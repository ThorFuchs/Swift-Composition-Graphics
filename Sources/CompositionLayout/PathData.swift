// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Reads SVG path data into absolute lines and cubic curves.
enum PathData {
    /// The path, or nil when the data is malformed, does not start with a move, holds a number that
    /// is not finite or beyond 1,000,000, or has more than `maximumCommands` commands.
    static func parse(_ text: String, maximumCommands: Int = 4096) -> ScenePath? {
        var scanner = Scanner(Array(text.utf8))
        var out: [ScenePath.Command] = []
        var current = Point(x: 0, y: 0), start = current, control = current
        var previous: UInt8 = 0
        while let letter = scanner.command() {
            let relative = letter >= 0x61
            let op = letter & 0xDF
            guard previous != 0 || op == 0x4D else { return nil }
            func point() -> Point? {
                guard let x = scanner.number(), let y = scanner.number() else { return nil }
                return relative ? Point(x: current.x + x, y: current.y + y) : Point(x: x, y: y)
            }
            var first = true
            repeat {
                guard out.count < maximumCommands else { return nil }
                switch op {
                case 0x4D: // M; further pairs are lines
                    guard let p = point() else { return nil }
                    out.append(first ? .move(p) : .line(p))
                    if first { start = p }
                    current = p
                case 0x4C:
                    guard let p = point() else { return nil }
                    out.append(.line(p)); current = p
                case 0x48:
                    guard let x = scanner.number() else { return nil }
                    current.x = relative ? current.x + x : x
                    out.append(.line(current))
                case 0x56:
                    guard let y = scanner.number() else { return nil }
                    current.y = relative ? current.y + y : y
                    out.append(.line(current))
                case 0x43, 0x53:
                    let smooth = op == 0x53, followsCurve = previous == 0x43 || previous == 0x53
                    guard let a = smooth ? (followsCurve ? mirrored(control, current) : current) : point(), let b = point(), let p = point() else { return nil }
                    out.append(.curve(a, b, p)); control = b; current = p
                case 0x51, 0x54:
                    let smooth = op == 0x54, followsCurve = previous == 0x51 || previous == 0x54
                    guard let q = smooth ? (followsCurve ? mirrored(control, current) : current) : point(), let p = point() else { return nil }
                    out.append(quadratic(from: current, q, p)); control = q; current = p
                case 0x41:
                    guard let rx = scanner.number(), let ry = scanner.number(), let angle = scanner.number(),
                          let large = scanner.flag(), let sweep = scanner.flag(), let p = point() else { return nil }
                    out += arc(from: current, to: p, rx: abs(rx), ry: abs(ry), degrees: angle, large: large, sweep: sweep); current = p
                case 0x5A:
                    out.append(.close); current = start
                default: return nil
                }
                previous = op
                first = false
            } while op != 0x5A && scanner.hasNumber()
        }
        return scanner.atEnd && !out.isEmpty ? ScenePath(out) : nil
    }

    static func quadratic(from s: Point, _ q: Point, _ p: Point) -> ScenePath.Command {
        .curve(Point(x: s.x + (q.x - s.x) * 2 / 3, y: s.y + (q.y - s.y) * 2 / 3), Point(x: p.x + (q.x - p.x) * 2 / 3, y: p.y + (q.y - p.y) * 2 / 3), p)
    }

    private static func mirrored(_ c: Point, _ p: Point) -> Point { Point(x: 2 * p.x - c.x, y: 2 * p.y - c.y) }

