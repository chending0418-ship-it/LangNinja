# LangNinja Translation Proxy

这是一个无状态的边缘代理模板。它接收结构化翻译请求，在服务端构建严格提示词，并把 v-pai/OpenAI-compatible 响应规范化为：

```json
{
  "translation": "译文",
  "session_title": "可选会话标题"
}
```

代理代码不会记录请求正文，也返回 `Cache-Control: no-store`。部署平台和上游模型提供商的日志、数据保留政策仍需分别确认。

## 配置

复制 `wrangler.toml.example` 为 `wrangler.toml`，然后把 API Key 保存为平台 Secret：

```bash
wrangler secret put VPAI_API_KEY
```

不要把 API Key 写进 `wrangler.toml`、iOS 工程或 Git。

## 本地联调

本地代理不需要安装 npm 依赖，并兼容两组环境变量：

- LangNinja：`VPAI_API_KEY`、`VPAI_BASE_URL`、`VPAI_MODEL`
- Jingsen LearningCenter：`OPENAI_API_KEY`、`OPENAI_BASE_URL`、`MODEL_NAME`

推荐为 LangNinja 使用独立的新 Key。复制 `.env.example` 为 `.env.local`，只在
本机填写：

```text
VPAI_API_KEY=<新 Key>
VPAI_BASE_URL=https://api.vveai.com/v1
VPAI_MODEL=gpt-5.6-luna
```

`.env.local` 已被仓库根目录的 `.gitignore` 排除，不要把它加入 Xcode 工程。
启动命令：

```bash
node --env-file=server/.env.local server/local-server.js
```

如果 Jingsen LearningCenter 的 `.env` 已经替换为全新的凭据，可以直接从
LangNinja 项目根目录启动：

```bash
node \
  --env-file="/path/to/Jingsen-LearningCenter-V1/.env" \
  server/local-server.js
```

代理仅监听 `127.0.0.1:8787`，不会打印凭据或请求正文。不要使用曾经出现在
截图、日志或提交记录中的旧 Key。

然后在 Xcode 中打开：

`Product → Scheme → Edit Scheme → Run → Arguments`

启用已经预置但默认关闭的环境变量：

```text
LANGNINJA_TRANSLATION_PROXY_URL=http://127.0.0.1:8787
```

再次运行 App 后，会话页的服务模式应显示“在线翻译”。完成联调后关闭该环境
变量，即可回到“本地演示”。

## 接口

- `GET /health`
- `POST /v1/translate`

生产发布前还需要在平台侧配置速率限制、费用告警，并接入 App Attest 或 DeviceCheck，避免公开代理被滥用。

## 测试

测试不访问网络，也不需要安装 npm 依赖：

```bash
npm test
```
