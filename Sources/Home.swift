import SwiftUI
import UniformTypeIdentifiers

struct Home: View {
    @ObservedObject var studio: Studio
    @FocusState private var focus: Bool
    @ViewState private var over = false
    var body: some View {
        HStack(spacing:0) {
            Sidebar(studio:studio)
            Rule(vertical:true)
            VStack(spacing:0) {
                top
                Rule()
                if let progress = studio.working { ImportBanner(progress:progress,cancel:studio.cancel); Rule() }
                if studio.loading {
                    ProgressView("读取本机资料库…").frame(maxWidth:.infinity,maxHeight:.infinity)
                } else if studio.unavailable {
                    ContentUnavailableView("无法打开资料库",systemImage:"externaldrive.badge.exclamationmark",description:Text("索引写入已暂停。请检查应用支持目录。"))
                } else if studio.films.isEmpty {
                    Welcome(studio:studio)
                } else {
                    HStack(spacing:0) {
                        results
                        if let hit = studio.selected, studio.showInspector {
                            Rule(vertical:true)
                            Inspector(studio:studio,hit:hit)
                        }
                    }
                }
            }
        }.frame(minWidth:1090,minHeight:690).background(Color.canvas)
            .preferredColorScheme(.dark).tint(Color.sea).foregroundStyle(Color.bright)
            .ignoresSafeArea(.container,edges:.top)
            .overlay(alignment:.bottom) { toast }
            .overlay { if over { dropTarget } }
            .dropDestination(for:URL.self) { urls,_ in
                let locals = urls.filter(\.isFileURL)
                if locals.count == 1, let first = locals.first, UTType(filenameExtension:first.pathExtension)?.conforms(to:.image) == true {
                    studio.matchImage(first); return true
                }
                if !locals.isEmpty { studio.add(locals); return true }
                return false
            } isTargeted: { over = $0 }
            .sheet(item:$studio.panel) { panel in SheetContent(studio:studio,panel:panel) }
            .alert("操作未完成",isPresented:Binding(get:{studio.failure != nil},set:{if !$0 { studio.failure = nil }})) {
                Button("知道了",role:.cancel) {}
            } message: { Text(studio.failure ?? "") }
            .confirmationDialog("移除这份索引？",isPresented:Binding(get:{studio.removing != nil},set:{if !$0 {studio.removing = nil}}),
                                titleVisibility:.visible,presenting:studio.removing) { film in
                Button("移除索引",role:.destructive) { studio.remove(film) }
                Button("取消",role:.cancel) {}
            } message: { film in Text("仅移除「\(film.name)」的缩略图、识别结果和星标。原片与字幕文件会保留。") }
            .onChange(of:studio.focusSignal) { _,_ in
                if studio.reference != nil { studio.visit(studio.shelf) }
                focus = true
            }
            .onAppear { studio.start() }
            .onOpenURL { url in if url.isFileURL {studio.add([url])} }
            .onKeyPress(.space) {
                guard !focus, let selected = studio.selected else { return .ignored }
                studio.playback.toggle(selected); return .handled
            }
            .onKeyPress(.leftArrow) { if focus { return .ignored }; studio.step(-1); return .handled }
            .onKeyPress(.rightArrow) { if focus { return .ignored }; studio.step(1); return .handled }
    }

