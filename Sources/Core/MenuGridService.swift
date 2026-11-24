import Foundation
import CoreGraphics

public struct LeftMenuIcon {
    public let row: Int
    public let col: Int
    /// Normalized Vision coordinates (0..1, bottom-left origin)
    public let bounds: CGRect
    /// Normalized Vision center (0..1, bottom-left origin)
    public let center: CGPoint
}

public struct MenuGridGeometry {
    public let iconWidth: Double
    public let iconHeight: Double
    public let colCenters: [Double]
    public let topRowCenterY: Double
    public let rowStepY: Double
}

/// Generic computer-vision extractor for Pet Simulator 99 left-sidebar menu icons.
/// Infers the exact 2D icon grid from clean dark-outlined anchor icons, then segments
/// every occupied grid cell regardless of each icon's individual outline color.
public struct MenuGridService {

    /// Extracts all occupied left-menu icons in Vision coordinates (0..1, bottom-left origin).
    public static func extractLeftMenuIcons(in image: CGImage) -> [LeftMenuIcon] {
        let imgW = Double(image.width)
        let imgH = Double(image.height)
        guard imgW > 100 && imgH > 100 else { return [] }

        let x1 = max(1, Int(imgW * 0.24))
        let y0 = max(0, Int(imgH * 0.12))
        let y1 = min(image.height, Int(imgH * 0.78))
        let cw = x1
        let ch = y1 - y0
        guard cw >= 20 && ch >= 20,
              let cropped = image.cropping(to: CGRect(x: 0, y: y0, width: cw, height: ch)),
              let data = cropped.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return [] }

        let bpr = cropped.bytesPerRow
        let bpp = cropped.bitsPerPixel / 8
        guard bpp >= 3 else { return [] }

        let anchors = findCleanAnchors(ptr: ptr, w: cw, h: ch, bpr: bpr, bpp: bpp, yOffset: y0, imgH: imgH)
        guard let geom = inferGeometry(anchors: anchors) else { return [] }

        var icons: [LeftMenuIcon] = []
        var curY = geom.topRowCenterY
        var rowIdx = 0
        let maxBottomY = imgH * 0.74

