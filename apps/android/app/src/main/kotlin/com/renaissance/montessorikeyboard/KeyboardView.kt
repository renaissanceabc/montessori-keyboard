package com.renaissance.montessorikeyboard

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.view.accessibility.AccessibilityNodeProvider
import com.renaissance.montessorikeyboard.core.Box
import com.renaissance.montessorikeyboard.core.KeyPress
import com.renaissance.montessorikeyboard.core.KeySlot
import com.renaissance.montessorikeyboard.core.KeyboardLayout
import com.renaissance.montessorikeyboard.core.KeyboardModel
import com.renaissance.montessorikeyboard.core.Metrics
import com.renaissance.montessorikeyboard.core.Palette
import com.renaissance.montessorikeyboard.core.PlacedKey
import com.renaissance.montessorikeyboard.core.PopupLayout
import com.renaissance.montessorikeyboard.core.RowKey
import kotlin.math.ceil

/** The whole keyboard in one view: the strip, the tiles and the popup, drawn from parts. All geometry is in dp. */
@SuppressLint("ViewConstructor") // Only the input method makes one.
class KeyboardView(context: Context, private val model: KeyboardModel, private val palette: Palette) : View(context) {
    var onNextKeyboard: () -> Unit = {}
    var onListKeyboards: () -> Unit = {}

    var showsGlobe = false
        set(value) {
            field = value
            modelChanged()
        }

    private val density = resources.displayMetrics.density
    private val painter = KeyboardPainter(context.assets, palette)
    private val nodes = KeyboardNodes(this)

    private var rows: List<List<RowKey>> = emptyList()
    private var metrics = Metrics()

    internal var layout = KeyboardLayout(emptyList(), 0.0, metrics)
        private set

    internal var popup: PopupLayout? = null
        private set

    /** The held key the popup sits over. */
    private var anchor: Box? = null

    /** Each finger on the keyboard, by pointer id. */
    private val touches = mutableMapOf<Int, Touch>()

