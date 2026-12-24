---
name: docklet-bridge
description: Docklet Bridge 远程会话的媒体、附件和交互表单入口。需要通过 docklet ui 让用户在手机上选择、填写或更新 A2UI 表单时使用。用户要求发截图、录屏、文档或安装包到手机，或消息中含有 @.docklet/attachments/ 引用时使用。Use for file delivery and uploads in Docklet Bridge sessions.
---

# Docklet Bridge

Bridge 在电脑上管理远程会话。只要当前会话已由 Bridge 托管，原生 Agent 和终端会话都可以使用媒体通道，无需安装 Neovim。仅凭环境变量或终端类型无法确认手机能否看到当前会话。

## 选择对应的 Skill

- 用户要在手机上查看生成物时，使用 `docklet-bridge-media`。要生成卡片，在助手正文中写 `![名称](file:///绝对路径)`。普通链接 `[名称](file:///绝对路径)` 供用户按需打开。
- 用户消息末尾含 `@.docklet/attachments/...` 时，使用 `docklet-bridge-attachments`，按会话工作目录读取指定文件。
- 文件没有出现在手机上或上传的附件打不开时，使用 `docklet-bridge-doctor`。

## 在手机上展示交互表单

在 Android 上收集多个参数、提供不同操作按钮或更新同一张表单时，用本机 `docklet ui`。普通问答沿用 Agent 原生提问。手机需配对并连接。先确认 `docklet capabilities` 包含 `commands.ui`，且 `docklet status` 返回的 `status.a2ui_v091` 为真。

- Bridge 启动的原生 Agent 继承会话绑定，表单显示在原会话。
- 自行启动的 Agent 没有绑定时，执行相同命令会在手机的会话列表里创建独立临时会话。
- 已知目标会话和对话时，可同时指定 `--id` 和 `--conv`。不要按目录或最近使用时间猜测目标。

```bash
docklet ui --stdin --wait <<'JSON'
{"op":"open","components":[
  {"id":"root","component":"Column","children":["title","scope","send"]},
  {"id":"title","component":"Text","variant":"h2","text":"测试计划"},
  {"id":"scope","component":"ChoicePicker","label":"验证范围","value":{"path":"/scope"},"options":[{"label":"会话","value":"chat"},{"label":"附件","value":"files"}]},
  {"id":"label","component":"Text","text":"确认选择"},
  {"id":"send","component":"Button","child":"label","action":{"event":{"name":"plan","context":{"scope":{"path":"/scope"}}}}}
]}
JSON
```

- 按 `root.children` 顺序排版，至少提供一段标题 Text。可添加 Divider、必填 TextField 和 ChoicePicker。多选设 `variant` 为 `multipleSelection`。字段用 `label` 和 `value.path`，路径为 `/字段ID`。最后放一至四个 Button，各自引用独立的 Text 标签，事件 context 绑定所有字段。不要索取密码或令牌。
- `--wait` 在本地等待，默认五分钟，输出结果后自动尝试关闭表单。只在 `ok` 为真且 `ui.state` 为 `answered` 时读取 `ui.event.action.name` 和 `ui.event.action.context`。上例选择「会话」会返回事件 `plan` 和 `{"scope":["chat"]}`。取消、超时或失败时停止，不自动重发。表单只收集输入，发布、部署等授权仍按原流程确认。
- 需要更新内容时省略 `--wait`，保存返回的 `ui.ticket` 和 `ui.revision`。后续沿用同一目标，通过标准输入传入 `op`、`ticket`、`revision`。用 `update` 加完整 `components` 替换界面并使用新版本号，旧草稿会清空。用 `poll` 读取结果，`close` 关闭。不要将票据写入聊天正文。

## 交付前检查

1. 只引用允许分享的文件。正文中的部分本地路径会自动生成卡片，举例时使用代码块。
2. 确认 Bridge 运行账号可以读取该普通文件。工作区外使用绝对路径，链接中的空格写成 `%20`。不要在正文粘贴 base64、凭据或私钥。
3. 如果无法确认会话是否接入 Bridge，请先核对会话来源。不要把写出路径当作手机已收到文件的证明。
