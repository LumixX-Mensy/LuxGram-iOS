import Foundation
import Postbox

/// A file the app may write itself while it goes out: a compressed video, a GIF turned into one. No camera has left its
/// notes there, so the upload need not wait for the end of the file.
public protocol LuxOwnMediaResource {
    var isWrittenByApp: Bool { get }
}

/// What has to be blanked in a file before it may leave the phone. The file itself stays as it is: the bytes are changed
/// while they are read for the upload.
struct LuxMediaPatches {
    fileprivate struct Patch {
        let offset: Int64
        let count: Int64
        /// Zeros when there are none.
        let bytes: [UInt8]?
    }

    fileprivate var patches: [Patch] = []
    fileprivate let fullLength: Int64
    /// How long the file is without what cameras add after the picture.
    fileprivate(set) var length: Int64

    fileprivate init(length: Int64) {
        self.fullLength = length
        self.length = length
    }

    var isEmpty: Bool {
        return self.patches.isEmpty && self.length == self.fullLength
    }

    /// Changes a part of the file that starts at `position`.
    func apply(to data: inout Data, at position: Int64) {
        for patch in self.patches {
            let from = max(patch.offset, position)
            let to = min(patch.offset + patch.count, position + Int64(data.count))
            if from >= to {
                continue
            }
            let lower = data.startIndex + Int(from - position)
            let range = lower ..< lower + Int(to - from)
            if let bytes = patch.bytes {
                data.replaceSubrange(range, with: bytes[Int(from - patch.offset) ..< Int(to - patch.offset)])
            } else {
                data.resetBytes(in: range)
            }
        }
    }
}

/// The file as it may leave the phone, nil when it is damaged: such a file could still tell where it was made.
func luxCleanedUploadData(_ data: MediaResourceData) -> MultipartUploadData? {
    guard let reader = data.reader() else {
        return .resourceData(data)
    }
    do {
        let patches = try LuxMediaCleaner.scan(length: reader.contentSize, read: { buffer, count, offset in
            return reader.read(buffer, count: count, at: offset)
        })
        return patches.isEmpty ? .resourceData(data) : .cleaned(data, patches)
    } catch {
        Logger.shared.log("LuxMediaCleaner", "a damaged file is not sent")
        return nil
    }
}

func luxCleanedUploadData(_ data: Data) -> MultipartUploadData? {
    do {
        let patches = try LuxMediaCleaner.scan(length: Int64(data.count), read: { buffer, count, offset in
            let lower = data.startIndex + Int(offset)
            data.copyBytes(to: buffer.assumingMemoryBound(to: UInt8.self), from: lower ..< lower + count)
            return count
        })
        if patches.isEmpty {
            return .data(data)
        }
        var result = data.subdata(in: data.startIndex ..< data.startIndex + Int(patches.length))
        patches.apply(to: &result, at: 0)
        return .data(result)
    } catch {
        Logger.shared.log("LuxMediaCleaner", "damaged data is not sent")
        return nil
    }
}

/// Removes the date, the place, the device and every other note of the camera from a photo or a video. Nothing is
/// recompressed: only the service fields are overwritten, at the same size, so that all offsets inside the file stay right
/// and the picture and the sound keep every byte. Anything else, music with its author included, goes as it is.
final class LuxMediaCleaner {
    private enum Failure: Error {
        case damaged
    }

    private struct Box {
        let type: String
        let start: Int64
        let data: Int64
        let end: Int64
    }

    private let reader: (UnsafeMutableRawPointer, Int, Int64) -> Int
    private let length: Int64
    private var result: LuxMediaPatches
    /// A DNG: its colors are worked out by the name of the camera, so the name stays there.
    private var isRaw = false

    /// The closure reads a number of bytes at an offset and returns how many there were. Throws when the file is damaged.
    static func scan(length: Int64, read: @escaping (UnsafeMutableRawPointer, Int, Int64) -> Int) throws -> LuxMediaPatches {
        let cleaner = LuxMediaCleaner(length: length, reader: read)
        try cleaner.scan()
        return cleaner.result
    }

    private init(length: Int64, reader: @escaping (UnsafeMutableRawPointer, Int, Int64) -> Int) {
        self.reader = reader
        self.length = length
        self.result = LuxMediaPatches(length: length)
    }

    // MARK: Reading. Every number comes from a file somebody else may have made, so nothing is used unchecked.

