import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

enum Shelf: Equatable { case all, starred, source(UUID) }
enum Panel: Identifiable { case settings, about, log
    var id: Int { self == .settings ? 0 : self == .about ? 1 : 2 }
}
struct ImportState {
    var name = "正在准备素材"
    var step = "查找视频"
    var percent = 0.0
    var count = 0
    var total = 0
    var cancelling = false
}
enum Order: String, CaseIterable { case relevant = "默认排序", timeline = "按时间码", longest = "长镜头优先" }

@MainActor
final class Studio: ObservableObject {
    let repository: Repository
    let playback = Playback()
    private let searcher = Searcher()
    @Published var catalog = Catalog()
    @Published var films = [Film]()
    @Published var shelf: Shelf = .all
    @Published var phrase = "" { didSet { if phrase != oldValue && !batch { refresh(reset:true,debounce:true) } } }
    @Published var scope: Scope = .all { didSet { if scope != oldValue && !batch { refresh(reset:true) } } }
    @Published var order = Order.relevant { didSet { if order != oldValue && !batch { refresh(reset:true) } } }
    @Published var output = SearchOutput(hits:[])
    @Published var selected: Hit?
    @Published var working: ImportState?
    @Published var busy = false
    @Published var loading = true
    @Published var unavailable = false
    @Published var panel: Panel?
    @Published var notice: String?
    @Published var removing: Film?
    @Published var log = [String]()
    @Published var showInspector = true
    @Published var focusSignal = 0
    @Published var showWeak = false
    @Published var reference: VisualQuery?
    @Published var readingImage = false
    @Published var failure: String?
    private var batch = false
    private var searchTask: Task<Void,Never>?
    private var imageTask: Task<Void,Never>?
    private var importTask: Task<Void,Never>?
    private var toastTask: Task<Void,Never>?
    private var inbox = [URL]()
    private var started = false
    init(root: URL = Resources.library) { repository = Repository(root:root) }
    var total: Int { films.reduce(0) { $0 + $1.shots.count } }
    var searching: Bool { reference != nil || !phrase.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    var currentTitle: String {
        switch shelf {
        case .all: return "全部镜头"
        case .starred: return "我的收藏"
        case .source(let id): return films.first(where:{$0.id == id})?.name ?? "原片"
        }
    }
    func start() {
        guard !started else { return }
        started = true
        let store = repository
        Task {
            do {
                let load = try await Task.detached(priority:.userInitiated) { try store.open() }.value
                self.catalog = load.catalog
                self.films = load.films
                self.log = load.problems
                self.loading = false
                self.refresh(reset:true)
                if !load.problems.isEmpty { self.panel = .log }
                if !self.inbox.isEmpty { let pending = self.inbox; self.inbox = []; self.add(pending) }
            } catch {
                self.unavailable = true; self.loading = false
                self.failure = "现有资料库无法读取，已暂停写入以保护索引。\n\(error.localizedDescription)"
            }
        }
    }
    func toast(_ text: String) {
        toastTask?.cancel()
        notice = text
        toastTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds:3_400_000_000) } catch { return }
            self?.notice = nil
        }
    }
    func visit(_ target: Shelf, query: String = "", kind: Scope = .all, image: VisualQuery? = nil) {
        imageTask?.cancel(); readingImage = false
        batch = true
        shelf = target; phrase = query; scope = kind; order = .relevant; reference = image
        batch = false
        refresh(reset:true)
    }
    func similar(_ hit: Hit) {
        let vector = hit.frame.features.withUnsafeBytes { Array($0.bindMemory(to:Float.self)) }
        let ref = VisualQuery(label:"\(hit.movie.name) · 镜头 \(hit.index+1)",vector:vector,omit:hit.key)
        visit(.all,kind:.image,image:ref)
    }
    func chooseImage() {
        guard !films.isEmpty else { toast("请先导入要检索的视频"); return }
        let panel = NSOpenPanel()
        panel.title = "以图找片"
        panel.message = "选择一张截图，在全部视频中查找相似镜头。参考图只用于本次检索。"
        panel.allowedContentTypes = [.jpeg,.png,.heic,.tiff,.webP]
        panel.prompt = "找相似镜头"
        if panel.runModal() == .OK, let image = panel.url { matchImage(image) }
    }
    func matchImage(_ image: URL) {
        guard !films.isEmpty else { toast("请先导入要检索的视频"); return }
        imageTask?.cancel()
        readingImage = true
        imageTask = Task {
            do {
                let vector = try await Task.detached(priority:.userInitiated) { try FrameTools.queryVector(image) }.value
                try Task.checkCancellation()
                visit(.all,kind:.image,image:VisualQuery(label:image.lastPathComponent,vector:vector,omit:nil))
            } catch {
                if !Task.isCancelled { readingImage = false; failure = error.localizedDescription }
            }
        }
    }
    func refresh(reset: Bool, debounce: Bool = false, includeWeak: Bool = false) {
        searchTask?.cancel()
        guard !loading else { return }
        if reset { showWeak = includeWeak }
        let raw = phrase, type = scope, rank = order, wider = showWeak, positions = catalog.positions ?? [:], ref = reference
        var list = films
        var stars: Set<String>?
        switch shelf {
        case .all: break
        case .starred: stars = catalog.favorites
        case .source(let id): list = list.filter { $0.id == id }
        }
        busy = true
        if reset { playback.player.pause() }
        searchTask = Task {
            do {
                if debounce { try await Task.sleep(nanoseconds:240_000_000) }
                var result = try await searcher.search(films:list,keys:stars,phrase:raw,scope:type,showMore:wider,positions:positions,reference:ref)
                try Task.checkCancellation()
                switch rank {
                case .relevant: break
                case .longest: result = SearchOutput(hits:result.hits.sorted { $0.shot.length > $1.shot.length },weaker:result.weaker,warning:result.warning)
                case .timeline: result = SearchOutput(hits:result.hits.sorted {
                    $0.movie.id == $1.movie.id ? $0.time < $1.time : $0.movie.name.localizedStandardCompare($1.movie.name) == .orderedAscending
                },weaker:result.weaker,warning:result.warning)
                }
                output = result
                busy = false
                if !reset, let old = selected, result.hits.contains(where:{$0.id == old.id}) { return }
                if let first = result.hits.first { select(first) }
                else { playback.clear(); selected = nil }
            } catch is CancellationError { return }
            catch { failure = error.localizedDescription; busy = false }
        }
    }
    func select(_ hit: Hit, play: Bool = false) {
        selected = hit
        if play { showInspector = true }
        playback.select(hit,play:play)
    }
    func step(_ delta: Int) {
        guard let hit = selected, let index = output.hits.firstIndex(where:{$0.id == hit.id}) else { return }
        let next = index+delta
        if output.hits.indices.contains(next) { select(output.hits[next]) }
    }
    func toggleFavorite(_ hit: Hit) {
        var next = catalog
        if next.positions == nil { next.positions = [:] }
        if next.favorites.insert(hit.key).inserted { next.positions?[hit.key] = hit.time }
        else { next.favorites.remove(hit.key); next.positions?.removeValue(forKey:hit.key) }
        guard save(next) else { return }
        if shelf == .starred { refresh(reset:false) }
    }
    @discardableResult func save(_ value: Catalog) -> Bool {
        guard !unavailable else { return false }
        do { try repository.save(value); catalog = value; return true }
        catch { failure = "资料库保存失败。\(error.localizedDescription)"; return false }
    }
    func copy(_ text: String, message: String = "已复制镜头信息") {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents(); pasteboard.setString(text,forType:.string)
        toast(message)
    }
    func reveal(_ movie: Film) {
        guard FileManager.default.fileExists(atPath:movie.url.path) else { toast("原片不在原位置，请重新定位。"); return }
        NSWorkspace.shared.activateFileViewerSelecting([movie.url])
    }
    func exportResults() {
        let hits = output.hits
        guard !hits.isEmpty else { return }
        let save = NSSavePanel()
        save.nameFieldStringValue = "镜头清单.csv"
        save.allowedContentTypes = [.commaSeparatedText]
        save.message = "清单包含原片完整路径、时间码和匹配文字。"
        guard save.runModal() == .OK, let url = save.url else { return }
        do { try ListExport.table(hits).write(to:url,atomically:true,encoding:.utf8); toast("已导出 \(hits.count) 条记录") }
        catch { failure = error.localizedDescription }
    }
    func choose() {
        guard working == nil, !unavailable else { return }
        let p = NSOpenPanel()
        p.title = "导入视频或文件夹"
        p.prompt = "导入"
        p.message = catalog.preferences.readSubs ? "所选文件夹包含子目录。优先读取与视频同名的 SRT 或 VTT 字幕，原片保持不变。" : "所选文件夹包含子目录，原片保持不变。"
        p.canChooseDirectories = true; p.canChooseFiles = true; p.allowsMultipleSelection = true
        p.allowedContentTypes = [.movie,.video] + SourceFiles.allowed.compactMap { UTType(filenameExtension:$0) }
        if p.runModal() == .OK { add(p.urls) }
    }
    func tryDemo(_ query: String = "", scope: Scope = .all) {
        if let example = films.first(where:\.example) { visit(.source(example.id),query:query,kind:scope) }
        else { add([Resources.demo], demoQuery:query, demoKind:scope) }
    }
    func cancel() {
        working?.cancelling = true
        importTask?.cancel()
    }
    func add(_ inputs: [URL], rebuild: Bool = false, demoQuery: String = "", demoKind: Scope = .all) {
        guard !unavailable, !inputs.isEmpty else { return }
        if loading { inbox.append(contentsOf:inputs); return }
        if working != nil { inbox.append(contentsOf:inputs); toast("已加入下一批导入"); return }
        working = ImportState()
        let settings = catalog.preferences, store = repository
        let current = films
        let owner = self
        importTask = Task.detached(priority:.userInitiated) {
            var problems = [String](), finished = [UUID](), reused = 0, cancelled = false
            do {
                let (urls, errors) = try SourceFiles.enumerate(inputs)
                problems = errors
                let indexer = Indexer(root:store.root,settings:settings)
                for (n,url) in urls.enumerated() {
                    try Task.checkCancellation()
                    let itemName = url.lastPathComponent
                    let total = urls.count
                    await owner.updateProgress(n,total,itemName,0,"核对素材")
                    do {
                        let old = current.first { $0.url.resolvingSymlinksInPath().path == url.path }
                        if !rebuild, let old, old.settings == settings,
                           old.stamp == (try SourceStamp.inspect(url,withSubs:settings.readSubs)),
                           old.warnings.isEmpty,
                           old.shots.allSatisfy({ shot in shot.frames.allSatisfy { FileManager.default.fileExists(atPath:old.thumb($0,root:store.root).path) } }) {
                            reused += 1; finished.append(old.id); continue
                        }
                        let movie = try await indexer.run(url,replacing:old) { pct, stage in
                            Task { @MainActor in owner.updateProgress(n,total,itemName,pct,stage) }
                        }
                        if Task.isCancelled { try? store.discard(movie.revision); throw CancellationError() }
                        do { try await owner.accept(movie, old:old) }
                        catch { try? store.discard(movie.revision); throw error }
                        finished.append(movie.id)
                        problems += movie.warnings.map { itemName + "  ·  " + $0 }
                    } catch is CancellationError { throw CancellationError() }
                    catch { problems.append("\(itemName)  ·  \(error.localizedDescription)") }
                }
            } catch is CancellationError { cancelled = true }
            catch { problems.append(error.localizedDescription) }
            await owner.done(finished,reused,problems,cancelled,demoQuery,demoKind)
        }
    }
    private func updateProgress(_ n: Int,_ total: Int,_ name: String,_ amount: Double,_ label: String) {
        guard let old = working, !old.cancelling else { return }
        let pct = (Double(n)+amount)/Double(max(1,total))
        if pct < old.percent || (pct-old.percent < 0.002 && old.step == label && old.name == name) { return }
        working = ImportState(name:name,step:label,percent:pct,count:n+1,total:total)
    }
    private func accept(_ movie: Film, old: Film?) throws {
        var next = catalog
        if let old {
            next.movies.removeAll { $0 == old.revision }
            let prior = next.favorites.filter { $0.hasPrefix(old.id.uuidString+"#") }
            next.favorites.subtract(prior)
            let previous = next.positions ?? [:]
            for key in prior { next.positions?.removeValue(forKey:key) }
            if old.stamp.sameMedia(movie.stamp) {
                for (i,shot) in old.shots.enumerated() where prior.contains(old.key(i)) {
                    let anchor = previous[old.key(i)] ?? shot.start+min(0.1,shot.length/2)
                    if let match = movie.shots.firstIndex(where:{ $0.start <= anchor && $0.end > anchor }) {
                        next.favorites.insert(movie.key(match))
                        next.positions?[movie.key(match)] = anchor
                    }
                }
            }
        }
        next.movies.insert(movie.revision,at:0)
        try repository.save(next)
        catalog = next
        films = [movie] + films.filter { $0.id != movie.id }
        if let old { invalidate(old) }
    }
    private func invalidate(_ old: Film) {
        if selected?.movie.id == old.id { playback.clear(); selected = nil }
        let store = repository, engine = searcher
        Task.detached(priority:.utility) {
            await engine.forget(old.revision)
            do { try store.discard(old.revision) }
            catch { await self.recordProblem("缓存未清理。\(error.localizedDescription)") }
        }
    }
    private func recordProblem(_ text: String) { log.append(text) }
    private func done(_ ids: [UUID],_ reused: Int,_ errors: [String],_ cancelled: Bool,_ demoQuery: String,_ kind: Scope) {
        importTask = nil
        working = nil
        var message = cancelled ? "导入已停止，保留 \(ids.count) 个完成项" : "已分析 \(ids.count-reused) 个视频"
        if reused > 0 { message += "，复用 \(reused) 份索引" }
        if !errors.isEmpty { message += "，有 \(errors.count) 条提示" }
        log = [message]+errors
        if !ids.isEmpty {
            if let id = ids.first, ids.count == 1 {
                visit(.source(id),query:demoQuery,kind:kind)
            } else { visit(.all) }
        } else { refresh(reset:false) }
        if !errors.isEmpty && panel == nil { panel = .log }
        else { toast(message) }
        if !inbox.isEmpty {
            let files = inbox
            inbox = []
            if !cancelled { add(files) }
        }
    }
    func remove(_ film: Film) {
        guard working == nil else { return }
        var next = catalog
        next.movies.removeAll { $0 == film.revision }
        next.favorites = next.favorites.filter { !$0.hasPrefix(film.id.uuidString+"#") }
        next.positions = next.positions?.filter { !$0.key.hasPrefix(film.id.uuidString+"#") }
        guard save(next) else { return }
        films.removeAll { $0.id == film.id }
        invalidate(film)
        visit(.all)
        toast("已移除这份索引，原片保留")
    }
    func relocate(_ film: Film) {
        guard !film.example, working == nil else { return }
        let panel = NSOpenPanel()
        panel.message = "请选择移位后的原片，文件内容必须与索引对应。"
        panel.prompt = "重新定位"
        guard panel.runModal() == .OK, let url = panel.url?.resolvingSymlinksInPath() else { return }
        guard !films.contains(where:{ $0.id != film.id && $0.url.path == url.path }) else { failure = "这个文件已在资料库中。"; return }
        do {
            let stamp = try SourceStamp.inspect(url,withSubs:film.settings.readSubs)
            guard stamp.sameMedia(film.stamp) else { throw FinderIssue("文件大小或内容抽样不符，请将新视频单独导入。") }
            var updated = film
            updated.path = url.path
            updated.stamp = SourceStamp(bytes:stamp.bytes,modified:stamp.modified,fingerprint:stamp.fingerprint,
                                        subtitleSignature:film.stamp.subtitleSignature)
            try repository.record(updated)
            if let idx = films.firstIndex(where:{$0.id == film.id}) { films[idx] = updated }
            playback.clear()
            visit(.source(film.id))
            toast(stamp.subtitleSignature == film.stamp.subtitleSignature ? "已重新定位原片" : "已定位原片，字幕有变化，可重新分析")
        } catch { failure = error.localizedDescription }
    }
}
