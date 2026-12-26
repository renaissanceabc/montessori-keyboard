package com.renaissance.montessorikeyboard

import android.app.Activity
import android.content.Intent
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.text.InputType
import android.view.View
import android.view.WindowInsets
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import com.renaissance.montessorikeyboard.core.KeyboardSettings

/** A bare setup and settings page, enough to try the keyboard. The iOS companion app's design is not ported. */
class SettingsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val padding = (20 * resources.displayMetrics.density).toInt()
        val column =
            LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(padding, padding, padding, padding)
            }
        val bold = Typeface.createFromAsset(assets, "AlloLearner-Bold.otf")
        val regular = Typeface.createFromAsset(assets, "AlloLearner-Regular.otf")

        fun <T : TextView> add(view: T, text: Int, font: Typeface = regular): T {
            view.setText(text)
            view.typeface = font
            view.textSize = 18f
            view.minHeight = 3 * padding
            column.addView(view)
            return view
        }

        add(TextView(this), R.string.app_name, bold).textSize = 28f
        add(Button(this), R.string.turn_on).setOnClickListener {
            startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS))
        }
        add(Button(this), R.string.choose).setOnClickListener {
            getSystemService(InputMethodManager::class.java).showInputMethodPicker()
        }
        column.addView(
            EditText(this).apply {
                id = R.id.try_it // Android keeps the text through a rebuild only for a view with an id.
                setHint(R.string.try_it)
                typeface = regular
                textSize = 24f
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            }
        )

        val preferences = SettingsStore(this).preferences
        val defaults = KeyboardSettings()
        listOf(
                Triple(SettingsStore.QWERTY, R.string.qwerty, false),
                Triple(SettingsStore.CURSIVE, R.string.cursive, defaults.cursive),
                Triple(SettingsStore.CAPITALS, R.string.capitals, defaults.capitalsWithShift),
                Triple(SettingsStore.PHONOGRAMS, R.string.phonograms, defaults.phonograms),
                Triple(SettingsStore.RHYMES, R.string.rhymes, defaults.rhymes),
                Triple(SettingsStore.BEADS, R.string.beads, defaults.beads),
                Triple(SettingsStore.KEY_CLICKS, R.string.key_clicks, defaults.keyClicks),
            )
            .forEach { (key, label, default) ->
                val switch = add(Switch(this), label)
                switch.isChecked = preferences.getBoolean(key, default)
                switch.setOnCheckedChangeListener { _, on -> preferences.edit().putBoolean(key, on).apply() }
            }

        setContentView(ScrollView(this).apply { addView(column) }.also(::keepClearOfBars))
    }

    /** Apps draw under the system bars from Android 15 on. */
    private fun keepClearOfBars(view: View) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        view.setOnApplyWindowInsetsListener { page, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime())
            page.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsets.CONSUMED
        }
    }
}
