package com.renaissance.montessorikeyboard

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import android.view.MotionEvent
import android.view.ViewGroup
import com.renaissance.montessorikeyboard.core.KeyLayer
import com.renaissance.montessorikeyboard.core.KeyOrder
import com.renaissance.montessorikeyboard.core.KeySlot
import com.renaissance.montessorikeyboard.core.KeyboardHost
import com.renaissance.montessorikeyboard.core.KeyboardModel
import com.renaissance.montessorikeyboard.core.KeyboardSettings
import com.renaissance.montessorikeyboard.core.Palette
import java.io.File
import java.time.Duration
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Draws the keyboard with Android's own graphics into build/renders, to look at without a device. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w392dp-h850dp-xxhdpi")
class RenderTest {
    private class Page(var text: String) : KeyboardHost {
        override fun insert(text: String) {
            this.text += text
        }

        override fun deleteBackward() = Unit

        override fun replaceBefore(count: Int, text: String) = Unit

        override fun textBeforeCursor() = text

        override fun enter() = Unit

        override fun moveCursor(offset: Int) = Unit

        override fun click() = Unit
    }

    private fun render(
        name: String,
        palette: Palette,
        settings: KeyboardSettings = KeyboardSettings(),
        typed: String = "cat",
        down: KeySlot? = null,
        held: Boolean = false,
        prepare: (KeyboardModel) -> Unit = {},
    ) {
        val context = RuntimeEnvironment.getApplication()
        val model = KeyboardModel(settings, Page(typed))
        val view = KeyboardView(context, model, palette)
        val width = context.resources.displayMetrics.widthPixels
        Robolectric.buildActivity(Activity::class.java).setup().get()
            .addContentView(view, ViewGroup.LayoutParams(width, ViewGroup.LayoutParams.WRAP_CONTENT))
        shadowOf(Looper.getMainLooper()).idle()
        prepare(model)
        model.refresh()
        val density = context.resources.displayMetrics.density
        down?.let { slot ->
            val box = view.layout.keys.first { it.slot == slot }.box
            view.onTouchEvent(
                MotionEvent.obtain(0, 0, MotionEvent.ACTION_DOWN, (box.midX * density).toFloat(), (box.midY * density).toFloat(), 0))
        }
        if (held) shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(450))
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val file = File("build/renders/$name.png").apply { parentFile!!.mkdirs() }
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }

        // The clear room above really is clear, and both letter colors are on the keyboard.
        if (!held) assertTrue(bitmap.getPixel(2, 2) ushr 24 == 0)
        if (model.layer == KeyLayer.LETTERS) {
            val pixels = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            assertTrue(palette.vowel in pixels && palette.consonant in pixels)
        }
    }

    @Test
    fun looks() {
        for ((name, palette) in mapOf("maple" to Palette.maple, "walnut" to Palette.walnut)) {
            render("$name-abc", palette)
            render("$name-qwerty", palette, KeyboardSettings(order = KeyOrder.QWERTY, capitalsWithShift = true))
            render("$name-numbers", palette) { it.toggleLayer() }
            render("$name-lift", palette, down = KeySlot.Letter('e'))
            render("$name-popup", palette, down = KeySlot.Letter('s'), held = true)
            render("$name-popup-top-row", palette, down = KeySlot.Letter('a'), held = true)
            render("$name-cursive", palette, KeyboardSettings(cursive = true))
        }
    }

    @Test
    @Config(qualifiers = "sw800dp-w1280dp-h800dp-land-xhdpi")
    fun tablet() = render("maple-tablet", Palette.maple)
}
