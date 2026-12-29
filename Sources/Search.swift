import Foundation

enum Scope: String, CaseIterable, Identifiable {
    case all = "综合", image = "画面", dialogue = "台词", text = "屏幕文字"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .image: return "photo"
        case .dialogue: return "waveform"
        case .text: return "text.viewfinder"
        }
    }
    var prompt: String {
        switch self {
        case .all: return "搜画面、台词、屏幕文字或片名"
        case .image: return "描述画面，比如「雪山下的湖泊」"
        case .dialogue: return "输入一句台词或几个关键词"
        case .text: return "搜索画面里的文字、路牌或标题"
        }
    }
}
enum HitKind: String {
    case scene = "镜头", image = "相似画面", speech = "语音", subtitle = "字幕", screen = "屏幕文字", file = "片名", color = "色彩"
}
struct Hit: Identifiable {
    let movie: Film
    let index: Int
    let frame: FrameRef
    let time: Double
    let kind: HitKind
    let label: String
    let score: Float
    let cue: Cue?
    var shot: Shot { movie.shots[index] }
    var key: String { movie.key(index) }
    var id: String { "\(movie.revision)-\(index)-\(kind.rawValue)-\(time)-\(cue?.id ?? "")" }
    var heading: String { label.isEmpty ? movie.url.deletingPathExtension().lastPathComponent : label }
    var copyText: String {
        "\(movie.name)  \(ClockText.value(time))\n镜头 \(ClockText.value(shot.start)) – \(ClockText.value(shot.end))\n\(label.isEmpty ? "" : label + "\n")\(movie.url.path)"
    }
}
struct SearchOutput {
    let hits: [Hit]
    var weaker = 0
    var warning: String?
}
struct VisualQuery {
    let label: String
    let vector: [Float]
    let omit: String?
}
private struct NormalizedMovie {
    let words: [[String]]
    let lines: [[Int]]
    let dialogue: [String]
    let traits: [[String]]
    init(_ movie: Film) throws {
        var map = [[Int]](repeating: [],count: movie.shots.count)
        var cueWords = [String](), cursor = 0
        for (idx,cue) in movie.cues.enumerated() {
            if idx % 80 == 0 { try Task.checkCancellation() }
            while cursor+1 < movie.shots.count && cue.start >= movie.shots[cursor].end { cursor += 1 }
            map[cursor].append(idx)
            cueWords.append(Language.compact(cue.text))
        }
        lines = map
        dialogue = cueWords
        var ocr = [[String]](), tags = [[String]]()
        for (i,shot) in movie.shots.enumerated() {
            if i % 80 == 0 { try Task.checkCancellation() }
            ocr.append(shot.frames.map { $0.words.isEmpty ? "" : Language.compact($0.words) })
            tags.append(shot.frames.map { $0.traits.joined() })
        }
        words = ocr
        traits = tags
    }
}