    /// An elliptical arc as curves of at most a quarter turn (SVG 1.1, appendix F.6).
    static func arc(from s: Point, to e: Point, rx: Double, ry: Double, degrees: Double, large: Bool, sweep: Bool) -> [ScenePath.Command] {
        if s == e { return [] }
        if rx == 0 || ry == 0 { return [.line(e)] }
        let phi = degrees * .pi / 180, c = cos(phi), n = sin(phi)
        let dx = (s.x - e.x) / 2, dy = (s.y - e.y) / 2
        let x1 = c * dx + n * dy, y1 = -n * dx + c * dy
        let grow = max(1, (x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)).squareRoot())
        let rx = rx * grow, ry = ry * grow
        let top = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let k = (large == sweep ? -1.0 : 1.0) * (max(0, top) / (rx * rx * y1 * y1 + ry * ry * x1 * x1)).squareRoot()
        let cx1 = k * rx * y1 / ry, cy1 = -k * ry * x1 / rx
        let cx = c * cx1 - n * cy1 + (s.x + e.x) / 2, cy = n * cx1 + c * cy1 + (s.y + e.y) / 2
        let a0 = atan2((y1 - cy1) / ry, (x1 - cx1) / rx)
        var sweepAngle = atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx) - a0
        if sweep, sweepAngle < 0 { sweepAngle += 2 * .pi } else if !sweep, sweepAngle > 0 { sweepAngle -= 2 * .pi }
        let count = max(1, Int((abs(sweepAngle) / (.pi / 2) - 1e-9).rounded(.up))), step = sweepAngle / Double(count), t = 4 / 3 * tan(step / 4)
        func at(_ x: Double, _ y: Double) -> Point { Point(x: cx + c * rx * x - n * ry * y, y: cy + n * rx * x + c * ry * y) }
        return (0..<count).map { i in
            let a = a0 + step * Double(i), b = a + step
            return .curve(at(cos(a) - t * sin(a), sin(a) + t * cos(a)), at(cos(b) + t * sin(b), sin(b) - t * cos(b)), i == count - 1 ? e : at(cos(b), sin(b)))
        }
    }

    /// Numbers separated by white space and commas, or nil for anything else.
    static func numbers(_ text: String, maximum: Int = 8192) -> [Double]? {
        var scanner = Scanner(Array(text.utf8)), out: [Double] = []
        while scanner.hasNumber() {
            guard out.count < maximum, let n = scanner.number() else { return nil }
            out.append(n)
        }
        return scanner.atEnd ? out : nil
    }

    struct Scanner {
        let bytes: [UInt8]
        var i = 0
        init(_ bytes: [UInt8]) { self.bytes = bytes }

        mutating func skip() { while i < bytes.count, [0x20, 0x09, 0x0A, 0x0D, 0x2C].contains(bytes[i]) { i += 1 } }
        var atEnd: Bool { mutating get { skip(); return i == bytes.count } }

        mutating func command() -> UInt8? {
            skip()
            guard i < bytes.count, (0x41...0x5A).contains(bytes[i]) || (0x61...0x7A).contains(bytes[i]) else { return nil }
            defer { i += 1 }
            return bytes[i]
        }
        mutating func hasNumber() -> Bool {
            skip()
            return i < bytes.count && ((0x30...0x39).contains(bytes[i]) || [0x2B, 0x2D, 0x2E].contains(bytes[i]))
        }
        mutating func flag() -> Bool? {
            skip()
            guard i < bytes.count, bytes[i] == 0x30 || bytes[i] == 0x31 else { return nil }
            defer { i += 1 }
            return bytes[i] == 0x31
        }
        mutating func number() -> Double? {
            skip()
            let start = i
            func digits() -> Int { let s = i; while i < bytes.count, (0x30...0x39).contains(bytes[i]) { i += 1 }; return i - s }
            if i < bytes.count, bytes[i] == 0x2B || bytes[i] == 0x2D { i += 1 }
            var count = digits()
            if i < bytes.count, bytes[i] == 0x2E { i += 1; count += digits() }
            guard count > 0 else { return nil }
            if i < bytes.count, bytes[i] | 0x20 == 0x65 {
                let mark = i
                i += 1
                if i < bytes.count, bytes[i] == 0x2B || bytes[i] == 0x2D { i += 1 }
                if digits() == 0 { i = mark }
            }
            guard let value = Double(String(decoding: bytes[start..<i], as: UTF8.self)), value.isFinite, abs(value) <= 1_000_000 else { return nil }
            return value
        }
    }
}

extension ScenePath {
    /// The exact bounds of the drawn geometry, without the stroke's width; nil for an empty path.
    public var bounds: Rect? {
        var x = (Double.infinity, -Double.infinity), y = x
        func add(_ p: Point) { x = (min(x.0, p.x), max(x.1, p.x)); y = (min(y.0, p.y), max(y.1, p.y)) }
        /// Where one coordinate of a curve turns, as parameters in 0…1.
        func turns(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double) -> [Double] {
            let a = -p0 + 3 * p1 - 3 * p2 + p3, b = 2 * (p0 - 2 * p1 + p2), c = p1 - p0
            var roots: [Double] = []
            if abs(a) < 1e-12 { if abs(b) > 1e-12 { roots = [-c / b] } }
            else { let d = b * b - 4 * a * c; if d >= 0 { roots = [(-b + d.squareRoot()) / (2 * a), (-b - d.squareRoot()) / (2 * a)] } }
            return roots.filter { $0 > 0 && $0 < 1 }
        }
        var current = Point(x: 0, y: 0), start = current
        for command in commands {
            switch command {
            case .move(let p): current = p; start = p; add(p)
            case .line(let p): current = p; add(p)
            case .curve(let a, let b, let p):
                for t in turns(current.x, a.x, b.x, p.x) + turns(current.y, a.y, b.y, p.y) {
                    let u = 1 - t
                    func at(_ s: Double, _ a: Double, _ b: Double, _ e: Double) -> Double { u * u * u * s + 3 * u * u * t * a + 3 * u * t * t * b + t * t * t * e }
                    add(Point(x: at(current.x, a.x, b.x, p.x), y: at(current.y, a.y, b.y, p.y)))
                }
                current = p; add(p)
            case .close: current = start
            }
        }
        return x.0 <= x.1 ? Rect(x: x.0, y: y.0, width: x.1 - x.0, height: y.1 - y.0) : nil
    }

    /// An ellipse that touches all four sides of `rect`.
    public static func ellipse(in rect: Rect) -> ScenePath {
        let k = 0.5522847498, rx = rect.width / 2, ry = rect.height / 2, cx = rect.midX, cy = rect.midY
        func p(_ x: Double, _ y: Double) -> Point { Point(x: cx + x * rx, y: cy + y * ry) }
        return ScenePath([.move(p(1, 0)), .curve(p(1, k), p(k, 1), p(0, 1)), .curve(p(-k, 1), p(-1, k), p(-1, 0)),
                          .curve(p(-1, -k), p(-k, -1), p(0, -1)), .curve(p(k, -1), p(1, -k), p(1, 0)), .close])
    }
}
