package com.renaissance.montessorikeyboard

import android.os.Looper
import android.view.inputmethod.EditorInfo
import com.renaissance.montessorikeyboard.core.KeySlot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class MontessoriKeyboardServiceTest {
    @Test
    fun `the service starts, shows the keyboard and follows a setting at once`() {
        val service = Robolectric.buildService(MontessoriKeyboardService::class.java).create().get()
        val view = service.onCreateInputView() as KeyboardView
        service.onStartInputView(EditorInfo(), false)
        assertEquals('a', firstLetter(view))
        assertFalse(service.onEvaluateFullscreenMode())

        SettingsStore(service).preferences.edit().putBoolean(SettingsStore.QWERTY, true).commit()
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals('q', firstLetter(view))
    }

    private fun firstLetter(view: KeyboardView) =
        (view.layout.keys.first().slot as KeySlot.Letter).letter
}
