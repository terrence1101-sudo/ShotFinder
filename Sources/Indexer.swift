import Foundation
import AVFoundation
import UniformTypeIdentifiers

enum SourceFiles {
    static func asset(_ url: URL) -> AVURLAsset {
        AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true,
            AVURLAssetReferenceRestrictionsKey: NSNumber(value:AVAssetReferenceRestrictions.forbidAll.rawValue)])
    }
    static let allowed: Set<String> = ["mp4","m4v","mov","mpg","mpeg","m2v","avi","mkv","mts","m2ts","webm","3gp","dv","ts","mxf","hevc","qt","mp4v","3g2"]
    static func enumerate(_ inputs: [URL]) throws -> ([URL], [String]) {
        var urls = [URL](), seen = Set<String>(), problems = [String]()
        let fm = FileManager.default
        func add(_ url: URL) {
            let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
            if seen.insert(canonical.path).inserted { urls.append(canonical) }
        }
        for file in inputs {
            try Task.checkCancellation()
            guard file.isFileURL else { problems.append("只支持本地文件。"); continue }
            let url = file.resolvingSymlinksInPath().standardizedFileURL
            var dir: ObjCBool = false
            guard fm.fileExists(atPath: url.path,isDirectory:&dir) else {
                problems.append("找不到 \(url.lastPathComponent)"); continue
            }
            if !dir.boolValue {
                if allowed.contains(url.pathExtension.lowercased()) || UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true { add(url) }
                else { problems.append("\(url.lastPathComponent) 不是支持的视频文件。") }
                continue
            }
            let keys: [URLResourceKey] = [.isSymbolicLinkKey,.isRegularFileKey,.isPackageKey,.isDirectoryKey]
            guard let files = fm.enumerator(at: url, includingPropertiesForKeys: keys,options:[.skipsHiddenFiles,.skipsPackageDescendants],
                                            errorHandler: { u,_ in problems.append("无法读取 \(u.lastPathComponent)"); return true }) else {
                problems.append("无法打开 \(url.lastPathComponent)"); continue
            }
            for case let child as URL in files {
                try Task.checkCancellation()
                guard let v = try? child.resourceValues(forKeys:Set(keys)), v.isSymbolicLink != true else {
                    files.skipDescendants(); continue
                }
                if v.isDirectory == true, v.isPackage == true { files.skipDescendants(); continue }
                if v.isRegularFile == true && allowed.contains(child.pathExtension.lowercased()) { add(child) }
            }
        }
        if urls.isEmpty && problems.isEmpty { problems.append("没有找到视频。请选择 MP4、MOV 等本机可播放的视频。") }
        return (urls.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending },problems)
    }
}

