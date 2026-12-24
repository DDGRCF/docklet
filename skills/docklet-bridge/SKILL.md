---
name: docklet-bridge
description: 在 Docklet 手机会话中收发附件、排查传输问题，或用 docklet ui 在 Android 展示 A2UI 表单。
---

# Docklet Bridge

- 发文件到手机用 `docklet-bridge-media`。
- 读取 `@.docklet/attachments/...` 用 `docklet-bridge-attachments`。
- 卡片缺失或附件打不开用 `docklet-bridge-doctor`。

## 在手机上展示交互表单

普通问答用原生提问。需要多字段或多个操作按钮时用 `docklet ui`。托管 Agent 默认回到原会话，无绑定时新建临时会话。指定目标须同时传 `--id` 和 `--conv`，不猜测会话。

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

- 根 `Column` 必须包含标题 `Text`。可加 `Divider`、`TextField` 和 `ChoicePicker`，多选用 `variant: multipleSelection`。字段必填，路径为 `/字段ID`。末尾放 1–4 个按钮，各自引用独立标签，`context` 绑定全部字段。
- `--wait` 默认等 5 分钟。仅在 `ok` 且 `ui.state == "answered"` 时取 `ui.event.action` 的 `name` 和 `context`。表单答复不替代授权。
- 动态更新时省略 `--wait`。同一目标下用 `ui.ticket` 和最新 `ui.revision` 调用 `update`（全量替换并清空草稿）、`poll` 或 `close`。票据只留本地。
