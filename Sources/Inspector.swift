import SwiftUI
import AVKit

private struct MoviePlayerPane: View {
    @ObservedObject var playback: Playback
    @ObservedObject var studio: Studio
    let hit: Hit
    var body: some View {
        VStack(spacing:8) {
            if let problem = playback.problem {
                VStack(spacing:12) {
                    Image(systemName:"exclamationmark.triangle").font(.title2).foregroundStyle(Color.star)
                    Text(problem).foregroundStyle(Color.muted).multilineTextAlignment(.center).font(.system(size:12))
                    if !hit.movie.example {
                        HStack {
                            Button("重新定位") { studio.relocate(hit.movie) }.buttonStyle(ActionStyle(compact:true))
                            Button("重新分析") { studio.add([hit.movie.url],rebuild:true) }.buttonStyle(ActionStyle(compact:true))
                        }.disabled(studio.working != nil)
                    }
                }.padding(10).frame(maxWidth:.infinity,minHeight:159).background(Color.canvas,in:RoundedRectangle(cornerRadius:9))
            } else {
                Color.black.aspectRatio(16/9,contentMode:.fit)
                    .overlay { NativePlayer(player:playback.player) }
                    .overlay {
                        if !playback.ready {
                            Poster(url:hit.movie.thumb(hit.frame,root:studio.repository.root),fit:true)
                                .overlay { ProgressView().controlSize(.small) }.allowsHitTesting(false)
                        }
                    }.clipShape(RoundedRectangle(cornerRadius:8))
                HStack(spacing:3) {
                    ToolButton(name:playback.playing ? "pause.fill" : "play.fill",label:playback.playing ? "暂停" : "播放",color:.bright) {
                        playback.toggle(hit)
                    }
                    Text(ClockText.value(playback.current)).monospacedDigit().foregroundStyle(Color.sea)
                    Text("/  \(ClockText.value(hit.movie.duration,fine:false))").foregroundStyle(Color.subtle)
                    Spacer(minLength:1)
                    ToolButton(name:"doc.on.doc",label:"复制当前播放时间码",size:13) {
                        studio.copy(ClockText.value(playback.current),message:"已复制播放时间码")
                    }
                }.font(.system(size:11.5,weight:.medium,design:.monospaced))
            }
        }
    }
}

