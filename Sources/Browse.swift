import SwiftUI

struct Welcome: View {
    @ObservedObject var studio: Studio
    var body: some View {
        VStack(spacing:0) {
            Spacer(minLength:8)
            HStack(spacing:10) {
                ForEach([0,1,2,3,4],id:\.self) { index in
                    Poster(url:Resources.base.appendingPathComponent("Assets/Covers/\(index).jpg"))
                        .overlay(alignment:.bottomLeading) {
                            TimePill(text:ClockText.value(Double(index*4),fine:false)).padding(8)
                        }
                        .frame(height:(index == 2 ? 163 : (index == 1 || index == 3 ? 141 : 119)))
                        .clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Color.white.opacity(0.12)))
                        .shadow(color:.black.opacity(0.25),radius:12,y:9)
                }
            }.frame(maxWidth:835).accessibilityHidden(true)
            Text("从一句话，找到一个镜头").font(.system(size:29,weight:.semibold)).tracking(0.2).padding(.top,34)
            Text("拖入视频或文件夹，自动切镜并生成缩略图。").font(.system(size:14)).foregroundStyle(Color.muted).padding(.top,11)
            HStack(spacing:12) {
                Button { studio.choose() } label: { Label("选择视频或文件夹",systemImage:"folder.badge.plus") }
                    .buttonStyle(ActionStyle(primary:true))
                Button { studio.tryDemo() } label: { Label("试用示例片",systemImage:"play.rectangle") }
                    .buttonStyle(ActionStyle())
            }.padding(.top,23).disabled(studio.working != nil || studio.unavailable)
            HStack(spacing:9) {
                Text("试搜").font(.system(size:12)).foregroundStyle(Color.subtle)
                example("水里的海龟",.image)
                example("等我回家",.dialogue)
                example("GOLDEN GATE",.text)
            }.padding(.top,27).disabled(studio.working != nil || studio.unavailable)
            Spacer(minLength:12)
            Text("支持 Mac 可解码的 MP4、MOV 等视频   ·   同名 SRT / VTT 字幕   ·   原片保持不变")
                .font(.system(size:12)).foregroundStyle(Color.subtle).padding(.bottom,25)
        }.padding(.horizontal,38).frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(RadialGradient(colors:[Color.sea.opacity(0.045),.clear],center:UnitPoint(x:0.5,y:0.3),startRadius:10,endRadius:410))
    }
    func example(_ name:String,_ type:Scope) -> some View {
        Button { studio.tryDemo(name,scope:type) } label: {
            HStack(spacing:5) {
                Image(systemName:type.icon).foregroundStyle(Color.sea)
                Text(name)
            }.font(.system(size:12)).foregroundStyle(Color.muted).padding(.horizontal,11).padding(.vertical,6)
                .background(Color.white.opacity(0.05),in:Capsule())
                .overlay(Capsule().strokeBorder(Color.rule))
        }.buttonStyle(.plain).help("用示例片搜索\(type.rawValue)")
    }
}
struct EmptyResults: View {
    @ObservedObject var studio: Studio
    var body: some View {
        let star = studio.shelf == .starred && studio.catalog.favorites.isEmpty
        VStack(spacing:14) {
            Image(systemName:star ? "star" : "magnifyingglass").font(.system(size:32,weight:.light)).foregroundStyle(Color.sea)
            Text(star ? "还没有收藏的镜头" : "没有找到匹配项").font(.system(size:18,weight:.semibold))
            Text(star ? "点缩略图上的星标，把镜头留在这里。" :
                    (studio.scope == .dialogue ? "试试更短的原话，或检查这段视频的字幕和语音索引。" : "换个关键词，或切换到其他搜索范围。"))
                .font(.system(size:13)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
            HStack {
                Button(star ? "浏览全部镜头" : "清除筛选") { studio.visit(star ? .all : studio.shelf) }.buttonStyle(ActionStyle())
                if studio.output.weaker > 0 {
                    Button("查看更多相似画面") { studio.refresh(reset:true,includeWeak:true) }.buttonStyle(ActionStyle(primary:true))
                }
            }.padding(.top,4)
        }.padding(28).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
struct ShotCard: View {
    let hit: Hit
    let root: URL
    let chosen: Bool
    let starred: Bool
    let choose: (Bool) -> Void
    let bookmark: () -> Void
    let locate: () -> Void
    let copy: () -> Void
    @ViewState private var hover = false
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Color.clear.aspectRatio(16/9,contentMode:.fit)
                .overlay { Poster(url:hit.movie.thumb(hit.frame,root:root),fit:hit.movie.height > hit.movie.width) }
                .overlay(alignment:.bottom) {
                    HStack {
                        TimePill(text:ClockText.value(hit.time,fine:false))
                        Spacer()
                        Text(ClockText.duration(hit.shot.length)).font(.system(size:11,weight:.medium)).shadow(radius:3)
                    }.padding(9).padding(.top,12).background(LinearGradient(colors:[.clear,.black.opacity(0.77)],startPoint:.top,endPoint:.bottom))
                }
                .overlay(alignment:.topLeading) {
                    if hit.kind != .scene {
                        Text(hit.kind.rawValue).font(.system(size:10,weight:.medium)).padding(.horizontal,7).padding(.vertical,4)
                            .foregroundStyle(hit.kind == .image ? .white : Color.sea).background(.black.opacity(0.75),in:RoundedRectangle(cornerRadius:5)).padding(9)
                    }
                }
                .overlay {
                    if hover {
                        Button { choose(true) } label: {
                            Image(systemName:"play.fill").font(.system(size:17,weight:.semibold)).padding(.leading,2).frame(width:39,height:39)
                                .background(.black.opacity(0.68),in:Circle()).overlay(Circle().strokeBorder(.white.opacity(0.3)))
                        }.buttonStyle(.plain).accessibilityLabel("从定位点播放")
                    }
                }
                .overlay(alignment:.topTrailing) {
                    Button(action:bookmark) {
                        Image(systemName:starred ? "star.fill" : "star").font(.system(size:13,weight:.semibold))
                            .foregroundStyle(starred ? Color.star : .white).frame(width:27,height:27)
                            .background(.black.opacity(starred || hover ? 0.7 : 0.42),in:Circle())
                    }.buttonStyle(.plain).help(starred ? "取消收藏" : "收藏镜头").accessibilityLabel(starred ? "取消收藏" : "收藏镜头")
                    .padding(7)
                }
            VStack(alignment:.leading,spacing:6) {
                Text(hit.heading).font(.system(size:13,weight:.medium)).lineLimit(1).truncationMode(.tail)
                HStack(spacing:6) {
                    Text(String(format:"镜头 %02d",hit.index+1)).monospacedDigit().foregroundStyle(chosen ? Color.sea : Color.muted)
                    Text("·")
                    Text(hit.movie.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength:0)
                }.font(.system(size:11)).foregroundStyle(Color.subtle)
            }.padding(.horizontal,11).frame(height:59)
        }.background(chosen ? Color(rgb:0x1D3533) : Color.tile)
            .clipShape(RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(chosen ? Color.sea : .white.opacity(hover ? 0.37 : 0.08),lineWidth:chosen ? 1.8 : 1))
            .contentShape(RoundedRectangle(cornerRadius:10))
            .onHover { hover = $0 }
            .onTapGesture(count:2) { choose(true) }
            .onTapGesture { choose(false) }
            .accessibilityElement(children:.contain)
            .accessibilityLabel("镜头 \(hit.index+1)，\(hit.heading)，定位 \(ClockText.value(hit.time))")
            .accessibilityAction { choose(false) }
            .contextMenu {
                Button("从这里播放",systemImage:"play.fill") { choose(true) }
                Button(starred ? "取消收藏" : "收藏镜头",systemImage:starred ? "star.slash" : "star",action:bookmark)
                Button("复制镜头信息",systemImage:"doc.on.doc",action:copy)
                Button("在访达中显示",systemImage:"folder",action:locate)
            }
    }
}
struct GridResults: View {
    @ObservedObject var studio: Studio
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:198,maximum:388),spacing:15,alignment:.top)],spacing:17) {
                    ForEach(studio.output.hits) { hit in
                        ShotCard(hit:hit,root:studio.repository.root,chosen:studio.selected?.id == hit.id,
                                 starred:studio.catalog.favorites.contains(hit.key),
                                 choose:{ studio.select(hit,play:$0) },bookmark:{ studio.toggleFavorite(hit) },
                                 locate:{ studio.reveal(hit.movie) },copy:{ studio.copy(hit.copyText) })
                            .id(hit.id)
                    }
                }
                if studio.output.weaker > 0 {
                    Button("查看更多相似画面  ·  \(studio.output.weaker)") { studio.refresh(reset:true,includeWeak:true) }
                        .buttonStyle(ActionStyle(compact:true)).padding(.vertical,14)
                }
                if studio.showWeak {
                    Text("已包含相似度较低的候选画面").font(.caption).foregroundStyle(Color.subtle).padding(.vertical,10)
                }
            }.onChange(of:studio.selected?.id) { _,id in if let id { proxy.scrollTo(id) } }
        }
    }
}
