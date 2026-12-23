---
name: sidekick-bridge
description: Docklet Bridge 远程会话的媒体和附件入口。用户要求发截图、录屏、文档或安装包到手机，或消息中含有 @.sidekick/attachments/ 引用时使用。Use for file delivery and uploads in Docklet Bridge sessions.
---

# Docklet Bridge

Bridge 在电脑上管理远程会话。只要当前会话已由 Bridge 托管，原生 Agent 和终端会话都可以使用媒体通道，无需安装 Neovim。仅凭环境变量或终端类型无法确认手机能否看到当前会话。

## 选择对应的 Skill

- 用户要在手机上查看生成物时，使用 `sidekick-bridge-media`。要生成卡片，在助手正文中写 `![名称](file:///绝对路径)`。普通链接 `[名称](file:///绝对路径)` 供用户按需打开。
- 用户消息末尾含 `@.sidekick/attachments/...` 时，使用 `sidekick-bridge-attachments`，按会话工作目录读取指定文件。
- 文件没有出现在手机上或上传的附件打不开时，使用 `sidekick-bridge-doctor`。

## 交付前检查

1. 只引用允许分享的文件。正文中的部分本地路径会自动生成卡片，举例时使用代码块。
2. 确认 Bridge 运行账号可以读取该普通文件。工作区外使用绝对路径，链接中的空格写成 `%20`。不要在正文粘贴 base64、凭据或私钥。
3. 如果无法确认会话是否接入 Bridge，请先核对会话来源。不要把写出路径当作手机已收到文件的证明。
