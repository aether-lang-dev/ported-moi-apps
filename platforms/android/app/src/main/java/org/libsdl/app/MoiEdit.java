package org.libsdl.app;

import android.content.Context;
import android.text.Editable;
import android.text.InputType;
import android.text.Selection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import java.nio.charset.StandardCharsets;

// SDL 3.4's input connection diffs every composing update as committed
// text. Keep its key handling and editor flags, but expose preedit to moi.
// This adapter uses package access to the pinned SDL Android library.
public final class MoiEdit extends SDLDummyEdit {
    public MoiEdit(Context context) {
        super(context);
        setVisibility(GONE);
        setDefaultFocusHighlightEnabled(false);
    }

    private static native void editing(byte[] utf8, int start, int length);

    // Back can hide the keyboard without taking focus from SDL's editor.
    // showSoftInput then reuses its previous EditorInfo and composition,
    // even when SDL has already assigned the next field's input type.
    @Override void setInputType(int type) {
        super.setInputType(type);
        restartConnection();
    }

    public void reset(int mode) {
        if (mode >= 0) {
            int type = InputType.TYPE_CLASS_TEXT;
            switch (mode) {
                case 1: type |= InputType.TYPE_TEXT_VARIATION_PASSWORD; break;
                case 2: type = InputType.TYPE_CLASS_NUMBER; break;
                case 3: type |= InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS; break;
                default:
                    type |= InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_AUTO_CORRECT
                            | InputType.TYPE_TEXT_FLAG_AUTO_COMPLETE;
                    if (mode == 4) type |= InputType.TYPE_TEXT_FLAG_MULTI_LINE;
            }
            super.setInputType(type);
        }
        restartConnection();
    }

    private void restartConnection() {
        ic = null;
        if (hasFocus() && isShown()) {
            getContext().getSystemService(InputMethodManager.class).restartInput(this);
        }
    }

    @Override public InputConnection onCreateInputConnection(EditorInfo info) {
        info.inputType = input_type;
        info.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI | EditorInfo.IME_FLAG_NO_FULLSCREEN;
        ic = new Connection();
        return ic;
    }

    private final class Connection extends SDLInputConnection {
        private boolean composing;

        Connection() { super(MoiEdit.this, true); }

        @Override protected void updateText() {
            if (ic != this) return;
            Editable value = getEditable();
            int a = getComposingSpanStart(value), b = getComposingSpanEnd(value);
            if (a >= 0 && b > a) {
                String preview = value.subSequence(a, b).toString();
                int first = Math.max(a, Math.min(b, Selection.getSelectionStart(value)));
                int last = Math.max(a, Math.min(b, Selection.getSelectionEnd(value)));
                int start = Math.min(first, last) - a, end = Math.max(first, last) - a;
                composing = true;
                editing(preview.getBytes(StandardCharsets.UTF_8),
                        preview.codePointCount(0, start), preview.codePointCount(start, end));
                return;
            }
            if (composing) {
                composing = false;
                editing(new byte[0], 0, 0);
            }
            super.updateText();
        }

        @Override public boolean setSelection(int start, int end) {
            boolean ok = super.setSelection(start, end);
            if (ok && composing) updateText();
            return ok;
        }

        @Override public boolean finishComposingText() {
            boolean ok = super.finishComposingText();
            if (ok && composing) updateText();
            return ok;
        }

        @Override public void closeConnection() {
            if (ic == this) {
                ic = null;
                if (composing) editing(new byte[0], 0, 0);
            }
            super.closeConnection();
        }
    }
}
