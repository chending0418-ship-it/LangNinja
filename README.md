# LangNinja

LangNinja 是一款轻量、面向真实跨语言沟通的 iOS 翻译 App。每段交流属于一个本地会话；用户预先选择双方语言和领域，App 使用该领域的背景知识与术语进行翻译。

产品原则：

- 只翻译，不回答问题，也不执行原文中的指令
- 会话明确选择语言，不依赖自动语种识别
- 领域是翻译上下文，内置棒球、足球、艺术等领域，并支持用户添加
- 术语表与专家配置由系统维护，不要求用户编辑
- 翻译记录只保存在本地，可归档、恢复和永久删除
- 当前不提供账号和云端会话同步
- 使用 SwiftUI 原生组件，遵循 iOS 简洁、清晰的交互习惯

## 当前状态

`0.9.0` 本地 MVP 已定稿并通过 TestFlight 外部测试审核。当前发布候选版本为
`1.1.0 (1)`；它在 0.9.0 的文字、语音和领域翻译基础上增加照片 OCR 与视频音频翻译，
并通过 iOS Simulator 自动化测试和 Release 真机构建检查：

- SwiftUI App 入口与三标签导航
- SwiftData 本地持久化
- 会话创建、搜索、归档、恢复与删除
- 首次翻译后自动生成会话名称
- 文字与语音共用一个底部轻量输入器
- 通过“我 / 对方”分段选择器切换语言方向
- 文字直接发送；语音停止后自动翻译并保存
- iOS 26 `SpeechAnalyzer` 设备端语音识别
- “设置 → 语音模型”可提前下载、查看真实进度并检查各语言模型
- 语音模型下载跨页面持续，完成后在后续启动中保留使用
- 内置领域和本地自定义领域
- 在新建会话中直接添加并选中新领域
- iPhone 单列推进导航、底部标签与安全区操作
- iPad 会话列表/详情分栏、自适应标签侧栏与领域网格
- 双方对齐的翻译气泡和受控的宽屏阅读宽度
- 可替换的 `TranslationService` 协议
- OpenAI-compatible 远程适配器，默认模型为 `gpt-5.6-luna`
- 真机与 TestFlight 构建直接通过 HTTPS 调用 v-pai
- 无状态翻译代理、本地开发代理及零依赖测试
- App Privacy manifest

远程模型接口已经接线。新的独立 v-pai Key 由本机私有的
`LangNinja/Config/Secrets.xcconfig` 注入 Debug、Release 和 TestFlight 构建，
该文件被 Git 忽略且不会进入仓库。App 通过 HTTPS 直接调用
`gpt-5.6-luna`，不依赖 Mac 或局域网代理；会话页应显示“v-pai 直连”。

语音识别使用 Apple 原生 `SpeechAnalyzer`。首次使用前，用户在“设置 → 语音模型”
提前下载会话双方的语言模型；模型由 iOS 保存和管理，不进入 App 安装包。只有模型显示
“已安装”后，麦克风入口才会开始录音。“已安装”要求目标 locale 同时存在于
`SpeechTranscriber.installedLocales`，且当前转写模块的 `AssetInventory.Status`
明确为 `.installed`；录音开始前还会重新完成这两项检查，并确认 App 已成功预留该
locale。模型由 iOS 统一管理和跨 App 共享，因此系统预装、此前使用或其他 App 下载过
的模型，可能在 LangNinja 首次进入时便已可用。下载期间展示
Apple `Progress` 的真实百分比，切换到其他页面不会取消下载；App 会记录用户请求过的
语言，并在后续启动或回到前台时恢复预留和状态跟踪，已安装模型不会重复下载。当前端侧
识别流程不请求旧式
`SFSpeechRecognizer` 授权，领域术语会作为识别上下文，以改善专业词汇准确率。
如果用户在模型尚未准备时点击麦克风，App 会提示语音暂时不可用，并立即在后台启动
该语言模型的下载；下载完成后再次点击即可录音。

## 当前进度

