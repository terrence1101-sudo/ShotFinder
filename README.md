# 镜头找片 · ShotFinder

**[下载 Mac 版 1.0.0 · 867 MB](https://github.com/terrence1101-sudo/ShotFinder/releases/download/v1.0.0/ShotFinder-1.0.0-Mac-arm64.zip)**　·　[安装与校验](https://github.com/terrence1101-sudo/ShotFinder/releases/tag/v1.0.0)　·　[一分钟试用](#一分钟试用)　·　[反馈体验](https://github.com/terrence1101-sudo/ShotFinder/issues/1)　·　[English](https://github.com/terrence1101-sudo/ShotFinder/blob/main/README.en.md)

**只记得一句台词，或者一只在水里游的海龟？** 在 Mac 上输入画面描述、台词或画面里的字，也可以拖入一张截图。镜头找片会在本地搜索视频，双击结果就能从命中处播放。

[![镜头找片的旅行示例，六个镜头按时间排列，选中第 4 镜海龟](https://raw.githubusercontent.com/terrence1101-sudo/ShotFinder/main/Docs/demo.png)](#一分钟试用)

**Apple 芯片 · macOS 14 及以上 · 简体中文界面**。下载 ZIP，解压后把「镜头找片.app」拖入「应用程序」。包内含模型和 24 秒示例，离线可用，无需账号。暂时不想安装，可以先看[旅行示例片](https://github.com/terrence1101-sudo/ShotFinder/blob/main/Assets/%E6%97%85%E8%A1%8C%E7%89%87%E6%AE%B5.mp4)和[示例字幕](https://github.com/terrence1101-sudo/ShotFinder/blob/main/Assets/%E6%97%85%E8%A1%8C%E7%89%87%E6%AE%B5.srt)。

> 此版本为本地临时签名，尚无 Apple Developer ID 签名和公证，macOS 可能拦截下载版。请保留系统安全设置，可查阅 [Apple 安全说明](https://support.apple.com/zh-cn/102445)或审阅后[从源码构建](#从源码构建)。

## 一分钟试用

打开应用，点击「试用示例片」。首次调用系统文字识别可能需要数十秒。示例有 6 个镜头和同名 SRT 文件。

| 想找什么 | 选择范围和操作 | 试用目标 |
| --- | --- | --- |
| 只记得画面 | 画面 · 输入「水里的海龟」 | 第四个镜头，取样点约在 14 秒 |
| 记得一句对白 | 台词 · 输入「等我回家」 | 第五个镜头，字幕起点 16.650 秒 |
| 只记得招牌 | 屏幕文字 · 输入 `GOLDEN GATE` | 第一个镜头 |
| 手里有一张图 | 拖入 [测试图](https://github.com/terrence1101-sudo/ShotFinder/blob/main/Assets/Covers/3.jpg)，或按 ⇧⌘I | 回到海龟画面 |
| 想找同类构图 | 在预览下方点「找相似镜头」 | 在全部视频中查找，排除当前镜头 |

示例字幕用于演示文字定位，片内没有配音。扩展测试会在本机生成独立的无字幕中文语音片和加噪片。

**愿意帮忙试一次？** 在 [#1](https://github.com/terrence1101-sudo/ShotFinder/issues/1) 留下你试的关键词、预期位置和实际结果。如果发现可复现的问题，可以[提交报告](https://github.com/terrence1101-sudo/ShotFinder/issues/new/choose)。请勿上传私人原片、完整路径或本机索引。

## 从源码构建

适用于 **Apple 芯片 Mac**。部署目标为 macOS 14 或更高版本，需要 Swift 5.9 或更新的 Swift 编译器及相应 macOS SDK。实测环境为 macOS 27.3、Swift 6.4.4。未逐一验证其他系统版本。需要 Git、Apple 命令行开发工具和约 4 GB 可用磁盘空间。

```bash
git clone https://github.com/terrence1101-sudo/ShotFinder.git
cd ShotFinder
bash Tools/fetch.sh
bash Tools/build.sh
open "Build/镜头找片.app"
```

首次构建从 GitHub、Hugging Face 下载约 1 GB 的固定版本依赖。请先查看 [模型和素材来源](https://github.com/terrence1101-sudo/ShotFinder/blob/main/Docs/NOTICES.md)。脚本会核对每个文件的 SHA-256。中断后可再次运行，已核对的文件会复用。若发现已有文件与清单不符，脚本会停止并提示。

构建产物包含所需模型和运行库。可以把整个应用复制到「应用程序」。本机构建使用临时签名，未经过 Apple 公证。构建不需要管理员权限、Python、云端密钥或收费接口。FFmpeg 只用于可选的扩展测试和重制示例片。

## 使用自己的素材

- **导入**　按 ⌘O 多选视频或文件夹，也可拖入。选择文件夹时递归寻找视频，跳过隐藏项、应用包及目录中的符号链接。实际解码能力由系统 AVFoundation 决定。建议从 H.264 或 HEVC 的 MP4、MOV 开始。
- **字幕和语音**　默认读取同目录同名 SRT、VTT，也支持常用语言后缀。没有可用字幕时，分析第一条音轨。可在「索引设置」切换为有字幕也转写。嵌在画面上的字用「屏幕文字」找。
- **搜索**　按 ⌘F，试试「雪山和湖泊」。台词支持片段、跨相邻行的短语和空格分隔的关键词。综合检索优先列出直接命中，可展开相似候选。中文画面描述不依赖文件名。
- **预览**　单击定位，双击播放。焦点离开搜索框后可用空格播放或暂停，左右键换结果。点击台词可回到句首，点击长镜头取样可跳到镜头内部。
- **收藏和交付**　⌘D 收藏当前命中点，每个镜头保留一处。⇧⌘C 复制镜头信息。⌘E 把当前列表导出为 UTF-8 CSV。清单包含台词、绝对路径和时间码，分享前请检查。
- **更新**　同一位置、内容抽样、修改时间、字幕信息和设置都未变化时复用索引。设置变更只影响后续导入。可从视频来源的菜单重新分析或重新定位已搬家的原片。

## 本地处理和边界

应用在本机执行画面向量检索、语音识别和屏幕文字识别，不要求登录，不向模型服务发送视频、查询或截图。选用云盘占位文件时，操作系统或云盘客户端可能需要取回原件。帮助页的外部链接由用户点击后打开。

索引位于 `~/Library/Application Support/镜头找片/`，包含文件位置、缩略图、特征向量、识别文本和收藏。索引未额外加密。参考图片仅在查询期间读取。移除视频索引会移除关联缓存和星标，保留原片与外部字幕。原片变化或移走后需重新分析或定位。

硬切比渐变、叠化更容易检测。默认每个镜头至少取一张图，长镜头约每 6 秒取一帧，密集模式约每 1.75 秒一帧。取样会漏掉短暂出现的字和物体。画面相似度用于排序，语音的文字和时间均为估计，正式剪辑前请回到原片核对。

## 测试和协作

```bash
bash Tools/test.sh
# 可选，需要提供 ffmpeg 和 macOS 本机可用的 Tingting 语音
bash Tools/test.sh --extended
```

[贡献指南](https://github.com/terrence1101-sudo/ShotFinder/blob/main/CONTRIBUTING.md) 包含各模块入口、测试数据和优先改进方向。[第三方声明](https://github.com/terrence1101-sudo/ShotFinder/blob/main/Docs/NOTICES.md) 列出模型、运行库和示例照片的来源。

### 源码使用说明

本仓库公开供查看、讨论，以及通过 GitHub 提交针对本项目的改进建议和 PR。项目原创代码暂未另行授予独立复用、分发或商业使用许可。第三方组件和素材遵循各自的条款。

---

**同一作者的其他项目**

- [交接台](https://github.com/terrence1101-sudo/RelayShelf#第一次使用)对照两版项目记录，找出待决定的事。
- [经纬纪元](https://github.com/terrence1101-sudo/meridian-epoch-community/blob/main/play/CHN-build.md)让你在浏览器里挑战五季筑城。
