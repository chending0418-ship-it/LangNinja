# LangNinja 里程碑 4：媒体翻译计划

更新日期：2026-08-16

当前状态：4A 照片文字翻译与 4B 视频音频翻译已在 `dev1.1.0` 完成代码实现与自动化
测试，发布版本为 `1.1.0 (1)`；发布候选已纳入 `main`，准备上传 TestFlight。真实
iPhone/iPad 媒体、端侧模型、耗时与资源占用验收将在 TestFlight 阶段继续完成。

## 目标

在现有文字与语音输入之外增加媒体输入，同时保持 LangNinja“轻量、领域化、只翻译”
的产品原则：

1. 先完成照片文字翻译：拍摄照片或选择照片，在设备端识别文字，用户确认后翻译。
2. 再验证并实现视频音频翻译：选择视频，读取其中的音轨，生成带时间戳的转写和译文。

里程碑 4 不包含 App Store 正式发布，也不包含通用图片理解、视频画面分析、译文配音
或把字幕重新写入视频。

## 产品原则

- Apple 原生能力优先：界面使用 SwiftUI，媒体选择使用 PhotosPicker，拍照使用系统相机
  界面，音轨读取使用 AVFoundation，OCR 使用 Vision，转写使用 SpeechAnalyzer，本地
  数据使用 SwiftData。
- 原生框架能够满足需求时不引入第三方 SDK；若出现明确能力缺口，必须先记录缺口、安装
  体积、隐私影响、许可证和长期维护成本，再决定是否引入。
- 会话仍明确设置双方语言，不因为加入 OCR 而恢复自动语种识别。
- 领域、专家说明、术语和最近上下文继续参与翻译。
- OCR 或语音转写完成后，用户能够检查和修改文字，再提交翻译。
- 原始照片和视频不发送到 v-pai；只发送用户确认的文字及必要翻译上下文。
- 会话记录继续只保存在本地。
- 默认不复制保存原始媒体，避免扩大本地数据和隐私范围。
- iPhone 使用紧凑的底部输入器，iPad 保持现有分栏和受控内容宽度。

## 总体流程

```text
统一媒体入口 → 拍照 / 选择照片 → 设备端 OCR → 选择并编辑文字 → TranslationService → 本地会话

统一媒体入口 → 录制 / 选择视频 → 提取音轨 → 设备端分段转写 → 分段翻译 → 本地双语时间轴
```

两条路径都复用现有的语言方向、领域上下文、错误展示、会话自动命名和本地持久化。

## 原生技术栈

| 能力 | Apple 原生方案 |
| --- | --- |
| iPhone/iPad 界面 | SwiftUI |
| 拍摄照片 | UIKit `UIImagePickerController` 系统相机 |
| 选择照片或视频 | SwiftUI `PhotosPicker` / PhotosUI |
| 图片文字识别 | Vision `RecognizeTextRequest` |
| 视频音轨提取 | AVFoundation `AVAssetExportSession`、`AVAudioFile` |
| 音频转写 | Speech `SpeechAnalyzer` |
| 本地会话与结果 | SwiftData |
| 异步任务与取消 | Swift Concurrency、`Progress` |

远程能力只保留现有 v-pai 文字翻译；原始图片、视频和音频均不交给第三方媒体识别 SDK。

## 阶段 A：照片文字翻译

### A1. 交互与入口

- 在统一输入器加入照片按钮，点击后显示“拍照”和“从照片中选择”。
- 相机拍摄完成或选择照片后进入同一个 OCR 确认页面。
- 确认页展示图片预览、识别进度和按版面顺序排列的文字块。
- 默认选中所有有效文字，允许取消某些文字块、复制、编辑和重新识别。
- 用户点击“翻译”后才调用远程翻译接口。

### A2. 原生技术方案

- 拍照使用 UIKit `UIImagePickerController` 提供的系统相机界面，只获取用户确认拍摄的
  单张照片；权限状态仍通过 AVFoundation 检查和请求。
- 相册使用 SwiftUI `PhotosPicker`；它只向 App 提供用户明确选择的媒体，不申请完整照片库
  访问权限。
- OCR 使用 Vision 的 Swift `RecognizeTextRequest`，优先 `.accurate` 并启用语言校正。
- `recognitionLanguages` 使用当前输入方在会话中配置的语言。
- `customWords` 注入当前领域术语，改善棒球、足球、艺术等专业词汇识别。
- 根据 EXIF 方向修正图片方向；对超大图片先按 OCR 需要等比例缩小，避免峰值内存过高。
- 建立 `ImageTextRecognitionService` 协议，使 Vision 实现和单元测试替身可替换。

Apple 参考：

