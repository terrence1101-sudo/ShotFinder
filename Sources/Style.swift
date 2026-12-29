import SwiftUI
import AppKit
import ImageIO

// Explicit property-wrapper spelling also works with the standalone macOS SDK.
typealias ViewState<Value> = SwiftUI.State<Value>

extension Color {
    init(rgb: Int) {
        self.init(.sRGB,red:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,opacity:1)
    }
    static let canvas = Color(rgb:0x101215)
    static let side = Color(rgb:0x171A1F)
    static let tile = Color(rgb:0x1E2229)
    static let field = Color(rgb:0x252931)
    static let rule = Color.white.opacity(0.095)
    static let bright = Color(rgb:0xF3F5F7)
    static let muted = Color(rgb:0xABB2BE)
    static let subtle = Color(rgb:0x959DAA)
    static let sea = Color(rgb:0x77EAC6)
    static let star = Color(rgb:0xFCD57B)
    static let darkText = Color(rgb:0x0A3028)
}
struct ActionStyle: ButtonStyle {
    var primary = false
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        ActionBody(configuration:configuration,primary:primary,compact:compact)
    }
    private struct ActionBody: View {
        let configuration: Configuration
        let primary: Bool
        let compact: Bool
        @Environment(\.isEnabled) var enabled
        @ViewState private var hover = false
        var body: some View {
            configuration.label
                .font(.system(size:compact ? 12 : 13,weight:.semibold))
                .lineLimit(1).padding(.horizontal,compact ? 11 : 14)
                .frame(height:compact ? 30 : 37)
                .foregroundStyle(primary ? Color.darkText : Color.bright)
                .background(primary ? Color.sea : Color.field, in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).fill(.white.opacity(hover && enabled ? 0.085 : 0)))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(primary ? .clear : Color.rule))
                .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
                .contentShape(RoundedRectangle(cornerRadius:8))
                .onHover { hover = $0 }
        }
    }
}

struct ToolButton: View {
    let name: String
    let label: String
    var color: Color = .muted
    var size: CGFloat = 14
    var action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:name).font(.system(size:size,weight:.medium)).foregroundStyle(hover ? .white : color)
                .frame(width:28,height:28).background(hover ? Color.white.opacity(0.09) : .clear,in:RoundedRectangle(cornerRadius:6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label).onHover { hover = $0 }
    }
}
struct Rule: View {
    var vertical = false
    var body: some View { Rectangle().fill(Color.rule).frame(width:vertical ? 1 : nil,height:vertical ? nil : 1) }
}
struct Eyebrow: View {
    let text: String
    init(_ label:String) { text = label }
    var body: some View { Text(text).font(.system(size:11,weight:.semibold)).foregroundStyle(Color.subtle).tracking(0.6) }
}
struct TimePill: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size:11,weight:.medium,design:.monospaced)).foregroundStyle(.white)
            .padding(.horizontal,6).padding(.vertical,3).background(.black.opacity(0.7),in:RoundedRectangle(cornerRadius:5))
    }
}
private final class PosterCache: @unchecked Sendable {
    static let shared = PosterCache()
    private let cache = NSCache<NSURL, NSImage>()
    init() { cache.totalCostLimit = 52*1024*1024; cache.countLimit = 150 }
    func get(_ url: URL) -> NSImage? {
        if let image = cache.object(forKey:url as NSURL) { return image }
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let cg = CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else { return nil }
        let image = NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height))
        cache.setObject(image,forKey:url as NSURL,cost:cg.width*cg.height*4)
        return image
    }
}
struct Poster: View {
    let url: URL
    var fit = false
    @ViewState private var image: NSImage?
    @ViewState private var loaded: URL?
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.52)
                if loaded == url, let image {
                    Image(nsImage:image).resizable().interpolation(.high).aspectRatio(contentMode:fit ? .fit : .fill)
                } else { Image(systemName:"film").foregroundStyle(.quaternary).font(.title2) }
            }.frame(width:proxy.size.width,height:proxy.size.height).clipped()
        }.task(id:url) {
            let requested = url
            let result = await Task.detached(priority:.userInitiated) { PosterCache.shared.get(requested) }.value
            if !Task.isCancelled { image = result; loaded = requested }
        }
    }
}
struct Brand: View {
    var body: some View {
        HStack(spacing:8) {
            Image(nsImage:NSApplication.shared.applicationIconImage).resizable().frame(width:38,height:38)
            VStack(alignment:.leading,spacing:1) {
                Text("镜头找片").font(.system(size:17,weight:.bold)).tracking(0.6)
                Text("SHOTFINDER").font(.system(size:9,weight:.semibold,design:.rounded)).tracking(1.8).foregroundStyle(Color.subtle)
            }
        }.accessibilityElement(children:.combine)
    }
}
struct Pill: View {
    let text: String
    var color: Color = .sea
    var body: some View {
        Text(text).font(.system(size:11,weight:.medium)).lineLimit(1)
            .padding(.horizontal,7).padding(.vertical,3).foregroundStyle(color).background(color.opacity(0.105),in:RoundedRectangle(cornerRadius:5))
    }
}
