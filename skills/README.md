# Docklet Bridge Skills

这四份说明帮助 Agent 在手机上展示交互表单、交付文件、读取上传的附件和排查传输问题。附件功能需要 Bridge 托管当前会话。独立启动的 Agent 也可通过本机 `docklet ui` 在 Android 打开临时表单。Skills 只包含 Markdown，安装时不会启动 Bridge 或配对手机。Neovim 是可选集成，详见[独立运行](../docs/remote-sync-design.md#独立运行)。

| Skill | 用途 |
| --- | --- |
| [docklet-bridge](docklet-bridge/SKILL.md) | 使用 CLI 展示 A2UI 表单，判断当前会话能否使用附件功能 |
| [docklet-bridge-media](docklet-bridge-media/SKILL.md) | 将本地文件显示为卡片，或提供按需下载的链接 |
| [docklet-bridge-attachments](docklet-bridge-attachments/SKILL.md) | 读取消息中引用的手机上传文件 |
| [docklet-bridge-doctor](docklet-bridge-doctor/SKILL.md) | 排查卡片缺失、文件过大或附件打不开 |

## 安装

使用 [Skills CLI](https://github.com/vercel-labs/skills) 从 Docklet 主仓库安装。在交互界面选择要使用的 Agent。旧版用户请先备份个人改动，移除旧版四个 Skill 后按新名称安装。

```bash
npx skills add DDGRCF/docklet -g \
  --skill docklet-bridge --skill docklet-bridge-media \
  --skill docklet-bridge-attachments --skill docklet-bridge-doctor
```

只给 Codex 安装时，在命令末尾加 `-a codex`。如果已经检出本仓库，在仓库根目录把 `DDGRCF/docklet` 换成 `.`。去掉 `-g` 可改为项目级安装。

## 核对安装来源

- 仓库中的维护位置为 `skills/<名称>/SKILL.md`。在仓库根目录运行 `npx skills add . --list` 可预览可安装项。
- 运行 `npx skills list -g` 检查全局安装。Codex 的共享目录为 `~/.agents/skills/`，项目级目录为 `.agents/skills/`。
- 如果之前从插件仓库安装，请用上面的 Docklet 命令重新安装。独立复制的文件不会随源码更新。

## 附件示例

在助手回复正文中使用下列语法。这里用代码块展示格式，实际投递时去掉代码块，换成已生成且允许分享的文件。

```markdown
![测试报告](file:///tmp/report.pdf)
[下载构建包](file:///tmp/build.apk)
```

第一行请求生成附件卡片，第二行只提供下载链接。手机上传的附件按消息给出的 `@.docklet/attachments/...` 路径读取，相对于会话工作目录。

## 维护

修改媒体行为时，同步更新对应的 Skill 和主仓库的 `CHANGELOG.md`。检出子模块后可在 `server/src/bridge/` 核对实现。媒体大小和格式见 `media.rs`，卡片生成见 `media/attachments.rs`，上传落盘见 `media_upload.rs`，普通文件下载见 `workspace_browse.rs`。
