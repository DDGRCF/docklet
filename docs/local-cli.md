# Docklet 本地 CLI

桌面程序、编辑器和脚本都可以启动同一个命令，通过标准输入和标准输出传递 JSON。CLI 连接当前用户的 Bridge Unix socket。它不启动服务，不连接 Relay，不需要手机配对或 Neovim。发送消息仍会由目标 Agent 处理，可能产生用量。

## 从仓库运行

在 Docklet 主仓库执行。已有新版构建时跳过第一行。

```bash
PATH="$HOME/.cargo/bin:$PATH" make -C server lab-build
./scripts/docklet --help
./scripts/docklet capabilities
./scripts/docklet status
./scripts/docklet sessions --cwd "$PWD"
```

需要直接使用 `docklet` 时，把本仓库的 `scripts/docklet` 软链接到 PATH 内的目录，或在程序里使用其绝对路径。安装到用户 bin 目录的脚本优先使用相邻的 lib/oms-v3 中的 Bridge。仓库脚本默认选较新的 debug 或 release 构建。固定版本时设置 `DOCKLET_BRIDGE_BIN` 指向可信的 Bridge 可执行文件。后台程序仍沿用内部名称 `sidekick-bridge`，等价的客户端入口为 `sidekick-bridge ctl --json`。

`capabilities` 无须服务在线。返回 CLI 契约版本 `version` 和命令表 `commands`。每个命令标注必填字段、可选字段、是否写入、是否持续输出和 `min_bridge_api`。运行时查看 `status.local_api`，缺失按 0 处理。工具是否安装、会话是否支持中断还需分别看 `tools` 和 `config`。新命令不会在旧 Bridge 上自动改成普通输入。

默认连接 `$XDG_RUNTIME_DIR/oms-v3/bridge.sock`，未设置时使用临时目录中的 `sidekick-bridge-<uid>.sock`。也可以在命令后加 `--socket PATH`。JSON 请求不能覆盖 socket。只把接口交给可信本地程序。能访问这个 socket 的进程能读取历史和终端内容，也能代表当前用户操作会话。不要把原始输出写到公共日志、传给远端模型或直接转发到网络端口。

## 在 Android 展示交互表单