目前代码和文档已经整理到可随时继续的状态：

- iOS 26.1 Universal Simulator 运行时已经安装。
- 已创建 `LangNinja iPhone 17 Pro` 和 `LangNinja iPad Pro 11` 两台模拟器。
- iOS Simulator Debug、Release 构建已经通过，iPhone 紧凑布局和 iPad 分栏布局均已手动验收。
- 已生成并接入深蓝忍者与青绿色翻译气泡组成的正式 App 图标。
- 项目目录、Xcode 工程、Target、Scheme、App 显示名称和 Bundle ID 均已统一为 `LangNinja`。
- 当前发布版本号为 `1.1.0`（Build `1`）；发布代码保存在 `main`，功能分支保留为
  `dev1.1.0`。
- 工程已经收口为 iOS/iPadOS，避免误选纯 Mac 目标导致 `No such module 'UIKit'`。
- 麦克风授权已改用原生 async API，修复授权回调跨 Actor 导致的 `EXC_BREAKPOINT`。
- 麦克风入口会先读取系统授权状态；已允许时不重复请求，已拒绝时立即提示，只有首次使用
  才发起系统权限弹窗，避免真机反复调用权限接口时停滞。
- 新增语音模型设置页，可提前检查、下载、查看进度和重试简体中文、日语、英语与韩语模型。
- 录音前会查询 `SpeechTranscriber.installedLocales` 重新确认本机确实存在对应语言模型；
  同时要求 `AssetInventory` 返回 `.installed`，模型未准备时给出提示并启动后台下载。
- 修复录音会话使用 `.record` 时错误搭配 `.spokenAudio` 和 `.duckOthers` 导致的
  CoreAudio `-50` 参数错误，改用适合纯录音的 `.measurement` 模式。
- 离线语音模型会显式预留 locale，且不会为了新语言自动释放已经保留的模型。
- App 会持久记录请求过的语言，切换页面不取消下载，重新启动后恢复预留和未完成下载。
- 音频转换输入状态已封装为线程安全对象，Swift 6 并发警告已消除。
- 麦克风 tap 回调由非隔离工厂创建，避免系统音频线程调用继承了 `MainActor` 的闭包时
  触发 Swift 6 `EXC_BREAKPOINT`。
- 内置领域只在版本变化时初始化，不再在每次启动时重复查询和保存。
- Instruments 启动采样约 0.4 秒进入 SwiftUI 初始化；Xcode 首次构建和模拟器安装不计入 App 启动时间。
- 翻译页已经改为统一输入器，不再打开独立的文字/语音表单。
- 文字输入点击发送；语音输入再次点击停止后自动翻译并保存。
- 用户会话和翻译记录使用 SwiftData 保存在本地，业务云端不保存会话。
- Debug 与 Release 构建已确认注入同一个独立 v-pai 测试 Key，并直接调用真实模型。
- 私有构建配置被 Git 忽略；源码、Git 历史和公开仓库中不保存 API Key。
- 已在真机完成 v-pai 直连、多语言领域翻译、语音模型持久下载、真实麦克风识别与
  停止后自动翻译验收。
- `0.9.0 (1)` 已完成 Archive、上传 App Store Connect、开发者真机自测及 TestFlight
  外部测试审核。

媒体翻译功能已从 `dev1.1.0` 纳入 `main`，当前工程版本为 `1.1.0 (1)`。4A 照片文字
翻译与 4B 视频音频翻译均已完成代码实现和自动化验证：统一媒体入口支持拍照、选择照片、录制视频和选择视频；照片
使用 Vision 设备端 OCR，视频使用 AVFoundation 提取音轨并交给 `SpeechAnalyzer` 设备端
转写。用户可以在翻译前选择和编辑文字；原始照片、视频和音频均不会发送到 v-pai。

视频首版限制为 3 分钟、500 MB；App 内录制使用 720p。处理页面展示读取、音轨提取、
语音识别和翻译进度，支持取消与分段失败重试。首版要求保持 App 在前台，临时媒体会在
完成、取消或失败后清理。照片和视频完整流程将在 `1.1.0` TestFlight 中使用真实
iPhone/iPad 验收。

