# Android 96×96 高清像素头像方案（t3ssel8r 管线）

> 本文保留早期 96×96 方案。Android 当前的 256×256 渲染与新增堆叠角色见 [头像堆叠引擎](avatar-stack.md)。

本文记录 Docklet Android 端独立像素头像模块（`PixelStack`）的高清渲染设计、角色与动作规范、会话绑定与通知栏策略，以及后续扩展路线。

## 1. 目标与边界

- **仅作用于 Android 端**，纯 Kotlin 实现、零新增第三方渲染依赖，不改动 `ios/`、`bot_motion.json` 或远端协议 `remote.proto`。
- **纯头像体验**：不悬浮或爬在输入框上；每个会话独立配置（键为 `(bridgeId, convId.ifBlank { sid })`），未设置头像的会话保持原有 `ToolIcon` 与工具名称，通知栏同步遵循同一规则。
- **实时与低功耗**：共享 `delay(intervalMs)` 节拍（交互特效 36 ms、执行中 42 ms、待机 66 ms），尊重系统减少动态效果设置（`reduced = true` 时输出静止正面帧）。

## 2. 渲染管线：96×96 G-buffer + t3ssel8r 风格化

参考 t3ssel8r 的 3D 像素艺术管线思路（低分目标渲染、深度/法线边缘检测、受光彩色描边与冷暖阶梯光照），在 [PixelStack.kt](file:///home/r/Scripts/docklet/android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/PixelStack.kt) 中以纯整数软栅格实现：

1. **分辨率升级**：`PixelStack.RESOLUTION` 从 `64` 升至 `96`（`2.25×` 像素数），体素网格维持 `30×28×36`（`scaleX = 2.52 / sqrt(squash)`、`zStep = 1.68 * squash`、`pitch = 0.39`），单帧可完成 360° 实时旋转。
2. **Pass 1：深度与法线 G-buffer（零每帧 GC）**
   - 通过 `ThreadLocal<GBuffer>` 复用 `depth`、`nx`、`ny`、`nz`、`lit`、`raw` 数组，兼顾主线程零分配与通知栏后台线程安全。
   - 沿 `z = GZ-1 .. 0` 反向映射命中首个非空体素，计算 6 邻域空体素梯度并混合径向法线（有机动物 `organic = 0.42` 消除阶梯噪点，机器人 `organic = 0.10` 保留方盒硬朗切面），再按 `yaw` 旋转到相机空间。
   - 伪深度：`z * 0.9 + ry * 0.65`。
3. **冷暖色相偏移 3 阶 Cel Shading**
   - 主光源（左上前）：`L = (-0.40, 0.60, 0.69)`，暖高光目标色 `WARM_HI = #FFF2CC`，冷阴影目标色 `COOL_SH = #2D275C`。
   - **高光阶**：顶面可见且 `ndotl > 0.30` 或 `ndotl > 0.44` → `shade(c, 1.09~1.14)` 并微混 `8%~10%` 暖色，保留高饱和度。
   - **中调阶**：保持纯正角色原色。
   - **阴影阶**：`ndotl < -0.10` 或高度 AO `< 0.88` → 混入 `28%` 冷紫靛后乘 `0.90`，避免发灰。
4. **Pass 2：深度/法线边缘检测与受光彩色描边**
   - **受光彩色外描边**：采样相邻前景原色，常规外框 `shade(mix(raw, #21234E, 0.68), 0.56)`；顶部迎光外框提亮为 `shade(mix(raw, #21234E, 0.52), 0.72)`，消除死黑粗边。
   - **重叠深度内描边**：相邻像素 `|dz| > 5.0`（如龙角、耳朵、鬃毛、吻部、尾巴遮挡）时，在后景侧压暗为 `shade(mix(raw, #21234E, 0.58), 0.70)`，前景高光侧微提亮。
   - **机器人直角棱边**：仅对 `robot` 启用 `dot(N_a, N_b) < 0.22` 的硬棱高亮/暗线。
   - **顶部棱线高光**：上方为空像素且 `nz > 0.35` 时混入 `22%` 暖高光，增强手办质感。
5. **1.5× 高清贴面层**
   - 圆润爪垫带高光顶帽与彩色描边（机器人保持方形机械手）。
   - 动物使用 `5×5` 亮圆眼 + 双高光点（神龙副高光偏金），机器人与机器兔使用 `5×7` 发光屏眼；支持眨眼、笑眼、怒眉、晕眩/失败叉眼、红晕与惊讶/微笑嘴型。
   - 笔记本（`26×13`）、漂浮状态徽章（来自 `bot_motion.json`）及粒子特效统一 `2×` 整数倍绘制，确保边缘锐利。

## 3. 9 套独立体素物种

全部物种拥有独立 3D 体素剪影，而非单纯换色：

| 槽位 | ID | 名称 | 默认推荐工具 | 造型特征 |
| :---: | :--- | :--- | :--- | :--- |
| 0 | `dino` | 小恐龙 | `opencode` | 加高三联橙色背冠、侧绕翘尾、方吻与白色小獠牙 |
| 1 | `dragon` | 小神龙 | `agy` / `antigravity` | 鹿角状金角、展翼红金小翅膀、背脊鳍刺 |
| 2 | `tiger` | 小老虎 | `omp` | 额头王字条纹、白颊毛、虎纹身躯与条纹尾 |
| 3 | `lion` | 小狮子 | `claude` / `claude-code` | 环绕蓬松棕红大鬃毛、绒球尾尖 |
| 4 | `robot` | 机器人 | `codex` | 倒角方屏头、胸前指示灯、双发光天线、方机械手 |
| 5 | `cat` | 小猫咪 | `pi` | 尖立粉耳、额头三道虎斑、上翘卷尾 |
| 6 | `dog` | 小垂耳狗 | `devin` | 大幅下垂双耳、突出吻部与黑鼻、小短尾 |
| 7 | `bunny` | 机器兔 | 其他默认 | 长竖耳、发光面罩屏眼、紫靛机身 |
| 8 | `fox` | 小狐狸 | `grok` | 黑尖大立耳、白颊绒毛、蓬松白尖大尾 |

*默认推荐仅用于编辑面板初始高亮，不会在用户未保存时改变会话原有图标。*

## 4. 40 个实时动作与交互反馈

定义于 `PixelStack.actions` 与 [agent_avatar_strings.xml](file:///home/r/Scripts/docklet/android/app/src/main/res/values-zh/agent_avatar_strings.xml)（iOS 端同步至 `BotMotion/PixelStack.swift` 与 `Localizable.strings`）：

- **12 个状态动作**：`idle`（待机）、`wave`（招手）、`thinking`（思考）、`dispatch`（派工）、`working`（执行中）、`summarizing`（汇总中）、`approval`（等待审批）、`question`（等待回答）、`done`（已完成）、`failed`（失败）、`stopped`（休息）、`independent`（已独立）。
- **28 个趣味/情绪/日常动作**：`dance`（摇摆舞）、`spin`（原地转圈）、`jump`（欢呼蹦跳）、`peek`（害羞偷看）、`shy`（脸红害羞）、`laugh`（哈哈大笑）、`angry`（生气嘟嘴）、`eat`（吃小零食）、`sleep_yawn`（打哈欠）、`bow`（鞠躬致意）、`nod`（赞同点头）、`stretch`（伸懒腰）、`cry`（委屈哭哭）、`love`（爱心满满）、`surprised`（吓了一跳）、`proud`（得意戴冠）、`confused`（一脸懵逼）、`scared`（发抖害怕）、`clap`（鼓掌欢呼）、`salute`（敬礼收到）、`peek_right`（向右偷看）、`sing`（开心唱歌）、`flip`（欢快空翻）、`party`（派对狂欢）、`coffee`（喝杯咖啡）、`read`（认真看书）、`search`（放大镜找）、`celebrate`（撒花庆祝）。
- **专属表情与像素道具**：新增泪眼滴泪（`cryEyes`/`tear`）、粉色爱心眼（`loveEyes`）、拍手向内位移（`pawIn`）以及 `exclaim`、`qmark`、`crown`、`cup`、`book`、`magnifier`、`confetti` 像素道具精灵。
- **自然待机彩蛋**：在 `idle` 且无按键/特效时，每 28 秒自动穿插 `nod`、`peek`、`stretch`、`peek_right`、`coffee`。
- **交互层（`StackInteraction`）**：盯打字光标（`lookX`/`lookY`/`typingEnergy`）、大删字符惊讶（`surprised`）、输入 `@` 亮灯泡（`triggerIdea`）、点击 Q 弹粒子爆发、连戳 3 下晕眩转圈、发送纸飞机（`sendProgress`）、流式输出加速（`streamRate`）、配饰弹簧滞后（`earLag`）、深夜打盹（`00:00..04:59`）、180° 入场转身与编辑页 360° 拖动旋转。

## 5. 会话隔离与通知栏策略

- **持久化**：[AgentAvatar.kt](file:///home/r/Scripts/docklet/android/app/src/main/kotlin/dev/ddgrcf/sidekick/ui/AgentAvatar.kt) 使用 `SharedPreferences("conversation-avatars")` 按 `(bridgeId, convId.ifBlank { sid })` 保存；`getOrNull()` 在未设置时返回 `null`，界面直接渲染原有 `ToolIcon`；支持「恢复默认」清除。
- **通知栏**：[NotificationVisuals.kt](file:///home/r/Scripts/docklet/android/app/src/main/kotlin/dev/ddgrcf/sidekick/service/NotificationVisuals.kt) 将 `96×96` 像素帧以 **2× 整数倍最近邻缩放**输出为 **192×192 圆形锐利位图**（无缩放锯齿），并按状态叠加徽章（`done→ok`、`approval→approve`、`question→ask`、`failed→alert`、`working→keys`），通过 `AgentEventNotifier` 与 `LiveNotification` 覆盖全部通知路径。

## 6. 性能与后续扩展

- **性能控制**：单帧 `96×96` 射线检测在现代手机约 1–3 ms，静态待机走 `PixelStackCache`（LRU 16 槽），通知栏位图按 `"slot:mood"` 缓存复用。
- **未来扩展（方案 B · `.vox` 管线）**：`PixelStack` 的体素层与 G-buffer 渲染已完全解耦，后续可新增离线 Python 脚本或轻量 Kotlin 解析器读取 CC0 的 MagicaVoxel `.vox` 动物模型，直接复用同一套 `96×96` t3ssel8r 渲染器与 24 个动作。
