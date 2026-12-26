import dev.ddgrcf.sidekick.motion.*
import dev.ddgrcf.sidekick.motion.behavior.Experience
import dev.ddgrcf.sidekick.motion.growth.Growth
import java.lang.management.ManagementFactory
import kotlin.math.PI

/** 比较同一渲染入口、64 个视角下的 CPU 软件绘制，不含 UI 和位图上传。 */
fun main() {
    val scene = listOf(PixelStack.character(27), PixelStack.character(28), PixelStack.character(18), PixelStack.character(36, Growth(321, 30, 350, 250, 300)))
    val poses = Array(64) { i ->
        val angle = (2 * PI * i / 64).toFloat()
        StackPose(yaw = angle, elapsedSec = angle, animSec = angle)
    }
    val pixels = IntArray(256 * 256)
    val bean = ManagementFactory.getThreadMXBean() as? com.sun.management.ThreadMXBean
    val threadId = Thread.currentThread().threadId()
    measureBehavior(bean, threadId)
    fun allocated() = bean?.takeIf { it.isThreadAllocatedMemoryEnabled }?.getThreadAllocatedBytes(threadId)
    fun rotate(actor: PixelCharacter) {
        for (p in poses) PixelStack.render(actor, p, pixels)
    }
    val preview = ModelPreview()
    val closeUp = ModelView.DEFAULT.transform(0.5f, 0.5f, 1.4f)
    fun inspect() {
        for (pose in poses) preview.render(scene.last(), pose, closeUp)
    }
    repeat(8) {
        for (actor in scene) rotate(actor)
        inspect()
    }
    val detailTimes = LongArray(11)
    for (i in detailTimes.indices) {
        val start = System.nanoTime()
        inspect()
        detailTimes[i] = System.nanoTime() - start
    }
    detailTimes.sort()
    println("芽芽 ${ModelPreview.SIZE}px 近景  每帧 ${detailTimes[5] / poses.size / 1000} µs")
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

/** 模拟三人小屋在同一拍重复取计划，包含情绪判定，排除绘制与换拍。 */
private fun measureBehavior(bean: com.sun.management.ThreadMXBean?, threadId: Long) {
    val actors = List(3) { RoomMember(it.toString(), Growth(it)) }
    for (member in actors) repeat(8) { member.mind.record(Experience.DISCOVER, 0) }
    val room = RoomSession(actors)
    fun sample(count: Int): Int {
        var result = 0
        repeat(count) { i ->
            val now = (i % 1800).toLong()
            val plan = room.step(Scene.AUTO, Cue.NEUTRAL, 0, now)
            result += plan.size + actors[i % actors.size].mind.feeling(now).ordinal
        }
        return result
    }
    val meter = bean?.takeIf { it.isThreadAllocatedMemoryEnabled }
    repeat(5) { check(sample(100_000) > 0) }
    val times = LongArray(11)
    val before = meter?.getThreadAllocatedBytes(threadId)
    for (i in times.indices) {
        val start = System.nanoTime()
        check(sample(100_000) > 0)
        times[i] = System.nanoTime() - start
    }
    val bytes = before?.let { meter.getThreadAllocatedBytes(threadId) - it }
    times.sort()
    println("情绪判定与同拍取计划  每次 ${times[5] / 100_000} ns  110 万次合计分配 ${bytes ?: "未知"} B")
}
