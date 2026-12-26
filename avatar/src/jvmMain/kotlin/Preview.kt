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
    ImageIO.write(sheet, "png", File(args.single()))
}
