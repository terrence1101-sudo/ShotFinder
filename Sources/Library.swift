import Foundation
import CryptoKit
import UniformTypeIdentifiers

struct FinderIssue: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Resources {
    static let base: URL = {
        #if TESTING
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        #else
        return Bundle.main.resourceURL!
        #endif
    }()
    static let models = base.appendingPathComponent("Vendor/Models", isDirectory: true)
    static let demo = base.appendingPathComponent("Assets/旅行片段.mp4")
    static let library = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("镜头找片", isDirectory: true)
}

enum ClockText {
    static func value(_ seconds: Double, fine: Bool = true) -> String {
        let ms = Int((max(0, seconds.isFinite ? seconds : 0) * 1000).rounded())
        let coarse = String(format: "%02d:%02d:%02d", ms / 3600000, (ms / 60000) % 60, (ms / 1000) % 60)
        return fine ? coarse + String(format: ".%03d", ms % 1000) : coarse
    }
    static func duration(_ time: Double) -> String {
        if time < 60 { return String(format: "%.1f 秒", time) }
        let s = Int(time.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) :
            String(format: "%d:%02d", s / 60, s % 60)
    }
}

enum Sensitivity: String, Codable, CaseIterable {
    case low = "保守", normal = "标准", high = "灵敏"
    var threshold: Double { self == .low ? 1.32 : self == .normal ? 1 : 0.72 }
}
struct Preferences: Codable, Equatable {
    var sensitivity: Sensitivity = .normal
    var speech = true
    var ocr = true
    var readSubs = true
    var forceSpeech = false
    var detailed = false
}
enum Origin: String, Codable {
    case speech = "语音", sidecar = "字幕", screen = "屏幕文字"
}
struct Cue: Codable, Identifiable {
    let start: Double
    let end: Double
    let text: String
    let origin: Origin
    var id: String { "\(origin.rawValue)-\(start)-\(text)" }
}
struct FrameRef: Codable {
    let index: Int
    let time: Double
    let features: Data
    let words: String
    let traits: [String]
}
struct Shot: Codable {
    let start: Double
    let end: Double
    let frames: [FrameRef]
    var length: Double { end - start }
}
struct SourceStamp: Codable, Equatable {
    let bytes: Int64
    let modified: Date
    let fingerprint: String
    let subtitleSignature: String
    static func inspect(_ url: URL, withSubs: Bool) throws -> SourceStamp {
        let fm = FileManager.default
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        guard info.isRegularFile == true, let n = info.fileSize, n > 0, let date = info.contentModificationDate else {
            throw FinderIssue("文件为空或无法读取。")
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        for offset in Set([0, max(0, (n-65536)/2), max(0, n-65536)]).sorted() {
            try file.seek(toOffset: UInt64(offset))
            hash.update(data: try file.read(upToCount: 65536) ?? Data())
        }
        var sub = ""
        if withSubs {
            for s in Subtitle.candidates(url) where fm.isReadableFile(atPath: s.path) {
                let meta = try s.resourceValues(forKeys: [.contentModificationDateKey,.fileSizeKey])
                sub += "\(s.lastPathComponent):\(meta.fileSize ?? -1):\(meta.contentModificationDate?.timeIntervalSince1970 ?? 0);"
            }
        }
        return SourceStamp(bytes: Int64(n), modified: date,
                           fingerprint: Data(hash.finalize()).base64EncodedString(), subtitleSignature: sub)
    }
    func sameMedia(_ other: SourceStamp) -> Bool { bytes == other.bytes && fingerprint == other.fingerprint }
}

struct Film: Codable, Identifiable {
    let id: UUID
    let revision: UUID
    var path: String
    let example: Bool
    let created: Date
    var stamp: SourceStamp
    let duration: Double
    let width: Int
    let height: Int
    let fps: Double
    let settings: Preferences
    let shots: [Shot]
    let cues: [Cue]
    let audioReport: String
    let warnings: [String]
    var url: URL { example ? Resources.demo : URL(fileURLWithPath: path) }
    var name: String { url.lastPathComponent }
    func key(_ index: Int) -> String { id.uuidString + "#" + String(Int((shots[index].start*1000).rounded())) }
    func lines(_ index: Int) -> [Cue] {
        let shot = shots[index]
        return cues.filter { $0.start < shot.end && $0.end > shot.start }
    }
    var specs: String {
        "\(width) × \(height)  ·  \(String(format: "%.2f", fps)) fps  ·  \(ClockText.duration(duration))"
    }
    func thumb(_ frame: FrameRef, root: URL) -> URL {
        Repository.media(root, revision).appendingPathComponent("\(frame.index).jpg")
    }
}

struct Catalog: Codable {
    var schema = 1
    var movies = [UUID]()
    var favorites = Set<String>()
    var positions: [String:Double]? = [:]
    var preferences = Preferences()
}
struct Loaded {
    var catalog: Catalog
    var films: [Film]
    var problems: [String]
}
struct Repository {
    let root: URL
    private let fm = FileManager.default
    var file: URL { root.appendingPathComponent("Library.json") }
    static func media(_ root: URL, _ revision: UUID) -> URL {
        root.appendingPathComponent("Media", isDirectory: true).appendingPathComponent(revision.uuidString, isDirectory: true)
    }
    func open() throws -> Loaded {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var cat = Catalog()
        if fm.fileExists(atPath: file.path) {
            cat = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
            guard cat.schema == 1 else { throw FinderIssue("资料库来自其他版本，请保留原库并使用对应版本。") }
        }
        var films = [Film](), warnings = [String]()
        for revision in cat.movies {
            do {
                let data = try Data(contentsOf: Self.media(root, revision).appendingPathComponent("Index.plist"))
                let m = try PropertyListDecoder().decode(Film.self, from: data)
                guard m.revision == revision, !m.shots.isEmpty, m.duration.isFinite, m.duration > 0,
                    m.shots.allSatisfy({ $0.start.isFinite && $0.end.isFinite && $0.end > $0.start &&
                        !$0.frames.isEmpty && $0.frames.allSatisfy { $0.features.count == 2048 && $0.time.isFinite } })
                else { throw FinderIssue("镜头索引不完整") }
                films.append(m)
            } catch {
                warnings.append("一份索引无法读取，已保留原目录 \(revision.uuidString.prefix(8))。\(error.localizedDescription)")
            }
        }
        return Loaded(catalog: cat, films: films, problems: warnings)
    }
    func save(_ catalog: Catalog) throws {
        try JSONEncoder().encode(catalog).write(to: file, options: .atomic)
    }
    func record(_ movie: Film) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(movie)
        try data.write(to: Self.media(root, movie.revision).appendingPathComponent("Index.plist"), options: .atomic)
    }
    func discard(_ revision: UUID) throws {
        // Only an app-created UUID directory, never a source path or a user folder.
        let folder = Self.media(root, revision)
        guard fm.fileExists(atPath: folder.path) else { return }
        let base = root.resolvingSymlinksInPath().appendingPathComponent("Media", isDirectory: true)
        guard folder.resolvingSymlinksInPath().path == base.appendingPathComponent(revision.uuidString).path,
              (try folder.resourceValues(forKeys: [.isSymbolicLinkKey])).isSymbolicLink != true else {
            throw FinderIssue("索引目录异常，未清理缓存。")
        }
        let entries = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey,.isSymbolicLinkKey])
        for entry in entries {
            let attrs = try entry.resourceValues(forKeys: [.isRegularFileKey,.isSymbolicLinkKey])
            let name = entry.lastPathComponent
            guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
                  name == "Index.plist" || (entry.pathExtension == "jpg" && Int(entry.deletingPathExtension().lastPathComponent) != nil) else {
                throw FinderIssue("索引中发现其他文件，目录已保留。")
            }
        }
        try fm.removeItem(at: folder)
    }
}

