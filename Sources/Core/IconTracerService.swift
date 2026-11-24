import Foundation
import CoreGraphics

// MARK: - Icon Border Tracer

public struct IconTracerService {

    /// Traces the icon graphic directly above a recognized text label.
    /// Prefers the inferred 2D Left-Menu Grid (`MenuGridService`) for pixel-exact, spillover-free isolation,
    /// falling back to bounded tinted-stroke + row/column gap tracing for non-grid or synthetic images.
    public static func traceIconBounds(
        in image: CGImage,
        textBoundingBox: CGRect
    ) -> (bounds: CGRect, center: CGPoint)? {
        // 1. Primary: Snap to exact Left-Menu Grid cell directly above the label
        let gridIcons = MenuGridService.extractLeftMenuIcons(in: image)
        if let matched = matchGridIcon(gridIcons, above: textBoundingBox) {
            return (bounds: matched.bounds, center: matched.center)
        }

        // 2. Fallback: Bounded ROI dark/tinted stroke tracing with row & column gap isolation
        return traceBoundedROI(in: image, textBoundingBox: textBoundingBox)
    }

    private static func matchGridIcon(_ icons: [LeftMenuIcon], above textBox: CGRect) -> LeftMenuIcon? {
        let candidates = icons.filter { icon in
            let dx = abs(icon.center.x - textBox.midX)
            let horizontallyAligned = dx <= max(icon.bounds.width * 0.75, textBox.width * 0.6)
            // In Vision coords (bottom-left origin), icon sits above textBox.maxY
            let verticallyAbove = icon.center.y > textBox.maxY &&
                icon.bounds.minY >= textBox.maxY - (icon.bounds.height * 0.45) &&
                icon.bounds.minY <= textBox.maxY + (icon.bounds.height * 0.65)
            return horizontallyAligned && verticallyAbove
        }
        return candidates.min { abs($0.bounds.minY - textBox.maxY) < abs($1.bounds.minY - textBox.maxY) }
    }

    private static func traceBoundedROI(
        in image: CGImage,
        textBoundingBox: CGRect
    ) -> (bounds: CGRect, center: CGPoint)? {
        let imgW = Double(image.width)
        let imgH = Double(image.height)
        guard imgW > 50 && imgH > 50 else { return nil }

        let textPixelX = textBoundingBox.minX * imgW
        let textPixelW = textBoundingBox.width * imgW
        let textPixelTopY = (1.0 - textBoundingBox.maxY) * imgH
        let textPixelH = textBoundingBox.height * imgH
        let textMidX = textPixelX + (textPixelW * 0.5)

        let roiW = max(textPixelW * 1.4, textPixelH * 2.8)
        let roiH = textPixelH * 2.8
        let roiX = max(0, textMidX - (roiW * 0.5))
        let roiY = max(0, textPixelTopY - roiH)
        let roiActualW = min(imgW - roiX, roiW)
        let roiActualH = min(imgH - roiY, roiH + (textPixelH * 0.15))

        let roiRect = CGRect(x: roiX, y: roiY, width: roiActualW, height: roiActualH)
        guard let cropped = image.cropping(to: roiRect),
              let data = cropped.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }

        let w = cropped.width
        let h = cropped.height
        let bpr = cropped.bytesPerRow
        let bpp = cropped.bitsPerPixel / 8
        guard bpp >= 3 && w >= 15 && h >= 15 else { return nil }

        let textCutoffY = max(0, Int(Double(h) - (textPixelH * 0.25)))
        var darkPoints: [(x: Int, y: Int)] = []
        var colDarkCounts = [Int](repeating: 0, count: w)
        var rowDarkCounts = [Int](repeating: 0, count: max(1, textCutoffY))

        for y in 0..<textCutoffY {
            let rowOffset = y * bpr
            for x in 0..<w {
                let offset = rowOffset + (x * bpp)
                let r = Int(ptr[offset]), g = Int(ptr[offset + 1]), b = Int(ptr[offset + 2])
                let lum = (r * 299 + g * 587 + b * 114) / 1000
                if lum < 95 && min(r, min(g, b)) < 48 {
                    darkPoints.append((x: x, y: y))
                    colDarkCounts[x] += 1
                    rowDarkCounts[y] += 1
                }
            }
        }

        guard darkPoints.count >= 20 else { return nil }
        let localMidX = max(0, min(w - 1, Int(textMidX - roiX)))
        guard let (minX, maxX) = isolateGapBounds(counts: colDarkCounts, center: localMidX) else { return nil }

        // Row-gap isolation scanning upward from just above the text label
        let bottomRow = rowDarkCounts.lastIndex(where: { $0 > 0 }) ?? (textCutoffY - 1)
        var minY = bottomRow
        var emptyRun = 0
        while minY > 0 {
            if rowDarkCounts[minY] == 0 {
                emptyRun += 1
                if emptyRun >= 3 {
                    minY += 3
                    break
                }
            } else {
                emptyRun = 0
            }
            minY -= 1
        }
        let maxY = bottomRow
        while minY < maxY && rowDarkCounts[minY] == 0 { minY += 1 }

        let iconPixelW = Double(maxX - minX)
        let iconPixelH = Double(maxY - minY)
        guard iconPixelW >= 8 && iconPixelH >= 8 else { return nil }

        let absCenterX = roiX + Double(minX + maxX) * 0.5
        let absCenterY = roiY + Double(minY + maxY) * 0.5
        let visionBox = CGRect(
            x: (roiX + Double(minX)) / imgW,
            y: 1.0 - ((roiY + Double(maxY)) / imgH),
            width: iconPixelW / imgW,
            height: iconPixelH / imgH
        )
        return (bounds: visionBox, center: CGPoint(x: absCenterX / imgW, y: 1.0 - (absCenterY / imgH)))
    }

    private static func isolateGapBounds(counts: [Int], center: Int) -> (Int, Int)? {
        guard center >= 0 && center < counts.count else { return nil }
        var left = center
        while left > 0 && !(counts[left] == 0 && counts[max(0, left - 1)] == 0) { left -= 1 }
        while left < center && counts[left] == 0 { left += 1 }
        var right = center
        while right < counts.count - 1 && !(counts[right] == 0 && counts[min(counts.count - 1, right + 1)] == 0) { right += 1 }
        while right > center && counts[right] == 0 { right -= 1 }
        guard right - left >= 8 else { return nil }
        return (left, right)
    }

    /// Refines a detected event target by tracing its icon bounds.
    /// Falls back gracefully to the original proportional coordinates if tracing fails.
    public static func refineTarget(_ target: DetectedText, in image: CGImage) -> DetectedText {
        guard let traced = traceIconBounds(in: image, textBoundingBox: target.boundingBox) else {
            return target
        }
        return DetectedText(
            text: target.text,
            boundingBox: target.boundingBox,
            targetPoint: traced.center,
            wholeIconBox: traced.bounds,
            wordBoxes: target.wordBoxes
        )
    }
}