final class Indexer {
    let store: Repository
    let settings: Preferences
    private var visual: CNEncoder?
    init(root: URL, settings: Preferences) {
        store = Repository(root:root)
        self.settings = settings
    }
    func run(_ url: URL, replacing old: Film? = nil, progress: @escaping (Double, String) -> Void) async throws -> Film {
        try Task.checkCancellation()
        let fileInfo = try SourceStamp.inspect(url, withSubs: settings.readSubs)
        guard url.isFileURL else { throw FinderIssue("只支持本地视频。") }
        let asset = SourceFiles.asset(url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0, duration < 31_536_000, try await asset.load(.isPlayable),
              let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw FinderIssue("macOS 无法播放此视频。请选用可播放的 MP4 或 MOV 文件。")
        }
        let (size, transform, frameRate) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let display = size.applying(transform)
        let revision = UUID()
        let folder = Repository.media(store.root, revision)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var complete = false
        defer { if !complete { try? store.discard(revision) } }
        progress(0.012,"检测剪切点")
        let cuts = try Detection.cuts(asset:asset,track:video,duration:duration,setting:settings.sensitivity) {
            progress(0.012+min(1,$0)*0.32,"检测剪切点")
        }
        try Task.checkCancellation()
        var warnings = [String]()
        let subs = settings.readSubs ? Subtitle.load(url,duration:duration,warnings:&warnings) : []
        let transcribe = settings.speech && (settings.forceSpeech || subs.isEmpty)
        var speech = [Cue](), report = ""
        if transcribe {
            progress(0.34, "识别人声")
            do {
                if let track = try await asset.loadTracks(withMediaType: .audio).first {
                    speech = try VoiceTrack.recognize(asset:asset,track:track,duration:duration) {
                        progress(0.34+min($0,1)*0.24,"识别人声")
                    }
                    report = speech.isEmpty ? "未检测到清晰人声" : "\(speech.count) 段语音"
                } else { report = "无音轨" }
            } catch is CancellationError { throw CancellationError() }
            catch {
                report = "语音识别未完成"
                warnings.append("\(report)  ·  \(error.localizedDescription)")
            }
        } else if !settings.speech { report = "语音识别已关闭" }
        if !subs.isEmpty {
            report = "\(subs.count) 条字幕" + (report.isEmpty ? "" : "  ·  " + report)
        }
        let cues = (subs+speech).sorted { $0.start < $1.start }
        let floorProgress = transcribe ? 0.59 : 0.34
        progress(floorProgress,"载入画面模型")
        if visual == nil { visual = try CNEncoder(text:false) }
        guard let encoder = visual else { throw FinderIssue("画面模型未就绪。") }
        let generator = AVAssetImageGenerator(asset:asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1120,height:1120)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var shots = [Shot](), frameIndex = 0, ocrErrors = 0, missing = 0
        for i in 0..<(cuts.count-1) {
            let start = cuts[i], end = cuts[i+1], length = end-start
            let count = max(1,Int(ceil(length/(settings.detailed ? 1.75 : 6.0))))
            var frames = [FrameRef]()
            for j in 0..<count {
                try Task.checkCancellation()
                let target = start + length*(Double(j)+0.5)/Double(count)
                let fraction = (start + length*Double(j)/Double(count))/duration
                let stage = frameIndex == 0 && settings.ocr ? "初始化文字识别，首次可能需要数十秒" : "分析画面  \(i+1) / \(cuts.count-1)"
                progress(floorProgress + (0.985-floorProgress)*fraction, stage)
                var picture: (image: CGImage, actualTime: CMTime)?
                for t in [target, start+length*0.29, start+length*0.73] {
                    picture = try? await generator.image(at: CMTime(seconds:t,preferredTimescale:60000))
                    if picture != nil { break }
                    try Task.checkCancellation()
                }
                guard let result = picture else { missing+=1; continue }
                let actual = result.actualTime.seconds
                let when = actual.isFinite && actual >= start && actual < end ? actual : target
                let frame = try autoreleasepool { () throws -> FrameRef in
                    let (data, traits) = try encoder.embed(image:result.image)
                    var words = ""
                    if settings.ocr {
                        do { words = try FrameTools.words(result.image) }
                        catch { ocrErrors += 1 }
                    }
                    try FrameTools.thumbnail(result.image,to:folder.appendingPathComponent("\(frameIndex).jpg"))
                    return FrameRef(index:frameIndex,time:when,features:data,words:words,traits:traits)
                }
                frames.append(frame); frameIndex += 1
            }
            guard !frames.isEmpty else {
                throw FinderIssue("无法提取 \(ClockText.value(start)) 的画面，已保留已有索引。")
            }
            shots.append(Shot(start:start,end:end,frames:frames))
        }
        if ocrErrors > 0 { warnings.append("\(ocrErrors) 张画面的屏幕文字识别失败。") }
        if missing > 0 { warnings.append("\(missing) 个取样点未能解码。") }
        try Task.checkCancellation()
        let check = try SourceStamp.inspect(url,withSubs:settings.readSubs)
        guard check == fileInfo else { throw FinderIssue("视频或字幕在分析期间被改动，请重新导入。") }
        let film = Film(id:old?.id ?? UUID(),revision:revision,path:url.path,
                        example:url.resolvingSymlinksInPath().path == Resources.demo.resolvingSymlinksInPath().path,
                        created:Date(),stamp:fileInfo,duration:duration,width:Int(abs(display.width)),
                        height:Int(abs(display.height)),fps:Double(frameRate),settings:settings,
                        shots:shots,cues:cues,audioReport:report,warnings:warnings)
        try store.record(film)
        complete = true
        progress(1,"已完成")
        return film
    }
}
