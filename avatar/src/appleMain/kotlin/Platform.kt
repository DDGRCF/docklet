package dev.ddgrcf.sidekick.motion

@kotlin.native.concurrent.ThreadLocal
internal actual object RenderPlatform {
    private val scratch = SculptCanvas.Buffer()
    actual fun buffer() = scratch
    actual fun table() = motionTable
}
