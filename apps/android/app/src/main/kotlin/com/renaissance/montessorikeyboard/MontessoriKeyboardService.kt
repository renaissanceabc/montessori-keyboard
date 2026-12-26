package com.renaissance.montessorikeyboard

import android.content.SharedPreferences
import android.content.res.Configuration
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.WindowInsetsController
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import com.renaissance.montessorikeyboard.core.KeyboardHost
import com.renaissance.montessorikeyboard.core.KeyboardModel
import com.renaissance.montessorikeyboard.core.Palette

/** The keyboard: it hosts [KeyboardView] and types into whatever field is open. */
class MontessoriKeyboardService : InputMethodService(), KeyboardHost {
    private lateinit var store: SettingsStore
    private lateinit var model: KeyboardModel
    private var keyboard: KeyboardView? = null

    private val editor = FieldEditor { currentInputConnection }

    // Preferences hold listeners weakly, so this one needs a home here.
    private val settingsChanged =
        SharedPreferences.OnSharedPreferenceChangeListener { _, _ -> model.settings = store.load() }

    override fun onCreate() {
        super.onCreate()
        store = SettingsStore(this)
        model = KeyboardModel(store.load(), this)
        store.preferences.registerOnSharedPreferenceChangeListener(settingsChanged)
    }

    override fun onDestroy() {
        store.preferences.unregisterOnSharedPreferenceChangeListener(settingsChanged)
        super.onDestroy()
    }

    override fun onCreateInputView(): View {
        val walnut = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        val palette = if (walnut) Palette.walnut else Palette.maple
        styleNavigationBar(palette, walnut)
        return KeyboardView(this, model, palette).also {
            it.onNextKeyboard = ::nextKeyboard
            it.onListKeyboards = { getSystemService(InputMethodManager::class.java).showInputMethodPicker() }
            keyboard = it
        }
    }

    /** The strip under the keyboard where Android draws its own hide and switch buttons. */
    @Suppress("DEPRECATION") // From Android 15 it is see-through and shows the keyboard view's own background.
    private fun styleNavigationBar(palette: Palette, walnut: Boolean) {
        val window = window?.window ?: return
        window.navigationBarColor = palette.systemBand
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val light = WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(if (walnut) 0 else light, light)
        }
    }

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        editor.cursor = info.initialSelEnd
        keyboard?.showsGlobe = shouldOfferSwitchingToNextInputMethod()
        model.fit(info.traits(), restarting)
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        keyboard?.cancelTouches()
    }

    override fun onUpdateSelection(
        oldSelStart: Int,
        oldSelEnd: Int,
        newSelStart: Int,
        newSelEnd: Int,
        candidatesStart: Int,
        candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        editor.cursor = newSelEnd
        model.refresh()
    }

    /** On its side a phone would swap the app for a full-screen text box, which loses the page being written on. */
    override fun onEvaluateFullscreenMode(): Boolean = false

    /** The clear room above the keyboard belongs to the app: it lays out and gets touches as if it weren't there. */
    override fun onComputeInsets(outInsets: Insets) {
        super.onComputeInsets(outInsets)
        val view = keyboard ?: return
        if (!isInputViewShown) return
        val top = IntArray(2).also(view::getLocationInWindow)[1] + view.headroom
        outInsets.contentTopInsets = top
        outInsets.visibleTopInsets = top
        // An open popup reaches into that room, and a team left showing there can be tapped.
        outInsets.touchableInsets =
            if (model.popupLetter == null) Insets.TOUCHABLE_INSETS_CONTENT else Insets.TOUCHABLE_INSETS_FRAME
    }

    private fun nextKeyboard() {
        switchToNextInputMethod(false)
    }

    // KeyboardHost

    override fun insert(text: String) = editor.insert(text)

    override fun deleteBackward() = editor.deleteBackward()

    override fun replaceBefore(count: Int, text: String) = editor.replaceBefore(count, text)

    override fun textBeforeCursor(): String = editor.textBeforeCursor()

    override fun moveCursor(offset: Int) = editor.moveCursor(offset)

    override fun enter() {
        val action = currentInputEditorInfo?.enterAction
        if (action != null) {
            currentInputConnection?.performEditorAction(action)
        } else {
            sendKeyChar('\n')
        }
    }

    /** Sound and a light tap under the finger. Neither needs a permission, unlike iOS's Full Access. */
    override fun click() {
        if (!model.settings.keyClicks) return
        keyboard?.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        getSystemService(AudioManager::class.java).playSoundEffect(AudioManager.FX_KEYPRESS_STANDARD)
    }
}
