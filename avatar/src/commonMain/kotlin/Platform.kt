package dev.ddgrcf.sidekick.motion

internal expect object RenderPlatform {
    fun buffer(): SculptCanvas.Buffer
    fun table(): String
}
