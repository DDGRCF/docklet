import dev.ddgrcf.sidekick.motion.*
import dev.ddgrcf.sidekick.motion.growth.Growth
import java.lang.management.ManagementFactory
import kotlin.math.PI

/** 比较同一渲染入口、64 个视角下的 CPU 软件绘制，不含 UI 和位图上传。 */
fun main() {
    val scene = listOf(PixelStack.character(18), PixelStack.character(36, Growth(321, 30, 350, 250, 300)))
    val poses = Array(64) { i ->
        val angle = (2 * PI * i / 64).toFloat()
        StackPose(yaw = angle, elapsedSec = angle, animSec = angle)
    }
    val pixels = IntArray(256 * 256)
    val bean = ManagementFactory.getThreadMXBean() as? com.sun.management.ThreadMXBean
    val threadId = Thread.currentThread().threadId()
    fun allocated() = bean?.takeIf { it.isThreadAllocatedMemoryEnabled }?.getThreadAllocatedBytes(threadId)
    fun rotate(actor: PixelCharacter) {
        for (p in poses) PixelStack.render(actor, p, pixels)
    }
    repeat(8) { for (actor in scene) rotate(actor) }
    for (actor in scene) {
        val batches = LongArray(11)
        val before = allocated()
        for (i in batches.indices) {
            val start = System.nanoTime()
            rotate(actor)
            batches[i] = System.nanoTime() - start
        }
        val bytes = before?.let { ((allocated() ?: it) - it) / (batches.size * poses.size) }
        batches.sort()
        println("${actor.id}  每帧 ${batches[batches.size / 2] / poses.size / 1000} µs  分配 ${bytes ?: "未知"} B")
    }
}
