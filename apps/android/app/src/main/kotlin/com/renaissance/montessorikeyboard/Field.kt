package com.renaissance.montessorikeyboard

import android.text.InputType
import android.view.inputmethod.EditorInfo
import com.renaissance.montessorikeyboard.core.FieldKind
import com.renaissance.montessorikeyboard.core.FieldTraits
import com.renaissance.montessorikeyboard.core.ReturnLook

/** The field's action for return, or null when return types a new line. */
val EditorInfo.enterAction: Int?
    get() {
        if (imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0) return null
        val action = imeOptions and EditorInfo.IME_MASK_ACTION
        return action.takeIf { it != EditorInfo.IME_ACTION_NONE && it != EditorInfo.IME_ACTION_UNSPECIFIED }
    }

/** Reads what kind of field this is from its input type and return action. */
fun EditorInfo.traits(): FieldTraits {
    val variation = inputType and InputType.TYPE_MASK_VARIATION
    val inputClass = inputType and InputType.TYPE_MASK_CLASS
    val text = inputClass == InputType.TYPE_CLASS_TEXT
    return FieldTraits(
        kind =
            when {
                inputClass == InputType.TYPE_CLASS_NUMBER ||
                    inputClass == InputType.TYPE_CLASS_PHONE ||
                    inputClass == InputType.TYPE_CLASS_DATETIME -> FieldKind.NUMBER
                text &&
                    (variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS ||
                        variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS) -> FieldKind.EMAIL
                text && variation == InputType.TYPE_TEXT_VARIATION_URI -> FieldKind.WEB
                else -> FieldKind.TEXT
            },
        returnLook =
            when (enterAction) {
                null -> ReturnLook.NEWLINE
                EditorInfo.IME_ACTION_SEARCH -> ReturnLook.SEARCH
                EditorInfo.IME_ACTION_SEND -> ReturnLook.SEND
                EditorInfo.IME_ACTION_GO -> ReturnLook.GO
                else -> ReturnLook.DONE
            },
        secret =
            if (text)
                variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            else
                inputClass == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD,
    )
}
