import Foundation
@main
enum Probe {
    static func main() async {
        do {
            let root = Resources.base.appendingPathComponent("Build/TestLibrary")
            let store = Repository(root: root)
            let opts = Preferences()
            let engine = Indexer(root:root, settings:opts)
            let request = try CNEncoder(text:true)
            var catalog = Catalog()
            let urls = [Resources.demo]+CommandLine.arguments.dropFirst().map { URL(fileURLWithPath:$0) }
            for url in urls {
                let date = Date()
                let film = try await engine.run(url) { _,_ in }
                print("MOVIE",film.name,film.specs,film.audioReport,"took",Date().timeIntervalSince(date),"seconds")
                print("CUTS",film.shots.map(\.start),"WARNINGS",film.warnings)
                print("OCR",film.shots.flatMap { $0.frames.map(\.words) })
                for cue in film.cues { print("CUE",cue.start,cue.end,cue.text) }
                if url == Resources.demo {
                    for label in ["红色的大桥","雪山和湖泊","天上飞着很多热气球","水里的海龟","城市高楼夜景","太空中蓝色的地球","一只趴在沙发上的猫","足球运动员","探险"] {
                        let vec = try request.embed(text:label)
                        let scores = film.shots.map { CNEncoder.similarity(vec,$0.frames[0].features) }
                        print("SEARCH",label,scores.map { String(format:"%.4f",$0) }.joined(separator:" "))
                    }
                }
                catalog.movies.append(film.revision)
                try store.save(catalog)
            }
        } catch { print("ERROR",error,error.localizedDescription); exit(1) }
    }
}
