# LangNinja TODO

更新日期：2026-07-31

## 当前状态

- `0.9.0` 本地 MVP 已定稿，里程碑 2 已完成。
- 会话、领域、本地保存、归档、删除、自动标题和统一翻译输入器已接通。
- 原生语音识别已接入真实安装状态、下载进度、跨页面任务和持久预留，并通过真机验收。
- 真机与 TestFlight 已改为通过 HTTPS 直接调用 v-pai；独立测试 Key 由 Git 忽略的私有构建配置注入。
- iOS 26.1 模拟器运行时已安装，并已创建 iPhone 17 Pro 与 11 英寸 iPad Pro 测试设备。
- iOS Simulator Debug、Release 构建已通过；iPhone 紧凑布局和 iPad 分栏布局均已手动验收。
- 工程目标已收口为 iOS/iPadOS，已消除误选纯 Mac 导致的 UIKit 编译错误。
- 工程版本号已锁定为 `0.9.0`（Build `1`）；`main` 与 `dev0.9.0` 保持同步。

## 里程碑 1：本地可启动 MVP（已完成）

目标：先在本机启动 App，完成“领域 → 翻译会话 → 本地记录 → 归档/删除”的完整本地闭环。

### 已完成

- [x] 明确产品边界：翻译工具，不是 AI 对话助手
- [x] 放弃自动语种识别；每个会话明确配置双方语言
- [x] 确定数据策略：用户翻译记录只保存在本地
- [x] 确定设计方向：SwiftUI 原生组件，简洁、克制、符合 iOS 设计规范
- [x] 确定领域策略：用户只选择或添加领域，术语与专家配置由系统维护
- [x] 调研 Jingsen LearningCenter 模型接入方式
- [x] 创建 Xcode 工程和 SwiftUI App 入口
- [x] 建立 SwiftData 本地数据模型
- [x] 实现会话列表、新建会话、会话详情
- [x] 实现归档、恢复和永久删除
- [x] 实现内置领域和自定义领域
- [x] 实现双向文字翻译本地演示
- [x] 建立可替换的翻译服务协议
- [x] 建立 OpenAI-compatible 翻译适配器
- [x] 默认模型设为 `gpt-5.6-luna`
- [x] 严格 JSON 翻译响应：只返回译文，不回答原文中的问题
- [x] 实现翻译服务自动选择：v-pai 直连 → 明确配置的代理 → 本地演示
- [x] 保留无状态翻译代理模板，并支持私有构建配置注入独立测试 Key
- [x] 增加请求大小、术语数量和上下文数量校验
- [x] 增加 45 秒超时、一次瞬时错误重试和用户可读错误
- [x] 禁用 URL Cache，并为代理响应设置 `Cache-Control: no-store`
- [x] 增加代理与本地服务器单元测试（5 项通过，不访问真实上游）
- [x] Debug 和 Release 配置曾通过 Catalyst 构建；当前工程已收口为 iOS/iPadOS
- [x] 首次翻译后自动生成便于识别的会话名称
- [x] 将双方文字与语音入口合并为会话页底部轻量输入器
- [x] 使用分段选择器切换“我 / 对方”，自动确定原文语言和翻译方向
- [x] 文字输入直接发送；语音再次点击停止后自动翻译并保存
- [x] 移除重复的语音按钮、键盘按钮和二级输入表单
- [x] 接入 iOS 26 `SpeechAnalyzer` 原生设备端语音识别
- [x] 将领域术语作为原生语音识别上下文
- [x] 修复麦克风授权回调跨 Actor 导致的 `EXC_BREAKPOINT`
- [x] 改用 `AVAudioApplication` 原生 async 麦克风授权，移除不需要的旧式 Speech 授权请求
- [x] 消除音频转换输入回调的 Swift 6 并发警告
- [x] 在下载和使用模型前显式预留 Speech locale，修复 `not subscribed to transcription` 错误
- [x] 将语音模型错误改为中文提示，并与翻译错误区分
- [x] 新增“设置 → 语音模型”，显示检查、下载、已安装、不支持和失败状态
- [x] 将模型下载与录音拆分；录音只使用系统确认已经安装的模型
- [x] 模型未准备时点击麦克风，提示语音暂时不可用并自动开始后台下载
- [x] 改用 `SpeechTranscriber.installedLocales` 确认本机确实存在目标语言模型
- [x] 只有 `installedLocales` 与 `AssetInventory.Status.installed` 同时通过才判定模型已安装
- [x] 使用 Apple `Progress` 展示语音模型真实下载百分比
- [x] 在设置页说明模型可能由 iOS 预装、此前使用或其他 App 下载后共享
- [x] 修复 `.record` 搭配 `.spokenAudio`、`.duckOthers` 导致的 CoreAudio `-50` 错误
- [x] 麦克风录音前先读取权限三态，仅在尚未决定时调用系统权限请求
- [x] 将 `AVAudioEngine` tap 回调移出 `MainActor`，修复首帧音频触发的并发断言
- [x] 下载任务由全局服务持有，切换标签或页面后继续下载和更新状态
- [x] 持久记录请求过的语言，App 重启或回到前台时恢复预留和未完成下载
- [x] 不再为下载新语言自动释放已经保留的语音 locale
- [x] 将内置领域初始化版本化，避免每次启动重复查询和保存
- [x] 使用 Instruments 验证启动过程，约 0.4 秒进入 SwiftUI 初始化阶段
- [x] 在新建会话内新增领域，并自动选中新领域
- [x] 重构为 iPhone/iPad 自适应原生布局
- [x] iPhone 使用单列推进导航、底部标签和安全区主操作
- [x] iPad 使用会话列表/详情分栏和自适应领域网格
- [x] 在 iPhone 尺寸验收紧凑宽度布局
- [x] 在 iPad 模拟器验收常规宽度与会话分栏布局
- [x] 生成忍者卡通头像并接入正式 1024×1024 App Icon
- [x] 将项目目录及全部产品命名统一为 `LangNinja`
- [x] 初始化 GitHub 仓库，建立稳定 `main` 分支
- [x] 将 `0.9.0` 定稿同步到 `main` 与 `dev0.9.0`，清理旧开发分支
- [x] 翻译记录使用双方对齐的移动端气泡布局
- [x] 统一输入器固定在底部安全区，并限制 iPad 宽屏输入宽度
- [x] 通过 Mac Catalyst 完成本地构建和启动验证
- [x] 安装 iOS 26.1 Universal Simulator 运行时
- [x] 创建 `LangNinja iPhone 17 Pro` 和 `LangNinja iPad Pro 11` 模拟器
- [x] 通过通用 iOS Simulator Debug、Release 构建
- [x] 用户手动启动 iPhone 模拟器并确认主要 UI 基本正常
- [x] 移除纯 Mac 运行目标，修复误选目标时的 `No such module 'UIKit'`
- [x] 保留本地代理实现，并兼容 Jingsen LearningCenter 的环境变量名称
- [x] 保持 Xcode Scheme 中的本地代理 URL 关闭
- [x] 移除不再需要的本地网络权限和 ATS 例外，直连接口使用 HTTPS
- [x] 真实调用 `gpt-5.6-luna` 完成日语→中文棒球翻译
- [x] 确认真实接口支持 JSON response format 与自动会话标题
- [x] 改为 Debug、Release 和 TestFlight 统一直连 v-pai，不依赖 Mac 本地代理
- [x] 使用被 Git 忽略的 `Secrets.xcconfig` 注入独立测试 Key
- [x] 验证 Debug 与 Release 真机构建均正确注入 Key

