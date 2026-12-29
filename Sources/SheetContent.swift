import SwiftUI

struct SheetContent: View {
    @ObservedObject var studio: Studio
    let panel: Panel
    @ViewState private var prefs = Preferences()
    private var title:String { panel == .settings ? "索引设置" : panel == .about ? "使用帮助与许可" : "最近一次导入" }
    var body: some View {
        VStack(alignment:.leading,spacing:17) {
            HStack {
                Text(title).font(.system(size:19,weight:.semibold))
                Spacer()
                ToolButton(name:"xmark",label:"关闭") { studio.panel = nil }
            }
            Rule()
            switch panel {
            case .settings: settings
            case .log: ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    ForEach(Array(studio.log.enumerated()),id:\.offset) { i, line in
                        Text(line).foregroundStyle(i == 0 ? Color.bright : Color.muted).textSelection(.enabled)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                }
            }.frame(minHeight:120,maxHeight:350)
            case .about: help
            }
            Rule()
            HStack {
                if panel == .settings {
                    Button("恢复默认") { prefs = Preferences() }.buttonStyle(.plain).foregroundStyle(Color.muted)
                }
                Spacer()
                if panel == .settings { Button("取消") { studio.panel = nil }.buttonStyle(ActionStyle(compact:true)).keyboardShortcut(.cancelAction) }
                Button(panel == .settings ? "保存设置" : "完成") {
                    if panel == .settings {
                        var next = studio.catalog
                        next.preferences = prefs
                        _ = studio.save(next)
                    }
                    studio.panel = nil
                }.buttonStyle(ActionStyle(primary:true,compact:true)).keyboardShortcut(.defaultAction)
            }
        }.padding(25).frame(width:535).background(Color.side)
            .foregroundStyle(Color.bright).preferredColorScheme(.dark).tint(Color.sea)
            .onAppear { prefs = studio.catalog.preferences }
    }

    private var settings: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("切镜灵敏度").fontWeight(.medium)
                Spacer()
                Picker("",selection:$prefs.sensitivity) {
                    ForEach(Sensitivity.allCases,id:\.self) { level in Text(level.rawValue).tag(level) }
                }.labelsHidden().pickerStyle(.segmented).frame(width:235)
            }
            hint("快速移动被切得太碎时选「保守」。漏掉相似画面的切换时选「灵敏」。")
            setting("密集取样","长镜头约每 1.75 秒取一帧，默认约每 6 秒取一帧。密集模式更慢，也会占用更多空间。",$prefs.detailed)
            setting("识别屏幕文字","读取取样画面中的中英文文字，适合找路牌、标题和硬字幕。",$prefs.ocr)
            setting("读取同名字幕","优先读取视频旁的 SRT 或 VTT 文件。",$prefs.readSubs)
            setting("离线语音识别","没有可用字幕时，分析原片第一条音轨。",$prefs.speech)
            if prefs.readSubs && prefs.speech {
                Toggle("有外挂字幕时也转写语音",isOn:$prefs.forceSpeech).toggleStyle(.checkbox)
            }
            hint("设置只影响之后的导入。已有视频可从「视频来源」的菜单选择「重新分析」。")
        }
    }
    private func setting(_ label:String,_ info:String,_ binding:Binding<Bool>) -> some View {
        HStack(alignment:.top,spacing:20) {
            VStack(alignment:.leading,spacing:4) { Text(label).fontWeight(.medium); hint(info) }
            Spacer(minLength:0)
            Toggle(label,isOn:binding).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
    private func hint(_ label:String) -> some View {
        Text(label).font(.system(size:12)).foregroundStyle(Color.muted).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
    }
    private var help: some View {
        VStack(alignment:.leading,spacing:13) {
            Brand()
            Text("导入与检索").fontWeight(.semibold)
            hint("⌘O 打开视频或文件夹，也能直接拖入。⌘F 搜索。画面支持中文描述，台词和屏幕文字支持片段或多个空格分隔的关键词。")
            hint("⇧⌘I 选择一张参考图，或拖入单张图片。也能从原片预览点「找相似镜头」，在全部视频中检索。参考图不会写入资料库。")
            hint("单击定位预览，双击从命中处播放。焦点离开搜索框后，空格播放或暂停，方向键切换镜头。⌘D 收藏，⌘E 导出当前清单。")
            Text("识别范围").fontWeight(.semibold)
            hint("切镜主要检测硬切。画面和屏幕文字按取样帧检索，相似画面仅供筛选，快速闪过的文字可能遗漏。语音识别的断句、文字和起点可能有误，请回看原片。")
            hint("视频保留在原位置，索引只保存在本机。移除索引会同时移除本片的缩略图、识别结果和收藏。")
            HStack(spacing:9) {
                Button("查看本机索引") { NSWorkspace.shared.open(studio.repository.root) }.buttonStyle(ActionStyle(compact:true))
                Button("查看第三方许可") { NSWorkspace.shared.open(Resources.base.appendingPathComponent("Vendor/Notices")) }
                    .buttonStyle(ActionStyle(compact:true))
            }
            hint("ShotFinder 1.0.0  ·  Chinese-CLIP  ·  ONNX Runtime  ·  sherpa-onnx  ·  Silero VAD")
            hint("SenseVoiceSmall by FunAudioLLM / FunASR, Alibaba Group")
            HStack {
                Link("语音模型来源",destination:URL(string:"https://huggingface.co/FunAudioLLM/SenseVoiceSmall")!)
                Text("·")
                Link("FunASR Model License v1.1",destination:URL(string:"https://github.com/FunAudioLLM/SenseVoice/blob/main/MODEL_LICENSE.md")!)
            }.font(.caption).foregroundStyle(Color.sea)
        }
    }
}