- [Vision RecognizeTextRequest](https://developer.apple.com/documentation/vision/recognizetextrequest)
- [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker)
- [UIImagePickerController](https://developer.apple.com/documentation/uikit/uiimagepickercontroller)

### A3. 会话与数据

- 为消息记录增加输入来源：`text`、`speech`、`photo`、`videoAudio`。
- 照片消息保存用户确认后的原文、译文、语言方向和领域信息。
- 默认不复制原始照片到 App 数据库；原图仍由系统照片库管理。
- 如果后续确实需要在会话中显示图片，只保存受控尺寸的本地缩略图，并提供删除策略。
- 现有数据库迁移必须把旧消息安全映射为 `text` 或兼容的默认类型。

### A4. 错误与边界

- 相机权限被拒绝时提供进入系统设置的说明，同时保留“从照片中选择”。
- 无文字或置信度过低时不自动调用翻译，允许换图或手动输入。
- 对图片读取失败、iCloud 下载失败、OCR 失败和翻译失败分别给出可恢复提示。
- 翻译失败时保留已经识别和编辑的文字，避免用户重新 OCR。

### A5. 验收标准

- iPhone 和 iPad 均可拍照或选择照片并完成翻译。
- 中文、日语、英语和韩语印刷文字能够按会话语言识别。
- 用户可以只选择图片中的一部分文字翻译，并可在发送前修正 OCR 错误。
- 棒球等领域术语会进入 OCR 与翻译上下文。
- 原始图片不会出现在 v-pai 请求中。
- 取消、无文字、权限拒绝、离线和远程翻译失败均可恢复。

## 阶段 B：视频音频翻译

### B1. 首版范围

首版只处理视频音轨，并生成双语时间轴：

- 输入：用户通过系统相机录制或 `PhotosPicker` 选择的单个视频。
- 输出：带起止时间的原文片段和对应译文。
- 不包含：画面 OCR、说话人分离、译文配音、实时播放跟随、SRT/VTT 导出、字幕烧录。
- 限制：最长 3 分钟、最大 500 MB、首版保持 App 在前台；App 内录制使用 720p。

### B2. 可行性验证

正式开发前先制作技术验证，不改主界面：

1. 已使用 AVFoundation 读取视频资产、时长、画面和音轨。
2. 已使用 `AVAssetExportPresetAppleM4A` 提取临时音频，并通过 `AVAudioFile` 交给
   `SpeechAnalyzer` 的预录音频接口。
3. 已接入带时间范围的渐进式转写结果，并按停顿、时长和字符数合并片段。
4. 已实现结构化取消、失败重试、存储空间检查和临时文件清理。
5. 时间戳准确性、不同采样率、峰值内存和真实处理耗时仍需在兼容真机验证。

Apple 参考：

- [AVFoundation Media Reading and Writing](https://developer.apple.com/documentation/avfoundation/media-reading-and-writing)
- [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer)

### B3. 转写与翻译流水线

- 使用当前会话输入方语言对应的端侧语音模型；模型未安装时沿用现有下载入口和状态。
- 识别结果按停顿、标点和最大时长组合成带时间戳片段。
- 翻译按片段顺序执行，同时携带有限的前文，保持人名、术语和语气一致。
- 每个片段独立记录转写与翻译状态，单段失败可以重试而不需要重新处理整个视频。
- 界面显示“读取视频、识别音频、翻译”三个阶段的真实进度，并始终允许取消。

### B4. 数据、性能与恢复

- 不复制或上传原始视频；只在处理期间读取用户选择的视频。
- 临时 PCM 或缓存文件使用应用临时目录，完成、取消或失败后清理。
- 第一版为前台任务；切到后台时取消当前处理并允许回到 App 后重试，已经保存的片段保留。
- 开始前检查视频是否包含音轨、可用存储空间和支持的格式。
- App 启动时清理超过 24 小时的遗留工作文件，正常完成、取消或失败时立即清理。
- 结果只保存文字时间轴及必要媒体元数据，不保存完整音频。

### B5. 验收标准

- 可处理短、中等长度的中文、日语、英语和韩语视频音轨。
- 无音轨、静音、损坏文件和未安装语言模型都有明确提示。
- 处理过程中可以取消，退出后不会遗留大型临时文件。
- 分段译文保持时间顺序和领域术语一致性。
- 原始视频和音频不会发送到 v-pai，只有转写文字进入翻译请求。

## 实施顺序

1. 已完成统一媒体入口、照片 OCR 确认页与视频时间轴确认页。
2. 已接通系统相机、`PhotosPicker`、Vision、AVFoundation 与 `SpeechAnalyzer`。
3. 已复用翻译服务和本地会话，并保存媒体来源和视频片段时间范围。
4. 已实现视频限制、存储检查、分阶段进度、取消、重试和临时数据清理。
5. 已通过照片和视频基础逻辑共 10 项自动化测试，以及 iOS Simulator Debug 构建。
6. 下一步在真实 iPhone/iPad 验收照片和视频全流程、时间戳、耗时与资源占用。

## 暂不纳入里程碑 4

- App Store 正式发布流程。
- 图片内容问答或通用视觉理解。
- 视频画面文字识别。
- 自动识别会话语言。
- 说话人分离和多音轨混音。
- 译文语音配音。
- SRT/VTT 导出和字幕烧录。
