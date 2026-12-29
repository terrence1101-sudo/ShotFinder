import SwiftUI
import AVKit

@MainActor
final class Playback: ObservableObject {
    let player = AVPlayer()
    @Published var problem: String?
    @Published var ready = false
    @Published var playing = false
    @Published var current = 0.0
    private var movieID: UUID?
    private var observer: Any?
    private var state: NSKeyValueObservation?
    private var status: NSKeyValueObservation?
    private var ticket = 0
    init() {
        player.actionAtItemEnd = .pause
        state = player.observe(\.timeControlStatus,options:[.new]) { [weak self] player,_ in
            Task { @MainActor in self?.playing = player.timeControlStatus == .playing }
        }
        observer = player.addPeriodicTimeObserver(forInterval:CMTime(value:1,timescale:10),queue:.main) { [weak self] t in
            if t.seconds.isFinite { Task { @MainActor in self?.current = t.seconds } }
        }
    }
    deinit { if let observer { player.removeTimeObserver(observer) } }
    func clear() {
        ticket += 1
        player.pause()
        status = nil
        player.replaceCurrentItem(with:nil)
        movieID = nil
        problem = nil
        ready = false
        current = 0
    }
    func select(_ hit: Hit, play: Bool = false) {
        let movie = hit.movie
        if movieID != movie.revision || player.currentItem == nil || player.currentItem?.asset as? AVURLAsset == nil {
            clear()
            guard let values = try? movie.url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey]),
                  let size = values.fileSize, let modified = values.contentModificationDate else {
                problem = "找不到原片，请接回硬盘或重新定位。"; return
            }
            if Int64(size) != movie.stamp.bytes || (!movie.example && abs(modified.timeIntervalSince(movie.stamp.modified)) > 0.01) {
                problem = "原片已变化，请重新分析后播放。"; return
            }
            movieID = movie.revision
            let item = AVPlayerItem(asset:SourceFiles.asset(movie.url))
            status = item.observe(\.status,options:[.new]) { [weak self] item,_ in
                Task { @MainActor in
                    guard let self, self.player.currentItem === item else { return }
                    self.ready = item.status == .readyToPlay
                    if item.status == .failed { self.problem = "无法播放原片，请检查格式和文件位置。" }
                }
            }
            player.replaceCurrentItem(with:item)
        }
        seek(hit.time, play:play)
    }
    func seek(_ seconds: Double, play: Bool) {
        guard player.currentItem != nil else { return }
        player.pause()
        ticket += 1
        let id = ticket
        current = max(0,seconds)
        player.seek(to:CMTime(seconds:current,preferredTimescale:60000),toleranceBefore:.zero,toleranceAfter:.zero) { [weak self] finished in
            Task { @MainActor in
                guard let self, self.ticket == id, finished else { return }
                if play { self.player.play() }
            }
        }
    }
    func toggle(_ hit: Hit) {
        if player.timeControlStatus != .paused { player.pause() }
        else if current >= hit.movie.duration-0.05 || player.currentItem == nil { select(hit,play:true) }
        else { player.play() }
    }
}
struct NativePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.showsSharingServiceButton = false
        view.allowsPictureInPicturePlayback = true
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

enum ListExport {
    static func table(_ hits: [Hit]) -> String {
        func cell(_ raw: String) -> String {
            var text = raw
            if let c = text.trimmingCharacters(in:.whitespacesAndNewlines).first, "=+-@＝＋－＠".contains(c) {
                text = "'" + text
            }
            return "\"" + text.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }
        var result = "\u{feff}原片,镜号,镜头起点,镜头终点,定位时间,匹配来源,内容,完整路径\r\n"
        for h in hits {
            result += [h.movie.name,String(h.index+1),ClockText.value(h.shot.start),ClockText.value(h.shot.end),
                       ClockText.value(h.time),h.kind.rawValue,h.label,h.movie.url.path].map(cell).joined(separator:",")+"\r\n"
        }
        return result
    }
}