    private var top: some View {
        HStack(spacing:15) {
            if studio.films.isEmpty {
                HStack(spacing:8) {
                    Image(systemName:"film.stack").foregroundStyle(Color.sea)
                    Text("本地视频资料库").font(.system(size:15,weight:.semibold))
                }
                Spacer()
            } else {
                HStack(spacing:10) {
                    Image(systemName:"magnifyingglass").font(.system(size:15,weight:.medium)).foregroundStyle(focus ? .sea : Color.muted)
                    if let image = studio.reference {
                        Text("以图找片").foregroundStyle(Color.sea).fixedSize()
                        Text(image.label).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength:0)
                    } else {
                        TextField("",text:$studio.phrase,prompt:Text(studio.scope.prompt).foregroundStyle(Color.subtle))
                            .textFieldStyle(.plain).font(.system(size:14)).focused($focus)
                            .onSubmit { focus = false; studio.refresh(reset:true) }
                            .onExitCommand { if studio.phrase.isEmpty { focus = false } else { studio.phrase = "" } }
                    }
                    if studio.busy || studio.readingImage { ProgressView().controlSize(.small) }
                    if !studio.phrase.isEmpty || studio.reference != nil {
                        ToolButton(name:"xmark.circle.fill",label:"清空搜索") {
                            if studio.reference != nil { studio.visit(.all) } else { studio.phrase = "" }
                            focus = true
                        }
                    } else { Text("⌘ F").font(.system(size:11,weight:.medium)).foregroundStyle(Color.subtle).fixedSize() }
                    ToolButton(name:"photo.badge.magnifyingglass",label:"以图找片，选择一张截图  ⇧⌘I",color:.sea,size:17) {
                        studio.chooseImage()
                    }.disabled(studio.readingImage)
                }.padding(.leading,13).padding(.trailing,10).frame(height:39)
                    .background(Color.tile,in:RoundedRectangle(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(focus ? Color.sea.opacity(0.78) : Color.rule))
                    .onTapGesture { focus = true }
            }
            if !studio.films.isEmpty {
                Button { studio.exportResults() } label: { Label("导出清单",systemImage:"square.and.arrow.up") }
                    .buttonStyle(ActionStyle()).disabled(studio.output.hits.isEmpty || studio.busy).help("将当前列表导出为 CSV")
            }
            Button { studio.choose() } label: {
                Label("导入视频",systemImage:"plus")
            }.buttonStyle(ActionStyle(primary:true)).disabled(studio.working != nil || studio.unavailable)
                .help("导入视频或文件夹  ⌘O")
            if !studio.films.isEmpty {
                ToolButton(name:"sidebar.right",label:studio.showInspector ? "收起预览" : "显示预览",
                           color:studio.showInspector ? .sea : .muted,size:17) { studio.showInspector.toggle() }
            }
        }.padding(.horizontal,24).frame(height:76).background(Color.canvas)
    }
    private var results: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.firstTextBaseline,spacing:9) {
                Text(studio.searching ? "搜索结果" : studio.currentTitle).font(.system(size:21,weight:.semibold))
                    .lineLimit(1).truncationMode(.middle)
                Text("\(studio.output.hits.count) " + (studio.scope == .all && !studio.searching ? "个镜头" : "条"))
                    .font(.system(size:12)).monospacedDigit().foregroundStyle(Color.subtle)
                Spacer(minLength:0)
                Menu {
                    Picker("排序方式",selection:$studio.order) {
                        ForEach(Order.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.inline)
                } label: {
                    HStack(spacing:6) { Image(systemName:"arrow.up.arrow.down"); Text(studio.order.rawValue) }
                        .font(.system(size:12)).foregroundStyle(Color.muted)
                }.menuStyle(.borderlessButton).fixedSize()
            }.padding(.top,22).padding(.bottom,15)
            HStack(spacing:5) {
                ForEach(Scope.allCases) { type in
                    let active = studio.scope == type
                    Button {
                        if studio.reference != nil && type != .image { studio.visit(.all,kind:type) }
                        else { studio.scope = type }
                    } label: {
                        HStack(spacing:5) {
                            Image(systemName:type.icon)
                            Text(type.rawValue).fontWeight(.medium)
                        }.font(.system(size:12)).lineLimit(1).foregroundStyle(active ? Color.sea : .muted)
                            .padding(.horizontal,11).frame(height:31)
                            .background(active ? Color.sea.opacity(0.13) : .clear,in:RoundedRectangle(cornerRadius:7))
                            .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(active ? Color.sea.opacity(0.24) : .clear))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
                }
                Spacer(minLength:0)
            }.padding(.bottom,16)
            if let note = studio.output.warning {
                Text(note).foregroundStyle(Color.star).font(.caption).padding(.bottom,10)
            }
            if studio.output.hits.isEmpty {
                if studio.busy { ProgressView("本机检索中…").frame(maxWidth:.infinity,maxHeight:.infinity) }
                else { EmptyResults(studio:studio) }
            } else {
                GridResults(studio:studio).padding(.bottom,15)
                    .opacity(studio.busy ? 0.63 : 1).allowsHitTesting(!studio.busy)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).padding(.horizontal,22)
    }
    @ViewBuilder private var toast: some View {
        if let note = studio.notice {
            Text(note).font(.system(size:13,weight:.medium)).foregroundStyle(.white).padding(.horizontal,17).padding(.vertical,11)
                .background(Color(rgb:0x313A42),in:Capsule()).overlay(Capsule().strokeBorder(Color.rule))
                .shadow(color:.black.opacity(0.2),radius:8,y:4).padding(.bottom,22).allowsHitTesting(false)
        }
    }
    private var dropTarget: some View {
        RoundedRectangle(cornerRadius:17).fill(Color.canvas.opacity(0.94))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(Color.sea,style:StrokeStyle(lineWidth:2,dash:[7,5])))
            .overlay {
                VStack(spacing:14) {
                    Image(systemName:"square.and.arrow.down").font(.system(size:38)).foregroundStyle(Color.sea)
                    Text("松开以导入视频或文件夹").font(.title2.weight(.medium))
                    Text(studio.films.isEmpty ? "只在本机建立索引，保留原片" : "拖入单张图片可在全部视频中查找相似画面").foregroundStyle(Color.muted)
                }
            }.padding(14).allowsHitTesting(false)
    }
}
