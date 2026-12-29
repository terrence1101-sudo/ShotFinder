import Foundation
import Accelerate
import CoreGraphics
import Vision
import ImageIO
import UniformTypeIdentifiers

enum Language {
    static func simplified(_ value: String) -> String {
        value.folding(options: [.widthInsensitive,.caseInsensitive,.diacriticInsensitive], locale: Locale(identifier: "zh_CN"))
            .applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? value.lowercased()
    }
    static func compact(_ value: String) -> String {
        simplified(value).filter { $0.isLetter || $0.isNumber }
    }
}

final class CNEncoder {
    private let model: OpaquePointer
    private var vocab: [String: Int64] = [:]
    init(text: Bool) throws {
        let path = Resources.models.appendingPathComponent(text ? "cn_clip_text.onnx" : "cn_clip_vision.onnx")
        guard let p = sf_open(path.path, text ? 3 : 5) else {
            throw FinderIssue("无法载入本地画面模型。\(String(cString: sf_error()))")
        }
        model = p
        if text {
            let contents = try String(contentsOf: Resources.models.appendingPathComponent("vocab.txt"), encoding: .utf8)
            let rows = contents.components(separatedBy: "\n")
            for (i, word) in rows.enumerated() { vocab[word.trimmingCharacters(in: .newlines)] = Int64(i) }
            guard vocab["[CLS]"] == 101, vocab["[SEP]"] == 102 else { throw FinderIssue("词表损坏，请重新安装软件。") }
        }
    }
    deinit { sf_close(model) }
    private func tokenize(_ string: String) -> [Int64] {
        var result: [Int64] = [101]
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            let chars = Array(word.prefix(100))
            var pieces = [Int64](), i = 0
            while i < chars.count {
                var end = chars.count
                var token: Int64?
                while end > i {
                    let sub = (i == 0 ? "" : "##") + String(chars[i..<end])
                    if let id = vocab[sub] { token = id; break }
                    end -= 1
                }
                guard let id = token else { pieces = [100]; break }
                pieces.append(id)
                i = end
            }
            result.append(contentsOf: pieces)
            word.removeAll(keepingCapacity: true)
        }
        for c in Language.simplified(String(string.prefix(240))) {
            if result.count >= 51 { break }
            if c.isASCII && (c.isLetter || c.isNumber) { word.append(c) }
            else {
                flush()
                if !c.isWhitespace { result.append(vocab[String(c)] ?? 100) }
            }
        }
        flush()
        return Array(result.prefix(51)) + [102]
    }
    func embed(text: String) throws -> [Float] {
        let ids = tokenize(text)
        var output = [Float](repeating: 0, count: 512)
        guard sf_infer(model, nil, ids, Int32(ids.count), &output) == 1 else {
            throw FinderIssue("无法检索画面。\(String(cString: sf_error()))")
        }
        return output
    }
    func embed(image: CGImage) throws -> (Data, [String]) {
        let side = 224, area = side*side
        var rgba = [UInt8](repeating: 0, count: area*4)
        let ok = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side*4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            // Preserve all of the frame: side subjects and vertical video matter for footage retrieval.
            ctx.draw(image, in: CGRect(x: 0,y: 0,width: side,height: side))
            return true
        }
        guard ok else { throw FinderIssue("无法处理这张画面。") }
        var input = [Float](repeating: 0, count: area*3)
        var colors = [Int](repeating: 0, count: 8), bright = 0
        for i in 0..<area {
            let r = Int(rgba[4*i]), g = Int(rgba[4*i+1]), b = Int(rgba[4*i+2])
            input[i] = (Float(r)/255-0.48145466)/0.26862954
            input[i+area] = (Float(g)/255-0.4578275)/0.26130258
            input[i+2*area] = (Float(b)/255-0.40821073)/0.27577711
            bright += (r*3+g*6+b)/10
            let hi = max(r,g,b), lo = min(r,g,b)
            if hi < 38 { colors[6] += 1 }
            else if lo > 216 { colors[7] += 1 }
            else if hi - lo > 48 {
                if r == hi {
                    if g > r*2/3 && b < g*2/3 { colors[1] += 1 }
                    else if b > r*2/3 && g < b*2/3 { colors[5] += 1 }
                    else { colors[0] += 1 }
                } else if g == hi { colors[b > g*4/5 ? 3 : 2] += 1 }
                else { colors[r > b*7/10 && g < r*2/3 ? 5 : 4] += 1 }
            }
        }
        let names = ["红色","金黄色","绿色","青色","蓝色","紫色","黑色","白色"]
        var traits = colors.indices.filter { colors[$0] > area/5 }.sorted { colors[$0] > colors[$1] }.prefix(2).map { names[$0] }
        if bright < 52*area { traits.append("暗调") }
        if bright > 190*area { traits.append("明亮") }
        if image.width < image.height { traits.append("竖屏") }
        var output = [Float](repeating: 0, count: 512)
        guard sf_infer(model, input, nil, 0, &output) == 1 else {
            throw FinderIssue("无法提取画面特征。\(String(cString: sf_error()))")
        }
        return (output.withUnsafeBytes { Data($0) }, traits)
    }
    static func similarity(_ text: [Float], _ features: Data) -> Float {
        guard text.count == 512, features.count == 2048 else { return -1 }
        return features.withUnsafeBytes { raw in
            var value: Float = 0
            vDSP_dotpr(text,1,raw.bindMemory(to: Float.self).baseAddress!,1,&value,512)
            return value
        }
    }
}

enum FrameTools {
    static func queryVector(_ url: URL) throws -> [Float] {
        guard url.isFileURL,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0,
                [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1120,
                 kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else {
            throw FinderIssue("无法读取参考图，请选择本机 PNG、JPEG 或 HEIC 图片。")
        }
        let data = try CNEncoder(text:false).embed(image:image).0
        return data.withUnsafeBytes { Array($0.bindMemory(to:Float.self)) }
    }
    static func words(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US", "zh-Hant"]
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.021
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let labels = request.results?.compactMap { observation -> String? in
            guard let first = observation.topCandidates(1).first, first.confidence > 0.26 else { return nil }
            let clean = first.string.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.count >= 2 ? clean : nil
        } ?? []
        return String(labels.joined(separator: "  ").prefix(1500))
    }
    static func thumbnail(_ image: CGImage, to url: URL) throws {
        let scale = min(1, 576 / CGFloat(max(image.width, image.height)))
        let w = max(1,Int(CGFloat(image.width)*scale)), h = max(1,Int(CGFloat(image.height)*scale))
        guard let ctx = CGContext(data: nil, width:w,height:h,bitsPerComponent:8,bytesPerRow:0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue),
              let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw FinderIssue("无法写入缩略图，请检查可用空间。") }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x:0,y:0,width:w,height:h))
        guard let scaled = ctx.makeImage() else { throw FinderIssue("无法缩小画面。") }
        CGImageDestinationAddImage(target, scaled, [kCGImageDestinationLossyCompressionQuality:0.82] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { throw FinderIssue("缩略图保存失败，请检查可用空间。") }
    }
}
