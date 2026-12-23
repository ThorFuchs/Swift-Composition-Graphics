// SPDX-License-Identifier: Apache-2.0

/// Checks a PNG completely before it is embedded: structure, checksums, dimensions and the pixel
/// stream. What it returns holds only the chunks that decide the pixels, so text, times and camera
/// data never reach a drawing.
enum PNG {
    enum Problem: Error { case corrupt(String), unsupported(String), tooManyPixels }
    struct Image { var bytes: [UInt8]; var width: Int; var height: Int; var scanlines: [UInt8] }

    static let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    /// Color space chunks change how pixels look, so they stay.
    static let keptAncillary: Set<String> = ["tRNS", "sRGB", "gAMA", "cHRM", "iCCP"]

    static func read(_ data: [UInt8], maximumPixels: Int) throws(Problem) -> Image {
        guard data.count >= 8, Array(data[0..<8]) == signature else { throw .unsupported("not a PNG file") }
        func u32(_ i: Int) -> Int { Int(data[i]) << 24 | Int(data[i + 1]) << 16 | Int(data[i + 2]) << 8 | Int(data[i + 3]) }
        var out = signature, at = 8
        var width = 0, height = 0, depth = 0, color = 0, interlaced = false
        var stream: [UInt8] = [], palette = false, dataEnded = false, ended = false
        while at < data.count {
            guard !ended else { throw .corrupt("data after the end") }
            guard data.count - at >= 12 else { throw .corrupt("a chunk is cut off") }
            let length = u32(at)
            guard length <= data.count - at - 12 else { throw .corrupt("a chunk is cut off") }
            let body = at + 8, end = body + length
            guard data[at + 4..<body].allSatisfy({ (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }) else { throw .corrupt("a chunk has no valid name") }
            let name = String(decoding: data[at + 4..<body], as: UTF8.self)
            guard crc(data[at + 4..<end]) == UInt32(u32(end)) else { throw .corrupt("the checksum of \(name) is wrong") }
            if at == 8, name != "IHDR" { throw .corrupt("IHDR is not the first chunk") }
            if !stream.isEmpty, name != "IDAT" { dataEnded = true }
            var keep = true
            switch name {
            case "IHDR":
                guard at == 8, length == 13 else { throw .corrupt("IHDR is misplaced or has a wrong length") }
                width = u32(body); height = u32(body + 4)
                depth = Int(data[body + 8]); color = Int(data[body + 9])
                let depths = [0: [1, 2, 4, 8, 16], 2: [8, 16], 3: [1, 2, 4, 8], 4: [8, 16], 6: [8, 16]][color] ?? []
                guard width > 0, height > 0, depths.contains(depth), data[body + 10] == 0, data[body + 11] == 0, data[body + 12] <= 1 else {
                    throw .corrupt("IHDR has values the format does not define")
                }
                guard width <= maximumPixels, height <= maximumPixels / width else { throw .tooManyPixels }
                interlaced = data[body + 12] == 1
            case "PLTE":
                guard !palette, stream.isEmpty, length > 0, length % 3 == 0, length <= 768 else { throw .corrupt("PLTE is misplaced or has a wrong length") }
                palette = true
            case "IDAT":
                guard !dataEnded, color != 3 || palette else { throw .corrupt("IDAT is misplaced") }
                stream += data[body..<end]
            case "IEND":
                guard length == 0, !stream.isEmpty else { throw .corrupt("there are no pixels") }
                ended = true
            case "acTL", "fcTL", "fdAT": throw .unsupported("animated PNG")
            default:
                guard data[at + 4] & 0x20 != 0 else { throw .unsupported("the critical chunk \(name)") }
                keep = keptAncillary.contains(name)
            }
            if keep { out += data[at..<end + 4] }
            at = end + 4
        }
        guard ended else { throw .corrupt("the end is missing") }

        let channels = [0: 1, 2: 3, 3: 1, 4: 2, 6: 4][color]!
        func rowBytes(_ w: Int) -> Int { (w * channels * depth + 7) / 8 }
        // Passes of Adam7: start and step in x, then in y.
        let passes = interlaced ? [(0, 8, 0, 8), (4, 8, 0, 8), (0, 4, 4, 8), (2, 4, 0, 4), (0, 2, 2, 4), (1, 2, 0, 2), (0, 1, 1, 2)] : [(0, 1, 0, 1)]
        let sizes = passes.map { p in (width: (width - p.0 + p.1 - 1) / p.1, height: (height - p.2 + p.3 - 1) / p.3) }.filter { $0.width > 0 && $0.height > 0 }
        let expected = sizes.reduce(0) { $0 + $1.height * (rowBytes($1.width) + 1) }
        guard let scanlines = Inflate.zlib(stream, expected: expected) else { throw .corrupt("the pixel data cannot be read") }
        var row = 0
        for size in sizes {
            for _ in 0..<size.height {
                guard scanlines[row] <= 4 else { throw .corrupt("a row has an unknown filter") }
                row += rowBytes(size.width) + 1
            }
        }
        return Image(bytes: out, width: width, height: height, scanlines: scanlines)
    }

    private static let table: [UInt32] = (0..<256).map { n in
        (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
    }
    static func crc(_ bytes: ArraySlice<UInt8>) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in bytes { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }
}

/// Decompresses a zlib stream (RFC 1950 and 1951) of a known size.
enum Inflate {
    /// The decompressed bytes, or nil when the stream is damaged or does not have exactly `expected` bytes.
    static func zlib(_ input: [UInt8], expected: Int) -> [UInt8]? {
        guard input.count >= 6, input[0] & 0x0F == 8, input[0] >> 4 <= 7, (Int(input[0]) << 8 | Int(input[1])) % 31 == 0, input[1] & 0x20 == 0 else { return nil }
        var reader = Reader(bytes: input, position: 2, end: input.count - 4)
        guard let out = blocks(&reader, expected: expected), out.count == expected, reader.position == reader.end else { return nil }
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in out { a = (a + UInt32(byte)) % 65521; b = (b + a) % 65521 }
        let n = input.count
        let sum = UInt32(input[n - 4]) << 24 | UInt32(input[n - 3]) << 16 | UInt32(input[n - 2]) << 8 | UInt32(input[n - 1])
        return sum == b << 16 | a ? out : nil
    }

    struct Reader {
        let bytes: [UInt8]
        var position: Int
        let end: Int
        var hold: UInt32 = 0, count = 0

        init(bytes: [UInt8], position: Int, end: Int) { self.bytes = bytes; self.position = position; self.end = end }

        mutating func bits(_ n: Int) -> Int? {
            while count < n {
                guard position < end else { return nil }
                hold |= UInt32(bytes[position]) << UInt32(count)
                position += 1; count += 8
            }
            let value = Int(hold & ((1 << UInt32(n)) - 1))
            hold >>= UInt32(n); count -= n
            return value
        }
        mutating func align() { hold = 0; count = 0 }
    }

    /// Canonical Huffman codes as counts per length and symbols in order.
    struct Codes {
        var counts = [Int](repeating: 0, count: 16)
        var symbols: [Int]

        init?(_ lengths: [Int]) {
            for l in lengths { counts[l] += 1 }
            counts[0] = 0
            var left = 1
            for l in 1..<16 { left = left * 2 - counts[l]; if left < 0 { return nil } }
            var offsets = [Int](repeating: 0, count: 17)
            for l in 1..<16 { offsets[l + 1] = offsets[l] + counts[l] }
            symbols = [Int](repeating: 0, count: lengths.count)
            for (symbol, l) in lengths.enumerated() where l > 0 { symbols[offsets[l]] = symbol; offsets[l] += 1 }
        }

        func next(_ reader: inout Reader) -> Int? {
            var code = 0, first = 0, index = 0
            for l in 1..<16 {
                guard let bit = reader.bits(1) else { return nil }
                code |= bit
                if code - counts[l] < first { return symbols[index + code - first] }
                index += counts[l]
                first = (first + counts[l]) << 1
                code <<= 1
            }
            return nil
        }
    }

    static let fixedLiterals = Codes([Int](repeating: 8, count: 144) + [Int](repeating: 9, count: 112) + [Int](repeating: 7, count: 24) + [Int](repeating: 8, count: 8))!
    static let fixedDistances = Codes([Int](repeating: 5, count: 30))!
    static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

    static func blocks(_ reader: inout Reader, expected: Int) -> [UInt8]? {
        var out: [UInt8] = []
        out.reserveCapacity(expected)
        while true {
            guard let last = reader.bits(1), let kind = reader.bits(2) else { return nil }
            switch kind {
            case 0:
                reader.align()
                guard let n = reader.bits(16), let check = reader.bits(16), n == ~check & 0xFFFF,
                      reader.end - reader.position >= n, out.count + n <= expected else { return nil }
                out += reader.bytes[reader.position..<reader.position + n]
                reader.position += n
            case 1:
                guard symbols(&reader, fixedLiterals, fixedDistances, &out, expected) else { return nil }
            case 2:
                guard let a = reader.bits(5), let b = reader.bits(5), let c = reader.bits(4), a <= 29, b <= 29 else { return nil }
                var lengths = [Int](repeating: 0, count: 19)
                for i in [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15].prefix(c + 4) {
                    guard let l = reader.bits(3) else { return nil }
                    lengths[i] = l
                }
                guard let code = Codes(lengths) else { return nil }
                var all: [Int] = []
                let total = a + 257 + b + 1
                while all.count < total {
                    guard let symbol = code.next(&reader) else { return nil }
                    switch symbol {
                    case 0..<16: all.append(symbol)
                    case 16:
                        guard let previous = all.last, let n = reader.bits(2) else { return nil }
                        all += [Int](repeating: previous, count: n + 3)
                    case 17:
                        guard let n = reader.bits(3) else { return nil }
                        all += [Int](repeating: 0, count: n + 3)
                    default:
                        guard let n = reader.bits(7) else { return nil }
                        all += [Int](repeating: 0, count: n + 11)
                    }
                }
                guard all.count == total, all[256] > 0, let literals = Codes(Array(all[..<(a + 257)])), let distances = Codes(Array(all[(a + 257)...])),
                      symbols(&reader, literals, distances, &out, expected) else { return nil }
            default: return nil
            }
            if last == 1 { return out }
        }
    }

    static func symbols(_ reader: inout Reader, _ literals: Codes, _ distances: Codes, _ out: inout [UInt8], _ expected: Int) -> Bool {
        while true {
            guard let symbol = literals.next(&reader) else { return false }
            if symbol == 256 { return true }
            if symbol < 256 {
                guard out.count < expected else { return false }
                out.append(UInt8(symbol))
                continue
            }
            let l = symbol - 257
            guard l < 29, let more = reader.bits(lengthExtra[l]), let d = distances.next(&reader), d < 30, let far = reader.bits(distanceExtra[d]) else { return false }
            let length = lengthBase[l] + more, distance = distanceBase[d] + far
            guard distance <= out.count, out.count + length <= expected else { return false }
            for _ in 0..<length { out.append(out[out.count - distance]) }
        }
    }
}
