# Docklet 头像堆叠引擎

Android 的 37 个角色都支持学习、锻炼和陪伴。长按已设置的会话头像，或点默认图标，在编辑器内选择角色。点击养成按钮可立即预览变化。在「方块」页选择「芽芽」可以观察独立部件的生长。保存后，会话列表、顶栏和通知使用同一份成长记录。关闭编辑器会放弃未保存的变化。暂时切换到其他角色可保留成长，恢复默认会清除该会话的成长记录。

下图使用相同的种子和姿态，从左到右依次为初始、学习 30 次、锻炼 30 次、陪伴 30 次。实际使用时三种经历可以混合。

![芽芽的四种成长示例](stack-sprout.png)

## 方块大头与近景观察

![原有方头机宝和方头猫猫在三个视角下的近景](avatar-heads.png)

[早期 PixelStack](pixel-avatar-hd.md) 参考了 t3ssel8r 的像素渲染思路。历史版本在低分辨率下记录深度、法线、受光信息和原色，再做冷暖分级着色与描边。后来的 [SculptCubeHeads](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/SculptCubeHeads.kt) 用可独立变换的长方体组合九个大头，屏幕表情由矩形绘制。棱边的亮线来自着色。当前 [SculptCanvas](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/SculptCanvas.kt) 在绘制几何体时计算光照，最后结合深度和受光信息描边。芽芽按体素切片构建，近景额外使用双密度的外壳、叶片、手套与鞋底。

在 Android 头像编辑器中，单指拖动可绕角色水平旋转和上下俯仰，双指捏合缩放，放大后双指平移。缩放范围为 75% 到 250%。双击复位，或按下方的缩放和复位按钮。点按时用当前帧深度将位置反投影到角色局部空间。上部、侧面、中心和下部分别触发示爱、挥手、弹跳和跳跃，透明背景不响应。这里按空间区域分类，不保证每一根天线或手指都有独立的命中区。

桌面预览点击「近景」观察主角。左键拖动旋转，滚轮缩放，右键拖动平移，单击互动，双击复位。关闭窗口会停止近景时钟。

[ModelPreview](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/ModelPreview.kt) 独立持有 384 × 384 的绘制缓冲。调用方可在返回的像素数组被下一次绘制覆盖前使用它。安卓预览包括深度、色彩、遮罩、输出数组和位图，按每像素 22 字节计算约 3.09 MiB。常规头像仍按 256 × 256 绘制。

## 互动与数据范围

在头像编辑器点击「小屋」。选择同一工作站另外一到两个自定义头像，可以切换自由活动、闲聊、切磋和各忙各的。三人场景下活动的两人轮换，第三个角色按自身偏好行动。闲聊使用本地短句，切磋只表现进攻和躲闪，不会向其他会话发送任何内容。退出小屋时释放预览实例。

- 在 RPC 会话发送时，就地匹配当前输入中的休息、感谢、失败、提问和挑战提示。排除引用和终端输入。头像层只保留情境枚举。工具判断只使用工具类别、调用标识和结果状态，跳过首次加载的历史。头像层不记录命令、参数、输出或对话正文。
- 有自定义头像的会话在界面观察到运行结束且连接正常时，按最近一次已识别成功工具活动累计一次成长。阅读、搜索和网页访问对应学习，编辑、命令和测试对应锻炼，协作对应陪伴。未设置头像的会话不会自动新增头像。成长记录只保存在本机。
- `CuePolicy` 供后续端侧分类器返回有限的互动意图，当前采用 `LocalCues`，没有下载模型。推理应在绘制循环外执行。真实任务状态始终由会话提供。
- `MotionTrack` 通过帧间隔累加身体节律，动作片段使用自己的局部时钟。切换时从上一帧的姿态平滑过渡，专注、兴奋、休息分别驱动视线、四肢、耳朵、羽翼和尾巴。工作中的小动作限于阅读、观察、点头和伸展。待审批、待回答和失败会打断当前表演。

## 记忆、情绪和伙伴关系

打开头像编辑器可查看当前心情。连续点四次「锻炼」，角色会进入疲劳状态，待机动作转为伸展和打哈欠。学习会激发好奇心，观察或阅读后好奇心逐渐减弱。保存后回到会话，角色仍保留这些近期经历。关闭编辑器会丢弃本次预览。

| 状态 | 影响 | 保存范围 |
| --- | --- | --- |
| 近期经历 | 发现、失败、修复和陪伴影响心情与下一次动作 | 每个角色只保留最近 8 个事件的类别和时间，在 2 分钟内衰减 |
| 疲劳 | 工作和锻炼增加疲劳，休息和空闲让体力恢复。疲劳时工作节奏放缓，完成后点头伸展 | 使用单调时钟，在内存中按经过时间计算 |
| 养成习惯 | 影响空闲时的动作偏好和是否愿意切磋 | 原有会话成长记录 |
| 伙伴关系 | 影响打招呼、安慰、约战以及主动靠近的距离 | 本机每个工作站最多保留最近互动的 64 对伙伴 |

在小屋邀请一个伙伴，选择「闲聊」，等两轮完整问答后，伙伴名字下方的关系由「初识」变为「熟悉」。点「返回编辑」再点「保存头像」，下次从任一方进入都会保留关系。每次打开编辑器，每对最多增加两次互动，累计六次为「挚友」。切换模式、中途退出、后台暂停、跳过整拍或各自活动均不补记关系。改昵称、切换造型和会话键升级会保留关系，恢复默认会清除该会话的关系。访客使用短期记忆的副本，互动不会改变访客的真实任务。

