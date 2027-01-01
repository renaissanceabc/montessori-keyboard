package com.renaissance.montessorikeyboard

import android.app.Activity
import android.os.Looper
import android.os.SystemClock
import android.text.InputType
import android.view.MotionEvent
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import com.renaissance.montessorikeyboard.core.FieldTraits
import com.renaissance.montessorikeyboard.core.KeySlot
import com.renaissance.montessorikeyboard.core.KeyboardHost
import com.renaissance.montessorikeyboard.core.KeyboardModel
import com.renaissance.montessorikeyboard.core.KeyboardSettings
import com.renaissance.montessorikeyboard.core.Palette
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf

/** Fingers on the real view, typing into a real EditText through its own input connection. */
@RunWith(RobolectricTestRunner::class)
class KeyboardViewTest {
    private val context = RuntimeEnvironment.getApplication()
    private val page = EditText(context).apply { inputType = InputType.TYPE_CLASS_TEXT }
    private val connection = page.onCreateInputConnection(EditorInfo())!!
    private val editor = FieldEditor { connection }
    private var entered = 0

    private val host =
        object : KeyboardHost {
            override fun insert(text: String) = editor.insert(text)

            override fun deleteBackward() = editor.deleteBackward()

            override fun replaceBefore(count: Int, text: String) = editor.replaceBefore(count, text)

            override fun textBeforeCursor() = editor.textBeforeCursor()

            override fun enter() {
                entered++
            }

            override fun moveCursor(offset: Int) = editor.moveCursor(offset)

            override fun click() = Unit
        }

    private val model = KeyboardModel(KeyboardSettings(), host)
    private val view =
        KeyboardView(context, model, Palette.maple).also {
            // On a screen, since a view's timers only run there.
            Robolectric.buildActivity(Activity::class.java).setup().get()
                .addContentView(it, ViewGroup.LayoutParams(WIDTH, ViewGroup.LayoutParams.WRAP_CONTENT))
            shadowOf(Looper.getMainLooper()).idle()
        }
    private val density = context.resources.displayMetrics.density

    private val text
        get() = page.text.toString()

    private fun center(slot: KeySlot) =
        view.layout.keys.first { it.slot == slot }.box.let { (it.midX * density).toFloat() to (it.midY * density).toFloat() }

    private fun touch(action: Int, vararg points: Pair<Float, Float>) {
        val properties = Array(points.size) { i -> MotionEvent.PointerProperties().apply { id = i } }
        val coords = Array(points.size) { i -> MotionEvent.PointerCoords().apply { x = points[i].first; y = points[i].second } }
        val now = SystemClock.uptimeMillis()
        val event = MotionEvent.obtain(now, now, action, points.size, properties, coords, 0, 0, 1f, 1f, 0, 0, 0, 0)
        view.onTouchEvent(event)
        event.recycle()
    }