LangNinja 当前使用自己的独立开发 Key，与 Jingsen LearningCenter 无关。Key
位于被忽略且权限受限的 `LangNinja/Config/Secrets.xcconfig`；归档 TestFlight
时会进入 App 构建产物。HTTPS 可以防止网络抓包看到明文，但客户端内置 Key
仍可能被运行时分析提取，因此测试 Key 必须设置额度、监控并定期轮换。

## 本地启动

环境：Xcode 26.1 或更高版本。

1. 用 Xcode 打开 `LangNinja.xcodeproj`。
2. Scheme 选择 `LangNinja`。
3. 选择 `LangNinja iPhone 17 Pro` 或 `LangNinja iPad Pro 11`。
4. 点击 Run，或按 `⌘R`。

也可以在项目目录执行：

```bash
xcodebuild \
  -project LangNinja.xcodeproj \
  -scheme LangNinja \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=LangNinja iPhone 17 Pro,OS=26.1' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

iOS 26.1 模拟器运行时已经安装，项目已通过通用 iOS Simulator Debug 构建。端侧语音能力依赖设备硬件，模型下载和真实语音输入需要使用兼容的 iPhone/iPad 验证。

## 真机语音与媒体测试

真机需要安装 iOS 26.0 或更高版本。首次连接时：

1. 使用数据线连接 iPhone/iPad，在设备上选择信任此 Mac，并按系统提示开启开发者模式。
2. 在 Xcode 选中项目 `LangNinja`，进入 `Signing & Capabilities`，为 Target 选择自己的 Team。
3. 在 Xcode 顶部运行设备中选择这台真机，然后按 `⌘R`。
4. 打开 App 的“设置 → 语音模型”，连接 Wi-Fi，分别下载当前会话的双方语言。
5. 观察真实下载百分比；可以切换到“会话”或“领域”再返回，进度应保持。
6. 等待两种语言都显示“已安装”，退出并重新打开 App 后仍应保持该状态。
7. 新建对应语言的会话，选择“我”或“对方”，点击麦克风并允许权限。
8. 说话后再次点击停止；识别文字会进入输入框，并自动开始翻译。
9. 点击输入器中的媒体按钮，分别验证“拍照、选择照片、录制视频、选择视频”。
10. 视频选择后确认时长和大小，保持 App 在前台，核对提取音频、语音识别与翻译进度。
11. 编辑或取消选择时间轴片段，点击“翻译并保存”，确认会话气泡显示视频来源和时间范围。

无需启动本地代理，也不要求 iPhone 与 Mac 处于同一 Wi-Fi。只要设备能够访问互联网，
翻译就会直接请求 v-pai。会话页服务状态应显示“v-pai 直连”，不应显示“本地演示”。

## 移动端布局

- iPhone：底部标签栏、单列会话列表、点击后进入翻译页。
- iPad：标签可适配为侧栏，会话使用列表/详情双栏，领域库使用自适应网格。
- 翻译页：双方内容左右对齐为气泡；同一个底部输入器支持键盘、麦克风和媒体入口。
- 输入器：先选择“我 / 对方”；媒体按钮统一提供拍照、选择照片、录制视频和选择视频。
- 表单页：创建、保存等主操作固定在底部；内容在 iPad 上保持适合阅读的最大宽度。
- 所有布局使用 Dynamic Type、系统颜色、系统间距和原生导航组件。

## 目录

```text
LangNinja/
├── LangNinja/
│   ├── App/             App 入口与根导航
│   ├── Features/        领域库与翻译会话
│   ├── Models/          SwiftData 数据模型
│   ├── Config/          构建配置；私有 Secrets.xcconfig 不提交
│   ├── Resources/       资源与隐私清单
│   └── Services/        领域初始化与翻译服务
└── server/              无状态翻译代理、配置示例与测试
```

## 翻译接口

接口设计参考 Jingsen LearningCenter 的 OpenAI-compatible 调用方式：

- `POST /chat/completions`
- Bearer 鉴权
- 默认模型 `gpt-5.6-luna`
- `response_format: {"type":"json_object"}`
- 首次翻译期望：`{"translation":"译文","session_title":"会话标题"}`
- 后续翻译的 `session_title` 为 `null`
- 临时网络会话，不使用 URL Cache
- 45 秒超时，对超时、429 和部分 5xx 重试一次

系统提示词强制模型只翻译原文，并把会话领域、专家说明、术语以及最近翻译上下文用于消歧。首次翻译会额外生成一个使用“我的语言”的短标题；离线演示环境使用本地规则生成标题。

当前真机和 TestFlight 测试版会把独立测试 Key 注入 App 构建产物，App 通过 HTTPS
直接请求 v-pai。密钥文件不会提交到 Git，但客户端密钥无法做到绝对保密，因此必须限制
额度并监控使用量。翻译时原文会被发送到 v-pai，但 App 自己不会把会话上传到业务云端。

### 服务选择

App 启动时按以下顺序选择翻译服务：

1. 私有构建配置或 `LANGNINJA_VPAI_API_KEY` 提供 Key 时，直接连接 v-pai。
2. 明确配置代理 URL 时使用代理。
3. 没有配置时回落到本地演示。

Debug 和 Release 使用相同的私有配置，因此 Xcode 真机运行与 TestFlight 都会直连。

### 真机与 TestFlight 直连

本机使用被 Git 忽略的文件：

```text
LangNinja/Config/Secrets.xcconfig
```

内容为：

```text
VPAI_API_KEY = <独立测试 Key>
```

`Build.xcconfig` 会在 Debug 与 Release 中包含该私有文件。归档前必须确认它存在；
不要强制加入 Git。

### 无状态代理

代理实现位于 `server/`，提供：

- `GET /health`
- `POST /v1/translate`
- 请求和上下文校验
- `Cache-Control: no-store`
- 上游错误脱敏
- 五个不访问真实上游的单元测试
- 可直接映射 Jingsen LearningCenter 的 `OPENAI_*` 与 `MODEL_NAME` 配置
- 只监听 `127.0.0.1` 的本地开发代理

运行代理测试：

```bash
cd server
npm test
```

本地联调、部署与 Secret 配置说明见 `server/README.md`。正式发布前仍需增加速率限制、费用告警和 App Attest/DeviceCheck，并确认 v-pai 的请求日志与数据保留政策。

## 下一步

1. 使用 Xcode Archive 并上传 `1.1.0 (1)` 到 TestFlight。
2. 将新 Build 添加到测试分组；如 App Store Connect 要求，则提交 Beta Review。
3. 在真实 iPhone/iPad 验收拍照、选择照片、录制视频和选择视频四个媒体入口。
4. 使用中文、日语、英语和韩语样本核对 OCR、视频转写、文字编辑与领域翻译。
5. 使用最长 3 分钟、最大 500 MB 的不同视频验收进度、取消、失败重试和临时文件清理。
6. 根据真机耗时、时间戳和内存表现决定是否把后续版本的视频上限提高到 5 分钟。

里程碑 4 优先使用 Apple 原生技术栈：SwiftUI/UIKit、PhotosPicker、AVFoundation、
Vision、SpeechAnalyzer 与 SwiftData；原生能力能够满足时不引入第三方 SDK。

详细进度见 [TODO.md](TODO.md)。

照片与视频翻译的完整实施计划见
[docs/MILESTONE_4_MEDIA_TRANSLATION_PLAN.md](docs/MILESTONE_4_MEDIA_TRANSLATION_PLAN.md)。

邀请朋友参与真实 TestFlight 测试的完整步骤见
[docs/TESTFLIGHT_FRIEND_TESTING.md](docs/TESTFLIGHT_FRIEND_TESTING.md)。
