import SwiftUI
import AppKit

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}

@main
struct ShotFinderApp: App {
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) private var delegate
    @StateObject private var studio = Studio()
    var body: some Scene {
        Window("镜头找片",id:"main") {
            Home(studio:studio)
        }.windowStyle(.hiddenTitleBar)
        .defaultSize(width:1320,height:820)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing:.newItem) {
                Button("导入视频或文件夹…") { studio.choose() }.keyboardShortcut("o")
                    .disabled(studio.working != nil || studio.unavailable)
                Button("导出镜头清单…") { studio.exportResults() }.keyboardShortcut("e")
                    .disabled(studio.output.hits.isEmpty || studio.busy)
            }
            CommandGroup(replacing:.appSettings) {
                Button("索引设置…") { studio.panel = .settings }.keyboardShortcut(",")
            }
            CommandMenu("镜头") {
                Button("搜索") { studio.focusSignal += 1 }.keyboardShortcut("f").disabled(studio.films.isEmpty)
                Button("以图找片…") { studio.chooseImage() }.keyboardShortcut("i",modifiers:[.command,.shift])
                    .disabled(studio.films.isEmpty || studio.readingImage)
                Button("收藏或取消收藏") { if let hit = studio.selected { studio.toggleFavorite(hit) } }
                    .keyboardShortcut("d").disabled(studio.selected == nil)
                Button("从定位点播放") { if let hit = studio.selected { studio.select(hit,play:true) } }
                    .keyboardShortcut(.return,modifiers:.command).disabled(studio.selected == nil)
                Button("复制镜头信息") { if let hit = studio.selected { studio.copy(hit.copyText) } }
                    .keyboardShortcut("c",modifiers:[.command,.shift]).disabled(studio.selected == nil)
                Button("在访达中显示") { if let hit = studio.selected { studio.reveal(hit.movie) } }
                    .keyboardShortcut("r",modifiers:[.command,.shift]).disabled(studio.selected == nil)
                Divider()
                Button("全部镜头") { studio.visit(.all) }.keyboardShortcut("1")
                Button("我的收藏") { studio.visit(.starred) }.keyboardShortcut("2")
                Button("显示或隐藏预览") { studio.showInspector.toggle() }.keyboardShortcut("i",modifiers:[.command,.option])
            }
            CommandGroup(replacing:.help) {
                Button("镜头找片使用帮助") { studio.panel = .about }
                Button("试用示例片") { studio.tryDemo() }.disabled(studio.working != nil)
            }
        }
    }
}
