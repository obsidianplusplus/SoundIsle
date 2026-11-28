// SPDX-License-Identifier: GPL-3.0-or-later
// Protocol algorithms adapted from L-1124/QQMusicApi 0.9.0; see docs/Sources.md.
import Foundation
import CryptoKit
import zlib

enum QQRequestSigner {
    static func zzc(_ payload: Data) -> String {
        let digest = Array(Insecure.SHA1.hash(data: payload))
        let hex = Array(digest.map { String(format: "%02X", $0) }.joined())
        let first = [23, 14, 6, 36, 16, 7, 19].map { String(hex[$0]) }.joined()
        let last = [16, 1, 32, 12, 19, 27, 8, 5].map { String(hex[$0]) }.joined()
        let mask: [UInt8] = [89, 39, 179, 150, 218, 82, 58, 252, 177, 52, 186, 123, 120, 64, 242, 133, 143, 161, 121, 179]
        let middle = Data(zip(digest, mask).map { $0 ^ $1 }).base64EncodedString()
            .filter { !"/+=\\".contains($0) }
        return "zzc\(first)\(middle)\(last)".lowercased()
    }

    static func gtk(_ key: String) -> Int {
        let result = key.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        return Int(result & 0x7fff_ffff)
    }

    static func decodeLyric(_ input: String) throws -> String {
        guard !input.isEmpty else { return "" }
        // Some lyric endpoints already return plaintext or base64 LRC.
        if input.contains("[") { return input }
        let chars = Array(input.utf8)
        guard chars.count.isMultiple(of: 2), chars.count >= 16,
              chars.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
            if let data = Data(base64Encoded: input), let text = String(data: data, encoding: .utf8) { return text }
            return input
        }
        let bytes = stride(from: 0, to: chars.count, by: 2).compactMap { index -> UInt8? in
            UInt8(String(decoding: chars[index..<index + 2], as: UTF8.self), radix: 16)
        }
        guard bytes.count == chars.count / 2, bytes.count.isMultiple(of: 8) else {
            throw MusicError.message("歌词数据格式无法识别。")
        }
        let key = Array("!@#)(*$%123ZXC!@!@#)(NHL".utf8)
        let decrypted = QQLyricCipher.decrypt(bytes, key: key)
        var unpacked = [UInt8](repeating: 0, count: 2 * 1024 * 1024)
        var length = uLongf(unpacked.count)
        let zstatus = decrypted.withUnsafeBufferPointer { source in
            unpacked.withUnsafeMutableBufferPointer { target in
                uncompress(target.baseAddress, &length, source.baseAddress, uLong(decrypted.count))
            }
        }
        guard zstatus == Z_OK,
              let result = String(bytes: unpacked.prefix(Int(length)), encoding: .utf8) else {
            throw MusicError.message("暂时无法解码这首歌的歌词。")
        }
        return result
    }

    static func parseLyrics(_ source: String) -> [LyricLine] {
        var body = source
        if source.contains("LyricContent=") {
            let delegate = QRCDocument()
            let parser = XMLParser(data: Data(source.utf8))
            parser.delegate = delegate
            guard parser.parse(), let content = delegate.content else { return [] }
            body = content
        }

        // XML readers normalize physical newlines inside attributes to spaces. The timing
        // headers delimit the rows in both XML-wrapped and standalone QRC.
        let sourceTiming = offsetMetadata(in: body)
        body = sourceTiming.text
        let headers = body.matches(of: #/\[(\d{1,10}),(\d{1,10})\]/#)
        guard !headers.isEmpty else { return parseLRC(body, offsetMilliseconds: sourceTiming.milliseconds) }
        var values: [Double: LyricLine] = [:]
        for (index, header) in headers.enumerated() {
            guard let milliseconds = Double(header.output.1) else { continue }
            let start = max(0, milliseconds - sourceTiming.milliseconds) / 1000
            let end = index + 1 < headers.count ? headers[index + 1].range.lowerBound : body.endIndex
            let row = body[header.range.upperBound..<end].trimmingCharacters(in: .newlines)
            let tokens = row.matches(of: #/\((\d{1,10}),(\d{1,10})\)/#)
            var cues: [LyricCue] = []
            var text = ""
            var previousEnd = row.startIndex
            for token in tokens {
                let fragment = String(row[previousEnd..<token.range.lowerBound])
                previousEnd = token.range.upperBound
                guard !fragment.isEmpty,
                      let cueStart = Double(token.output.1), let duration = Double(token.output.2) else { continue }
                text += fragment
                let onset = cueStart - sourceTiming.milliseconds
                let clippedOnset = max(0, onset)
                let clippedDuration = max(0, onset + duration - clippedOnset)
                cues.append(LyricCue(text: fragment, start: clippedOnset / 1000, duration: clippedDuration / 1000))
            }
            let tail = String(row[previousEnd...]).trimmingCharacters(in: .whitespacesAndNewlines)
            text += tail
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if !tail.isEmpty, !cues.isEmpty { cues[cues.count - 1].text += tail }
            let ordered = zip(cues, cues.dropFirst()).allSatisfy { $0.start <= $1.start }
            if ordered {
                for i in cues.indices.dropLast() {
                    cues[i].duration = min(cues[i].duration, cues[i + 1].start - cues[i].start)
                }
            }
            values[start] = LyricLine(time: start, text: text, cues: ordered && !cues.isEmpty ? cues : nil)
        }
        return values.values.sorted { $0.time < $1.time }
    }

    static func addingTranslations(_ translated: [LyricLine], to lines: [LyricLine]) -> [LyricLine] {
        guard !translated.isEmpty else { return lines }
        var candidate = 0
        return lines.map { line in
            // QRC uses milliseconds; the companion LRC can round the same start to centiseconds.
            while candidate + 1 < translated.count,
                  abs(translated[candidate + 1].time - line.time) < abs(translated[candidate].time - line.time) {
                candidate += 1
            }
            var result = line
            if abs(translated[candidate].time - line.time) <= 0.010 {
                result.translation = translated[candidate].text
            }
            return result
        }
    }

    private static func offsetMetadata(in content: String) -> (text: String, milliseconds: Double) {
        let pattern = #/\[(?i:offset)\s*:\s*([+-]?\d{1,10})\s*\]/#
        guard let tag = content.firstMatch(of: pattern), let milliseconds = Double(tag.output.1) else {
            return (content, 0)
        }
        // LRC's positive offset advances the lyrics relative to the recording.
        return (content.replacing(pattern, with: ""), milliseconds)
    }

    static func parseLRC(_ content: String) -> [LyricLine] {
        let timing = offsetMetadata(in: content)
        return parseLRC(timing.text, offsetMilliseconds: timing.milliseconds)
    }

    private static func parseLRC(_ content: String, offsetMilliseconds: Double) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2}(?:\.\d+)?)\]"#) else { return [] }
        var values: [Double: String] = [:]
        for raw in content.components(separatedBy: .newlines) {
            let range = NSRange(raw.startIndex..., in: raw)
            let matches = regex.matches(in: raw, range: range)
            let text = regex.stringByReplacingMatches(in: raw, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            for match in matches {
                guard let minutesRange = Range(match.range(at: 1), in: raw),
                      let secondsRange = Range(match.range(at: 2), in: raw),
                      let minutes = Double(raw[minutesRange]), let seconds = Double(raw[secondsRange]),
                      seconds < 60 else { continue }
                let stamp = (minutes * 60 + seconds) * 1000
                values[max(0, stamp.rounded() - offsetMilliseconds) / 1000] = text
            }
        }
        return values.sorted { $0.key < $1.key }.map { LyricLine(time: $0.key, text: $0.value) }
    }
}