enum Subtitle {
    static func candidates(_ video: URL) -> [URL] {
        let stem = video.deletingPathExtension()
        return ["srt", "vtt", "zh.srt", "zh-CN.srt", "zh-Hans.srt", "zh.vtt", "en.srt", "en.vtt", "SRT", "VTT"]
            .map { stem.appendingPathExtension($0) }
    }
    static func load(_ video: URL, duration: Double, warnings: inout [String]) -> [Cue] {
        for sub in candidates(video) where FileManager.default.fileExists(atPath: sub.path) {
            do {
                let size = try sub.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 25_000_000 else { throw FinderIssue("文件过大") }
                let data = try Data(contentsOf: sub)
                let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
                let encodings: [String.Encoding] = data.starts(with: [255,254]) || data.starts(with: [254,255]) ? [.utf16] : [.utf8, gb]
                for enc in encodings {
                    if let text = String(data: data, encoding: enc) {
                        let items = parse(text, duration: duration)
                        if !items.isEmpty { return items }
                    }
                }
                throw FinderIssue("没有可用的字幕时间码")
            } catch {
                let note = "未读入 \(sub.lastPathComponent)  ·  \(error.localizedDescription)"
                if !warnings.contains(note) { warnings.append(note) }
            }
        }
        return []
    }
    static func parse(_ input: String, duration: Double) -> [Cue] {
        func time(_ line: Substring) -> Double? {
            guard let part = line.split(whereSeparator: \.isWhitespace).first else { return nil }
            let fields = part.replacingOccurrences(of: ",", with: ".").split(separator: ":")
            let t = fields.compactMap { Double($0) }
            guard t.count == fields.count, (2...3).contains(t.count), t.allSatisfy({ $0.isFinite && $0 >= 0 }),
                  t[t.count - 1] < 60, t.count == 2 || t[1] < 60 else { return nil }
            return t.reduce(0){$0*60+$1}
        }
        let text = input.replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let rows = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var result = [Cue]()
        var i = 0
        while i < rows.count {
            let parts = rows[i].components(separatedBy: "-->")
            i += 1
            guard parts.count == 2, let a = time(parts[0][...]), let b = time(parts[1][...]), a < duration, b > a else { continue }
            var label = [String]()
            while i < rows.count, !rows[i].isEmpty, !rows[i].contains("-->") {
                if i+1 < rows.count, Int(rows[i]) != nil, rows[i+1].contains("-->") { break }
                label.append(rows[i]); i += 1
            }
            let cleaned = label.joined(separator: " ")
                .replacingOccurrences(of: #"<[^>]*>|\{\\[^}]*\}"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&nbsp;", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                result.append(Cue(start: a, end: min(duration,b), text: cleaned, origin: .sidecar))
            }
        }
        var seen = Set<String>()
        return result.sorted { $0.start < $1.start }.filter { seen.insert($0.id).inserted }
    }
}