    private func read(_ offset: Int64, _ count: Int64) throws -> [UInt8] {
        guard offset >= 0, count >= 0, offset <= self.length, count <= self.length - offset, count <= 64 << 20 else {
            throw Failure.damaged
        }
        if count == 0 {
            return []
        }
        var bytes = [UInt8](repeating: 0, count: Int(count))
        let done = bytes.withUnsafeMutableBytes { buffer -> Int in
            return self.reader(buffer.baseAddress!, Int(count), offset)
        }
        guard done == Int(count) else {
            throw Failure.damaged
        }
        return bytes
    }

    private static func number(_ bytes: [UInt8], _ at: Int, _ size: Int, little: Bool = false) throws -> Int64 {
        guard at >= 0, size >= 0, size <= 8, at <= bytes.count - size else {
            throw Failure.damaged
        }
        var result: UInt64 = 0
        for i in 0 ..< size {
            result = (result << 8) | UInt64(bytes[little ? at + size - 1 - i : at + i])
        }
        return Int64(bitPattern: result)
    }

    private func number(at offset: Int64, _ size: Int, little: Bool = false) throws -> Int64 {
        return try LuxMediaCleaner.number(self.read(offset, Int64(size)), 0, size, little: little)
    }

    private static func text(_ bytes: [UInt8], _ at: Int, _ count: Int) throws -> String {
        guard at >= 0, count >= 0, at <= bytes.count - count else {
            throw Failure.damaged
        }
        return String(decoding: bytes[at ..< at + count], as: UTF8.self)
    }

    private func zero(_ offset: Int64, _ count: Int64) throws {
        guard offset >= 0, count >= 0, offset <= self.length, count <= self.length - offset else {
            throw Failure.damaged
        }
        if count > 0 {
            self.result.patches.append(LuxMediaPatches.Patch(offset: offset, count: count, bytes: nil))
        }
    }

    private func put(_ offset: Int64, _ bytes: [UInt8]) throws {
        guard offset >= 0, offset <= self.length, Int64(bytes.count) <= self.length - offset else {
            throw Failure.damaged
        }
        if !bytes.isEmpty {
            self.result.patches.append(LuxMediaPatches.Patch(offset: offset, count: Int64(bytes.count), bytes: bytes))
        }
    }

    private static let pictureBrands: Set<String> = ["mif1", "msf1", "heic", "heix", "heim", "heis", "hevc", "hevx", "hevm", "hevs", "avif", "avis"]

    private func scan() throws {
        guard self.length >= 16 else {
            return
        }
        let head = try self.read(0, 16)
        let start = try LuxMediaCleaner.number(head, 0, 4)
        let name = try LuxMediaCleaner.text(head, 0, 4)
        let type = try LuxMediaCleaner.text(head, 4, 4)
        if head[0] == 0xff && head[1] == 0xd8 && head[2] == 0xff {
            try self.jpegFile()
        } else if start == 0x89504e47 {
            try self.png()
        } else if try name == "RIFF" && LuxMediaCleaner.text(head, 8, 4) == "WEBP" {
            try self.webp()
        } else if start == 0x49492a00 || start == 0x4d4d002a {
            try self.tiff()
        } else if start == 0x1a45dfa3 {
            try self.elements(0, self.length, depth: 0)
        } else if type == "ftyp" {
            let brands = try self.read(8, min(max(start - 8, 4), min(256, self.length - 8)))
            var isPicture = false
            for i in stride(from: 0, to: brands.count - 3, by: 4) {
                if try LuxMediaCleaner.pictureBrands.contains(LuxMediaCleaner.text(brands, i, 4)) {
                    isPicture = true
                }
            }
            if isPicture {
                try self.heif()
            } else {
                try self.mp4()
            }
        } else if type == "moov" || type == "mdat" || type == "wide" {
            try self.mp4()
        }
    }

    // MARK: JPEG

    private func jpegFile() throws {
        var position: Int64 = 0
        while true {
            position = try self.jpeg(position)
            // A picture may be followed by its HDR map, one more JPEG.
            let gap = 64 * 1024
            let tail = try self.read(position, min(self.length - position, Int64(gap + 3)))
            guard let start = tail.firstIndex(where: { $0 != 0 }), start <= gap, start + 3 <= tail.count, tail[start] == 0xff, tail[start + 1] == 0xd8, tail[start + 2] == 0xff else {
                break
            }
            position += Int64(start)
        }
        // What cameras add after the pictures: the time, the country, a short video of the moment.
        self.result.length = position
    }