private final class QRCDocument: NSObject, XMLParserDelegate {
    var content: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        if content == nil { content = attributeDict["LyricContent"] }
    }
}

// Copyright (c) 2024 沉默の金 <cmzj@cmzj.org>
// SPDX-License-Identifier: GPL-3.0-only
// The upstream QRC cipher deliberately preserves its historical PC-2 offset.
// It is incompatible with standard Triple DES and must not use CCCrypt 3DES.
private enum QQLyricCipher {
    static let sboxes: [[UInt32]] = [
        [14,4,13,1,2,15,11,8,3,10,6,12,5,9,0,7,0,15,7,4,14,2,13,1,10,6,12,11,9,5,3,8,4,1,14,8,13,6,2,11,15,12,9,7,3,10,5,0,15,12,8,2,4,9,1,7,5,11,3,14,10,0,6,13],
        [15,1,8,14,6,11,3,4,9,7,2,13,12,0,5,10,3,13,4,7,15,2,8,15,12,0,1,10,6,9,11,5,0,14,7,11,10,4,13,1,5,8,12,6,9,3,2,15,13,8,10,1,3,15,4,2,11,6,7,12,0,5,14,9],
        [10,0,9,14,6,3,15,5,1,13,12,7,11,4,2,8,13,7,0,9,3,4,6,10,2,8,5,14,12,11,15,1,13,6,4,9,8,15,3,0,11,1,2,12,5,10,14,7,1,10,13,0,6,9,8,7,4,15,14,3,11,5,2,12],
        [7,13,14,3,0,6,9,10,1,2,8,5,11,12,4,15,13,8,11,5,6,15,0,3,4,7,2,12,1,10,14,9,10,6,9,0,12,11,7,13,15,1,3,14,5,2,8,4,3,15,0,6,10,10,13,8,9,4,5,11,12,7,2,14],
        [2,12,4,1,7,10,11,6,8,5,3,15,13,0,14,9,14,11,2,12,4,7,13,1,5,0,15,10,3,9,8,6,4,2,1,11,10,13,7,8,15,9,12,5,6,3,0,14,11,8,12,7,1,14,2,13,6,15,0,9,10,4,5,3],
        [12,1,10,15,9,2,6,8,0,13,3,4,14,7,5,11,10,15,4,2,7,12,9,5,6,1,13,14,0,11,3,8,9,14,15,5,2,8,12,3,7,0,4,10,1,13,11,6,4,3,2,12,9,5,15,10,11,14,1,7,6,0,8,13],
        [4,11,2,14,15,0,8,13,3,12,9,7,5,10,6,1,13,0,11,7,4,9,1,10,14,3,5,12,2,15,8,6,1,4,11,13,12,3,7,14,10,15,6,8,0,5,9,2,6,11,13,8,1,4,10,7,9,5,0,15,14,2,3,12],
        [13,2,8,4,6,15,11,1,10,9,3,14,5,0,12,7,1,15,13,8,10,3,7,4,12,5,6,11,0,14,9,2,7,11,4,1,9,12,14,2,0,6,10,13,15,3,5,8,2,1,14,7,4,10,8,13,15,12,9,0,3,5,6,11]
    ]
    static let leftBits = [38,46,54,62,6,14,22,30,36,44,52,60,4,12,20,28,34,42,50,58,2,10,18,26,32,40,48,56,0,8,16,24]
    static let rightBits = [39,47,55,63,7,15,23,31,37,45,53,61,5,13,21,29,35,43,51,59,3,11,19,27,33,41,49,57,1,9,17,25]
    static let permutation = [16,25,12,11,3,20,4,15,31,17,9,6,27,14,1,22,30,24,8,18,0,5,29,23,13,19,2,26,10,21,28,7]
    static let pcC = [56,48,40,32,24,16,8,0,57,49,41,33,25,17,9,1,58,50,42,34,26,18,10,2,59,51,43,35]
    static let pcD = [62,54,46,38,30,22,14,6,61,53,45,37,29,21,13,5,60,52,44,36,28,20,12,4,27,19,11,3]
    static let compression = [13,16,10,23,0,4,2,27,14,5,20,9,22,18,11,3,25,7,15,6,26,19,12,1,40,51,30,36,46,54,29,39,50,44,32,47,43,48,38,55,33,52,45,41,49,35,28,31]
    static let shifts = [1,1,2,2,2,2,2,2,1,2,2,2,2,2,2,1]

