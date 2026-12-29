import SwiftUI

struct SourceMenu: View {
    @ObservedObject var studio: Studio
    let movie: Film
    var body: some View {
        Button("在访达中显示",systemImage:"folder") { studio.reveal(movie) }
        if !movie.example {
            Button("重新定位原片…",systemImage:"link") { studio.relocate(movie) }.disabled(studio.working != nil)
        }
        Button("重新分析",systemImage:"arrow.triangle.2.circlepath") { studio.add([movie.url],rebuild:true) }
            .disabled(studio.working != nil)
        Divider()
        Button("移除索引…",systemImage:"trash",role:.destructive) { studio.removing = movie }
            .disabled(studio.working != nil)
    }
}

private struct LibraryItem: View {
    let label: String
    let icon: String
    let count: Int
    let active: Bool
    let action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action:action) {
            HStack(spacing:10) {
                Image(systemName:icon).font(.system(size:14)).frame(width:18)
                Text(label).font(.system(size:13,weight:.medium))
                Spacer()
                Text("\(count)").font(.system(size:12,design:.rounded)).monospacedDigit()
                    .foregroundStyle(active ? .sea : Color.subtle)
            }.foregroundStyle(active ? .sea : Color.bright)
                .padding(.horizontal,11).frame(height:37)
                .background(active ? Color.sea.opacity(0.12) : hover ? Color.rule : .clear,in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

private struct SourceRow: View {
    @ObservedObject var studio: Studio
    let movie: Film
    @ViewState private var hover = false
    var active: Bool { studio.shelf == .source(movie.id) }
    var body: some View {
        HStack(spacing:9) {
            Button { studio.visit(.source(movie.id)) } label: {
                HStack(spacing:9) {
                    if let frame = movie.shots.first?.frames.first {
                        Poster(url:movie.thumb(frame,root:studio.repository.root)).frame(width:43,height:31).clipShape(RoundedRectangle(cornerRadius:5))
                    }
                    VStack(alignment:.leading,spacing:3) {
                        Text(movie.example ? "旅行示例片" : movie.name).font(.system(size:12,weight:.medium)).lineLimit(1)
                            .truncationMode(.middle).foregroundStyle(active ? Color.sea : Color.bright)
                        Text("\(movie.shots.count) 镜 · \(ClockText.value(movie.duration,fine:false))")
                            .font(.system(size:11)).foregroundStyle(Color.subtle).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(movie.name)
            Menu { SourceMenu(studio:studio,movie:movie) } label: {
                Image(systemName:"ellipsis").frame(width:16,height:24).foregroundStyle(Color.muted)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("原片操作").accessibilityLabel("原片操作")
        }.padding(.horizontal,9).frame(height:49)
            .background(active ? Color.sea.opacity(0.10) : hover ? Color.white.opacity(0.055) : .clear,in:RoundedRectangle(cornerRadius:8))
            .onHover { hover = $0 }
            .contextMenu { SourceMenu(studio:studio,movie:movie) }
    }
}

struct Sidebar: View {
    @ObservedObject var studio: Studio
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Brand().padding(.leading,16).padding(.top,41).padding(.bottom,23)
            VStack(spacing:4) {
                LibraryItem(label:"全部镜头",icon:"rectangle.grid.2x2",count:studio.total,active:studio.shelf == .all) { studio.visit(.all) }
                LibraryItem(label:"我的收藏",icon:"star",count:studio.catalog.favorites.count,active:studio.shelf == .starred) { studio.visit(.starred) }
            }.padding(.horizontal,12)
            Rule().padding(.horizontal,20).padding(.top,19).padding(.bottom,11)
            HStack {
                Eyebrow("视频来源")
                if !studio.films.isEmpty { Text("\(studio.films.count)").font(.caption).foregroundStyle(Color.subtle) }
                Spacer()
                ToolButton(name:"plus",label:"导入视频或文件夹") { studio.choose() }.disabled(studio.working != nil || studio.unavailable)
            }.padding(.leading,21).padding(.trailing,14).padding(.bottom,5)
            if studio.films.isEmpty {
                Text("还没有导入视频").font(.system(size:12)).foregroundStyle(Color.subtle).padding(.leading,22).padding(.top,7)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing:3) {
                        ForEach(studio.films) { movie in SourceRow(studio:studio,movie:movie) }
                    }.padding(.horizontal,11)
                }
            }
            VStack(alignment:.leading,spacing:3) {
                if !studio.log.isEmpty {
                    sidebarTool("导入记录","list.bullet.rectangle") { studio.panel = .log }
                }
                if !studio.films.isEmpty && !studio.films.contains(where:\.example) {
                    sidebarTool("试用示例","play.rectangle") { studio.tryDemo() }.disabled(studio.working != nil)
                }
                sidebarTool("索引设置","slider.horizontal.3") { studio.panel = .settings }
                Rule().padding(.vertical,9).padding(.horizontal,7)
                HStack(spacing:7) {
                    Image(systemName:"lock.shield").foregroundStyle(Color.sea)
                    Text("本机离线处理").font(.system(size:12)).foregroundStyle(Color.muted)
                    Spacer()
                    ToolButton(name:"questionmark.circle",label:"帮助与许可") { studio.panel = .about }
                }.padding(.leading,9)
            }.padding(.horizontal,12).padding(.vertical,13)
        }.frame(width:208).background(Color.side)
    }
    private func sidebarTool(_ text:String,_ icon:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:11) {
                Image(systemName:icon).font(.system(size:13)).frame(width:17)
                Text(text).font(.system(size:13))
                Spacer()
            }.foregroundStyle(Color.muted).frame(height:30).padding(.horizontal,10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct ImportBanner: View {
    let progress: ImportState
    let cancel: () -> Void
    var body: some View {
        HStack(spacing:14) {
            Image(systemName:"waveform.and.magnifyingglass").font(.system(size:20)).foregroundStyle(Color.sea)
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing:10) {
                    if progress.total > 1 { Text("\(progress.count)/\(progress.total)").foregroundStyle(Color.sea) }
                    Text(progress.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength:12)
                    Text(progress.cancelling ? "正在停止…" : progress.step).foregroundStyle(Color.muted)
                    Text("\(Int(progress.percent*100))%").monospacedDigit().frame(width:39,alignment:.trailing)
                }.font(.system(size:12,weight:.medium))
                ProgressView(value:progress.percent).progressViewStyle(.linear).tint(.sea)
            }
            ToolButton(name:"xmark.circle",label:"停止导入，保留已完成项目",action:cancel).disabled(progress.cancelling)
        }.padding(.horizontal,24).padding(.vertical,13).background(Color.tile)
    }
}
