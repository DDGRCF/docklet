import dev.ddgrcf.sidekick.motion.*
import java.awt.*
import java.awt.event.MouseAdapter
import java.awt.event.MouseEvent
import java.awt.event.MouseWheelEvent
import java.awt.image.BufferedImage
import javax.swing.*
import kotlin.math.pow

/** 窗口关闭即停止计时，不在小屋的绘制循环里保留大图缓冲。 */
internal class ModelInspector(private val actor: PixelCharacter) : JPanel() {
    private val preview = ModelPreview()
    private val track = MotionTrack()
    private val side = ModelPreview.SIZE
    private val frame = BufferedImage(side, side, BufferedImage.TYPE_INT_ARGB)
    private var camera = ModelView.DEFAULT
    private val start = System.nanoTime()
    private var action = "idle"
    private var until = 0L
    private fun now() = (System.nanoTime() - start) / 1_000_000

    init {
        background = Color(0xEEF2F9)
        preferredSize = Dimension(side, side)
        val gestures = object : MouseAdapter() {
            private var previous = Point()
            private var grabbed = false
            override fun mousePressed(e: MouseEvent) {
                previous = e.point
                grabbed = SwingUtilities.isLeftMouseButton(e) &&
                    preview.beginDrag(e.x.toFloat() / width, e.y.toFloat() / height)
            }
            override fun mouseReleased(e: MouseEvent) {
                if (grabbed) preview.endDrag()
                grabbed = false
            }
            override fun mouseDragged(e: MouseEvent) {
                val dx = (e.x - previous.x).toFloat() / width
                val dy = (e.y - previous.y).toFloat() / height
                when {
                    grabbed -> preview.dragBy(dx, dy)
                    SwingUtilities.isRightMouseButton(e) -> camera = camera.transform(0.5f, 0.5f, 1f, dx, dy)
                    else -> camera = camera.orbit(dx, dy)
                }
                previous = e.point
                repaint()
            }
            override fun mouseWheelMoved(e: MouseWheelEvent) {
                camera = camera.transform(e.x.toFloat() / width, e.y.toFloat() / height,
                    1.15.pow(-e.preciseWheelRotation).toFloat())
                repaint()
            }
            override fun mouseClicked(e: MouseEvent) {
                if (e.clickCount >= 2) {
                    preview.endDrag(false)
                    camera = ModelView.DEFAULT
                    until = 0L
                } else {
                    action = preview.hit(e.x.toFloat() / width, e.y.toFloat() / height)?.action ?: return
                    until = now() + PixelStack.clipDurationMs(action)
                }
            }
        }
        addMouseListener(gestures)
        addMouseMotionListener(gestures)
        addMouseWheelListener(gestures)
    }

    override fun paintComponent(g: Graphics) {
        super.paintComponent(g)
        val t = now()
        val pose = track.sample(actor, if (t < until) action else "idle", t)
        frame.setRGB(0, 0, side, side, preview.render(actor, pose, camera), 0, side)
        g.drawImage(frame, 0, 0, width, height, null)
    }

    fun open(owner: Window) {
        val dialog = JDialog(owner, "模型近景 · ${actor.id}", Dialog.ModalityType.DOCUMENT_MODAL)
        dialog.defaultCloseOperation = JDialog.DISPOSE_ON_CLOSE
        dialog.add(this)
        val drag = if (ModelPreview.hasJoints(actor.id)) "可拖耳朵或天线" else "拖动旋转"
        dialog.add(JLabel("$drag · 滚轮缩放 · 右键平移 · 双击复位", JLabel.CENTER), BorderLayout.SOUTH)
        dialog.isResizable = false
        dialog.pack()
        dialog.setLocationRelativeTo(owner)
        val timer = Timer(40) { repaint() }
        timer.start()
        try { dialog.isVisible = true } finally { timer.stop() }
    }
}
