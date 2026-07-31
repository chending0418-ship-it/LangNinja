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

首个本地 MVP 已完成，并通过 iOS Simulator Debug、Release 构建：

- SwiftUI App 入口与双标签导航
- SwiftData 本地持久化
- 会话创建、搜索、归档、恢复与删除
- 首次翻译后自动生成会话名称
- 文字与语音共用一个底部轻量输入器
- 通过“我 / 对方”分段选择器切换语言方向
- 文字直接发送；语音停止后自动翻译并保存
- iOS 26 `SpeechAnalyzer` 设备端语音识别
- 内置领域和本地自定义领域
- 在新建会话中直接添加并选中新领域
- iPhone 单列推进导航、底部标签与安全区操作
- iPad 会话列表/详情分栏、自适应标签侧栏与领域网格
- 双方对齐的翻译气泡和受控的宽屏阅读宽度
- 可替换的 `TranslationService` 协议
- OpenAI-compatible 远程适配器，默认模型为 `gpt-5.6-luna`
- 自动选择代理、Debug 直连或本地演示服务
- 无状态翻译代理、本地开发代理及零依赖测试
- App Privacy manifest

远程模型接口已经接线。新的独立 v-pai Key 只保存在本地代理配置中，已经成功
调用 `gpt-5.6-luna` 完成日语→中文棒球翻译，并验证 JSON response format 与
自动会话标题。Xcode Debug Scheme 当前已启用本地代理，运行后会话页应显示
“在线翻译”。

语音识别使用 Apple 原生 `SpeechAnalyzer`。只有用户点击麦克风后才会请求麦克风权限；
当前端侧识别流程不再请求旧式 `SFSpeechRecognizer` 授权。某种语言首次使用时，系统可能
按需准备对应的设备端语音模型。App 会先为所选语言建立模型资源预留，再检查和下载模型。
领域术语会作为识别上下文，以改善专业词汇准确率。

## 当前进度

目前代码和文档已经整理到可随时继续的状态：

- iOS 26.1 Universal Simulator 运行时已经安装。
- 已创建 `LangNinja iPhone 17 Pro` 和 `LangNinja iPad Pro 11` 两台模拟器。
- iOS Simulator Debug、Release 构建已经通过，iPhone 紧凑布局和 iPad 分栏布局均已手动验收。
- 已生成并接入深蓝忍者与青绿色翻译气泡组成的正式 App 图标。
- 项目目录、Xcode 工程、Target、Scheme、App 显示名称和 Bundle ID 均已统一为 `LangNinja`。
- 代码已发布到 GitHub；`main` 保存当前稳定基线，日常开发在 `dev0.0.1` 分支继续。
- 工程已经收口为 iOS/iPadOS，避免误选纯 Mac 目标导致 `No such module 'UIKit'`。
- 麦克风授权已改用原生 async API，修复授权回调跨 Actor 导致的 `EXC_BREAKPOINT`。
- 离线语音模型会先显式预留 locale，修复未订阅 transcription 资源的错误。
- 音频转换输入状态已封装为线程安全对象，Swift 6 并发警告已消除。
- 内置领域只在版本变化时初始化，不再在每次启动时重复查询和保存。
- Instruments 启动采样约 0.4 秒进入 SwiftUI 初始化；Xcode 首次构建和模拟器安装不计入 App 启动时间。
- 翻译页已经改为统一输入器，不再打开独立的文字/语音表单。
- 文字输入点击发送；语音输入再次点击停止后自动翻译并保存。
- 用户会话和翻译记录使用 SwiftData 保存在本地，业务云端不保存会话。
- 本地真实模型调用已经通过，项目和 iOS App 中没有保存 API Key。
- 本地代理使用被 Git 忽略的 `server/.env.local` 保存 LangNinja 独立开发 Key。

LangNinja 当前使用自己的独立开发 Key，与 Jingsen LearningCenter 无关。Key
位于被忽略且权限受限的 `server/.env.local`；不要把它加入 Xcode、提交到 Git
或发送到聊天中。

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

iOS 26.1 模拟器运行时已经安装，项目已通过通用 iOS Simulator Debug 构建。真实语音输入仍需要连接一台开启开发者模式的 iPhone 验证。

## 移动端布局

- iPhone：底部标签栏、单列会话列表、点击后进入翻译页。
- iPad：标签可适配为侧栏，会话使用列表/详情双栏，领域库使用自适应网格。
- 翻译页：双方内容左右对齐为气泡；同一个底部输入器支持键盘和麦克风。
- 输入器：先选择“我 / 对方”，文字点发送；语音再次点击停止后直接翻译，不打开二级页面。
- 表单页：创建、保存等主操作固定在底部；内容在 iPad 上保持适合阅读的最大宽度。
- 所有布局使用 Dynamic Type、系统颜色、系统间距和原生导航组件。

## 目录

```text
LangNinja/
├── LangNinja/
│   ├── App/             App 入口与根导航
│   ├── Features/        领域库与翻译会话
│   ├── Models/          SwiftData 数据模型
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

正式版不会把 API Key 写入 iOS App，也不会提交密钥文件。计划由无状态服务端代理请求，并关闭请求正文日志；模型提供方是否支持零保留仍需在上线前确认。翻译时原文会被发送到翻译服务，但 App 自己不会把会话上传到业务云端。

### 服务选择

App 启动时按以下顺序选择翻译服务：

1. `LANGNINJA_TRANSLATION_PROXY_URL` 环境变量或 Release 的 `TRANSLATION_PROXY_URL` 构建设置。
2. 仅 Debug：`LANGNINJA_VPAI_API_KEY` 开发直连。
3. 没有配置时回落到本地演示。

Release 构建不会读取直连 API Key。代理 URL 不是秘密，可以写入 Release 构建设置。

### Debug 开发直连

在 Xcode 的 `Product → Scheme → Edit Scheme → Run → Arguments` 中添加环境变量：

```text
LANGNINJA_VPAI_API_KEY=<新的测试 Key>
LANGNINJA_VPAI_BASE_URL=https://api.vveai.com/v1
LANGNINJA_VPAI_MODEL=gpt-5.6-luna
```

只有 API Key 是必填项。环境变量不会写入工程；不要把 Key 放进 Info.plist、Swift 文件或 `.xcconfig`。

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

1. 在 Xcode 中按一次 `⌘R`，重新验证中文、日文离线模型准备和实时识别。
2. 确认会话页显示“在线翻译”，完成日/中、英/中、韩/中的真实领域翻译验收。
3. 连接真机，验证真实麦克风输入和设备端语音识别效果。
4. 补齐核心单元测试和 UI 测试。
5. 部署无状态代理，增加速率限制、费用告警和 App Attest/DeviceCheck。
6. 完成隐私复核后准备内部 TestFlight。

详细进度见 [TODO.md](TODO.md)。
