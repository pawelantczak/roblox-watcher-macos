import Foundation
import AppKit
import CoreGraphics
import Vision
import ImageIO

// MARK: - Screen Capture & Vision OCR Service

public struct VisionService {
    
    public static func captureRobloxWindow(savePath: String) -> (image: CGImage, bounds: CGRect)? {
        let task = Process()
        task.launchPath = "/usr/sbin/screencapture"
        
        var windowBounds = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        if let win = WindowService.findRobloxWindow() {
            task.arguments = ["-x", "-o", "-l", "\(win.windowId)", savePath]
            windowBounds = win.bounds
        } else {
            // Attempt to restore window if Roblox is running but minimized in Dock
            WindowService.unminimizeRobloxIfNeeded()
            if let win = WindowService.findRobloxWindow() {
                task.arguments = ["-x", "-o", "-l", "\(win.windowId)", savePath]
                windowBounds = win.bounds
            } else {
                // Safety: Never capture the user's primary monitor to prevent OCR false-positives
                return nil
            }
        }
         
        try? task.run()
        task.waitUntilExit()
        
        guard task.terminationStatus == 0 else { return nil }
        let url = URL(fileURLWithPath: savePath) as CFURL
        guard let source = CGImageSourceCreateWithURL(url, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return (cgImage, windowBounds)
    }
    
    public static func scanScreenForText(image: CGImage) -> (detected: [DetectedText], durationMs: Double) {
        let startTime = DispatchTime.now()
        var detected: [DetectedText] = []
        let request = VNRecognizeTextRequest { req, _ in
            guard let observations = req.results as? [VNRecognizedTextObservation] else { return }
            for obs in observations {
                if let topCandidate = obs.topCandidates(1).first {
                    let words = extractWordBoxes(from: obs, candidate: topCandidate)
                    detected.append(DetectedText(text: topCandidate.string, boundingBox: obs.boundingBox, wordBoxes: words))
                }
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        
        let endTime = DispatchTime.now()
        let elapsedNano = endTime.uptimeNanoseconds - startTime.uptimeNanoseconds
        let durationMs = Double(elapsedNano) / 1_000_000.0
        return (detected, durationMs)
    }
    
    public static func scanLeftSidebarForText(image: CGImage, sidebarWidthRatio: CGFloat = 0.20, scale: Int = 4) -> [DetectedText] {
        let sidebarWidth = max(1, Int(CGFloat(image.width) * sidebarWidthRatio))
        guard let sidebar = image.cropping(to: CGRect(x: 0, y: 0, width: sidebarWidth, height: image.height)) else { return [] }
        
        let targetW = sidebarWidth * scale
        let targetH = image.height * scale
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        
        ctx.interpolationQuality = .high
        ctx.draw(sidebar, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        guard let upscaled = ctx.makeImage() else { return [] }
        
        var detected: [DetectedText] = []
        let req = VNRecognizeTextRequest { r, _ in
            guard let observations = r.results as? [VNRecognizedTextObservation] else { return }
            for obs in observations {
                guard let top = obs.topCandidates(1).first else { continue }
                let mappedX = (obs.boundingBox.origin.x * CGFloat(sidebarWidth)) / CGFloat(image.width)
                let mappedW = (obs.boundingBox.size.width * CGFloat(sidebarWidth)) / CGFloat(image.width)
                let fullBox = CGRect(x: mappedX, y: obs.boundingBox.origin.y, width: mappedW, height: obs.boundingBox.size.height)
                let words = extractWordBoxes(
                    from: obs,
                    candidate: top,
                    transformX: { ($0 * CGFloat(sidebarWidth)) / CGFloat(image.width) },
                    transformW: { ($0 * CGFloat(sidebarWidth)) / CGFloat(image.width) }
                )
                detected.append(DetectedText(text: top.string, boundingBox: fullBox, wordBoxes: words))
            }
        }
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        
        let handler = VNImageRequestHandler(cgImage: upscaled, options: [:])
        try? handler.perform([req])
        return detected
    }
    
    private static func extractWordBoxes(
        from observation: VNRecognizedTextObservation,
        candidate: VNRecognizedText,
        transformX: ((CGFloat) -> CGFloat)? = nil,
        transformW: ((CGFloat) -> CGFloat)? = nil
    ) -> [DetectedWord] {
        let string = candidate.string
        let words = string.components(separatedBy: .whitespacesAndNewlines)
        guard words.count > 1 else {
            let b = observation.boundingBox
            let fx = transformX?(b.origin.x) ?? b.origin.x
            let fw = transformW?(b.size.width) ?? b.size.width
            return [DetectedWord(word: string, boundingBox: CGRect(x: fx, y: b.origin.y, width: fw, height: b.size.height))]
        }
        var wordBoxes: [DetectedWord] = []
        var searchStart = string.startIndex
        for w in words where !w.isEmpty {
            if let range = string.range(of: w, range: searchStart..<string.endIndex) {
                if let box = try? candidate.boundingBox(for: range) {
                    let b = box.boundingBox
                    let fx = transformX?(b.origin.x) ?? b.origin.x
                    let fw = transformW?(b.size.width) ?? b.size.width
                    wordBoxes.append(DetectedWord(word: w, boundingBox: CGRect(x: fx, y: b.origin.y, width: fw, height: b.size.height)))
                }
                searchStart = range.upperBound
            }
        }
        return wordBoxes.isEmpty ? [DetectedWord(word: string, boundingBox: observation.boundingBox)] : wordBoxes
    }
    
    public static func createThumbnailBase64(from imageURL: URL, maxDimension: CGFloat = 960) -> String? {
        guard FileManager.default.fileExists(atPath: imageURL.path),
              let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let rep = NSBitmapImageRep(cgImage: thumbnail)
        guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.65]) else { return nil }
        return jpegData.base64EncodedString()
    }
    
    public static func cropBase64(from image: CGImage, boundingBox: CGRect, scale: Double = 1.0) -> String? {
        let imgW = Double(image.width)
        let imgH = Double(image.height)
        let boxW = max(32.0, Double(boundingBox.width) * imgW)
        let boxH = max(32.0, Double(boundingBox.height) * imgH)
        let x0: Double
        let y0: Double
        let cropW: Double
        let cropH: Double
        if scale > 1.0 {
            let targetW = boxW * scale
            let targetH = boxH * scale
            let midX = Double(boundingBox.midX) * imgW
            let midY = (1.0 - Double(boundingBox.midY)) * imgH
            x0 = max(0.0, midX - targetW * 0.5)
            y0 = max(0.0, midY - targetH * 0.5)
            cropW = min(imgW - x0, targetW)
            cropH = min(imgH - y0, targetH)
        } else {
            let padX = max(4.0, boxW * 0.06)
            let padY = max(4.0, boxH * 0.06)
            x0 = max(0.0, Double(boundingBox.minX) * imgW - padX)
            y0 = max(0.0, (1.0 - Double(boundingBox.maxY)) * imgH - padY)
            cropW = min(imgW - x0, boxW + padX * 2.0)
            cropH = min(imgH - y0, boxH + padY * 2.0)
        }
        let cropRect = CGRect(x: x0, y: y0, width: max(1.0, cropW), height: max(1.0, cropH))
        guard let cropped = image.cropping(to: cropRect) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cropped)
        return rep.representation(using: .png, properties: [:])?.base64EncodedString()
    }
}