struct Inspector: View {
    @ObservedObject var studio: Studio
    let hit: Hit
    var movie: Film { hit.movie }
    var starred: Bool { studio.catalog.favorites.contains(hit.key) }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:5) {
                Text("原片预览").font(.system(size:14,weight:.semibold))
                Spacer()
                ToolButton(name:starred ? "star.fill" : "star",label:starred ? "取消收藏" : "收藏镜头",color:starred ? .star : .muted) {
                    studio.toggleFavorite(hit)
                }
                Menu { SourceMenu(studio:studio,movie:movie) } label: {
                    Image(systemName:"ellipsis.circle").foregroundStyle(Color.muted).font(.system(size:16)).frame(width:24,height:25)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("原片菜单")
            }
            MoviePlayerPane(playback:studio.playback,studio:studio,hit:hit)
            VStack(alignment:.leading,spacing:6) {
                Text(movie.name).lineLimit(1).truncationMode(.middle).font(.system(size:14,weight:.semibold))
                    .help(movie.url.path).textSelection(.enabled)
                Text(movie.specs).lineLimit(1).minimumScaleFactor(0.8).font(.system(size:11)).foregroundStyle(Color.muted)
            }
            HStack(spacing:8) {
                Button { studio.copy(hit.copyText) } label: {
                    Label("复制镜头信息",systemImage:"doc.on.doc").frame(maxWidth:.infinity)
                }.buttonStyle(ActionStyle(compact:true)).help("复制片名、命中时间、镜头区间和路径")
                Button { studio.reveal(movie) } label: {
                    Label("访达显示",systemImage:"folder")
                }.buttonStyle(ActionStyle(compact:true))
            }
            Rule()
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(String(format:"镜头 %02d",hit.index+1)).font(.system(size:13,weight:.semibold))
                            Spacer()
                            Text(ClockText.duration(hit.shot.length)).font(.system(size:12)).foregroundStyle(Color.muted)
                        }
                        HStack(spacing:6) {
                            timeButton(hit.shot.start,label:"播放镜头开头")
                            Image(systemName:"arrow.right").font(.system(size:11)).foregroundStyle(Color.subtle).frame(maxWidth:.infinity)
                            timeButton(hit.shot.end,label:"定位镜头结尾",end:true)
                        }
                        if hit.kind != .scene {
                            Button { studio.playback.seek(hit.time,play:true) } label: {
                                HStack {
                                    Image(systemName:"play.circle.fill")
                                    Text("从\(hit.kind.rawValue)处播放")
                                    Spacer()
                                    Text(ClockText.value(hit.time)).monospacedDigit()
                                }.font(.system(size:12,weight:.medium)).foregroundStyle(Color.sea).padding(10)
                                    .background(Color.sea.opacity(0.10),in:RoundedRectangle(cornerRadius:7))
                            }.buttonStyle(.plain)
                        }
                    }
                    if hit.shot.frames.count > 1 { strip }
                    HStack(spacing:5) {
                        ForEach(hit.frame.traits.prefix(2),id:\.self) { Pill(text:$0,color:.muted) }
                        Spacer(minLength:0)
                        Button { studio.similar(hit) } label: {
                            Label("找相似镜头",systemImage:"photo.on.rectangle.angled").font(.system(size:12))
                                .foregroundStyle(Color.sea)
                        }.buttonStyle(.plain).help("在全部视频中查找相似镜头")
                    }
                    Rule()
                    dialogue
                    if hit.shot.frames.contains(where:{!$0.words.isEmpty}) { Rule(); recognizedWords }
                    if !movie.warnings.isEmpty {
                        ForEach(movie.warnings,id:\.self) { Text($0).font(.caption).foregroundStyle(Color.star) }
                    }
                }.padding(.vertical,3).frame(maxWidth:.infinity,alignment:.leading)
            }.id(hit.id)
        }.padding(.horizontal,17).padding(.top,16).padding(.bottom,12).frame(width:338)
            .background(Color.side)
    }
    private func timeButton(_ time:Double,label:String,end:Bool = false) -> some View {
        Button {
            studio.playback.seek(end ? max(hit.shot.start,time-1/max(movie.fps,1)) : time,play:!end)
        } label: {
            Text(ClockText.value(time)).font(.system(size:12,weight:.medium,design:.monospaced))
                .foregroundStyle(Color.bright).frame(width:130,height:30).background(Color.field,in:RoundedRectangle(cornerRadius:6))
        }.buttonStyle(.plain).help(label)
    }
    private var strip: some View {
        VStack(alignment:.leading,spacing:6) {
            Eyebrow("镜头内取样")
            ScrollView(.horizontal) {
                LazyHStack(spacing:6) {
                    ForEach(hit.shot.frames,id:\.index) { f in
                        Button { studio.playback.seek(f.time,play:true) } label: {
                            Poster(url:movie.thumb(f,root:studio.repository.root),fit:movie.height > movie.width)
                                .frame(width:96,height:55).clipShape(RoundedRectangle(cornerRadius:6))
                                .overlay(alignment:.bottomTrailing) { TimePill(text:ClockText.value(f.time,fine:false)).padding(2) }
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(height:65)
        }
    }
    private var dialogue: some View {
        let cues = movie.lines(hit.index)
        return VStack(alignment:.leading,spacing:9) {
            HStack { Eyebrow("本镜台词"); Spacer(); Text(movie.audioReport).font(.caption).foregroundStyle(Color.subtle) }
            if cues.isEmpty { Text("本镜头没有已识别的台词").font(.system(size:12)).foregroundStyle(Color.subtle) }
            ForEach(cues) { cue in
                let active = cue.id == hit.cue?.id
                Button { studio.playback.seek(cue.start,play:true) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        HStack(spacing:6) {
                            Image(systemName:"play.fill").font(.system(size:9))
                            Text(ClockText.value(cue.start)).font(.system(size:11,design:.monospaced))
                            Spacer()
                            Text(cue.origin.rawValue).font(.system(size:11))
                        }.foregroundStyle(Color.sea)
                        Text(cue.text).font(.system(size:13)).foregroundStyle(Color.bright).lineSpacing(3).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                    }.padding(11).frame(maxWidth:.infinity,alignment:.leading)
                        .background(active ? Color.sea.opacity(0.105) : Color.tile,in:RoundedRectangle(cornerRadius:8))
                }.buttonStyle(.plain).help("从这句话播放").contextMenu {
                    Button("复制台词") { studio.copy(cue.text,message:"已复制台词") }
                    Button("复制台词时间码") { studio.copy(ClockText.value(cue.start),message:"已复制台词时间码") }
                }
            }
        }
    }
    private var recognizedWords: some View {
        VStack(alignment:.leading,spacing:9) {
            Eyebrow("屏幕文字")
            ForEach(hit.shot.frames.filter { !$0.words.isEmpty },id:\.index) { frame in
                Button { studio.playback.seek(frame.time,play:false) } label: {
                    HStack(alignment:.top,spacing:8) {
                        Image(systemName:"text.viewfinder").foregroundStyle(Color.sea)
                        Text(frame.words).font(.system(size:12)).multilineTextAlignment(.leading).lineLimit(8)
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).contextMenu {
                    Button("复制屏幕文字") { studio.copy(frame.words,message:"已复制屏幕文字") }
                }
            }
        }
    }
}
