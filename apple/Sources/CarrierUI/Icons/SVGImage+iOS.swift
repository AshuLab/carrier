#if os(iOS)
import CoreGraphics
import Foundation
import UIKit

/// Draws the bundled SVGs of the icon sets and the provider marks, which `UIImage` cannot read.
/// Only what those files use, which `SVGSupport` lists (and `SVGSupportTests` checks every bundled file against): the shapes, the path commands and the presentation
/// attributes, inherited from `svg` and `g`.
/// Everything is drawn in black: the image is a template, which takes the color of its text. Anything else in a file (a gradient, a clip, a transform) is ignored.
enum SVGImage {
    /// Pixels on the longer side of the bitmap: eight per point of the 24 point grid, sharp up to a 72 pt tile at 3x.
    static let pixels: CGFloat = 192

    /// The image, `viewBox` points square-ish (24 by 24 for the icons) at `pixels` on its longer side; nil when the text is not an SVG with a shape.
    static func image(_ svg: String, pixels: CGFloat = SVGImage.pixels) -> UIImage? {
        let reader = SVGReader()
        let parser = XMLParser(data: Data(svg.utf8))
        parser.delegate = reader
        // a file that stops half way still draws what was read
        parser.parse()
        guard reader.shapes.isEmpty == false, reader.box.width > 0, reader.box.height > 0 else { return nil }
        let box = reader.box
        let format = UIGraphicsImageRendererFormat()
        format.scale = pixels / max(box.width, box.height)
        format.opaque = false
        return UIGraphicsImageRenderer(size: box.size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: -box.minX, y: -box.minY)
            for shape in reader.shapes {
                cg.setLineWidth(shape.style.strokeWidth)
                cg.setLineCap(shape.style.cap)
                cg.setLineJoin(shape.style.join)
                if shape.style.fill {
                    cg.setFillColor(UIColor.black.withAlphaComponent(shape.style.fillOpacity).cgColor)
                    cg.addPath(shape.path)
                    cg.fillPath(using: shape.style.evenOdd ? .evenOdd : .winding)
                }
                if shape.style.stroke {
                    cg.setStrokeColor(UIColor.black.cgColor)
                    cg.addPath(shape.path)
                    cg.strokePath()
                }
            }
        }
    }
}

/// How a shape is painted. The defaults are the SVG's own: filled, not stroked, a stroke of 1 with butt caps and miter joins.
private struct SVGStyle {
    var fill = true
    var stroke = false
    var strokeWidth: CGFloat = 1
    var cap = CGLineCap.butt
    var join = CGLineJoin.miter
    var evenOdd = false
    var fillOpacity: CGFloat = 1

    /// This style with the presentation attributes of an element on top.
    func applying(_ attributes: [String: String]) -> SVGStyle {
        var style = self
        for (key, value) in attributes {
            switch SVGSupport.Presentation(rawValue: key) {
            case .fill: style.fill = value != "none"
            case .stroke: style.stroke = value != "none"
            case .strokeWidth: if let width = Double(value) { style.strokeWidth = CGFloat(width) }
            case .strokeLinecap: style.cap = value == "round" ? .round : value == "square" ? .square : .butt
            case .strokeLinejoin: style.join = value == "round" ? .round : value == "bevel" ? .bevel : .miter
            case .fillRule: style.evenOdd = value == "evenodd"
            case .fillOpacity: if let opacity = Double(value) { style.fillOpacity = CGFloat(opacity) }
            case nil: continue
            }
        }
        return style
    }
}

private final class SVGReader: NSObject, XMLParserDelegate {
    struct Shape {
        let path: CGPath
        let style: SVGStyle
    }

