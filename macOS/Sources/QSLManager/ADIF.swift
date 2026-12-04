import Foundation

enum ADIF {
    /// Parses ADIF text into records with lowercase field names.
    /// Field lengths are counted in UTF-8 bytes (as QRZ.com does); if a length does not land
    /// on the next tag (e.g. a program that counted characters), the value is extended to the next "<".
    static func parse(_ text: String) -> [[String: String]] {
        let b = Array(text.utf8)
        let n = b.count
        let lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">")
        var records: [[String: String]] = []
        var current: [String: String] = [:]
        var i = 0

        func isSpace(_ c: UInt8) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }

        while i < n {
            guard b[i] == lt else { i += 1; continue }
            var j = i + 1
            while j < n && b[j] != gt { j += 1 }
            guard j < n else { break }
            let tag = String(decoding: b[(i + 1)..<j], as: UTF8.self)
            let parts = tag.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            let name = parts[0].lowercased().trimmingCharacters(in: .whitespaces)
            i = j + 1
            if name == "eor" {
                if !current.isEmpty { records.append(current) }
                current = [:]
                continue
            }
            if name == "eoh" {
                current = [:]
                continue
            }
            guard parts.count >= 2, let len = Int(parts[1].trimmingCharacters(in: .whitespaces)), len >= 0 else { continue }

            var end = min(n, i + len)
            // Check that the declared length ends right before the next tag.
            var k = end
            while k < n && isSpace(b[k]) { k += 1 }
            if k < n && b[k] != lt {
                // Length does not match: take everything up to the next "<".
                var m = i
                while m < n && b[m] != lt { m += 1 }
                end = m
                while end > i && isSpace(b[end - 1]) { end -= 1 }
            } else if end < n, end > i {
                // Do not cut a multi-byte character in half.
                while end < n && (b[end] & 0xC0) == 0x80 { end += 1 }
            }
            current[name] = String(decoding: b[i..<end], as: UTF8.self)
            i = end
        }
        if !current.isEmpty, current["call"] != nil { records.append(current) }
        return records
    }

    static func record(_ fields: [String: String]) -> String {
        fields.keys.sorted().compactMap { key in
            guard let v = fields[key], !v.isEmpty else { return nil }
            return "<\(key):\(v.utf8.count)>\(v)"
        }.joined(separator: " ") + " <eor>"
    }
}