    static func decrypt(_ bytes: [UInt8], key: [UInt8]) -> [UInt8] {
        let keys = [schedule(Array(key[16..<24]), decrypt: true),
                    schedule(Array(key[8..<16]), decrypt: false),
                    schedule(Array(key[0..<8]), decrypt: true)]
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        for offset in stride(from: 0, to: bytes.count, by: 8) {
            var block = Array(bytes[offset..<offset + 8])
            for schedule in keys { block = crypt(block, key: schedule) }
            result.append(contentsOf: block)
        }
        return result
    }

    private static func schedule(_ key: [UInt8], decrypt: Bool) -> [[UInt32]] {
        let word = key.enumerated().reduce(UInt64(0)) { $0 | (UInt64($1.element) << ($1.offset * 8)) }
        var c: UInt32 = 0
        var d: UInt32 = 0
        for i in 0..<28 {
            let cp = pcC[i] < 32 ? 31 - pcC[i] : 95 - pcC[i]
            let dp = pcD[i] < 32 ? 31 - pcD[i] : 95 - pcD[i]
            c |= UInt32((word >> cp) & 1) << (31 - i)
            d |= UInt32((word >> dp) & 1) << (31 - i)
        }
        var rows = [[UInt32]](repeating: [UInt32](repeating: 0, count: 6), count: 16)
        for round in 0..<16 {
            let shift = shifts[round]
            c = ((c << shift) | (c >> (28 - shift))) & 0xfffffff0
            d = ((d << shift) | (d >> (28 - shift))) & 0xfffffff0
            let destination = decrypt ? 15 - round : round
            for bit in 0..<48 {
                let value: UInt32 = bit < 24
                    ? (c >> (31 - compression[bit])) & 1
                    : (d >> (31 - (compression[bit] - 27))) & 1
                rows[destination][bit / 8] |= value << (7 - bit % 8)
            }
        }
        return rows
    }