    var shapes: [Shape] = []
    var box = CGRect(x: 0, y: 0, width: 24, height: 24)
    private var styles: [SVGStyle] = [SVGStyle()]

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let style = styles[styles.count - 1].applying(attributes)
        styles.append(style)
        guard let element = SVGSupport.Element(rawValue: name) else { return }
        func number(_ key: String) -> CGFloat {
            assert(SVGSupport.geometry[element]?.contains(key) == true, "\(key) of <\(name)> is not in SVGSupport")
            return attributes[key].flatMap(Double.init).map { CGFloat($0) } ?? 0
        }
        let path = CGMutablePath()
        switch element {
        case .svg:
            let numbers = SVGScanner(attributes["viewBox"] ?? "").numbers()
            if numbers.count == 4 { box = CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]) }
        case .path:
            SVGScanner(attributes["d"] ?? "").addPath(to: path)
        case .circle:
            let r = number("r")
            path.addEllipse(in: CGRect(x: number("cx") - r, y: number("cy") - r, width: 2 * r, height: 2 * r))
        case .ellipse:
            path.addEllipse(in: CGRect(x: number("cx") - number("rx"), y: number("cy") - number("ry"), width: 2 * number("rx"), height: 2 * number("ry")))
        case .rect:
            let rect = CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
            // a missing radius takes the other's, and neither is more than half the side
            let rx = min(attributes["rx"] == nil ? number("ry") : number("rx"), rect.width / 2)
            let ry = min(attributes["ry"] == nil ? number("rx") : number("ry"), rect.height / 2)
            if rx > 0 && ry > 0 { path.addRoundedRect(in: rect, cornerWidth: rx, cornerHeight: ry) } else { path.addRect(rect) }
        case .line:
            path.move(to: CGPoint(x: number("x1"), y: number("y1")))
            path.addLine(to: CGPoint(x: number("x2"), y: number("y2")))
        case .polyline, .polygon:
            let numbers = SVGScanner(attributes["points"] ?? "").numbers()
            for index in stride(from: 0, to: numbers.count - 1, by: 2) {
                let point = CGPoint(x: numbers[index], y: numbers[index + 1])
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            if element == .polygon { path.closeSubpath() }
        case .g:
            return
        }
        if path.isEmpty == false { shapes.append(Shape(path: path, style: style)) }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        styles.removeLast()
    }
}

/// Reads the numbers and the commands of an SVG attribute: `d`, `points`, `viewBox`.
private struct SVGScanner {
    private let bytes: [UInt8]
    private var index = 0

    init(_ text: String) { bytes = Array(text.utf8) }

    func numbers() -> [CGFloat] {
        var scanner = self
        var found: [CGFloat] = []
        while let value = scanner.number() { found.append(value) }
        return found
    }

    private mutating func skipSeparators() {
        while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x2C || bytes[index] == 0x0A || bytes[index] == 0x09 || bytes[index] == 0x0D { index += 1 }
    }

    private func isDigit(_ byte: UInt8) -> Bool { byte >= 0x30 && byte <= 0x39 }

    /// A letter that may start a segment: `e` and `E` are exponents, not commands.
    private func isCommandLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 0x61 && (byte | 0x20) <= 0x7A && (byte | 0x20) != 0x65 }

    /// The next number: `-.5`, `1.5.5` (two numbers), `1e-3`; nil when the next thing is a command, the end or a number too big to be finite (`1e999`).
    private mutating func number() -> CGFloat? {
        skipSeparators()
        let start = index
        if index < bytes.count, bytes[index] == 0x2B || bytes[index] == 0x2D { index += 1 }
        while index < bytes.count, isDigit(bytes[index]) { index += 1 }
        if index < bytes.count, bytes[index] == 0x2E {
            index += 1
            while index < bytes.count, isDigit(bytes[index]) { index += 1 }
        }
        if index < bytes.count, bytes[index] == 0x65 || bytes[index] == 0x45 {
            var end = index + 1
            if end < bytes.count, bytes[end] == 0x2B || bytes[end] == 0x2D { end += 1 }
            if end < bytes.count, isDigit(bytes[end]) {
                while end < bytes.count, isDigit(bytes[end]) { end += 1 }
                index = end
            }
        }
        guard let text = String(bytes: bytes[start..<index], encoding: .utf8), let value = Double(text), value.isFinite else {
            index = start
            return nil
        }
        return CGFloat(value)
    }

    /// An arc's flag is one character, and may touch the number after it (`a1 1 0 011 1`).
    private mutating func flag() -> Bool? {
        skipSeparators()
        guard index < bytes.count, bytes[index] == 0x30 || bytes[index] == 0x31 else { return nil }
        index += 1
        return bytes[index - 1] == 0x31
    }

    /// The segments of a `d`, up to the first thing it cannot read: what came before is still drawn.
    func addPath(to path: CGMutablePath) {
        var scanner = self
        scanner.read(into: path)
    }

    private mutating func read(into path: CGMutablePath) {
        var command: UInt8 = 0
        var previous: UInt8 = 0
        var current = CGPoint.zero, start = CGPoint.zero
        var cubicControl = CGPoint.zero
        while true {
            skipSeparators()
            guard index < bytes.count else { return }
            let before = index
            if isCommandLetter(bytes[index]) || command == 0 {
                command = bytes[index]
                index += 1
            }
            guard SVGSupport.pathCommands.contains(Character(Unicode.Scalar(command))) else { return }
            let relative = command >= 0x61
            let origin = relative ? current : .zero
            func absolute(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x, y: origin.y + y) }
            switch command | 0x20 {
            case 0x6D:  // m
                guard let x = number(), let y = number() else { return }
                current = absolute(x, y)
                start = current
                path.move(to: current)
                // the pairs after the first are lines
                command = relative ? 0x6C : 0x4C
            case 0x6C:  // l
                guard let x = number(), let y = number() else { return }
                current = absolute(x, y)
                path.addLine(to: current)
            case 0x68:  // h
                guard let x = number() else { return }
                current = CGPoint(x: origin.x + x, y: current.y)
                path.addLine(to: current)
            case 0x76:  // v
                guard let y = number() else { return }
                current = CGPoint(x: current.x, y: origin.y + y)
                path.addLine(to: current)
            case 0x63, 0x73:  // c, s
                var first = CGPoint(x: 2 * current.x - cubicControl.x, y: 2 * current.y - cubicControl.y)
                if command | 0x20 == 0x63 {
                    guard let x1 = number(), let y1 = number() else { return }
                    first = absolute(x1, y1)
                } else if previous | 0x20 != 0x63 && previous | 0x20 != 0x73 {
                    first = current
                }
                guard let x2 = number(), let y2 = number(), let x = number(), let y = number() else { return }
                cubicControl = absolute(x2, y2)
                current = absolute(x, y)
                path.addCurve(to: current, control1: first, control2: cubicControl)
            case 0x71:  // q
                guard let x1 = number(), let y1 = number(), let x = number(), let y = number() else { return }
                current = absolute(x, y)
                path.addQuadCurve(to: current, control: absolute(x1, y1))
            case 0x61:  // a
                guard let rx = number(), let ry = number(), let turn = number(), let large = flag(), let sweep = flag(), let x = number(), let y = number() else { return }
                let end = absolute(x, y)
                SVGArc.add(to: path, from: current, radii: CGSize(width: abs(rx), height: abs(ry)), rotation: turn, large: large, sweep: sweep, end: end)
                current = end
            case 0x7A:  // z
                path.closeSubpath()
                current = start
                // only a command letter can follow a `z`: a number, a sign or any other byte has no command to belong to
                skipSeparators()
                if index < bytes.count, isCommandLetter(bytes[index]) == false { return }
            default:
                return
            }
            // an iteration that read nothing would read nothing again, for ever
            if index == before { return }
            previous = command
        }
    }
}

