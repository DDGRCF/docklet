import dev.ddgrcf.sidekick.motion.*
import dev.ddgrcf.sidekick.motion.behavior.*
import dev.ddgrcf.sidekick.motion.growth.Activity
import dev.ddgrcf.sidekick.motion.growth.Growth
import java.awt.*
import java.awt.image.BufferedImage
import javax.swing.*
import kotlin.math.PI
import kotlin.math.sin

/** 独立桌面预览器。只使用演示角色及内存中的成长状态。 */
private class Stage : JPanel() {
    private val n = PixelStack.RESOLUTION
    private val pixels = IntArray(n * n)
    private val image = BufferedImage(n, n, BufferedImage.TYPE_INT_ARGB)
    private val tracks = List(3) { MotionTrack() }
    private val slots = intArrayOf(36, 20, 5)
    private val members = MutableList(3) { Growth(321 + it) }
    private val cast = MutableList(3) { PixelStack.character(slots[it], members[it]) }
    private val visit = Visit()
    private val minds = List(3) { CompanionMind() }
    private var start = 0L
    var time = 0L
    private var room = newRoom()
    private fun newRoom(): RoomSession {
        start = time
        return RoomSession(members.mapIndexed { i, growth -> RoomMember(i.toString(), growth, minds[i]) }, visit)
    }
    var mode = Scene.AUTO
        set(value) {
            field = value
            room = newRoom()
        }
    var cue = Cue.NEUTRAL
        set(value) {
            field = value
            when (value) {
                Cue.SUCCESS -> minds[0].record(Experience.PASS, time)
                Cue.SETBACK -> minds[0].record(Experience.FAIL, time)
                Cue.DISCOVERY -> minds[0].record(Experience.DISCOVER, time)
                Cue.REST -> minds[0].record(Experience.BREAK, time)
                else -> Unit
            }
            room = newRoom()
        }

    init {
        preferredSize = Dimension(768, 320)
        background = Color(0xEEF2F9)
    }

    fun inspector() = ModelInspector(cast.first())

    var compare = false
        set(value) {
            field = value
            refreshCast()
        }

    private fun refreshCast() {
        for (i in cast.indices) {
            cast[i] = PixelStack.character(if (compare) slots[0] else slots[i], members[i])
        }
    }

    fun choose(index: Int, slot: Int) {
        slots[index] = slot
        refreshCast()
    }

    fun train(index: Int, kind: Activity) {
        members[index] = members[index].experience(kind)
        minds[index].learn(kind, time)
        refreshCast()
        room = newRoom()
    }

    override fun paintComponent(g: Graphics) {
        super.paintComponent(g)
        val beat = ((time - start) / SharedRoom.BEAT_MS).toInt()
        val local = (time - start) % SharedRoom.BEAT_MS
        val moves = room.step(mode, cue, beat, time)
        val reach = sin(PI * (local / 1200.0).coerceIn(0.0, 1.0))
        for ((i, actor) in cast.withIndex()) {
            val move = moves[i]
            val feeling = minds[i].feeling(time)
            tracks[i].feeling = feeling
            val pose = tracks[i].sample(actor, move.action, time, StackInteraction(lookX = move.approach * 2f),
                offsetMs = i * 431L, localMs = local)
            PixelStack.render(actor, pose, pixels)
            image.setRGB(0, 0, n, n, pixels, 0, n)
            val center = i * n + n / 2 + (n * move.approach * reach * reach).toInt()
            g.drawImage(image, center - n / 2, 32, null)
            g.color = Color(0x273555)
            val text = move.line?.let { lines[it.ordinal] } ?: actor.id
            g.drawString(text, center - g.fontMetrics.stringWidth(text) / 2, 26)
            val status = feelings[feeling.ordinal] + if (i == 0) "" else
                " · " + levels[visit.bond("0", i.toString()).level.ordinal]
            g.drawString(status, center - g.fontMetrics.stringWidth(status) / 2, 303)
        }
    }
}

private val lines = listOf("今天好吗？", "有新发现！", "搞定啦！", "有点卡住了", "歇一会儿？",
    "挺好的！", "说来听听", "好样的！", "一起看看", "我去泡茶", "接招！", "又见面啦！", "一起玩吧！",
    "想你啦！", "有我在呢", "再来一局！", "吃点什么？", "分你一半！")
private val feelings = listOf("很放松", "想探索", "很开心", "有点担心", "想歇歇")
private val levels = listOf("初识", "熟悉", "挚友")

fun main() = SwingUtilities.invokeLater {
    val stage = Stage()
    if (GraphicsEnvironment.isHeadless()) {
        stage.choose(0, 27)
        stage.compare = true
        stage.setSize(stage.preferredSize)
        val canvas = BufferedImage(stage.width, stage.height, BufferedImage.TYPE_INT_ARGB)
        val g = canvas.createGraphics()
        for (mode in Scene.entries) {
            stage.mode = mode
            repeat(10) {
                stage.time += SharedRoom.BEAT_MS
                stage.paint(g)
            }
        }
        stage.compare = false
        stage.choose(0, 36)
        val inspector = stage.inspector()
        inspector.setSize(inspector.preferredSize)
        inspector.paint(g)
        g.dispose()
        return@invokeLater
    }
    val window = JFrame("Docklet · 像素小屋")
    val controls = JPanel()
    val slot = JComboBox(PixelStack.characters.map { it.id }.toTypedArray())
    slot.selectedIndex = 36
    slot.addActionListener { stage.choose(0, slot.selectedIndex) }
    controls.add(slot)
    controls.add(JCheckBox("同款对照").apply { addActionListener { stage.compare = isSelected } })
    controls.add(JButton("近景").apply { addActionListener { stage.inspector().open(window) } })
    for ((index, label) in listOf("学习", "锻炼", "陪伴").withIndex()) {
        controls.add(JButton(label).apply { addActionListener { stage.train(0, Activity.entries[index]) } })
    }
    val mode = JComboBox(arrayOf("自由活动", "闲聊", "切磋", "各忙各的"))
    mode.addActionListener { stage.mode = Scene.entries[mode.selectedIndex] }
    controls.add(mode)
    val cue = JComboBox(arrayOf("日常", "发现", "成功", "受挫", "休息", "挑战"))
    cue.addActionListener { stage.cue = Cue.entries[cue.selectedIndex] }
    controls.add(cue)
    window.defaultCloseOperation = JFrame.EXIT_ON_CLOSE
    window.add(stage)
    window.add(controls, BorderLayout.SOUTH)
    window.isResizable = false
    window.pack()
    window.isVisible = true
    val start = System.nanoTime()
    Timer(50) {
        if (window.state != Frame.ICONIFIED && window.isActive) {
            stage.time = (System.nanoTime() - start) / 1_000_000
            stage.repaint()
        }
    }.start()
}