## 里程碑 2：核心功能验收（已完成）

- [x] 在 iPhone 模拟器验证麦克风授权不再发生 `EXC_BREAKPOINT`
- [x] 在真机完成 v-pai 直连端到端翻译验收
- [x] 使用真实接口完成日/中、英/中、韩/中的领域翻译验收
- [x] 在真机设置页核验中文、日文、英文和韩文模型显示“已安装”
- [x] 在真机验证下载百分比会更新，切换页面后下载和进度继续
- [x] 在真机重启 App，确认已安装模型不重复下载并仍显示“已安装”
- [x] 在真机验证真实麦克风输入、端侧识别和停止后自动翻译
- [x] 验收拒绝麦克风权限、网络离线、超时和接口限流时的错误提示与恢复

## 里程碑 3：内部 TestFlight

- [ ] 增加朗读译文
- [ ] 增加核心模型、服务选择和本地持久化单元测试
- [ ] 增加创建会话、翻译、归档和删除 UI 测试
- [ ] 为 TestFlight 直连测试 Key 配置额度、费用告警和轮换策略
- [ ] 确认 v-pai 数据保留政策并复核 App Privacy 清单和隐私标签
- [ ] 检查启动画面、显示名称和应用分类
- [x] 将 App 版本号锁定为 `0.9.0`、构建号设为 `1`
- [ ] 在 Apple Developer 与 App Store Connect 确认正式 Team 和 Bundle ID
- [ ] 使用真机 Release 构建并完成 Xcode Archive 验证
- [ ] 上传构建到 App Store Connect 并邀请内部测试用户

