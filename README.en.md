# ShotFinder · Offline video search for Mac

**[Download 1.0.0 for Apple silicon · 867 MB](https://github.com/terrence1101-sudo/ShotFinder/releases/download/v1.0.0/ShotFinder-1.0.0-Mac-arm64.zip)** · [Release notes and SHA-256](https://github.com/terrence1101-sudo/ShotFinder/releases/tag/v1.0.0) · [Try the demo](#try-the-demo) · [Feedback](https://github.com/terrence1101-sudo/ShotFinder/issues/1) · [简体中文](README.md)

Search by a scene you remember, a screenshot, a line of dialogue or text on screen. Double-click a result to play the original video at the matching time. Shot detection, visual search, speech recognition and OCR all run on your Mac.

[![ShotFinder showing the six shots in its built-in travel clip, with the sea turtle selected](Docs/demo.png)](#try-the-demo)

## Install

Use **macOS 14 or later on Apple silicon**. The interface is in Simplified Chinese. Unzip the download and move **镜头找片.app** to Applications. The package includes the offline models and a 24-second [sample video](Assets/旅行片段.mp4) with [subtitles](Assets/旅行片段.srt). You can try it without an account or any personal files.

> This build is ad hoc signed. It has no Developer ID signature or Apple notarization. macOS may block it. Keep system protections enabled. See [Apple’s guidance](https://support.apple.com/en-us/102445) or [review and build the source](#build-from-source).

## Try the demo

Click **试用示例片**. The first OCR pass can take a little time. Try one of these searches, then double-click the result.

| Search mode | Paste this | What to expect |
| --- | --- | --- |
| 画面 · Visual | 水里的海龟 | Shot 4, a sea turtle at about 14 seconds |
| 台词 · Dialogue | 等我回家 | Shot 5, a subtitle at 00:00:16.650 |
| 屏幕文字 · On-screen text | GOLDEN GATE | Shot 1, the bridge |

Drag in [this still](Assets/Covers/3.jpg) to find the turtle by image. The clip is silent. Its dialogue test uses the companion SRT file.

**Did you get a different result?** [Reply on #1](https://github.com/terrence1101-sudo/ShotFinder/issues/1) with the search mode, query and time you got. English and Chinese are welcome. You can also [report a bug](https://github.com/terrence1101-sudo/ShotFinder/issues/new/choose). Keep private media, transcripts, full paths and index files out of public reports.

## Working with your footage

- Press **⌘O** to import videos or folders. The app uses formats your Mac can decode. Use **⇧⌘I** for image search, **⌘D** to bookmark a result and **⌘E** to export a CSV.
- Video analysis samples frames. Fast cuts, brief text and gradual transitions can be missed. Check important timings in the original.
- The local index contains thumbnails, file paths, embeddings, recognized text and bookmarks. It has no additional encryption. Removing an index leaves the original files in place. CSV exports can contain full paths and dialogue.
- Files stored only in the cloud may first need to be downloaded by the operating system or your sync client.

## Build from source

On an Apple silicon Mac with Git, Apple Command Line Tools, Swift 5.9 or later and the macOS SDK, allow about 4 GB of free space. The first fetch downloads and verifies about 1 GB of pinned dependencies.

```bash
git clone https://github.com/terrence1101-sudo/ShotFinder.git
cd ShotFinder
bash Tools/fetch.sh
bash Tools/build.sh
bash Tools/test.sh
open "Build/镜头找片.app"
```

[Contributions](CONTRIBUTING.md) to this project are welcome. The original source is public for review, discussion and project pull requests. No separate license for independent reuse, redistribution or commercial use of the original code has been granted. [Third-party components and sample media](Docs/NOTICES.md) retain their own terms.

---

**More from the same developer**

- [RelayShelf](https://github.com/terrence1101-sudo/RelayShelf/blob/main/README.en.md) compares project notes and shows what needs a decision.
- [Meridian Epoch](https://github.com/terrence1101-sudo/meridian-epoch-community/blob/main/README.en.md#try-a-five-season-chapter) lets you play through five seasons of a strategy game on GitHub.
