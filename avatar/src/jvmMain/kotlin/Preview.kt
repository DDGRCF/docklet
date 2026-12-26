import dev.ddgrcf.sidekick.motion.*
import java.awt.image.BufferedImage
import java.io.File
import javax.imageio.ImageIO

fun main(args: Array<String>) {
    val n = PixelStack.RESOLUTION
    val characters = PixelStack.characters
    val sheet = BufferedImage(n * 6, n * ((characters.size + 5) / 6), BufferedImage.TYPE_INT_ARGB)
    val pixels = IntArray(n * n)
    characters.forEachIndexed { index, character ->
        PixelStack.render(character, PixelStack.pose("idle", index * 111L), pixels)
        sheet.setRGB(index % 6 * n, index / 6 * n, n, n, pixels, 0, n)
    }
    val file = File(args.single())
    ImageIO.write(sheet, "png", file)

    val preview = ModelPreview()
    val side = ModelPreview.SIZE
    val views = BufferedImage(side * 3, side, BufferedImage.TYPE_INT_ARGB)
    val model = PixelStack.character(36, dev.ddgrcf.sidekick.motion.growth.Growth(101, 30, 550, 320, 600))
    val home = ModelView.DEFAULT
    listOf(home, home.orbit(0.09f, 0.12f), home.orbit(0.43f, -0.07f)).forEachIndexed { i, view ->
        val frame = preview.render(model, StackPose(), view)
        views.setRGB(i * side, 0, side, side, frame, 0, side)
    }
    ImageIO.write(views, "png", File(file.parentFile, "detail.png"))

    val heads = BufferedImage(side * 3, side * 2, BufferedImage.TYPE_INT_ARGB)
    val angles = listOf(home, home.orbit(0.095f, 0.11f), home.orbit(-0.105f, -0.045f))
    for ((row, slot) in listOf(27, 28).withIndex()) {
        for ((column, view) in angles.withIndex()) {
            val frame = preview.render(characters[slot], StackPose(), view)
            heads.setRGB(column * side, row * side, side, side, frame, 0, side)
        }
    }
    ImageIO.write(heads, "png", File(file.parentFile, "heads.png"))
}
