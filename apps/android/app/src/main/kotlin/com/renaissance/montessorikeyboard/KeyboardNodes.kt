package com.renaissance.montessorikeyboard

import android.graphics.Rect
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction
import android.view.accessibility.AccessibilityNodeProvider
import com.renaissance.montessorikeyboard.core.Box
import com.renaissance.montessorikeyboard.core.KeyLayer
import com.renaissance.montessorikeyboard.core.KeySlot
import com.renaissance.montessorikeyboard.core.Phonograms

/** The keys and rhymes for TalkBack: one node each, since the keyboard itself is a single view. */
internal class KeyboardNodes(private val view: KeyboardView) : AccessibilityNodeProvider() {
    private class Item(val label: String, val box: Box, val slot: KeySlot?, val rhyme: String?)

    private val model
        get() = view.keyboardModel

    private var hovered = View.NO_ID
    private var focused = View.NO_ID

    /** Rhymes first, then the keys, in reading order. A node's id is its place here. */
    private fun items(): List<Item> =
        model.rhymes.zip(view.layout.stripSlots).map { (word, box) -> Item(word, box, null, word) } +
            view.layout.keys.map { Item(label(it.slot), it.box, it.slot, null) }

    private fun label(slot: KeySlot): String =
        when (slot) {
            is KeySlot.Letter -> model.label(slot.letter)
            is KeySlot.Digit -> slot.digit.toString()
            is KeySlot.Mark -> slot.mark
            KeySlot.Shift -> if (model.capsLock) "Caps lock" else "Shift"
            KeySlot.Delete -> "Delete"
            KeySlot.Layer -> if (model.layer == KeyLayer.LETTERS) "Numbers" else "Letters"
            KeySlot.Globe -> "Next keyboard"
            KeySlot.Space -> "Space"
            KeySlot.Return -> model.field.returnLook.label
            KeySlot.Blank -> ""
        }

    private fun teams(item: Item): List<String> {
        val letter = (item.slot as? KeySlot.Letter)?.letter ?: return emptyList()
        return if (model.settings.phonograms) Phonograms.teams(model.label(letter).single()) else emptyList()
    }

    @Suppress("DEPRECATION") // obtain() and setBoundsInParent are what API 29 has.
    override fun createAccessibilityNodeInfo(id: Int): AccessibilityNodeInfo? {
        val items = items()
        if (id == HOST_VIEW_ID) {
            return AccessibilityNodeInfo.obtain(view).also { info ->
                view.onInitializeAccessibilityNodeInfo(info)
                items.indices.forEach { info.addChild(view, it) }
            }
        }
        val item = items.getOrNull(id) ?: return null
        return AccessibilityNodeInfo.obtain(view, id).apply {
            setParent(view)
            packageName = view.context.packageName
            className = "android.widget.Button"
            contentDescription = item.label
            isEnabled = true
            isClickable = true
            isFocusable = true
            isVisibleToUser = true
            isAccessibilityFocused = id == focused
            // A letter types when the finger lifts, as TalkBack does on any keyboard.
            isTextEntryKey = item.slot != null
            val bounds = view.boundsInView(item.box)
            setBoundsInParent(bounds)
            val corner = IntArray(2).also(view::getLocationOnScreen)
            setBoundsInScreen(Rect(bounds).apply { offset(corner[0], corner[1]) })
            addAction(AccessibilityAction.ACTION_CLICK)
            addAction(
                if (id == focused) AccessibilityAction.ACTION_CLEAR_ACCESSIBILITY_FOCUS
                else AccessibilityAction.ACTION_ACCESSIBILITY_FOCUS
            )
            teams(item).forEachIndexed { index, team -> addAction(AccessibilityAction(FIRST_TEAM + index, team)) }
        }
    }

    override fun performAction(id: Int, action: Int, arguments: Bundle?): Boolean {
        val item = items().getOrNull(id) ?: return false
        when (action) {
            AccessibilityNodeInfo.ACTION_CLICK -> {
                item.slot?.let(view::tap)
                item.rhyme?.let(model::swap)
            }
            AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS -> {
                focused = id
                send(id, AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUSED)
            }
            AccessibilityNodeInfo.ACTION_CLEAR_ACCESSIBILITY_FOCUS -> {
                focused = View.NO_ID
                send(id, AccessibilityEvent.TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED)
            }
            else -> {
                val team = teams(item).getOrNull(action - FIRST_TEAM) ?: return false
                model.type(team)
            }
        }
        return true
    }

    /** TalkBack turns a finger sliding over the keyboard into hovers: tell it which key is under it. */
    fun hover(event: MotionEvent, x: Double, y: Double): Boolean {
        val id =
            if (event.actionMasked == MotionEvent.ACTION_HOVER_EXIT) View.NO_ID
            else items().indexOfFirst { it.box.contains(x, y) }
        if (id == hovered) return id != View.NO_ID
        if (hovered != View.NO_ID) send(hovered, AccessibilityEvent.TYPE_VIEW_HOVER_EXIT)
        hovered = id
        if (id != View.NO_ID) send(id, AccessibilityEvent.TYPE_VIEW_HOVER_ENTER)
        return true
    }

    /** The keys moved or changed: TalkBack should read them anew. */
    fun changed() {
        hovered = View.NO_ID
        send(HOST_VIEW_ID, AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
    }

    private fun send(id: Int, type: Int) {
        val manager = view.context.getSystemService(AccessibilityManager::class.java)
        if (!manager.isEnabled) return
        @Suppress("DEPRECATION")
        val event = AccessibilityEvent.obtain(type)
        event.packageName = view.context.packageName
        event.className = "android.widget.Button"
        event.setSource(view, id)
        items().getOrNull(id)?.let { event.contentDescription = it.label }
        view.parent?.requestSendAccessibilityEvent(view, event)
    }

    private companion object {
        /** Our own actions' ids, one per team, in the range for an app's own so they never meet Android's. */
        const val FIRST_TEAM = 0x7F0F0000
    }
}