    /** When each key was last let go, so its flash and lifted copy can fade. */
    private val releasedAt = mutableMapOf<KeySlot, Long>()

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        model.onChange = ::modelChanged
        modelChanged()
    }

    /** The clear room above the keyboard, in pixels. */
    val headroom: Int
        get() = pixels(metrics.headroom)

    private fun pixels(dp: Double) = ceil(dp * density).toInt()

    private fun modelChanged() {
        val screen = resources.configuration
        val newMetrics =
            Metrics(
                tablet = screen.smallestScreenWidthDp >= 600,
                compact = screen.screenHeightDp != Configuration.SCREEN_HEIGHT_DP_UNDEFINED && screen.screenHeightDp < SHORT_SCREEN,
                strip = model.settings.rhymes,
            )
        val newRows = model.rows(showsGlobe)
        if (newMetrics != metrics) requestLayout()
        if (newRows != rows || newMetrics != metrics) {
            rows = newRows
            metrics = newMetrics
            place()
        }
        val held = anchor
        val open = popup != null
        popup =
            if (model.popupLetter == null || held == null) null
            else PopupLayout(held, model.popupChoices.size, layout.width, layout.metrics.scale)
        // The input method works out which touches are the keyboard's after each layout.
        if (open != (popup != null)) requestLayout()
        invalidate()
    }

    private fun place() {
        layout = KeyboardLayout(rows, width / density.toDouble(), metrics)
        nodes.changed()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), pixels(metrics.viewHeight) + paddingBottom)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) = place()

    /** Where Android draws its hide and switch buttons inside the keyboard's window, the keys stay above them. */
    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        @Suppress("DEPRECATION") // The typed insets need API 30.
        setPadding(0, 0, 0, insets.systemWindowInsetBottom)
        return insets
    }

    // Drawing

    override fun onDraw(canvas: Canvas) {
        val now = SystemClock.uptimeMillis()
        canvas.scale(density, density)
        val top = metrics.headroom
        painter.background(canvas, Box(0.0, top, layout.width, height / density - top))
        model.rhymes.zip(layout.stripSlots).forEachIndexed { index, (word, slot) ->
            val pressed = touches.values.any { it is Touch.Strip && it.index == index }
            painter.rhyme(canvas, word, slot, divider = index > 0, pressed, model.settings.cursive, layout.metrics.scale)
        }
        var fading = false
        for (key in layout.keys) {
            val since = releasedAt[key.slot]?.let { now - it }
            if (since != null && since < FLASH) fading = true
            val flash = if (isDown(key.slot)) 1f else if (since == null) 0f else 1 - since / FLASH.toFloat()
            painter.key(canvas, key, model, metrics, isDown(key.slot), flash.coerceIn(0f, 1f))
        }
        for (key in layout.keys) {
            if (!key.slot.isTile || model.popupLetter != null) continue
            val since = releasedAt[key.slot]?.let { now - it - LIFT_LINGERS }
            val alpha = if (isDown(key.slot)) 1f else if (since == null) 0f else 1 - since / LIFT_FADES.toFloat()
            if (alpha > 0) painter.lifted(canvas, key, model, metrics, alpha.coerceAtMost(1f), layout.width)
        }
        popup?.let { painter.popup(canvas, it, model.popupChoices, model.popupChoice, model.settings.cursive, layout.metrics.scale) }
        if (fading) postInvalidateOnAnimation()
    }

    private fun isDown(slot: KeySlot) = touches.values.any { it is Touch.Key && it.key.slot == slot && it.press.active }

    // Touch

    /** What a finger went down on. */
    private sealed interface Touch {
        class Key(val key: PlacedKey, val press: KeyPress, val timer: Runnable, var x: Double) : Touch

        class Strip(val index: Int) : Touch

        class Popup(val index: Int) : Touch
    }

    // A tap types through the accessibility nodes, one per key, rather than through the view's own click.
    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val index = event.actionIndex
        val x = event.getX(index) / density.toDouble()
        val y = event.getY(index) / density.toDouble()
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN,
            MotionEvent.ACTION_POINTER_DOWN -> begin(event.getPointerId(index), x, y)
            MotionEvent.ACTION_MOVE ->
                for (i in 0 until event.pointerCount) {
                    val touch = touches[event.getPointerId(i)] as? Touch.Key ?: continue
                    if (touch.press.held) slide(touch, event.getX(i) / density.toDouble(), event.getY(i) / density.toDouble())
                }
            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_POINTER_UP -> end(event.getPointerId(index), x, y)
            MotionEvent.ACTION_CANCEL -> cancelTouches()
        }
        return true
    }

    private fun begin(pointer: Int, x: Double, y: Double) {
        val chip = popup?.chips?.indexOfFirst { it.contains(x, y) } ?: -1
        val rhyme = layout.stripSlots.indexOfFirst { it.contains(x, y) }
        if (chip >= 0) {
            touches[pointer] = Touch.Popup(chip)
        } else if (rhyme in model.rhymes.indices) {
            touches[pointer] = Touch.Strip(rhyme)
        } else {
            layout.keyAt(x, y)?.let { press(pointer, it, x) }
        }
        invalidate()
    }

    private fun press(pointer: Int, key: PlacedKey, x: Double) {
        val repeats = key.slot == KeySlot.Delete
        val press = KeyPress(repeats)
        lateinit var touch: Touch.Key
        val timer =
            object : Runnable {
                override fun run() {
                    if (!press.active) return
                    if (repeats) {
                        model.tapDelete()
                        postDelayed(this, REPEAT_EVERY)
                    } else if (hold(touch)) {
                        press.hold()
                    }
                }
            }
        touch = Touch.Key(key, press, timer, x)
        touches[pointer] = touch
        if (repeats) model.tapDelete()
        postDelayed(timer, if (repeats) REPEAT_AFTER else HOLD_AFTER)
    }

    /** Whether holding the key did something, so lifting doesn't also type it. */
    private fun hold(touch: Touch.Key): Boolean =
        when (val slot = touch.key.slot) {
            is KeySlot.Letter -> {
                anchor = touch.key.box
                model.hold(slot.letter)
            }
            KeySlot.Space -> {
                model.beginTrackpad()
                true
            }
            KeySlot.Globe -> {
                onListKeyboards()
                true
            }
            else -> false
        }

    private fun slide(touch: Touch.Key, x: Double, y: Double) {
        if (touch.key.slot is KeySlot.Letter) {
            popup?.let { model.choose(it.choice(x, y)) }
        } else if (touch.key.slot == KeySlot.Space) {
            val steps = ((x - touch.x) / CURSOR_STEP).toInt()
            model.moveCursor(steps)
            touch.x += steps * CURSOR_STEP
        }
    }

    private fun end(pointer: Int, x: Double, y: Double) {
        when (val touch = touches.remove(pointer)) {
            is Touch.Key -> {
                removeCallbacks(touch.timer)
                releasedAt[touch.key.slot] = SystemClock.uptimeMillis()
                when (touch.press.end()) {
                    KeyPress.Release.TAP -> tap(touch.key.slot)
                    KeyPress.Release.LIFT ->
                        if (touch.key.slot == KeySlot.Space) model.endTrackpad()
                        else if (touch.key.slot is KeySlot.Letter) model.liftFromPopup()
                    KeyPress.Release.NONE -> Unit
                }
            }
            is Touch.Strip ->
                if (layout.stripSlots.getOrNull(touch.index)?.contains(x, y) == true) {
                    model.rhymes.getOrNull(touch.index)?.let(model::swap)
                }
            is Touch.Popup -> if (popup?.chips?.getOrNull(touch.index)?.contains(x, y) == true) model.pick(touch.index)
            null -> Unit
        }
        invalidate()
    }

    /** Lets every finger go without typing. */
    fun cancelTouches() {
        touches.values.filterIsInstance<Touch.Key>().forEach {
            removeCallbacks(it.timer)
            it.press.cancel()
        }
        touches.clear()
        if (model.trackpad) model.endTrackpad()
        model.closePopup()
    }

    override fun onDetachedFromWindow() {
        cancelTouches()
        super.onDetachedFromWindow()
    }

    internal fun tap(slot: KeySlot) {
        when (slot) {
            is KeySlot.Letter -> model.tap(slot.letter)
            is KeySlot.Digit -> model.tap(slot.digit.toString())
            is KeySlot.Mark -> model.tap(slot.mark)
            KeySlot.Shift -> model.tapShift(SystemClock.uptimeMillis())
            KeySlot.Delete -> model.tapDelete()
            KeySlot.Layer -> model.toggleLayer()
            KeySlot.Globe -> onNextKeyboard()
            KeySlot.Space -> model.tapSpace()
            KeySlot.Return -> model.tapReturn()
            KeySlot.Blank -> Unit
        }
    }

    // TalkBack

    override fun getAccessibilityNodeProvider(): AccessibilityNodeProvider = nodes

    override fun dispatchHoverEvent(event: MotionEvent): Boolean =
        nodes.hover(event, event.x / density.toDouble(), event.y / density.toDouble()) || super.dispatchHoverEvent(event)

    internal fun boundsInView(box: Box) =
        android.graphics.Rect(
            (box.x * density).toInt(),
            (box.y * density).toInt(),
            (box.maxX * density).toInt(),
            (box.maxY * density).toInt(),
        )

    internal val keyboardModel
        get() = model

    private companion object {
        const val HOLD_AFTER = 400L
        const val REPEAT_AFTER = 450L
        const val REPEAT_EVERY = 90L
        const val CURSOR_STEP = 9.0
        const val FLASH = 250L
        const val LIFT_LINGERS = 70L
        const val LIFT_FADES = 80L

        /** Screens shorter than this get the compact tiles, so the keyboard doesn't take them over. */
        const val SHORT_SCREEN = 640
    }
}
