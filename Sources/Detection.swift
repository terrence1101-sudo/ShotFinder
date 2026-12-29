import Foundation
import AVFoundation
import CoreVideo

private struct Signature {
    static let count = 40*24
    var values: [Int16]
    var hist: [Int]
    init?(_ pixel: CVPixelBuffer) {
        guard CVPixelBufferGetPlaneCount(pixel) == 2,
              CVPixelBufferLockBaseAddress(pixel, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pixel, .readOnly) }
        guard let p0 = CVPixelBufferGetBaseAddressOfPlane(pixel,0),
              let p1 = CVPixelBufferGetBaseAddressOfPlane(pixel,1) else { return nil }
        let y = p0.assumingMemoryBound(to: UInt8.self), uv = p1.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(pixel,0), height = CVPixelBufferGetHeightOfPlane(pixel,0)
        guard width >= 2, height >= 2 else { return nil }
        let stride0 = CVPixelBufferGetBytesPerRowOfPlane(pixel,0), stride1 = CVPixelBufferGetBytesPerRowOfPlane(pixel,1)
        var data = [Int16](); data.reserveCapacity(Self.count*3)
        var hs = [Int](repeating: 0,count: 48)
        for row in 0..<24 {
            let iy = (row * 2 + 1)*height/48
            for col in 0..<40 {
                let ix = (col * 2 + 1)*width/80
                let a = Int(y[iy*stride0+ix])
                let idx = (iy/2)*stride1 + ((ix/2)*2)
                let b = Int(uv[idx]), c = Int(uv[idx+1])
                data.append(Int16(a)); data.append(Int16(b)); data.append(Int16(c))
                hs[a/16] += 1; hs[16+b/16] += 1; hs[32+c/16] += 1
            }
        }
        values = data; hist = hs
    }
    func change(from prior: Signature) -> Double {
        var y = 0, uv = 0, hY = 0, hUV = 0
        for i in stride(from:0,to:values.count,by:3) {
            y += Int(abs(values[i] - prior.values[i]))
            uv += Int(abs(values[i+1] - prior.values[i+1])) + Int(abs(values[i+2] - prior.values[i+2]))
        }
        for i in 0..<16 { hY += abs(hist[i]-prior.hist[i]) }
        for i in 16..<48 { hUV += abs(hist[i]-prior.hist[i]) }
        let n = Double(Self.count)
        let spatial = (Double(y) + 0.82*Double(uv))/(255*n)
        let dissimilarity = (0.58*Double(hY) + 0.21*Double(hUV))/(2*n)
        return spatial * (0.60 + 1.65 * dissimilarity) + 0.036*dissimilarity
    }
}

enum Detection {
    static func cuts(asset: AVAsset, track: AVAssetTrack, duration: Double, setting: Sensitivity,
                     progress: (Double) -> Void) throws -> [Double] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw FinderIssue("无法解码这条视频轨。") }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? FinderIssue("视频读取失败。") }
        defer { reader.cancelReading() }
        var times: [Double] = [0], last: Signature?, candidate: (time: Double, before: Signature)?
        var normal = 0.0, lastReported = -1.0, frames = 0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard time.isFinite, time >= 0, time < duration, let pixel = CMSampleBufferGetImageBuffer(sample),
                  let current = Signature(pixel) else { continue }
            frames += 1
            defer { last = current }
            if time-lastReported > max(0.4, duration/180) {
                progress(time/duration)
                lastReported = time
            }
            guard let prev = last else { continue }
            let delta = current.change(from: prev)
            if let check = candidate {
                candidate = nil
                if current.change(from: check.before) < 0.070 { continue } // isolated flash
                times.append(check.time)
            }
            let threshold = max(0.143*setting.threshold, normal*2.75 + 0.065*setting.threshold)
            if delta >= threshold, time - (times.last ?? 0) >= 0.18, duration-time > 0.12 {
                candidate = (time, prev)
            } else {
                normal = normal*0.84 + min(0.17,delta)*0.16
            }
        }
        if reader.status == .failed { throw reader.error ?? FinderIssue("视频解码中断。") }
        guard frames > 0 else { throw FinderIssue("视频中没有可读取的图像。") }
        if let check = candidate { times.append(check.time) }
        times.append(duration)
        return times
    }
}

enum VoiceTrack {
    static func recognize(asset: AVAsset, track: AVAssetTrack, duration: Double, progress: (Double) -> Void) throws -> [Cue] {
        let root = Resources.models
        guard let engine = sf_voice(root.appendingPathComponent("sensevoice.onnx").path,
                                    root.appendingPathComponent("tokens.txt").path,
                                    root.appendingPathComponent("silero_vad.onnx").path) else {
            throw FinderIssue("无法载入本地语音模型。")
        }
        defer { sf_release(engine) }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        guard reader.canAdd(output) else { throw FinderIssue("不支持这条音轨。") }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? FinderIssue("音轨读取失败。") }
        defer { reader.cancelReading() }
        var cues = [Cue](), firstTime: Double?, sampleCount = 0, reported = -1.0
        func drain() throws {
            var start = 0.0, end = 0.0
            while let raw = sf_next(engine, &start, &end) {
                try Task.checkCancellation()
                let text = String(cString: raw).replacingOccurrences(of: #"<\|[^|]*\|>"#, with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let offset = firstTime ?? 0
                let a = max(0, start+offset), b = min(duration,end+offset)
                guard !text.isEmpty, b > a else { continue }
                cues.append(Cue(start: a, end: b, text: text, origin: .speech))
            }
        }
        let silence = [Float](repeating: 0, count: 4096)
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let timestamp = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            guard timestamp.isFinite, let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            if firstTime == nil { firstTime = timestamp }
            let n = CMBlockBufferGetDataLength(block)/MemoryLayout<Float>.size
            guard n > 0 else { continue }
            let gap = Int(((timestamp - (firstTime ?? 0))*16000).rounded()) - sampleCount
            if gap > 800 && gap < Int((duration+1)*16000) {
                var left = gap
                while left > 0 {
                    try Task.checkCancellation()
                    let count = min(left,silence.count)
                    sf_feed(engine,silence,Int32(count))
                    sampleCount += count; left -= count
                    try drain()
                }
            }
            var pcm = [Float](repeating: 0,count:n)
            let status = pcm.withUnsafeMutableBytes { dest in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: n*4, destination: dest.baseAddress!)
            }
            guard status == noErr else { throw FinderIssue("音频采样失败。") }
            pcm.withUnsafeBufferPointer { samples in
                sf_feed(engine, samples.baseAddress, Int32(n))
            }
            sampleCount += n
            try drain()
            if timestamp - reported > max(0.5, duration/150) {
                progress(max(0, timestamp/duration)); reported = timestamp
            }
        }
        if reader.status == .failed { throw reader.error ?? FinderIssue("音频解码中断。") }
        guard sampleCount > 0 else { throw FinderIssue("音轨为空。") }
        sf_feed(engine,nil,0)
        try drain()
        return cues
    }
}