## 里程碑 4：App Store 发布

- [ ] 根据内部 TestFlight 反馈修复崩溃和关键体验问题
- [ ] 准备隐私政策、支持页面和联系信息
- [ ] 准备 iPhone/iPad 商店截图、应用说明、关键词和审核备注
- [ ] 在 App Store Connect 完成 App Privacy、年龄分级和出口合规问卷
- [ ] 说明麦克风用途、端侧语音模型以及翻译服务的数据流
- [ ] 提交 App Review，并处理审核反馈

## 后续版本候选

- [ ] 增加相机与图片文字识别
- [ ] 增加本地领域专家配置生成
- [ ] 规划账号和端到端加密同步；当前版本继续只保存在本地

## 下次恢复开发

1. 补齐核心模型、服务选择、本地持久化单元测试和关键 UI 测试。
2. 配置测试 Key 额度、费用告警和轮换策略。
3. 确认 v-pai 数据保留政策，并复核 App Privacy 清单和隐私标签。
4. 在 Apple Developer 与 App Store Connect 确认正式 Team 和 Bundle ID。
5. 使用真机 Release 配置完成 Xcode Archive 验证。
6. 上传 `0.9.0` Build `1`，邀请首批内部 TestFlight 测试者。

## 模型接口

参考 Jingsen LearningCenter，当前按 OpenAI-compatible 形式设计：

- Base URL：`https://api.vveai.com/v1`
- Bearer API Key
- Model ID：`gpt-5.6-luna`
- `POST /chat/completions`
- 使用 `response_format: {"type":"json_object"}`
- [x] 真实接口已确认支持 `gpt-5.6-luna` 和 JSON response format
- [x] 当前选择非流式响应：翻译结果短，优先保证完整 JSON
- [x] 客户端和代理请求超时为 45 秒
- [x] 对超时、429 和部分 5xx 执行一次重试
- [ ] 确认并配置生产限流规则与费用告警
- [ ] 确认 v-pai 是否提供零保留/关闭请求日志能力
- [ ] 根据最终数据保留政策复核 App Privacy 清单和 App Store 隐私标签

当前测试 Key 会进入真机和 TestFlight 构建产物，但不会提交到仓库。HTTPS 防止网络
明文传输；客户端 Key 仍可能被提取，因此需要额度限制、费用告警和定期轮换。

首次翻译时返回可选的 `session_title`，用于生成会话名称；该字段是列表元数据，不会作为对话内容展示。离线演示服务会用本地规则生成名称。

当前接口选择顺序：

1. 私有构建配置存在 v-pai Key 时直接连接真实接口。
2. 明确配置代理 URL 时使用 `ProxyTranslationService`。
3. 其余情况使用 `DemoTranslationService`。

Debug 和 Release 都读取同一个 Git 忽略的私有构建配置。当前已验证两种构建均正确
注入独立测试 Key，并已完成真机多语言与语音翻译验收。