private enum SVGArc {
    /// An elliptical arc as cubic curves, one for every quarter turn at most (SVG 1.1, appendix F.6: the endpoint form becomes a centre and two angles).
    static func add(to path: CGMutablePath, from p0: CGPoint, radii: CGSize, rotation: CGFloat, large: Bool, sweep: Bool, end p1: CGPoint) {
        guard p0 != p1 else { return }
        var rx = radii.width, ry = radii.height
        guard rx > 0, ry > 0 else { return path.addLine(to: p1) }
        let phi = rotation * .pi / 180, cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy, y1 = -sinPhi * dx + cosPhi * dy
        // radii too small to reach the end grow until they just do
        let scale = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
        if scale > 1 { rx *= scale.squareRoot(); ry *= scale.squareRoot() }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let factor = (max(0, numerator / denominator)).squareRoot() * (large == sweep ? -1 : 1)
        let cx1 = factor * rx * y1 / ry, cy1 = -factor * ry * x1 / rx
        let centre = CGPoint(x: cosPhi * cx1 - sinPhi * cy1 + (p0.x + p1.x) / 2, y: sinPhi * cx1 + cosPhi * cy1 + (p0.y + p1.y) / 2)
        let start = atan2((y1 - cy1) / ry, (x1 - cx1) / rx)
        var delta = atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx) - start
        if sweep == false && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }

        func point(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: centre.x + cosPhi * rx * cos(angle) - sinPhi * ry * sin(angle),
                y: centre.y + sinPhi * rx * cos(angle) + cosPhi * ry * sin(angle))
        }
        func slope(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: -cosPhi * rx * sin(angle) - sinPhi * ry * cos(angle),
                y: -sinPhi * rx * sin(angle) + cosPhi * ry * cos(angle))
        }
        // huge radii overflow to NaN; a straight line is what is left to draw
        guard delta.isFinite else { return path.addLine(to: p1) }
        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(segments)
        let handle = 4 / 3 * tan(step / 4)
        for segment in 0..<segments {
            let from = start + step * CGFloat(segment), to = from + step
            let a = point(from), b = slope(from), c = slope(to)
            let target = segment == segments - 1 ? p1 : point(to)
            path.addCurve(
                to: target,
                control1: CGPoint(x: a.x + handle * b.x, y: a.y + handle * b.y),
                control2: CGPoint(x: target.x - handle * c.x, y: target.y - handle * c.y))
        }
    }
}
#endif