先确认 `docklet capabilities` 中有 `commands.ui`，且 `docklet status` 的 `status.a2ui_v091` 为真。手机需配对并连接。可直接运行 [docklet-bridge 中的表单示例](../skills/docklet-bridge/SKILL.md#在手机上展示交互表单)。在仓库根目录也能用下列样例测试多选、文本输入和两个按钮。

```bash
./scripts/docklet ui --stdin --wait < server/tests/data/a2ui.json
```

通过 `--stdin` 传表单对象。使用 `docklet call` 时将它放在 `ui` 字段内，`wait` 是顶层布尔字段。显式目标需要同时提供 `--id` 和 `--conv`。未指定时，Bridge 新启动的原生 Agent 通过继承的环境变量绑定原会话。手动启动且没有绑定时，`open` 新建独立临时会话，不启动模型。每个会话同时容纳一张表单，最多四个独立会话。绑定残缺或失效会报错。

- `open` 提供 `components`，可选 `timeoutMs` 范围 1000 到 900000，默认 300000。请求最多 32 KiB、64 个组件、12 个必填字段、每个选择器 24 个选项、每个文本输入 4096 字节。只支持示例所用的基础组件及单选。
- `--wait` 在本机轮询。成功答复时 `ui.state` 为 `answered`，`ui.event.action.name` 是事件名，`context` 按字段 ID 返回文本字符串和选择值数组。取消为 `cancelled`，过期或失效返回错误。输出后 CLI 尝试关闭表单。按钮不触发命令或授权。
- 省略 `--wait` 时保存本地返回的 `ui.ticket` 和 `ui.revision`。沿用同一目标，将这两个值与 `op` 一起传入。用 `update` 传完整 `components`，清空旧草稿并取得新版本号，截止时间不变。用 `poll` 查询，等待中为 `pending`。读完或放弃时用 `close` 释放。不要把票据放进对话或公共日志。

## 命令表

字段名加两个短横线就是对应选项，例如 `--tool pi`。也可用 `docklet call` 从标准输入读取一个含 `cmd` 的 JSON 对象，发送后关闭标准输入。所有示例中的 ID 由运行时获取，不根据目录猜测目标。

| 命令 | 必填字段 | 可选字段 | 返回或效果 |
| --- | --- | --- | --- |
| capabilities | | | 离线命令表 |
| status | | | status 中的进程和接口信息 |
| tools | | | tools 数组，含安装状态和结构化历史支持 |
| workspaces | | | workspaces 数组，含 cwd 和名称 |
| files | cwd | query、limit | files.entries 是授权目录下的文件索引，truncated 表示扫描截断 |
| sessions | | tool、cwd | sessions 数组，按指定字段精确过滤 |
| session | id | | 单个 session，已结束时返回错误 |
| start | tool、cwd | resume、instance | 启动并返回 session。resume 是历史对话 ID |
| stop | id | | 关闭这个会话，禁止省略 id |
| history | | tool、cwd、limit | history 数组 |
| messages | tool、conv | after、limit | messages 数组和可选的 has_more |
| attachments | tool、conv | after、limit | 取本页 attachments、last_seq 和 has_more |
| upload | id、conv、file | | 只保存附件，返回 rel_path 和 media_id |
| download | media_id、output | | 按 ID 下载并校验，不覆盖已存在的文件 |
| send | id、conv、text | file | 提交原生消息，成功表示已投递 |
| watch | id、conv | after 和 anchor | 持续输出事件 |
| result | id、conv、after、anchor | | 取回指定工具结果的 output |
| config | id、conv | | config 中的模型、思考级别、运行状态和中断能力 |
| commands | id、conv | | commands 数组，来自 Agent 声明 |
| ui | ui | id、conv、wait | 在 Android 展示表单，读取按钮和输入值 |
| requests | id、conv | | requests 数组，当前待审批或待答复的请求 |
| respond | id、conv、reply | | 按原请求 ID 答复一次 |
| interrupt | id、conv | | 请求中断当前回合。用 watch 或 config 确认最终状态 |
| capture | id | lines | 终端 ANSI 快照和尺寸 |
| input | id、text | submit | 输入终端文本，带 --submit 时提交 |
| keys | id、keys | | CLI 传逗号分隔的按键，JSON 传字符串数组 |

`id` 取自 `session.id`，`conv` 取自 `session.conversation.id`。后端值 3 表示原生会话，1 和 2 分别表示 tmux 与 Zellij。原生会话应使用 send。会话尚未报告对话 ID 时重新查询。activity 的 1 到 5 分别代表空闲、工作中、等待审批、等待输入、出错。未报告的默认字段可能省略，不要把空闲当成会话已结束。

`limit` 默认 100，历史和消息最多 500，文件最多 1000。终端快照默认 2000 行，CLI 最多接受 10000 行。按键支持 enter、escape、tab、shift_tab、backspace、方向键 up/down/left/right、ctrl_c 和 ctrl_d。终端输出可能包含控制字符，按不可信数据处理。

## 附件

```bash
docklet upload --id "$sid" --conv "$conv" --file ./report.pdf
printf '%s' '请检查这个报告' | docklet send --id "$sid" --conv "$conv" --file ./report.pdf --stdin
docklet attachments --tool pi --conv "$conv"
docklet download --media-id "$media_id" --output ./received.pdf
```

前两行是两种用法，按需选一种。upload 只存文件，不向 Agent 提交消息。send 加 file 会先保存文件，再把 `@.docklet/attachments/…` 作为末尾独立段落随正文提交给目标 Agent。若文件已保存而发消息失败，文件仍在工作区。两者都要求 Bridge 本地接口 v1，只接受 1 字节至 16 MiB 的普通文件。文件按内容和文件名存放，重复上传同内容同名文件沿用同一路径。

attachments 仅列出该消息页内的卡片，按消息序号继续翻页。可用返回的 media_id 下载。媒体缓存被清理或服务重启时重新查消息。下载单个媒体最多 48 MiB，目标目录需已存在并支持硬链接。文件校验通过后才发布到指定路径。命令行接受 `--media-id` 或 `--media_id`，JSON 使用 `media_id`。

同机文件由 CLI 分块读写，经本用户 Unix socket 交给 Bridge。每块 256 KiB，最终校验 SHA-256。手机仍通过配对的加密连接和 Relay 传输。上传到工作区不会主动向手机推送文件。手机能否看到卡片取决于对应消息和会话同步。

## 订阅与答复

```bash
docklet watch --id "$sid" --conv "$conv"
# 在另一个终端执行
printf '%s' '请检查工作区中的变更' | docklet send --id "$sid" --conv "$conv" --stdin
docklet requests --id "$sid" --conv "$conv"
```

watch 首帧确认 session，随后逐行输出 JSON。带 seq 和 anchor 的帧是消息，draft 表示草稿，running 表示回合状态。带 request 的帧提示刷新 requests。订阅默认重放最近 40 条消息。断开后用最后确认的 `--after SEQ --anchor HASH` 一起恢复。遇到 reset 清空旧视图并接收新快照。result 为 true 的消息可用同一对参数查询工具输出。关闭管道或终止客户端可退订，断线不会自动停止 Agent。

审批和问题使用 respond。先核对 requests 中的请求内容、request_id、选项 ID 和用户意图。kind 为 1 时使用 approval，为 2 时使用 answers。取消使用 cancel。示例值仅用于说明格式。

```json
{"cmd":"respond","id":"SID","conv":"CONV","reply":{"kind":"answers","request_id":"q","items":[{"question_id":"q","selected_values":["B"]}]}}
```

每题回答一次，允许自定义时可用 custom_text。审批的 reply 形如 `{"kind":"approval","request_id":"a","decision":"reject"}`，decision 取自当前 approval_options 的 id。取消使用 `{"kind":"cancel","request_id":"q"}`。使用命令行选项时可将 reply 对象单独传给 `docklet respond --id "$sid" --conv "$conv" --stdin`。正文、答复优先走标准输入，避免出现在进程参数里。

## 程序接入

```python
import json
import subprocess

def call(cmd, **fields):
    proc = subprocess.run(
        ["docklet", "call"], input=json.dumps({"cmd": cmd, **fields}),
        capture_output=True, text=True, timeout=75,
    )
    data = json.loads(proc.stdout)
    if proc.returncode or not data["ok"]:
        raise RuntimeError(data["code"])
    return data

for session in call("sessions").get("sessions", []):
    print(session["id"], session.get("activity", 0))
```

单次成功返回退出码 0 和一行含 ok=true 的 JSON。失败返回非零退出码及 ok=false、code 和 error。订阅应使用子进程逐行读取。请求行上限 4 MiB，响应单帧上限 16 MiB，实际输入还受 Bridge 的 max_input_bytes 约束。写入超时 10 秒，首帧读取超时 60 秒，订阅空闲期间等待事件。断线或超时后先重查状态，避免重复创建、发送或审批。调用方负责设置整个操作的截止时间和取消子进程。