    private fun pause(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    private fun tap(slot: KeySlot) {
        val point = center(slot)
        touch(MotionEvent.ACTION_DOWN, point)
        touch(MotionEvent.ACTION_UP, point)
    }

    private fun type(word: String) = word.forEach { tap(if (it == ' ') KeySlot.Space else KeySlot.Letter(it)) }

    @Test
    fun `taps type, and tapping a rhyme swaps the word`() {
        type("a cat")
        assertEquals("a cat", text)
        val slot = view.layout.stripSlots[1]
        val point = (slot.midX * density).toFloat() to (slot.midY * density).toFloat()
        touch(MotionEvent.ACTION_DOWN, point)
        touch(MotionEvent.ACTION_UP, point)
        assertEquals("a hat", text)
    }

    @Test
    fun `holding s and sliding to sh types sh`() {
        val key = center(KeySlot.Letter('s'))
        touch(MotionEvent.ACTION_DOWN, key)
        pause(450)
        val chip = view.popup!!.chips[1]
        val team = (chip.midX * density).toFloat() to (chip.midY * density).toFloat()
        touch(MotionEvent.ACTION_MOVE, team)
        touch(MotionEvent.ACTION_UP, team)
        assertEquals("sh", text)
        assertNull(view.popup)
    }

    @Test
    fun `a slow press on a letter with no teams still types it`() {
        val key = center(KeySlot.Letter('b'))
        touch(MotionEvent.ACTION_DOWN, key)
        pause(900)
        touch(MotionEvent.ACTION_UP, key)
        assertEquals("b", text)
    }

    @Test
    fun `two thumbs overlap and both letters type`() {
        val (h, i) = center(KeySlot.Letter('h')) to center(KeySlot.Letter('i'))
        touch(MotionEvent.ACTION_DOWN, h)
        touch(MotionEvent.ACTION_POINTER_DOWN or (1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), h, i)
        touch(MotionEvent.ACTION_POINTER_UP, h, i)
        touch(MotionEvent.ACTION_CANCEL, i)
        assertEquals("h", text)
        type("i")
        assertEquals("hi", text)
    }

    @Test
    fun `delete repeats while held and stops when let go`() {
        type("abcdefgh")
        val key = center(KeySlot.Delete)
        touch(MotionEvent.ACTION_DOWN, key)
        assertEquals("abcdefg", text)
        pause(450 + 2 * 90)
        touch(MotionEvent.ACTION_UP, key)
        assertEquals("abcd", text)
        pause(1_000)
        assertEquals("abcd", text)
    }

    @Test
    fun `delete takes off a whole emoji, or the selection`() {
        editor.insert("a👨‍👩‍👧")
        tap(KeySlot.Delete)
        assertEquals("a", text)
        editor.insert("bcd")
        page.setSelection(1, 3)
        tap(KeySlot.Delete)
        assertEquals("ad", text)
    }

    @Test
    fun `holding space moves the cursor and types nothing`() {
        type("cat")
        editor.cursor = 3
        val (x, y) = center(KeySlot.Space)
        touch(MotionEvent.ACTION_DOWN, x to y)
        pause(450)
        touch(MotionEvent.ACTION_MOVE, x - 19 * density to y)
        touch(MotionEvent.ACTION_UP, x - 19 * density to y)
        assertEquals("cat", text)
        assertEquals(1, page.selectionStart)
        touch(MotionEvent.ACTION_DOWN, x to y)
        pause(450)
        touch(MotionEvent.ACTION_MOVE, x - 90 * density to y)
        touch(MotionEvent.ACTION_UP, x - 90 * density to y)
        assertEquals(0, page.selectionStart)
    }

    @Test
    fun `a cancelled touch types nothing`() {
        touch(MotionEvent.ACTION_DOWN, center(KeySlot.Letter('a')))
        touch(MotionEvent.ACTION_CANCEL, center(KeySlot.Letter('a')))
        pause(1_000)
        assertEquals("", text)
    }

    @Test
    fun `fields say what they are`() {
        fun traits(type: Int, options: Int = 0) = EditorInfo().apply { inputType = type; imeOptions = options }.traits()

        assertEquals(FieldTraits(), traits(InputType.TYPE_CLASS_TEXT))
        assertTrue(traits(InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD).secret)
        assertTrue(traits(InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD).secret)
        assertEquals("Search", traits(InputType.TYPE_CLASS_TEXT, EditorInfo.IME_ACTION_SEARCH).returnLook.label)
        val chat = EditorInfo.IME_ACTION_SEND or EditorInfo.IME_FLAG_NO_ENTER_ACTION
        assertEquals("Return", traits(InputType.TYPE_CLASS_TEXT, chat).returnLook.label)
    }

    @Test
    fun `TalkBack finds every key, types with it and offers its teams`() {
        val nodes = view.accessibilityNodeProvider
        val index = view.layout.keys.indexOfFirst { it.slot == KeySlot.Letter('s') }
        val node = nodes.createAccessibilityNodeInfo(index)!!
        assertEquals("s", node.contentDescription)
        nodes.performAction(index, AccessibilityNodeInfo.ACTION_CLICK, null)
        val team = node.actionList.single { it.label == "sh" }
        nodes.performAction(index, team.id, null)
        assertEquals("ssh", text)
    }

    @Test
    fun `the app asks for no permissions`() {
        val info = context.packageManager.getPackageInfo(context.packageName, android.content.pm.PackageManager.GET_PERMISSIONS)
        assertNull(info.requestedPermissions)
    }

    private companion object {
        const val WIDTH = 360
    }
}