    /// Returns where this picture ends.
    private func jpeg(_ start: Int64) throws -> Int64 {
        var p = start + 2
        while true {
            var marker = try self.read(p, 2)
            guard marker[0] == 0xff else {
                throw Failure.damaged
            }
            while marker[1] == 0xff {
                p += 1
                marker = try self.read(p, 2)
            }
            let type = marker[1]
            if type == 0xd9 {
                return p + 2
            }
            if type == 0x01 || (type >= 0xd0 && type <= 0xd8) {
                p += 2
                continue
            }
            let size = try self.number(at: p + 2, 2)
            guard size >= 2 else {
                throw Failure.damaged
            }
            if (type >= 0xe0 && type <= 0xef) || type == 0xfe {
                try self.segment(p, type: type, count: Int(size) - 2)
            }
            p += 2 + size
            if type == 0xda {
                p = try self.endOfScan(p)
            }
        }
    }

    private static let packetName = "http://ns.adobe.com/xap/1.0/\0"

    private func segment(_ p: Int64, type: UInt8, count: Int) throws {
        let data = try self.read(p + 4, Int64(count))
        let starts: (String) -> Bool = { prefix in
            return data.starts(with: Array(prefix.utf8))
        }
        if type == 0xe0 && starts("JFIF\0") {
            return
        }
        if type == 0xee && starts("Adobe") {
            return
        }
        if type == 0xe2 && (starts("ICC_PROFILE\0") || starts("MPF\0") || starts("urn:iso:std:iso:ts:21496")) {
            // Colors, parts of the picture, HDR.
            return
        }
        if type == 0xe1 && starts("Exif\0") {
            var exif = [UInt8](repeating: 0, count: count)
            if count >= 32 {
                let turn = LuxMediaCleaner.minimalExif((try? LuxMediaCleaner.orientation(data, 6)) ?? 1)
                exif.replaceSubrange(0 ..< 6, with: data[0 ..< 6])
                exif.replaceSubrange(6 ..< 6 + turn.count, with: turn)
            }
            try self.put(p + 4, exif)
            return
        }
        if type == 0xe1 && starts(LuxMediaCleaner.packetName) {
            let prefix = LuxMediaCleaner.packetName.utf8.count
            if let kept = LuxMediaCleaner.hdrPacket(Array(data[prefix...])) {
                try self.put(p + 4 + Int64(prefix), kept)
                return
            }
        }
        // An empty private segment of the same size.
        try self.put(p + 1, [0xef])
        try self.zero(p + 4, Int64(count))
    }

    private static func pattern(_ value: String) -> NSRegularExpression? {
        return try? NSRegularExpression(pattern: value, options: [])
    }

    private static let privateWords = pattern("(?i)date|time|gps|location|city|country|creator|author|serial|owner|motionphoto|microvideo|history|document")
    private static let gainMapItem = pattern("<[^<>]*Semantic=\"GainMap\"[^<>]*>")
    private static let itemLength = pattern("Length=\"(\\d+)\"")
    private static let hdrValue = pattern("hdrgm:\\w+=\"[-0-9.eEA-Za-z, ]*\"")