actor Searcher {
    private var cache = [UUID:NormalizedMovie]()
    private var language: CNEncoder?
    private var recentVectors = [String:[Float]]()
    private var releaseTask: Task<Void,Never>?
    private func releaseIdle() { language = nil }
    func forget(_ revision: UUID) { cache.removeValue(forKey:revision) }
    private func vector(_ query: String) throws -> [Float] {
        if let v = recentVectors[query] { return v }
        if language == nil { language = try CNEncoder(text: true) }
        guard let encoder = language else { throw FinderIssue("无法读取画面模型。") }
        let result = try encoder.embed(text:query)
        if recentVectors.count >= 48 { recentVectors.removeAll(keepingCapacity:true) }
        recentVectors[query] = result
        releaseTask?.cancel()
        releaseTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 75_000_000_000) } catch { return }
            await self?.releaseIdle()
        }
        return result
    }

    func search(films: [Film], keys: Set<String>?, phrase: String, scope: Scope, showMore: Bool = false, positions: [String:Double] = [:], reference: VisualQuery? = nil) throws -> SearchOutput {
        let raw = phrase.trimmingCharacters(in:.whitespacesAndNewlines)
        let query = Language.compact(raw)
        let tokens = raw.split(whereSeparator:\.isWhitespace).map { Language.compact(String($0)) }.filter { !$0.isEmpty }
        func contains(_ value: String) -> Bool {
            if query.isEmpty { return !value.isEmpty }
            if value.contains(query) { return true }
            return tokens.count > 1 && tokens.allSatisfy { value.contains($0) }
        }
        let withImage = scope == .image || scope == .all
        let withSpeech = scope == .dialogue || scope == .all
        let withText = scope == .text || scope == .all
        var embedding: [Float]? = reference?.vector, warning: String?
        if reference == nil && !query.isEmpty && withImage && !films.isEmpty {
            do { embedding = try vector(raw) }
            catch { warning = error.localizedDescription }
        }
        var strong = [Hit](), soft = [Hit]()
        for film in films {
            try Task.checkCancellation()
            if cache[film.revision] == nil { cache[film.revision] = try NormalizedMovie(film) }
            guard let lookup = cache[film.revision] else { continue }
            let nameMatch = scope == .all && !query.isEmpty && contains(Language.compact(film.name))
            for (i, shot) in film.shots.enumerated() {
                if i % 64 == 0 { try Task.checkCancellation() }
                if let keys, !keys.contains(film.key(i)) { continue }
                if let ref = reference, ref.omit == film.key(i) { continue }
                let pos = strong.count
                let first = lookup.lines[i].first.map { film.cues[$0] }
                let cover = shot.frames[shot.frames.count/2]
                if query.isEmpty && withImage && reference == nil {
                    let at = keys != nil ? positions[film.key(i)] : nil
                    let time = at.flatMap { $0 >= shot.start && $0 < shot.end ? $0 : nil } ?? shot.start
                    let picked = at == nil ? cover : shot.frames.min { abs($0.time-time) < abs($1.time-time) } ?? cover
                    let caption = lookup.lines[i].map { film.cues[$0] }.first { $0.start <= time && $0.end > time } ?? first
                    strong.append(Hit(movie:film,index:i,frame:picked,time:time,kind:.scene,label:caption?.text ?? "",score:0,cue:nil))
                    continue
                }
                if withSpeech {
                    for idx in lookup.lines[i] {
                        let cue = film.cues[idx]
                        var label = cue.text, words = lookup.dialogue[idx]
                        var matches = contains(words)
                        // Join adjacent lines only when the match actually starts on this line.
                        if !matches && !query.isEmpty && idx+1 < film.cues.count {
                            var later = "", stop = cue.end
                            for next in (idx+1)..<min(film.cues.count,idx+5) {
                                let more = film.cues[next]
                                guard more.origin == cue.origin, more.start - stop < 1.25 else { break }
                                words += lookup.dialogue[next]
                                later += lookup.dialogue[next]
                                label += " " + more.text
                                stop = more.end
                                if contains(later) { break }
                                if contains(words) { matches = true; break }
                            }
                        }
                        if matches {
                            let frame = shot.frames.min { abs($0.time-cue.start) < abs($1.time-cue.start) } ?? cover
                            strong.append(Hit(movie:film,index:i,frame:frame,time:cue.start,
                                              kind:cue.origin == .speech ? .speech : .subtitle,label:label,score:2,cue:cue))
                        }
                    }
                }
                if withText && (!query.isEmpty || scope == .text) {
                    var previous = ""
                    for (j, frame) in shot.frames.enumerated() {
                        let words = lookup.words[i][j]
                        if !words.isEmpty && words != previous && contains(words) {
                            strong.append(Hit(movie:film,index:i,frame:frame,time:frame.time,kind:.screen,label:frame.words,score:1.8,cue:nil))
                        }
                        previous = words
                    }
                }
                if strong.count == pos && nameMatch {
                    strong.append(Hit(movie:film,index:i,frame:cover,time:shot.start,kind:.file,label:first?.text ?? "",score:1.6,cue:nil))
                }
                if strong.count == pos, let vector = embedding {
                    var high: Float = -1, best = cover
                    var trait = false
                    for (j, frame) in shot.frames.enumerated() {
                        let isTrait = query.count > 1 && lookup.traits[i][j].contains(query)
                        let score: Float = isTrait ? 1.2 : CNEncoder.similarity(vector,frame.features)
                        if score > high { high = score; best = frame; trait = isTrait }
                    }
                    let hit = Hit(movie:film,index:i,frame:best,time:best.time,kind:trait ? .color : .image,
                                  label:first?.text ?? "",score:high,cue:nil)
                    if trait { strong.append(hit) } else { soft.append(hit) }
                }
            }
        }
        try Task.checkCancellation()
        if query.isEmpty && reference == nil { return SearchOutput(hits:strong) }
        strong.sort { $0.score > $1.score }
        soft.sort { $0.score > $1.score }
        let threshold = reference == nil ? max(Float(0.336), (soft.first?.score ?? 0) - 0.067) :
            max(Float(0.54), (soft.first?.score ?? 0) - 0.18)
        // Keep quotation and OCR matches uncluttered. Visual alternatives remain one click away.
        let allowRelated = strong.isEmpty || scope == .image
        let normal = soft.prefix { allowRelated && $0.score >= threshold }
        let more = showMore ? 0 : soft.count - normal.count
        strong.append(contentsOf: showMore ? soft[...] : normal)
        return SearchOutput(hits:strong, weaker:more, warning:warning)
    }
}