    private static func crypt(_ block: [UInt8], key: [[UInt32]]) -> [UInt8] {
        let word = block.enumerated().reduce(UInt64(0)) { $0 | (UInt64($1.element) << ($1.offset * 8)) }
        var left: UInt32 = 0
        var right: UInt32 = 0
        for i in 0..<32 {
            left |= UInt32((word >> leftBits[i]) & 1) << (31 - i)
            right |= UInt32((word >> rightBits[i]) & 1) << (31 - i)
        }
        for round in 0..<15 {
            let previousRight = right
            right = function(right, key: key[round]) ^ left
            left = previousRight
        }
        left = function(right, key: key[15]) ^ left
        var output: UInt64 = 0
        for i in 0..<32 {
            output |= UInt64((left >> (31 - i)) & 1) << leftBits[i]
            output |= UInt64((right >> (31 - i)) & 1) << rightBits[i]
        }
        return (0..<8).map { UInt8((output >> ($0 * 8)) & 0xff) }
    }

    private static func function(_ state: UInt32, key: [UInt32]) -> UInt32 {
        var t1 = ((state & 1) << 31) | ((state & 0xf8000000) >> 1)
        t1 |= ((state & 0x1f800000) >> 3) | ((state & 0x01f80000) >> 5) | ((state & 0x001f8000) >> 7)
        var t2 = ((state & 0x0001f800) << 15) | ((state & 0x00001f80) << 13)
        t2 |= ((state & 0x000001f8) << 11) | ((state & 0x0000001f) << 9) | ((state & 0x80000000) >> 23)
        let k = [((t1 >> 24) & 255) ^ key[0], ((t1 >> 16) & 255) ^ key[1], ((t1 >> 8) & 255) ^ key[2],
                 ((t2 >> 24) & 255) ^ key[3], ((t2 >> 16) & 255) ^ key[4], ((t2 >> 8) & 255) ^ key[5]]
        let indexes = [k[0] >> 2, ((k[0] & 3) << 4) | (k[1] >> 4), ((k[1] & 15) << 2) | (k[2] >> 6), k[2] & 63,
                       k[3] >> 2, ((k[3] & 3) << 4) | (k[4] >> 4), ((k[4] & 15) << 2) | (k[5] >> 6), k[5] & 63]
        var combined: UInt32 = 0
        for i in 0..<8 {
            let a = indexes[i]
            let index = Int((a & 32) | ((a & 31) >> 1) | ((a & 1) << 4))
            combined |= sboxes[i][index] << (28 - i * 4)
        }
        var result: UInt32 = 0
        for i in 0..<32 { result |= ((combined >> permutation[i]) & 1) << (31 - i) }
        return result
    }
}
