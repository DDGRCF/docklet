# 自研头像引擎

Android 和桌面共用 [core:motion](../android/core/motion/src/main/kotlin/dev/ddgrcf/sidekick/motion)。九款方块大头保留原有轮廓、配色和五官比例。

| 模块 | 实施方式 |
| --- | --- |
| `SculptCubeHeads` | 按角色 ID 组装头壳、五官和可动部件。 |
| `BeveledBox` | 为头壳和屏幕切出窄倒角，复用顶点，剔除背面。 |
| `SculptCanvas` | 按面法线分级着色，用深度差压暗接触边缘。常规头像用 256 × 256，近景用 384 × 384。 |
| `HeadRig` | 机宝和电视的天线用两段等长连杆求解，猫猫和柴犬的耳朵绕耳根转动。 |
| `ModelPreview` | 按深度记录可见部件。拖动耳朵或天线，松手回弹。拖动其他区域旋转视角。 |

## 验收

在仓库根目录使用 JDK 21 串行运行。

```sh
./android/gradlew -p avatar jvmTest smoke preview benchmark
./scripts/check
./scripts/update android --build-only --offline
```

- 对照[样图](avatar-heads.png)检查 `avatar/build/heads.png` 的轮廓、眼睛和关节连接。
- 运行 `./android/gradlew -p avatar desktop`，选择 `head_bot` 或 `head_kitty`，点击「近景」。转动视角后分别拖动左右部件，确认松手回弹。
- 对比同机基准的单帧绘制时间和分配量。
