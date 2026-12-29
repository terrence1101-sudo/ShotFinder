# 第三方组件与示例素材

镜头找片 ShotFinder 使用以下本地组件。原作者保留各自权利，本项目关于原创代码的说明不改变第三方许可。构建脚本按 [SHA-256 清单](../Vendor/SHA256SUMS) 核对下载内容，应用内的「帮助与许可 → 查看第三方许可」提供本机副本。

## 模型与运行库

| 名称 | 来源 | 用途及许可文件 |
| --- | --- | --- |
| Chinese-CLIP ViT-B/16 | [OFA-Sys 团队](https://github.com/OFA-Sys/Chinese-CLIP) 和[原始模型](https://huggingface.co/OFA-Sys/chinese-clip-vit-base-patch16) | 画面和中文查询编码。原项目 [MIT 许可](https://github.com/OFA-Sys/Chinese-CLIP/blob/master/MIT-LICENSE.txt)见 Chinese-CLIP.txt |
| Chinese-CLIP ONNX 转换 | [felixdu 的转换文件](https://huggingface.co/felixdu/chinese-clip-vit-base-patch16-onnx/tree/47080d16c631d8416d2e6b155c59f8fd2c322e98) | 沿用上游权重，未经本项目训练。原词表来自 OFA-Sys |
| SenseVoiceSmall | **SenseVoiceSmall by FunAudioLLM / FunASR, Alibaba Group** · [Original model](https://huggingface.co/FunAudioLLM/SenseVoiceSmall) · [FunASR Model License v1.1 and SenseVoiceSmall clarification](https://github.com/FunAudioLLM/SenseVoice/blob/main/MODEL_LICENSE.md) | 本机语音转写。模型条款见 SenseVoiceSmall-model.md，代码许可见 SenseVoice.txt |
| SenseVoiceSmall INT8 ONNX | [csukuangfj 为 sherpa-onnx 提供的转换及词表](https://huggingface.co/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/tree/2365baeacb507f821a0c8120fcee3d484dba7a07) | 下载上游量化版本并保留来源提示 sherpa-model.txt |
| Silero VAD | [Silero Team](https://github.com/snakers4/silero-vad) | 人声分段，MIT 许可见 silero-vad.txt |
| sherpa-onnx 2.0.4 | [k2-fsa 发行文件](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v2.0.4) | C 接口，Apache 2.0 许可见 sherpa-onnx.txt |
| ONNX Runtime 1.28.2 | [Microsoft](https://github.com/microsoft/onnxruntime/tree/v1.28.2) | CPU 推理，MIT 许可和依赖声明见 ONNXRuntime.txt 与 ONNXRuntime-ThirdParty.txt |

本仓库用脚本从上述来源取得模型和运行库。第三方模型与二进制文件没有提交到 Git 历史。构建时请保留适用的上游条款。

## 24 秒旅行示例

以下照片均来自 Wikimedia Commons。示例为静态照片按每张四秒排列而成，经过裁幅、缩放及视频编码，部分画面添加英文标题。封面图是视频抽帧。随片 SRT 使用本项目编写的演示文字，片内没有语音或音乐。

| 时间 | 作品和作者 | 原图标注 |
| --- | --- | --- |
| 00:00 | [GoldenGateBridge](https://commons.wikimedia.org/wiki/File:GoldenGateBridge.jpg) · Peter Craig | 摄影者放入公共领域 |
| 00:04 | [Grand Teton National Park Mountains](https://commons.wikimedia.org/wiki/File:Grand_Teton_National_Park_Mountains.jpg) · The People's Internet | CC0 1.0 |
| 00:08 | [Albuquerque Balloon Fiesta](https://commons.wikimedia.org/wiki/File:Albuquerque_Balloon_Fiesta.jpg) · NoTalkMan | CC0 1.0 |
| 00:12 | [Loggerhead Sea turtle](https://commons.wikimedia.org/wiki/File:Loggerhead_Sea_turtle.jpg) · NOAA | 美国联邦政府作品，原图标注公共领域 |
| 00:16 | [Clouds over Lower Manhattan skyscrapers at night](https://commons.wikimedia.org/wiki/File:Clouds_over_Lower_Manhattan_skyscrapers_at_night.jpg) · Alfred Twu | CC0 1.0 |
| 00:20 | [Earthrise, Apollo 8](https://commons.wikimedia.org/wiki/File:NASA-Apollo8-Dec24-Earthrise.jpg) · NASA / Bill Anders | NASA 原图，公共领域 |

[CC0 1.0 说明](https://creativecommons.org/publicdomain/zero/1.0/)。来源标注仅用于识别素材，以上机构未参与或背书本项目。
