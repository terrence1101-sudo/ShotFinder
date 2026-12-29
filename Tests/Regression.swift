import Foundation
import AppKit
import AVFoundation
import CryptoKit

enum Verify {
    static var count = 0
    static func that(_ condition: Bool,_ detail: String) throws {
        if !condition { throw FinderIssue("FAIL  " + detail) }
        count += 1
        print("PASS  \(detail)")
    }
}

@main
struct Regression {
    static func main() async {
        do {
            try await verify()
            print("PASS  \(Verify.count) assertions")
        } catch { print("ERROR  \(error.localizedDescription)"); exit(1) }
    }
    static func hash(_ file: URL) throws -> SHA256.Digest { SHA256.hash(data:try Data(contentsOf:file)) }
    static func verify() async throws {
        let check = Verify.that
        let root = Resources.base.appendingPathComponent("Build/Regression-\(UUID().uuidString)")
        let fixture = Resources.base.appendingPathComponent("Build/Fixtures")
        let store = Repository(root:root), fm = FileManager.default
        let original = try hash(Resources.demo)
        try check(try store.open().films.isEmpty,"isolated library starts empty")
        try check(ClockText.value(3601.234) == "01:00:01.234","timecode milliseconds")
        try check(ClockText.value(59.9998) == "00:01:00.000","timecode carry")
        try check(Language.compact("紅色的橋，Ａbc!") == Language.compact("红色的桥abc"),"Traditional, width and punctuation folding")
        let srt = "\u{feff}1\r\n00:00:00,200 --> 00:00:01,300\r\n<i>第一行</i>\r\n第二行\r\n\r\n2\r\n00:00:10,000 --> 00:00:12,000\r\n越界"
        let lines = Subtitle.parse(srt,duration:5)
        try check(lines.count==1 && lines[0].text=="第一行 第二行","BOM, CRLF, markup and out-of-range cue")
        let webText = "WEBVTT\n\nNOTE test\n\ncue-5\n00:02.125 --> 00:04.250 align:start\n<v A>窗外很安静</v>\n\n00:03.050 --> 00:02.000\n反向\n\n"
        let vtt = Subtitle.parse(webText,duration:4)
        try check(vtt.count==1 && vtt[0].start==2.125 && vtt[0].end==4 && vtt[0].text=="窗外很安静","WebVTT cue ID, tag, alignment and time clamp")
        let selected = root.appendingPathComponent("素材 空格")
        let sub = selected.appendingPathComponent("Part")
        try fm.createDirectory(at:sub,withIntermediateDirectories:true)
        let src = sub.appendingPathComponent("A.MP4")
        try fm.copyItem(at:Resources.demo,to:src)
        let srtURL = src.deletingPathExtension().appendingPathExtension("srt")
        try srt.write(to:srtURL,atomically:true,encoding:.utf8)
        let before = try SourceStamp.inspect(src,withSubs:true)
        try (srt+" extra").write(to:srtURL,atomically:true,encoding:.utf8)
        let after = try SourceStamp.inspect(src,withSubs:true)
        try check(before != after && before.sameMedia(after),"sidecar change invalidates index without changing movie")
        try fm.createSymbolicLink(at:selected.appendingPathComponent("linked"),withDestinationURL:Resources.base)
        try fm.createSymbolicLink(at:selected.appendingPathComponent("alias.mp4"),withDestinationURL:Resources.demo)
        let selection = try SourceFiles.enumerate([selected,src])
        try check(selection.0.count==1 && selection.0[0].lastPathComponent=="A.MP4","recursive import, duplicate and symlink filtering")
        let opts = Preferences(), builder = Indexer(root:root,settings:opts)
        let movie = try await builder.run(Resources.demo) { _,_ in }
        try check(movie.shots.map(\.start) == [0,4,8,12,16,20] && movie.duration == 24,"six known hard cuts and 24-second bounds")
        try check(movie.cues.count == 6 && movie.cues.allSatisfy { $0.origin == .sidecar },"six SRT captions, no extra speech pass")
        try check(movie.shots.flatMap(\.frames).allSatisfy { f in
            f.features.count == 2048 && fm.isReadableFile(atPath:movie.thumb(f,root:root).path)
        },"all frame features and JPEG previews")
        let search = Searcher()
        func find(_ q:String,_ mode:Scope = .all,more:Bool = false) async throws -> [Hit] {
            try await search.search(films:[movie],keys:nil,phrase:q,scope:mode,showMore:more).hits
        }
        for (i,label) in ["红色的大桥","雪山和湖泊","天上飞着很多热气球","水里的海龟","城市高楼夜景","太空中蓝色的地球"].enumerated() {
            let first = try await find(label,.image).first
            try check(first?.index == i && first?.time == Double(i*4+2),"visual top result  \(label)")
        }
        try check(try await find("一只趴在沙发上的猫",.image).isEmpty,"weak unrelated image is hidden")
        try check(try await find("一只趴在沙发上的猫",.image,more:true).count==6,"optional weaker alternatives")
        let quote = try await find("等我回家")
        try check(quote.count==1 && quote.first?.time==16.65 && quote.first?.kind == .subtitle,"literal hit first, visual alternatives folded")
        try check(try await find("等我回家",.dialogue).first?.time==16.65,"dialogue seek")
        try check(try await find("湖面 镜子",.dialogue).first?.index==1,"space-separated keywords")
        try check(try await find("出发了风停了",.dialogue).first?.index==0,"phrase across adjacent cues")
        try check(try await find("golden gate",.text).first?.index==0,"embedded title OCR")
        try check(try await find("MANHATTAN",.text).first?.index==4,"second OCR location")
        try check(try await find("MANHATTAN",.dialogue).isEmpty,"OCR and dialogue remain separate")
        try check(try await find("旅行片段.mp4").count==6,"filename match")
        try check(try await find("",.text).count==2,"screen text browsing")
        let photo = Resources.base.appendingPathComponent("Assets/Covers/3.jpg")
        let digest = try hash(photo)
        let ref = try VisualQuery(label:"sample",vector:FrameTools.queryVector(photo),omit:nil)
        let visual = try await search.search(films:[movie],keys:nil,phrase:"",scope:.image,reference:ref)
        try check(visual.hits.first?.index == 3 && visual.hits.first?.time == 14,"image query retrieves matching shot")
        let testRef = VisualQuery(label:"existing",vector:ref.vector,omit:movie.key(3))
        let neighbors = try await search.search(films:[movie],keys:nil,phrase:"",scope:.image,showMore:true,reference:testRef)
        try check(neighbors.hits.count == 5 && !neighbors.hits.contains(where: { $0.index==3 }),"similar shots exclude original hit")
        try check(try hash(photo) == digest,"reference image unchanged")
        try check(NSImage(systemSymbolName:"photo.badge.magnifyingglass",accessibilityDescription:nil) != nil,"image search icon")
        let q = quote[0]
        var catalog = Catalog()
        catalog.movies = [movie.revision]
        catalog.favorites = [q.key]
        catalog.positions = [q.key:q.time]
        try store.save(catalog)
        let opened = try store.open()
        try check(opened.problems.isEmpty && opened.films.count==1 && opened.catalog.favorites.contains(q.key),"index and favorite persistence")
        let favorites = try await search.search(films:opened.films,keys:opened.catalog.favorites,phrase:"",scope:.all,positions:opened.catalog.positions ?? [:])
        try check(favorites.hits.first?.time==16.65 && favorites.hits.count==1,"saved hit retains exact time")
        let list = ListExport.table([q])
        try check(list.hasPrefix("\u{feff}") && list.contains("00:00:16.650") && list.contains("00:00:20.000"),"CSV export and exact anchor")
        let risky = Hit(movie:movie,index:0,frame:q.frame,time:0,kind:.screen,label:"=X,\"hello\"",score:1,cue:nil)
        try check(ListExport.table([risky]).contains("'=X,\"\"hello\"\""),"CSV literal escaping")
        let blank = root.appendingPathComponent("bad.mov")
        try Data().write(to:blank)
        do { _ = try await builder.run(blank) { _,_ in }; try check(false,"empty input rejected") }
        catch { try check(((try? Data(contentsOf:blank))?.isEmpty ?? false) && !error.localizedDescription.hasPrefix("FAIL"),"empty input rejected without deletion") }
        let cancelled = Task { try await builder.run(src) { _,_ in } }
        cancelled.cancel()
        do { _ = try await cancelled.value; try check(false,"cancelled import") }
        catch is CancellationError { try check(true,"cancelled import") }
        let fake = UUID(), dir = Repository.media(root,fake)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let keep = dir.appendingPathComponent("unrelated.txt")
        try "keep".write(to:keep,atomically:true,encoding:.utf8)
        do { try store.discard(fake) } catch {}
        try check(fm.fileExists(atPath:keep.path),"foreign files protected in cache cleanup")
        if CommandLine.arguments.contains("--extended") {
            var fast = opts; fast.ocr = false
            let indexer = Indexer(root:root,settings:fast)
            for name in ["无字幕测试.mp4","加噪测试.mp4"] {
                let video = fixture.appendingPathComponent(name)
                let prior = try hash(video)
                let asr = try await indexer.run(video) { _,_ in }
                print("VOICE  \(name)",asr.cues.map { "\(String(format:"%.3f",$0.start))  \($0.text)" })
                let one = try await search.search(films:[asr],keys:nil,phrase:"看日出",scope:.dialogue)
                let two = try await search.search(films:[asr],keys:nil,phrase:"蓝色的雨伞",scope:.dialogue)
                try check(asr.cues.allSatisfy({ $0.origin == .speech }) && one.hits.count == 1 && two.hits.count == 1,"\(name)  two ASR queries")
                try check(abs(one.hits[0].time-4.604)<0.45 && abs(two.hits[0].time-17.307)<0.45,"\(name)  speech timing")
                if name == "无字幕测试.mp4" { try check(one.hits[0].label.contains("我们明天"),"opening syllables retained") }
                try check(try hash(video) == prior,"\(name)  source unchanged")
            }
            let portrait = try await indexer.run(fixture.appendingPathComponent("竖屏测试.mov")) { _,_ in }
            try check(portrait.width==720 && portrait.height==1280 && portrait.shots[0].frames[0].traits.contains("竖屏"),"portrait display rotation and preview")
            let long = try await indexer.run(fixture.appendingPathComponent("闪帧长镜.mp4")) { _,_ in }
            try check(long.shots.count==1 && long.shots[0].frames.count==3,"single-frame flash suppression and long take sampling")
            let colors = try await indexer.run(fixture.appendingPathComponent("纯色切换.mp4")) { _,_ in }
            try check(colors.shots.map(\.start)==[0,1,2],"black, white and color transitions")
            let moving = try await indexer.run(fixture.appendingPathComponent("移动画面.mp4")) { _,_ in }
            print("MOTION",moving.shots.map(\.start))
            try check(moving.shots.map(\.start)==[0,4,8,12,16,20],"continuous pan versus hard cuts")
        }
        try store.discard(movie.revision)
        try check(!fm.fileExists(atPath:Repository.media(root,movie.revision).path) && (try? hash(Resources.demo)) == original,"removing owned index leaves original intact")
    }
}