    private static func matches(_ pattern: NSRegularExpression?, in text: String) -> [NSTextCheckingResult]? {
        return pattern?.matches(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length))
    }

    /// The parameters of HDR live in XMP next to the notes of the camera. Nil when there is nothing to keep.
    private static func hdrPacket(_ bytes: [UInt8]) -> [UInt8]? {
        let packet = String(decoding: bytes, as: UTF8.self)
        let isGainMap = packet.contains("hdrgm")
        guard isGainMap || packet.contains("HDRGainMap"), let found = matches(privateWords, in: packet) else {
            return nil
        }
        let result: String
        if found.isEmpty {
            result = packet
        } else if isGainMap {
            var body: String
            if let item = matches(gainMapItem, in: packet)?.first {
                let itemText = (packet as NSString).substring(with: item.range)
                guard let count = matches(itemLength, in: itemText)?.first, count.numberOfRanges > 1 else {
                    return nil
                }
                body = "<rdf:Description xmlns:Container=\"http://ns.google.com/photos/1.0/container/\" xmlns:Item=\"http://ns.google.com/photos/1.0/container/item/\" xmlns:hdrgm=\"http://ns.adobe.com/hdr-gain-map/1.0/\" hdrgm:Version=\"1.0\"><Container:Directory><rdf:Seq>"
                body += "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Semantic=\"Primary\" Item:Mime=\"image/jpeg\"/></rdf:li>"
                body += "<rdf:li rdf:parseType=\"Resource\"><Container:Item Item:Semantic=\"GainMap\" Item:Mime=\"image/jpeg\" Item:Length=\""
                body += (itemText as NSString).substring(with: count.range(at: 1))
                body += "\"/></rdf:li></rdf:Seq></Container:Directory></rdf:Description>"
            } else {
                body = "<rdf:Description xmlns:hdrgm=\"http://ns.adobe.com/hdr-gain-map/1.0/\""
                for value in matches(hdrValue, in: packet) ?? [] {
                    body += " " + (packet as NSString).substring(with: value.range)
                }
                body += "/>"
            }
            result = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">" + body + "</rdf:RDF></x:xmpmeta>"
        } else {
            return nil
        }
        let kept = Array(result.utf8)
        guard kept.count <= bytes.count else {
            return nil
        }
        return kept + [UInt8](repeating: 0x20, count: bytes.count - kept.count)
    }

    private func endOfScan(_ start: Int64) throws -> Int64 {
        var p = start
        var isMarker = false
        while true {
            let buffer = try self.read(p, min(256 * 1024, self.length - p))
            guard !buffer.isEmpty else {
                throw Failure.damaged
            }
            for i in 0 ..< buffer.count {
                let byte = buffer[i]
                if isMarker && byte != 0 && byte != 0xff && !(byte >= 0xd0 && byte <= 0xd7) {
                    return p + Int64(i) - 1
                }
                isMarker = byte == 0xff
            }
            p += Int64(buffer.count)
        }
    }

    /// Only how the picture is turned.
    private static func minimalExif(_ orientation: UInt8) -> [UInt8] {
        return [0x49, 0x49, 0x2a, 0, 8, 0, 0, 0, 1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, orientation, 0, 0, 0, 0, 0, 0, 0]
    }

    private static func orientation(_ bytes: [UInt8], _ start: Int) throws -> UInt8 {
        let little = try self.number(bytes, start, 1) == 0x49
        let directory = try start + Int(self.number(bytes, start + 4, 4, little: little))
        let count = try Int(self.number(bytes, directory, 2, little: little))
        for i in 0 ..< count {
            let entry = directory + 2 + i * 12
            if try self.number(bytes, entry, 2, little: little) == 0x0112 {
                let value = try self.number(bytes, entry + 8, 2, little: little)
                return value >= 1 && value <= 8 ? UInt8(value) : 1
            }
        }
        return 1
    }

    // MARK: PNG and WebP

    private func png() throws {
        var p: Int64 = 8
        while p + 12 <= self.length {
            let head = try self.read(p, 8)
            let size = try LuxMediaCleaner.number(head, 0, 4)
            let type = try LuxMediaCleaner.text(head, 4, 4)
            guard p + 12 + size <= self.length else {
                throw Failure.damaged
            }
            if type == "eXIf" || type == "tEXt" || type == "zTXt" || type == "iTXt" || type == "tIME" {
                // A private chunk without contents that every reader skips.
                let name = Array("luXx".utf8)
                let sum = LuxMediaCleaner.checksum(name, zeros: size)
                try self.put(p + 4, name)
                try self.zero(p + 8, size)
                try self.put(p + 8 + size, [UInt8(truncatingIfNeeded: sum >> 24), UInt8(truncatingIfNeeded: sum >> 16), UInt8(truncatingIfNeeded: sum >> 8), UInt8(truncatingIfNeeded: sum)])
            }
            p += 12 + size
            if type == "IEND" {
                self.result.length = p
                return
            }
        }
    }

    private static let checksumTable: [UInt32] = (0 ..< 256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0 ..< 8 {
            value = value & 1 == 1 ? 0xedb88320 ^ (value >> 1) : value >> 1
        }
        return value
    }

    /// The checksum of a PNG chunk that has a name and nothing but zeros.
    private static func checksum(_ name: [UInt8], zeros: Int64) -> UInt32 {
        let table = checksumTable
        var value: UInt32 = 0xffffffff
        for byte in name {
            value = table[Int((value ^ UInt32(byte)) & 0xff)] ^ (value >> 8)
        }
        for _ in 0 ..< zeros {
            value = table[Int(value & 0xff)] ^ (value >> 8)
        }
        return value ^ 0xffffffff
    }

    private func webp() throws {
        var flags: Int64?
        var isFound = false
        var p: Int64 = 12
        while p + 8 <= self.length {
            let head = try self.read(p, 8)
            let type = try LuxMediaCleaner.text(head, 0, 4)
            let size = try LuxMediaCleaner.number(head, 4, 4, little: true)
            if type == "VP8X" {
                flags = p + 8
            }
            if type == "EXIF" || type == "XMP " {
                try self.put(p, Array("JUNK".utf8))
                try self.zero(p + 8, min(size, self.length - p - 8))
                isFound = true
            }
            p += 8 + size + (size & 1)
        }
        if isFound, let flags {
            let value = try self.read(flags, 1)[0]
            try self.put(flags, [value & ~0x0c])
        }
    }

    // MARK: TIFF and DNG

    private static let privateTags: Set<Int64> = [
        0x0131, 0x0132, 0x013b, 0x02bc, 0x83bb, 0x9003, 0x9004, 0x9010, 0x9011, 0x9012, 0x9290, 0x9291, 0x9292, 0x927c, 0x9286,
        0xa420, 0xa430, 0xa431, 0xa435, 0xc62f, 0xc634
    ]

    private func tiff() throws {
        let head = try self.read(0, 8)
        let little = head[0] == 0x49
        let first = try LuxMediaCleaner.number(head, 4, 4, little: little)
        let count = try self.number(at: first, 2, little: little)
        let entries = try self.read(first + 2, count * 12)
        for i in 0 ..< Int(count) {
            if try LuxMediaCleaner.number(entries, i * 12, 2, little: little) == 0xc612 {
                self.isRaw = true
            }
        }
        try self.directory(first, little: little, depth: 0)
        try self.dates()
    }

    /// Programs leave old copies of the notes that nothing points to any more. A date written as text is found anywhere.
    private func dates() throws {
        let isDigit: (UInt8) -> Bool = { byte in
            return byte >= 0x30 && byte <= 0x39
        }
        let part: Int64 = 1 << 20
        var p: Int64 = 0
        while p + 19 <= self.length {
            let buffer = try self.read(p, min(part, self.length - p))
            var i = 4
            while i + 15 <= buffer.count {
                if buffer[i] == 0x3a && buffer[i + 3] == 0x3a && buffer[i + 6] == 0x20 && buffer[i + 9] == 0x3a && buffer[i + 12] == 0x3a && isDigit(buffer[i - 4]) && isDigit(buffer[i + 14]) {
                    try self.zero(p + Int64(i) - 4, 19)
                }
                i += 1
            }
            p += part - 18
        }
    }

    private func directory(_ start: Int64, little: Bool, depth: Int) throws {
        var offset = start
        var chain = 0
        while offset != 0 && depth < 5 {
            guard chain <= 64 else {
                throw Failure.damaged
            }
            let count = try Int(self.number(at: offset, 2, little: little))
            let entries = try self.read(offset + 2, Int64(count * 12 + 4))
            for i in 0 ..< count {
                let tag = try LuxMediaCleaner.number(entries, i * 12, 2, little: little)
                let type = try LuxMediaCleaner.number(entries, i * 12 + 2, 2, little: little)
                let items = try LuxMediaCleaner.number(entries, i * 12 + 4, 4, little: little)
                let value = try LuxMediaCleaner.number(entries, i * 12 + 8, 4, little: little)
                if tag == 0x8769 || (tag == 0x014a && items == 1) {
                    try self.directory(value, little: little, depth: depth + 1)
                } else if tag == 0x014a && items <= 32 {
                    let list = try self.read(value, items * 4)
                    for k in 0 ..< Int(items) {
                        try self.directory(LuxMediaCleaner.number(list, k * 4, 4, little: little), little: little, depth: depth + 1)
                    }
                } else if tag == 0x8825 {
                    // The place: the directory itself becomes empty, and so do the values it pointed to.
                    let inside = try Int(self.number(at: value, 2, little: little))
                    let list = try self.read(value + 2, Int64(inside * 12))
                    for k in 0 ..< inside {
                        let size = try LuxMediaCleaner.sizeOf(LuxMediaCleaner.number(list, k * 12 + 2, 2, little: little)) * LuxMediaCleaner.number(list, k * 12 + 4, 4, little: little)
                        if size > 4 {
                            try self.zero(LuxMediaCleaner.number(list, k * 12 + 8, 4, little: little), size)
                        }
                    }
                    try self.zero(value, 2 + Int64(inside * 12))
                } else if LuxMediaCleaner.privateTags.contains(tag) || (!self.isRaw && (tag == 0x010f || tag == 0x0110)) {
                    let size = LuxMediaCleaner.sizeOf(type) * items
                    if size > 4 {
                        try self.zero(value, size)
                    } else {
                        try self.zero(offset + 2 + Int64(i * 12) + 8, 4)
                    }
                }
            }
            offset = try LuxMediaCleaner.number(entries, count * 12, 4, little: little)
            chain += 1
        }
    }

    private static func sizeOf(_ type: Int64) -> Int64 {
        switch type {
        case 3, 8:
            return 2
        case 4, 9, 11, 13:
            return 4
        case 5, 10, 12:
            return 8
        default:
            return 1
        }
    }

    // MARK: MP4, MOV and HEIF are made of boxes

    private func box(_ p: Int64, _ limit: Int64) throws -> Box {
        let head = try self.read(p, 8)
        let type = try LuxMediaCleaner.text(head, 4, 4)
        var size = try LuxMediaCleaner.number(head, 0, 4)
        var data = p + 8
        if size == 1 {
            size = try self.number(at: p + 8, 8)
            data = p + 16
        } else if size == 0 {
            size = limit - p
        }
        guard size >= data - p, size <= limit - p else {
            throw Failure.damaged
        }
        return Box(type: type, start: p, data: data, end: p + size)
    }

    private func boxes(_ from: Int64, _ to: Int64) throws -> [Box] {
        var result: [Box] = []
        var p = from
        while p + 8 <= to {
            let box = try self.box(p, to)
            result.append(box)
            p = box.end
        }
        return result
    }

    /// An empty box of the same size that every player skips.
    private func free(_ box: Box) throws {
        try self.put(box.start + 4, Array("free".utf8))
        try self.zero(box.data, box.end - box.data)
    }

    private static let topLevel: Set<String> = [
        "ftyp", "styp", "moov", "moof", "mdat", "mfra", "sidx", "ssix", "prft", "free", "skip", "wide", "pnot", "meta", "idat", "emsg"
    ]

    /// The boxes of the file; the notes of the camera among them and after them are removed.
    private func topBoxes() throws -> [Box] {
        var top: [Box] = []
        var p: Int64 = 0
        while p + 8 <= self.length {
            guard let box = try? self.box(p, self.length) else {
                // A cut film still tells where it was made; anything else here is a tail of the camera.
                let type = try LuxMediaCleaner.text(self.read(p + 4, 4), 0, 4)
                if top.isEmpty || type == "moov" || type == "meta" {
                    throw Failure.damaged
                }
                break
            }
            if LuxMediaCleaner.topLevel.contains(box.type) {
                top.append(box)
            } else if box.end < self.length {
                try self.free(box)
            } else {
                self.result.length = box.start
                return top
            }
            p = box.end
        }
        if p < self.length {
            self.result.length = p
        }
        return top
    }

    private func mp4() throws {
        let top = try self.topBoxes()
        var isVideo = false
        for box in top where box.type == "moov" {
            for track in try self.boxes(box.data, box.end) where track.type == "trak" {
                if try self.handler(track) == "vide" {
                    isVideo = true
                }
            }
        }
        if !isVideo {
            // Music keeps its title and its author.
            self.result = LuxMediaPatches(length: self.length)
            return
        }
        for box in top {
            if box.type == "moov" {
                try self.movie(box)
            } else if box.type == "meta" {
                try self.free(box)
            }
        }
    }

    private func movie(_ movie: Box) throws {
        for box in try self.boxes(movie.data, movie.end) {
            switch box.type {
            case "mvhd":
                try self.times(box)
            case "udta", "meta", "uuid":
                try self.free(box)
            case "trak":
                try self.track(box)
            default:
                break
            }
        }
    }

    private static let usefulTracks: Set<String> = ["vide", "soun", "text", "sbtl", "subt", "clcp", "auxv", "pict"]

    private func track(_ track: Box) throws {
        if let handler = try self.handler(track), !LuxMediaCleaner.usefulTracks.contains(handler) {
            // The place second by second, the clock of the camera.
            try self.samples(track)
            try self.free(track)
            return
        }
        for box in try self.boxes(track.data, track.end) {
            switch box.type {
            case "tkhd":
                try self.times(box)
            case "udta", "meta", "uuid", "tref":
                try self.free(box)
            case "mdia":
                for inner in try self.boxes(box.data, box.end) {
                    if inner.type == "mdhd" {
                        try self.times(inner)
                    } else if inner.type == "udta" || inner.type == "meta" {
                        try self.free(inner)
                    }
                }
            default:
                break
            }
        }
    }

    /// When it was made and changed.
    private func times(_ box: Box) throws {
        let count: Int64 = try self.number(at: box.data, 1) == 1 ? 16 : 8
        guard box.data + 4 + count <= box.end else {
            throw Failure.damaged
        }
        try self.zero(box.data + 4, count)
    }

    private func find(_ parent: Box, _ path: [String]) throws -> Box? {
        var box = parent
        for type in path {
            guard let next = try self.boxes(box.data, box.end).first(where: { $0.type == type }) else {
                return nil
            }
            box = next
        }
        return box
    }

    private func handler(_ track: Box) throws -> String? {
        guard let box = try self.find(track, ["mdia", "hdlr"]) else {
            return nil
        }
        return try LuxMediaCleaner.text(self.read(box.data + 8, 4), 0, 4)
    }

    private func samples(_ track: Box) throws {
        guard let table = try self.find(track, ["mdia", "minf", "stbl"]), let sizes = try self.find(table, ["stsz"]), let chunks = try self.find(table, ["stsc"]) else {
            return
        }
        let narrow = try self.find(table, ["stco"])
        let wide = try self.find(table, ["co64"])
        guard let offsets = narrow ?? wide else {
            return
        }
        let width = narrow == nil ? 8 : 4
        let same = try self.number(at: sizes.data + 4, 4)
        let total = try self.number(at: sizes.data + 8, 4)
        if same != 0 && total > self.length / same {
            throw Failure.damaged
        }
        let each = try same == 0 ? self.read(sizes.data + 12, total * 4) : []
        let runs = try self.read(chunks.data + 8, chunks.end - chunks.data - 8)
        let runCount = try Int(self.number(at: chunks.data + 4, 4))
        let chunkCount = try Int(self.number(at: offsets.data + 4, 4))
        let places = try self.read(offsets.data + 8, Int64(chunkCount) * Int64(width))
        var run = 0
        var sample: Int64 = 0
        var chunk = 0
        while chunk < chunkCount && sample < total {
            while run + 1 < runCount {
                if try LuxMediaCleaner.number(runs, (run + 1) * 12, 4) > Int64(chunk) + 1 {
                    break
                }
                run += 1
            }
            var size: Int64 = 0
            var left = try LuxMediaCleaner.number(runs, run * 12 + 4, 4)
            while left > 0 && sample < total {
                if same != 0 {
                    size += same
                } else {
                    size += try LuxMediaCleaner.number(each, Int(sample) * 4, 4)
                }
                left -= 1
                sample += 1
            }
            try self.zero(LuxMediaCleaner.number(places, chunk * width, width), size)
            chunk += 1
        }
    }

    private func heif() throws {
        for box in try self.topBoxes() {
            if box.type == "meta" {
                try self.items(box)
            } else if box.type == "moov" {
                // A sequence of pictures.
                try self.movie(box)
            }
        }
    }

    private func items(_ meta: Box) throws {
        var locations: Box?
        var info: Box?
        var inner: Box?
        for box in try self.boxes(meta.data + 4, meta.end) {
            switch box.type {
            case "iloc":
                locations = box
            case "iinf":
                info = box
            case "idat":
                inner = box
            case "udta", "uuid":
                try self.free(box)
            default:
                break
            }
        }
        guard let locations, let info else {
            return
        }
        var types: [Int64: String] = [:]
        let infoVersion = try self.number(at: info.data, 1)
        for entry in try self.boxes(info.data + (infoVersion == 0 ? 6 : 8), info.end) {
            let bytes = try self.read(entry.data, min(64, entry.end - entry.data))
            guard entry.type == "infe", let version = bytes.first, version >= 2 else {
                continue
            }
            let id = try LuxMediaCleaner.number(bytes, 4, version == 2 ? 2 : 4)
            types[id] = try LuxMediaCleaner.text(bytes, version == 2 ? 8 : 10, 4)
        }

        let bytes = try self.read(locations.data, locations.end - locations.data)
        let version = try LuxMediaCleaner.number(bytes, 0, 1)
        let widths = try Int(LuxMediaCleaner.number(bytes, 4, 2))
        let offsetSize = (widths >> 12) & 15
        let lengthSize = (widths >> 8) & 15
        let baseSize = (widths >> 4) & 15
        let indexSize = version > 0 ? widths & 15 : 0
        let idSize = version < 2 ? 2 : 4
        var p = 6
        let count = try LuxMediaCleaner.number(bytes, p, idSize)
        p += idSize
        for _ in 0 ..< count {
            let id = try LuxMediaCleaner.number(bytes, p, idSize)
            p += idSize
            let method = try version > 0 ? LuxMediaCleaner.number(bytes, p, 2) & 15 : 0
            p += version > 0 ? 4 : 2
            let base = try LuxMediaCleaner.number(bytes, p, baseSize)
            p += baseSize
            let extents = try LuxMediaCleaner.number(bytes, p, 2)
            p += 2
            let type = types[id]
            for _ in 0 ..< extents {
                p += indexSize
                let offset = try LuxMediaCleaner.number(bytes, p, offsetSize)
                let size = try LuxMediaCleaner.number(bytes, p + offsetSize, lengthSize)
                p += offsetSize + lengthSize
                guard type == "Exif" || type == "mime" || type == "uri " else {
                    continue
                }
                var start: Int64 = 0
                if method == 1, let inner {
                    start = inner.data
                } else if method != 0 {
                    throw Failure.damaged
                }
                guard base >= 0, base <= self.length, offset >= 0, offset <= self.length, size >= 0, size <= 16 << 20 else {
                    throw Failure.damaged
                }
                let place = start + base + offset
                let old = try self.read(place, size)
                var blank: [UInt8]
                if type == "Exif" {
                    // How the picture is turned is kept in another place.
                    blank = [UInt8](repeating: 0, count: old.count)
                    let empty: [UInt8] = [0, 0, 0, 0, 0x49, 0x49, 0x2a, 0, 8]
                    let known = min(empty.count, blank.count)
                    blank.replaceSubrange(0 ..< known, with: empty[0 ..< known])
                } else {
                    blank = LuxMediaCleaner.hdrPacket(old) ?? [UInt8](repeating: 0x20, count: old.count)
                }
                try self.put(place, blank)
            }
        }
    }

    // MARK: Matroska and WebM

    private func width(at p: Int64) throws -> Int {
        let first = try self.read(p, 1)[0]
        guard first != 0 else {
            throw Failure.damaged
        }
        return first.leadingZeroBitCount + 1
    }

    private func elements(_ start: Int64, _ end: Int64, depth: Int) throws {
        guard depth < 8 else {
            throw Failure.damaged
        }
        var p = start
        while p + 2 <= end {
            let idWidth = try self.width(at: p)
            let id = try self.number(at: p, idWidth)
            let sizeWidth = try self.width(at: p + Int64(idWidth))
            let mask = (Int64(1) << Int64(7 * sizeWidth)) - 1
            let value = try self.number(at: p + Int64(idWidth), sizeWidth) & mask
            let data = p + Int64(idWidth + sizeWidth)
            let isOpen = value == mask
            guard data <= end, isOpen || value <= end - data else {
                throw Failure.damaged
            }
            let next = isOpen ? end : data + value
            if id == 0x18538067 || id == 0x1549a966 {
                try self.elements(data, next, depth: depth + 1)
            } else if id == 0x4461 || id == 0x7ba9 {
                // The date, the title.
                try self.zero(data, next - data)
            } else if id == 0x1254c367 && idWidth + sizeWidth - 1 <= 8 {
                // Tags, the place is one of them.
                let voidWidth = idWidth + sizeWidth - 1
                let size = next - data
                var head = [UInt8](repeating: 0, count: 1 + voidWidth)
                head[0] = 0xec
                for i in 0 ..< voidWidth {
                    head[voidWidth - i] = UInt8(truncatingIfNeeded: size >> Int64(8 * i))
                }
                head[1] |= UInt8(1) << UInt8(8 - voidWidth)
                try self.put(p, head)
                try self.zero(data, size)
            } else if id == 0x1f43b675 && isOpen {
                // A live recording: pictures and sound till the end.
                return
            }
            p = next
        }
    }
}

/// A file is not uploaded twice, the app remembers it by its contents. One that went out before the cleaning was switched on
/// must not be taken instead of the cleaned one.
func luxSentMediaHash(_ hash: Data) -> Data {
    return LuxSettings.current.cleanFiles ? hash + Data([1]) : hash
}