- [CompanionMind](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/behavior/CompanionMind.kt) 只在事件发生时写入记忆。宿主向 `record`、`work` 和 `feeling` 传入同一来源的单调毫秒数。重绘和重复读取不会增加疲劳。进程退出或会话控制器被淘汰后，短期记忆释放。
- [RoomSession](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/RoomSession.kt) 每两拍组成一次交流，第一拍决定主题，第二拍回应。同一拍反复绘制复用同一份计划。切换成员或从后台恢复时创建新的场景实例，保持同一份 `Visit` 草稿。桌面预览的关系仅保留在当前窗口。
- `AvatarPlayer.mind` 暴露相同的行为状态。姿态变化叠加在待机、思考、工作和阅读上，手动动作和紧急状态保留原有优先级。减少动态效果时使用静态画面。

## 跨平台构建

Android 的 `core:stack` 和 `core:motion` 按现有子仓库流程独立构建。主仓库的 [avatar](../avatar/build.gradle.kts) 用 Kotlin Multiplatform 编译同一份源码，Android 打包不引入桌面和 Apple 运行库。桌面预览只需要 JDK 21 和已检出的 Android 子仓库，不需要连接设备。在仓库根目录运行以下命令。

```sh
./android/gradlew -p avatar jvmTest smoke preview benchmark
./android/gradlew -p avatar desktop
```

`preview` 在 `avatar/build/avatars.png` 生成全部角色图，同目录下的 `heads.png` 和 `detail.png` 分别展示方块大头和芽芽的近景。桌面窗口允许选角色、养成、调节情境和互动模式，使用本地演示数据。无显示环境用 `smoke` 运行四种场景。基准测试预热 8 轮，再测 11 轮，每轮 64 个视角，输出每轮平均绘制时间的中位数和 JVM 当前线程每帧分配。渲染耗时不含姿态生成、位图上传和 UI 合成。另测 11 轮、每轮 10 万次情绪判断和同拍计划读取，单独报告这条路径的时间与总分配量。

在安装 Xcode 的 Mac 上可构建 Apple 静态框架。

```sh
./android/gradlew -p avatar linkReleaseFrameworkIosArm64
./android/gradlew -p avatar linkDebugFrameworkIosSimulatorArm64
./android/gradlew -p avatar linkReleaseFrameworkMacosArm64
```

Apple 构建将同一份动作表嵌入框架。每个可见角色持有一个 `AvatarPlayer(slot, seed, record)`，向 `frame(action, timeMs, reduced)` 传单调递增的毫秒时钟，返回可复用的 256 × 256 ARGB 数组。调用方若需跨帧持有画面，须在下一次绘制前复制。当前未替换 iOS 或 macOS 宿主界面。

## 从切片到画面

- [core:stack](../android/core/stack/src/main/kotlin/dev/ddgrcf/sidekick/stack) 是纯 Kotlin 模块，运行时只依赖标准库。每个部件至多 32 × 32 × 32 格。切片按高度从底向上编号，行从后到前，列从左到右。点号或 0 代表空气。字符串接受十六进制材质编号，程序生成时可用 `set` 写入 0 到 255。
- `SurfaceCompiler` 按六个方向扫描，跳过相邻实心格之间的面，把同一平面内相邻同材质的区域合为矩形。每个矩形存平面位置、两个起点、两个终点和材质号，各一个字节。保留六个方向的分段索引，绘制时根据局部视线只提交朝向相机的面。
- [core:motion](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion) 中的 `SculptCanvas` 实现 `QuadTarget`，负责正交投影、深度遮挡、光照和描边。堆叠部件与原有图元共用深度缓冲。只支持不透明格子，透明材质需要单独的绘制路径。
- [SproutParts](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/SproutParts.kt) 定义可复用的静态部件。[Sprout](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion/Sprout.kt) 负责按姿态和成长组合部件。旧角色保留原来的渲染路径和存储槽位。
- 成长模型在 `motion/growth`。初始种子决定基础色与叶片差异，最近的经历权重更大。学习改变茎高与叶展，锻炼改变手脚，陪伴改变花朵。习惯可以逐渐改变，成长次数单独记录。其他角色的表面色、体形比例随这三种经历变化。

## 增加部件

例如给角色加一个两层的按钮，在初始化部件时只编译一次。

```kotlin
val button = Slices(3, 2, 3).apply {
    layer(0, ".1.", "111", ".1.")
    layer(1, "...", ".2.", "...")
}.compile()
```

在角色绘制函数内，传入共享画布、调色板、局部视线、部件中心与每格尺寸。调色板须覆盖最高材质编号。需要动的部位单独编译，动画仅更新变换与调色板。

```kotlin
button.draw(c, ch.paletteArgb, c.m20, c.m21, c.m22, 0f, 5f, 32f, 2f)
```

## 内存核算

- 芽芽的 7 份共享网格共 275 个矩形。按 `StackMesh.geometryBytes` 计算，几何数组载荷为 275 × 6 + 7 × 40 = 1,930 字节。编译期间的体素、扫描面和临时数组会在编译后释放引用。
- 256 × 256 的 ARGB 像素占 256 KiB。每个活动头像使用一个像素数组和一张位图，合计 512 KiB。静态头像不分配这组动画缓冲。主界面和通知的静态位图缓存分别最多 16 和 12 张，像素载荷上限分别为 4 和 3 MiB。
- 原有画布按渲染线程共享深度、原色、光照、遮罩、输出数组，每线程约 896 KiB。上述数字按每个 Boolean 为一字节估算，未计入对象头、系统图形缓存、合成和其他应用内存。

## 验证

`core:stack` 的测试逐格对照六个方向的可见面，检查空洞、越界和调色板索引。`core:motion` 的测试覆盖全部角色，以及芽芽三种成长方向的多角度轮廓。应用层的 `SproutIdentityTest` 检查会话隔离、迁移、通知缓存和重置。仓库根目录运行 `./scripts/check` 和 `./scripts/update android --build-only`。