        while curY + geom.iconHeight * 0.4 < maxBottomY {
            var rowHasIcon = false
            for (colIdx, cx) in geom.colCenters.enumerated() {
                if cellContainsIcon(ptr: ptr, w: cw, h: ch, bpr: bpr, bpp: bpp, yOffset: y0, cx: cx, cy: curY, iconW: geom.iconWidth, iconH: geom.iconHeight) {
                    rowHasIcon = true
                    let boxW = geom.iconWidth * 1.12
                    let boxH = geom.iconHeight * 1.12
                    let bx = max(0.0, cx - boxW * 0.5)
                    let by = max(0.0, curY - boxH * 0.5)
                    let actualW = min(imgW - bx, boxW)
                    let actualH = min(imgH - by, boxH)

                    let vX = bx / imgW
                    let vY = 1.0 - ((by + actualH) / imgH)
                    let vW = actualW / imgW
                    let vH = actualH / imgH
                    let vCenter = CGPoint(x: cx / imgW, y: 1.0 - (curY / imgH))

                    icons.append(LeftMenuIcon(
                        row: rowIdx,
                        col: colIdx,
                        bounds: CGRect(x: vX, y: vY, width: vW, height: vH),
                        center: vCenter
                    ))
                }
            }
            if !rowHasIcon && rowIdx >= 3 { break }
            curY += geom.rowStepY
            rowIdx += 1
        }
        return icons
    }

    /// Infers grid geometry from clean dark-outlined anchor icons.
    public static func inferGeometry(in image: CGImage) -> MenuGridGeometry? {
        let imgW = Double(image.width)
        let imgH = Double(image.height)
        guard imgW > 100 && imgH > 100 else { return nil }

        let x1 = max(1, Int(imgW * 0.24))
        let y0 = max(0, Int(imgH * 0.12))
        let y1 = min(image.height, Int(imgH * 0.78))
        let cw = x1
        let ch = y1 - y0
        guard cw >= 20 && ch >= 20,
              let cropped = image.cropping(to: CGRect(x: 0, y: y0, width: cw, height: ch)),
              let data = cropped.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }

        let anchors = findCleanAnchors(ptr: ptr, w: cw, h: ch, bpr: cropped.bytesPerRow, bpp: cropped.bitsPerPixel / 8, yOffset: y0, imgH: imgH)
        return inferGeometry(anchors: anchors)
    }

    private static func findCleanAnchors(
        ptr: UnsafePointer<UInt8>, w: Int, h: Int, bpr: Int, bpp: Int, yOffset: Int, imgH: Double
    ) -> [CGRect] {
        var dark = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            let rowOff = y * bpr
            for x in 0..<w {
                let off = rowOff + x * bpp
                let lum = (Int(ptr[off]) * 299 + Int(ptr[off + 1]) * 587 + Int(ptr[off + 2]) * 114) / 1000
                if lum < 55 { dark[y * w + x] = true }
            }
        }

        var visited = [Bool](repeating: false, count: w * h)
        var anchors: [CGRect] = []
        let minDim = max(14, Int(imgH * 0.032))
        let maxDim = Int(imgH * 0.11)
        var queue = [(Int, Int)]()
        queue.reserveCapacity(512)

        for sy in 0..<h {
            for sx in 0..<w {
                let startIdx = sy * w + sx
                guard dark[startIdx] && !visited[startIdx] else { continue }
                visited[startIdx] = true
                queue.removeAll(keepingCapacity: true)
                queue.append((sx, sy))
                var head = 0
                var minX = sx, maxX = sx, minY = sy, maxY = sy

                while head < queue.count {
                    let (cx, cy) = queue[head]
                    head += 1
                    if cx < minX { minX = cx }
                    if cx > maxX { maxX = cx }
                    if cy < minY { minY = cy }
                    if cy > maxY { maxY = cy }
                    for dy in -1...1 {
                        let ny = cy + dy
                        guard ny >= 0 && ny < h else { continue }
                        for dx in -1...1 {
                            let nx = cx + dx
                            guard nx >= 0 && nx < w else { continue }
                            let nIdx = ny * w + nx
                            if dark[nIdx] && !visited[nIdx] {
                                visited[nIdx] = true
                                queue.append((nx, ny))
                            }
                        }
                    }
                }

                let bw = maxX - minX + 1
                let bh = maxY - minY + 1
                let aspect = Double(bw) / Double(max(1, bh))
                if bw >= minDim && bw <= maxDim && bh >= minDim && bh <= maxDim && aspect >= 0.65 && aspect <= 1.45 && head >= bw * 2 {
                    anchors.append(CGRect(x: minX, y: minY + yOffset, width: bw, height: bh))
                }
            }
        }
        return anchors
    }

    private static func inferGeometry(anchors: [CGRect]) -> MenuGridGeometry? {
        guard anchors.count >= 4 else { return nil }
        let widths = anchors.map { Double($0.width) }.sorted()
        let heights = anchors.map { Double($0.height) }.sorted()
        let iconW = widths[widths.count / 2]
        let iconH = heights[heights.count / 2]

        let colCenters = cluster1D(anchors.map { Double($0.midX) }, tol: iconW * 0.4).sorted()
        let rowCenters = cluster1D(anchors.map { Double($0.midY) }, tol: iconH * 0.4).sorted()
        guard !colCenters.isEmpty && !rowCenters.isEmpty else { return nil }

        let diffs = zip(rowCenters, rowCenters.dropFirst()).map { $1 - $0 }
        let validDiffs = diffs.filter { $0 >= iconH * 0.9 && $0 <= iconH * 1.8 }.sorted()
        let rowStepY = validDiffs.isEmpty ? iconH * 1.25 : validDiffs[validDiffs.count / 2]

        return MenuGridGeometry(iconWidth: iconW, iconHeight: iconH, colCenters: colCenters, topRowCenterY: rowCenters[0], rowStepY: rowStepY)
    }

    private static func cluster1D(_ values: [Double], tol: Double) -> [Double] {
        guard !values.isEmpty else { return [] }
        let sorted = values.sorted()
        var groups: [[Double]] = [[sorted[0]]]
        for v in sorted.dropFirst() {
            if v - groups[groups.count - 1].last! <= tol {
                groups[groups.count - 1].append(v)
            } else {
                groups.append([v])
            }
        }
        return groups.filter { $0.count >= 2 }.map { $0[$0.count / 2] }
    }

    private static func cellContainsIcon(
        ptr: UnsafePointer<UInt8>, w: Int, h: Int, bpr: Int, bpp: Int, yOffset: Int,
        cx: Double, cy: Double, iconW: Double, iconH: Double
    ) -> Bool {
        let x0 = max(1, Int(cx - iconW * 0.50))
        let x1 = min(w - 1, Int(cx + iconW * 0.50))
        let y0 = max(1, Int(cy - iconH * 0.50) - yOffset)
        let y1 = min(h - 1, Int(cy + iconH * 0.50) - yOffset)
        let area = (x1 - x0) * (y1 - y0)
        guard area >= 50 else { return false }

        var edgeX = 0, edgeY = 0, colorful = 0, upperEdge = 0
        let midY = (y0 + y1) / 2
        for y in y0..<y1 {
            let rowOff = y * bpr
            let nextRowOff = (y + 1) * bpr
            for x in x0..<x1 {
                let off = rowOff + x * bpp
                let r = Int(ptr[off]), g = Int(ptr[off + 1]), b = Int(ptr[off + 2])
                if max(r, max(g, b)) - min(r, min(g, b)) > 45 { colorful += 1 }
                let rx = off + bpp
                let dx = abs(r - Int(ptr[rx])) + abs(g - Int(ptr[rx + 1])) + abs(b - Int(ptr[rx + 2]))
                if dx > 55 {
                    edgeX += 1
                    if y < midY { upperEdge += 1 }
                }
                let dyOff = nextRowOff + x * bpp
                let dy = abs(r - Int(ptr[dyOff])) + abs(g - Int(ptr[dyOff + 1])) + abs(b - Int(ptr[dyOff + 2]))
                if dy > 55 { edgeY += 1 }
            }
        }
        let fArea = Double(area)
        return (Double(edgeX) / fArea) > 0.035 &&
               (Double(edgeY) / fArea) > 0.035 &&
               (Double(colorful) / fArea) > 0.12 &&
               (Double(upperEdge) / (fArea * 0.5)) > 0.025
    }
}
