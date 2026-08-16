# LangNinja：邀请朋友通过 TestFlight 测试

本文用于把 LangNinja 的真实测试版本分发给朋友。朋友不需要连接开发者的 Mac，
也不需要安装 Xcode；他们通过 TestFlight 安装 App，App 会通过 HTTPS 直接调用
v-pai 的 `gpt-5.6-luna`。

## 当前项目配置

- App 名称：`LangNinja`
- Bundle ID：`com.jasonchan.LangNinja`
- 当前版本：`0.9.0`
- 当前构建号：`1`
- 最低系统：iOS/iPadOS 26.0
- 翻译模式：App 直接连接 v-pai
- v-pai Key：由本机私有的
  `LangNinja/Config/Secrets.xcconfig` 注入 Release/TestFlight 构建
- 会话和翻译记录：只保存在测试者设备本地
- 发送到 v-pai 的数据：待翻译文字、语言方向、领域背景、术语和少量最近翻译上下文

## 开始前检查

### Apple 账号

需要有效的 Apple Developer Program 会员资格，并能登录：

- [Apple Developer](https://developer.apple.com/account/)
- [App Store Connect](https://appstoreconnect.apple.com/)

### v-pai 测试 Key

归档前确认下面的本地文件存在：

```text
LangNinja/Config/Secrets.xcconfig
```

文件格式：

```text
VPAI_API_KEY = <独立测试 Key>
```

不要把真实 Key 写进本文、源码、提交记录或聊天。该文件已经被 Git 忽略，但 Key
会进入 TestFlight 的 App 构建产物。HTTPS 可以避免普通网络抓包看到明文 Key，
但无法阻止专业人员从客户端运行时提取 Key。因此邀请朋友前应当：

- 使用专门的测试 Key，不与其他项目共用
- 在 v-pai 后台设置额度或消费上限
- 开启费用和异常流量告警
- 记录测试开始时间，测试结束后轮换或撤销 Key
- 首轮优先使用邮箱邀请，不要立即公开邀请链接

### Xcode

打开 `LangNinja.xcodeproj`，检查：

1. Target 为 `LangNinja`。
2. `Signing & Capabilities` 已选择正确的 Team。
3. Bundle Identifier 为 `com.jasonchan.LangNinja`。
4. Scheme 中的 `LANGNINJA_TRANSLATION_PROXY_URL` 保持关闭。
5. Release 构建能够成功完成。

## 第一次创建 App Store Connect App

如果 App Store Connect 里还没有 LangNinja：

1. 登录 [App Store Connect](https://appstoreconnect.apple.com/)。
2. 打开 `Apps`。
3. 点击 `+`，选择 `New App`。
4. 建议填写：

   - Platforms：`iOS`
   - Name：`LangNinja`
   - Primary Language：`Simplified Chinese`
   - Bundle ID：`com.jasonchan.LangNinja`
   - SKU：例如 `langninja-ios`
   - User Access：按团队需要选择

5. 创建 App。

如果列表中找不到 Bundle ID，先到 Apple Developer 的
`Certificates, Identifiers & Profiles` 确认该 Identifier 已注册到当前 Team。

Apple 官方说明：
[创建 App 记录](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)

## 从 Xcode 上传 TestFlight Build

每次重新上传，都必须使用新的 Build Number。第一次可以使用 `1`，下一次依次改为
`2`、`3`。

1. 在 Xcode 选中项目和 Target。
2. 在 `General` 中确认：

   - Version：`1.1.0`
   - Build：`1`（如果曾上传过同版本 Build `1`，请先改为 `2`）

3. 顶部运行目标选择 `Any iOS Device (arm64)`，不要选择 Simulator。
4. 执行 `Product → Archive`。
5. 等待 Xcode Organizer 打开。
6. 选择最新 Archive。
7. 点击 `Distribute App`。
8. 选择 `App Store Connect`。
9. 选择 `Upload`，按提示继续。
10. 确认签名、Bundle ID、版本号和构建号无误，然后上传。
11. 回到 App Store Connect 的 LangNinja → `TestFlight`，等待 Build 完成处理。

上传后不会立刻出现。Apple 处理完成后通常会通过邮件通知；如果状态是
`Processing`，先等待处理，不要立即重复上传相同 Build Number。

Apple 官方说明：
[上传 Build](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)

## 填写 TestFlight 测试信息

进入 App Store Connect → LangNinja → `TestFlight`，填写：

- Beta App Description
- Feedback Email
- Contact Information
- What to Test
- Export Compliance 信息

“What to Test”可以先使用：

```text
请重点测试：
1. 中文、日语、英语或韩语的双向文字翻译。
2. 棒球、足球、艺术等领域术语是否准确。
3. 设置页面下载语音模型后，语音输入是否可用。
4. 拍照或选择照片后，能否识别、选择、编辑文字并翻译。
5. 录制或选择含清晰语音的视频后，能否提取音频、生成时间轴并翻译。
6. 会话名称是否只在首次翻译后自动生成。
7. 会话本地保存、归档、恢复和删除是否正常。
8. 如果发生翻译失败、界面异常或崩溃，请通过 TestFlight 截图反馈。
```

关于出口合规和加密问题，应根据当前 App 实际使用的 HTTPS、系统加密能力及 Apple
页面提示如实填写；如果不确定，不要随意猜测。

## 建立测试分组

Apple 当前要求：建立 External Testing 分组前，先建立一个 Internal Testing 分组。

### Internal Testing

内部测试者必须是 App Store Connect 团队用户。普通朋友通常不应该被添加为内部用户，
因为这会给他们 App Store Connect 权限。

1. 在 `TestFlight → Internal Testing` 点击 `+`。
2. 创建分组，例如 `Internal`。
3. 如有真正参与开发的团队成员，可以添加到该分组。

### External Testing

普通朋友应使用 External Testing：

1. 在 `TestFlight → External Testing` 点击 `+`。
2. 创建分组，例如 `Friends`。
3. 点击 `Add Builds`。
4. 选择刚上传的 LangNinja Build。
5. 填写 `What to Test`。
6. 开启或关闭 `Automatically notify testers`。
7. 点击 `Submit Review`，提交 TestFlight App Review。

第一个外部测试 Build 通常需要完整的 TestFlight Beta Review；同一版本的后续 Build
可能不再需要完整审核。审核通过后才能向外部朋友分发。

Apple 官方说明：
[邀请外部测试者](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers)

## 邀请朋友

### 推荐：邮箱邀请

首轮小范围测试建议使用邮箱：

1. 打开 `TestFlight → External Testing → Friends`。
2. 在 Testers 旁点击 `+`。
3. 选择通过 Email 添加。
4. 输入朋友的邮箱地址。
5. 发送邀请。

朋友会收到 Apple 的 TestFlight 邀请邮件。

### 公开链接

测试稳定后可以建立 Public Link：

1. 打开 `TestFlight → External Testing → Friends`。
2. 点击 `Create Public Link`。
3. 建议设置测试人数上限。
4. 如有需要，设置设备和系统版本条件。
5. 复制链接并发给朋友。

任何拿到公开链接的人都可能继续转发，因此启用公开链接前，必须先配置 v-pai Key
的额度和费用告警。不再需要时应立即关闭公开链接。

## 朋友需要怎么操作

把下面的内容直接发给朋友：

```text
1. 在 App Store 安装 TestFlight。
2. 打开邀请邮件或邀请链接，接受 LangNinja 测试。
3. 在 TestFlight 中安装 LangNinja。
4. 首次打开后，进入“设置 → 语音模型”。
5. 下载准备使用的两种语言模型，例如简体中文和日语；页面会显示真实进度。
6. 创建会话，选择双方语言和交流领域。
7. 确认会话顶部显示“v-pai 直连”。
8. 分别测试文字输入、语音输入以及媒体入口中的拍照、选择照片、录制视频和选择视频。
9. 视频首版最长 3 分钟、最大 500 MB；处理期间请保持 App 在前台。
10. 如果出现问题，可以在 TestFlight 中提交反馈，或在 App 内截图后提交。
```

如果模型尚未准备好就点击麦克风，App 会提示语音暂时不可用，并自动开始下载对应模型；
下载完成后再点击一次麦克风。下载时可以切换到其他页面，任务不会取消；安装完成后，
重新打开 App 不需要再次下载。

## 建议朋友测试的内容

- 中文 → 日语、日语 → 中文
- 中文 → 英语、英语 → 中文
- 中文 → 韩语、韩语 → 中文
- 普通交流和棒球、足球、艺术领域的术语
- “我 / 对方”切换后的语言方向
- 首次翻译后的自动会话名称
- 连续多轮翻译的上下文一致性
- 会话关闭后重新打开，记录是否仍然存在
- 归档、恢复和永久删除
- 无网络、弱网络和 v-pai 返回错误时的提示
- 语音模型下载、麦克风授权、开始和停止录音
- 拍照和选择照片后的 OCR、文字选择、编辑与翻译
- 录制和选择视频后的音轨提取、时间轴、分段翻译、取消与失败恢复
- 30 秒、1 分钟和 3 分钟视频，以及无音轨、静音、超时长和超体积提示
- iPhone 和 iPad 的界面布局

反馈至少包含：

- 设备型号
- iOS/iPadOS 版本
- LangNinja Version 和 Build
- 双方语言
- 选择的领域
- 原文、实际译文和期望译文
- 是否使用语音输入
- 是否使用照片或视频，以及媒体时长和文件大小
- 截图或 TestFlight 崩溃反馈

## 发布新测试版本

修复问题后：

1. 增加 Xcode Build Number。
2. 重新执行 `Product → Archive`。
3. 上传新的 Build。
4. 在 App Store Connect 把新 Build 添加到 `Friends` 分组。
5. 填写本次变更和重点测试内容。
6. 通知测试者更新。

每个 TestFlight Build 最长可测试 90 天。到期或测试结束后，可以停止该 Build 的测试，
关闭 Public Link，并轮换 v-pai 测试 Key。

## 官方参考

- [TestFlight 概览](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
- [创建 App 记录](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)
- [上传 Build](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
- [邀请外部测试者](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers)
