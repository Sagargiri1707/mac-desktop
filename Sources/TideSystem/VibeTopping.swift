import AppKit
import TideCore

extension IconRenderer {
    /// What a vibe leaves along the top of an icon, the same size as the icon.
    public static func topping(_ vibe: Vibe, on icon: CGImage) -> CGImage? {
        let side = pixels
        var alpha = [UInt8](repeating: 0, count: side * side)
        let isRead = alpha.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                    bytesPerRow: side,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
            else { return false }
            context.draw(icon, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isRead else { return nil }
        // The first solid pixel from the top in each column.
        let tops = (0..<side).map { x in (0..<side).first { alpha[$0 * side + x] > 150 } }
        guard let peak = tops.compactMap({ $0 }).min() else { return nil }
        // Snow slides off steep corners.
        let columns = (0..<side).filter { x in tops[x].map { $0 - peak < side / 9 } ?? false }
        guard let first = columns.first, let last = columns.last, last - first > side / 8 else { return nil }

        func surface(_ x: Int) -> Double {
            let near = (max(first, x - 9)...min(last, x + 9)).compactMap { tops[$0] }.filter {
                $0 - peak < side / 5
            }
            return Double(side) - Double(near.reduce(0, +)) / Double(max(near.count, 1))
        }
        func depth(_ x: Int) -> Double {
            let edge = min(Double(min(x - first, last - x)) / 34, 1)
            return (25 + 5 * sin(Double(x) * 0.045) + 3 * sin(Double(x) * 0.11)) * sqrt(edge)
        }
        func cap(lowered: Double) -> CGPath {
            let path = CGMutablePath()
            let steps = Array(stride(from: first, through: last, by: 2))
            path.move(to: CGPoint(x: Double(first), y: surface(first)))
            for x in steps { path.addLine(to: CGPoint(x: Double(x), y: surface(x) + depth(x) * 0.62)) }
            for x in steps.reversed() {
                // Rounded drips along the lower edge.
                let drip = depth(x) * (0.42 + 0.4 * abs(sin(Double(x) * 0.052)))
                path.addLine(to: CGPoint(x: Double(x), y: surface(x) - drip - lowered))
            }
            path.closeSubpath()
            return path
        }
        return draw { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            func lay(_ top: CGColor, _ shade: CGColor) {
                context.addPath(cap(lowered: 5))
                context.setFillColor(shade)
                context.fillPath()
                context.addPath(cap(lowered: 0))
                context.setFillColor(top)
                context.fillPath()
            }
            /// A place along the top edge, from 0 to 1.
            func spot(_ part: Double) -> (x: Double, y: Double) {
                let x = first + Int(Double(last - first) * part)
                return (Double(x), surface(x))
            }
            // Pieces are sized for a full icon, and shrink on narrow shapes.
            let unit = Double(side) / 512 * min(Double(last - first) / Double(side) / 0.6, 1)
            switch vibe {
            case .auto, .off: break
            case .snow: lay(paint(0xFAFCFF), paint(0x9EC2E6, 0.9))
            case .spring:
                for (part, lift, radius, petal) in [
                    (0.05, -8, 38, 0xFFFFFF), (0.27, 0, 40, 0xFF8FBC), (0.14, 8, 50, 0xFFB3D1),
                    (0.88, 2, 44, 0xFF9EC4), (0.99, -10, 32, 0xFFFFFF),
                ] as [(Double, Double, Double, UInt32)] {
                    let at = spot(part)
                    context.leaf(
                        at.x + 26 * unit, at.y + (lift - 16) * unit, 30 * unit, turn: 2, paint(0x58A858))
                    context.flower(
                        at.x, min(at.y + lift * unit, Double(side) - radius * unit - 3), radius * unit,
                        petals: 5, petal: paint(petal),
                        middle: paint(0xF6B93B))
                }
            case .summer:
                let middle = spot(0.5)
                let (y, half) = (middle.y - 26 * unit, 58 * unit)
                context.setStrokeColor(paint(0x1B1D22))
                context.setLineWidth(12 * unit)
                context.setLineCap(.round)
                context.move(to: CGPoint(x: middle.x - 140 * unit, y: y + 24 * unit))
                context.addLine(to: CGPoint(x: middle.x + 140 * unit, y: y + 24 * unit))
                context.strokePath()
                for offset in [-70.0, 70] {
                    let lens = CGRect(
                        x: middle.x + offset * unit - half, y: y - 40 * unit, width: half * 2,
                        height: 74 * unit)
                    let shape = CGPath(
                        roundedRect: lens, cornerWidth: 32 * unit, cornerHeight: 32 * unit, transform: nil)
                    context.addPath(shape)
                    context.setFillColor(paint(0x1B1D22))
                    context.fillPath()
                    context.saveGState()
                    context.addPath(shape)
                    context.clip()
                    context.setStrokeColor(paint(0xFF9F45, 0.85))
                    context.setLineWidth(16 * unit)
                    context.move(to: CGPoint(x: lens.minX + 18 * unit, y: lens.minY - 4))
                    context.addLine(to: CGPoint(x: lens.midX + 22 * unit, y: lens.maxY + 4))
                    context.strokePath()
                    context.restoreGState()
                }
            case .autumn:
                for (part, lift, radius, turn, color) in [
                    (0.03, -6, 44, 0.6, 0x9C2F1B), (0.2, 6, 50, -0.5, 0xE67A1E), (0.4, -4, 38, 1.9, 0xF2B030),
                    (0.74, 0, 40, -1.4, 0xC8401F), (0.92, 2, 50, 0.4, 0xE9962A),
                ] as [(Double, Double, Double, Double, UInt32)] {
                    let at = spot(part)
                    context.leaf(
                        at.x, min(at.y + lift * unit, Double(side) - radius * unit - 3), radius * unit,
                        turn: turn, paint(color))
                }
            case .mountains:
                lay(paint(0x5E9A55), paint(0x2F5E3C, 0.9))
                for (part, tall) in [(0.08, 78.0), (0.24, 104), (0.38, 70), (0.86, 92), (0.98, 64)] {
                    let at = spot(part)
                    context.pine(
                        at.x, min(at.y - 8 * unit, Double(side) - tall * unit - 3), tall: tall * unit,
                        paint(0x23614A), snowy: true)
                }
            case .beach:
                lay(paint(0xF4DDA6), paint(0xC9A766, 0.95))
                let (star, shell) = (spot(0.2), spot(0.84))
                context.starfish(
                    star.x, min(star.y + 8 * unit, Double(side) - 46 * unit), 38 * unit, turn: 0.3)
                for rib in -3...3 {
                    context.saveGState()
                    context.translateBy(x: shell.x, y: min(shell.y - 12 * unit, Double(side) - 66 * unit))
                    context.rotate(by: Double(rib) * -0.33)
                    context.setFillColor(rib.isMultiple(of: 2) ? paint(0xFFE9EE) : paint(0xF7A8B8))
                    context.fillEllipse(
                        in: CGRect(x: -11 * unit, y: 0, width: 22 * unit, height: 62 * unit))
                    context.restoreGState()
                }
            }
        }
    }
}
