package org.moi.scheme;

import android.graphics.Rect;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import static android.view.accessibility.AccessibilityNodeInfo.*;
import static android.view.accessibility.AccessibilityEvent.*;

// The SDL surface owns the virtual children. Only Android's UI thread
// touches this snapshot. Actions return through the SDL event queue.
final class MoiAccessibility extends AccessibilityNodeProvider {
    private static final int STRIDE = 13, GROUP = 10, LIVE = 512, SECRET = 64;
    private static final int SWITCH = 5, RADIO = 6, SLIDER = 7, PROGRESS = 8, CHOICE = 9;
    private static final String[] CLASSES = {"android.widget.TextView", "android.widget.Button",
            "android.widget.CheckBox", "android.widget.EditText", "android.widget.ScrollView",
            "android.widget.Switch", "android.widget.RadioButton", "android.widget.SeekBar",
            "android.widget.ProgressBar", "android.widget.Spinner", "android.view.ViewGroup"};
    private static final int NONE = Integer.MIN_VALUE;
    private final View host;
    private final AccessibilityManager manager;
    private int[] data = new int[0];
    private String[] strings = new String[0];
    private int reading = NONE, hovering = NONE, typing = NONE;

    MoiAccessibility(View surface) {
        host = surface;
        manager = surface.getContext().getSystemService(AccessibilityManager.class);
        surface.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        surface.setAccessibilityDelegate(new View.AccessibilityDelegate() {
            @Override
            public AccessibilityNodeProvider getAccessibilityNodeProvider(View view) {
                return MoiAccessibility.this;
            }
        });
        surface.setOnHoverListener((v, event) -> explore(event));
    }

    private int index(int id) {
        for (int i = 0; i < data.length; i += STRIDE) if (data[i] == id) return i;
        return -1;
    }

    private Rect bounds(int i) {
        return new Rect(data[i+3], data[i+4], data[i+5], data[i+6]);
    }

    void replace(int[] next, String[] labels) {
        int old = typing;
        int[] before = data;
        String[] prior = strings;
        data = next;
        strings = labels;
        if (index(reading) < 0) reading = NONE;
        if (index(hovering) < 0) hovering = NONE;
        typing = NONE;
        for (int i = 0; i < data.length; i += STRIDE)
            if ((data[i+2] & 2) != 0) typing = data[i];
        if (manager.isEnabled()) {
            host.sendAccessibilityEvent(TYPE_WINDOW_CONTENT_CHANGED);
            if (typing != NONE && typing != old) send(typing, TYPE_VIEW_FOCUSED);
            for (int i = 0; i < data.length; i += STRIDE) {
                int role = data[i+1], flags = data[i+2];
                if (role != 3 && role != 4 && (flags & LIVE) == 0) continue;
                int j = i;
                if (j >= before.length || before[j] != data[i]) {
                    for (j = 0; j < before.length && before[j] != data[i]; j += STRIDE) {}
                    if (j == before.length) continue;
                }
                int a = i/STRIDE*4, b = j/STRIDE*4;
                if ((flags & LIVE) != 0 && !labels[a].equals(prior[b]))
                    send(data[i], TYPE_WINDOW_CONTENT_CHANGED);
                if (role == 4 && data[i+9] != before[j+9]) send(data[i], TYPE_VIEW_SCROLLED);
                if (role == 3 && (flags & SECRET) == 0) {
                    if (!labels[a+1].equals(prior[b+1])) send(data[i], TYPE_VIEW_TEXT_CHANGED, prior[b+1]);
                    if (data[i+11] >= 0 && (data[i+11] != before[j+11] || data[i+12] != before[j+12]))
                        send(data[i], TYPE_VIEW_TEXT_SELECTION_CHANGED);
                    if (!labels[a+3].equals(prior[b+3])) send(data[i], TYPE_WINDOW_CONTENT_CHANGED);
                }
            }
        }
    }

    private void send(int id, int type) {
        send(id, type, null);
    }

    private void send(int id, int type, String before) {
        int i = index(id);
        if (i < 0 || !manager.isEnabled() || host.getParent() == null) return;
        AccessibilityEvent e = AccessibilityEvent.obtain(type);
        e.setSource(host, id);
        e.setPackageName(host.getContext().getPackageName());
        e.setClassName(CLASSES[data[i+1]]);
        int s = i/STRIDE*4;
        String value = strings[s+1];
        e.setContentDescription(strings[s]);
        e.setPassword((data[i+2] & SECRET) != 0);
        if (type == TYPE_VIEW_TEXT_SELECTION_CHANGED) {
            e.setFromIndex(data[i+11]);
            e.setToIndex(data[i+12]);
            e.setItemCount(value.length());
            e.getText().add(value);
        } else if (type == TYPE_VIEW_TEXT_CHANGED) {
            e.setBeforeText(before);
            e.setFromIndex(0);
            e.setRemovedCount(before.length());
            e.setAddedCount(value.length());
            e.getText().add(value);
        } else if (type == TYPE_WINDOW_CONTENT_CHANGED) {
            e.setContentChangeTypes(CONTENT_CHANGE_TYPE_TEXT);
            e.getText().add(strings[s+3].isEmpty() ? strings[s] : strings[s+3]);
        } else if (type == TYPE_VIEW_SCROLLED) {
            int current = (int)Float.intBitsToFloat(data[i+9]), max = (int)Float.intBitsToFloat(data[i+8]);
            if ((data[i+2] & 1024) != 0) { e.setScrollX(current); e.setMaxScrollX(max); }
            else { e.setScrollY(current); e.setMaxScrollY(max); }
        }
        e.setEnabled((data[i+2] & 1) != 0);
        e.setChecked((data[i+2] & 8) != 0);
        host.getParent().requestSendAccessibilityEvent(host, e);
    }

    private boolean explore(MotionEvent e) {
        if (!manager.isTouchExplorationEnabled()) return false;
        int target = NONE;
        if (e.getAction() != MotionEvent.ACTION_HOVER_EXIT) {
            for (int i = 0; i < data.length; i += STRIDE)
                if (bounds(i).contains((int)e.getX(), (int)e.getY())) target = data[i];
        }
        if (hovering != target) {
            send(target, TYPE_VIEW_HOVER_ENTER);
            send(hovering, TYPE_VIEW_HOVER_EXIT);
            hovering = target;
        }
        return target != NONE;
    }

    @Override public AccessibilityNodeInfo createAccessibilityNodeInfo(int id) {
        if (id == HOST_VIEW_ID) {
            AccessibilityNodeInfo root = AccessibilityNodeInfo.obtain(host);
            host.onInitializeAccessibilityNodeInfo(root);
            for (int i = 0; i < data.length; i += STRIDE)
                if (data[i+10] == 0) root.addChild(host, data[i]);
            return root;
        }
        int i = index(id);
        if (i < 0) return null;
        int role = data[i+1], flags = data[i+2];
        boolean enabled = (flags & 1) != 0;
        AccessibilityNodeInfo node = AccessibilityNodeInfo.obtain();
        node.setSource(host, id);
        int parent = index(data[i+10]);
        if (parent < 0) node.setParent(host);
        else node.setParent(host, data[parent]);
        if (role == GROUP || role == 4)
            for (int j = i+STRIDE; j < data.length; j += STRIDE)
                if (data[j+10] == id) node.addChild(host, data[j]);
        node.setPackageName(host.getContext().getPackageName());
        node.setClassName(CLASSES[role]);
        int s = i/STRIDE*4;
        String name = strings[s], value = strings[s+1], description = strings[s+2];
        String spoken = description.isEmpty() ? name : name + ". " + description;
        if ((flags & LIVE) != 0) node.setLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        if (role == 3) {
            node.setText(value);
            node.setHintText(spoken);
            // Some clients read only contentDescription and omit hint/error.
            node.setContentDescription(strings[s+3].isEmpty() ? spoken : spoken + ". " + strings[s+3]);
            node.setEditable(enabled);
            if (data[i+11] >= 0) node.setTextSelection(data[i+11], data[i+12]);
            if (enabled && (flags & SECRET) == 0) {
                node.addAction(ACTION_SET_TEXT);
                node.addAction(ACTION_SET_SELECTION);
            }
            node.setPassword((flags & 64) != 0);
            node.setMultiLine((flags & 128) != 0);
            node.setContentInvalid((flags & 256) != 0);
            if ((flags & 256) != 0) node.setError(strings[s+3]);
        } else if (role == CHOICE) {
            node.setText(value);
            node.setContentDescription(spoken + ", " + value);
            if (enabled) node.addAction((flags & 4) == 0 ? ACTION_EXPAND : ACTION_COLLAPSE);
        } else {
            node.setText(name);
            if (!description.isEmpty()) node.setContentDescription(spoken);
        }
        if (role == SLIDER || role == PROGRESS) {
            node.setRangeInfo(RangeInfo.obtain(RangeInfo.RANGE_TYPE_FLOAT,
                    Float.intBitsToFloat(data[i+7]), Float.intBitsToFloat(data[i+8]),
                    Float.intBitsToFloat(data[i+9])));
            if (role == SLIDER && enabled) node.addAction(AccessibilityAction.ACTION_SET_PROGRESS);
        }
        node.setEnabled(enabled);
        node.setFocusable(role != 0 && role != PROGRESS && role != GROUP && enabled);
        node.setFocused(typing == id);
        node.setSelected((flags & 4) != 0);
        node.setCheckable(role == 2 || role == SWITCH || role == RADIO);
        node.setChecked((flags & 8) != 0);
        if ((role == 4 || role == SLIDER) && enabled) {
            node.setScrollable(true);
            if ((flags & 16) != 0) node.addAction(ACTION_SCROLL_BACKWARD);
            if ((flags & 32) != 0) node.addAction(ACTION_SCROLL_FORWARD);
            node.addAction(ACTION_FOCUS);
        }
        node.setClickable(node.isFocusable() && role != 4 && role != SLIDER);
        if (node.isClickable()) {
            node.addAction(ACTION_CLICK);
            node.addAction(ACTION_FOCUS);
        }
        node.setAccessibilityFocused(reading == id);
        node.addAction(reading == id ? ACTION_CLEAR_ACCESSIBILITY_FOCUS : ACTION_ACCESSIBILITY_FOCUS);
        Rect b = bounds(i);
        Rect local = new Rect(b);
        if (parent >= 0) local.offset(-data[parent+3], -data[parent+4]);
        node.setBoundsInParent(local);
        int[] xy = new int[2];
        host.getLocationOnScreen(xy);
        b.offset(xy[0], xy[1]);
        node.setBoundsInScreen(b);
        Rect visible = new Rect();
        node.setVisibleToUser(host.getGlobalVisibleRect(visible) && Rect.intersects(b, visible));
        return node;
    }

    @Override public AccessibilityNodeInfo findFocus(int focus) {
        return createAccessibilityNodeInfo(focus == FOCUS_ACCESSIBILITY ? reading : typing);
    }

    @Override public boolean performAction(int id, int action, Bundle args) {
        if (id == HOST_VIEW_ID) return host.performAccessibilityAction(action, args);
        int i = index(id);
        if (i < 0) return false;
        if (action == ACTION_ACCESSIBILITY_FOCUS && reading != id) {
            send(reading, TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
            reading = id;
            send(id, TYPE_VIEW_ACCESSIBILITY_FOCUSED);
            return true;
        }
        if (action == ACTION_CLEAR_ACCESSIBILITY_FOCUS && reading == id) {
            reading = NONE;
            send(id, TYPE_VIEW_ACCESSIBILITY_FOCUS_CLEARED);
            return true;
        }
        int role = data[i+1];
        if (role == PROGRESS || role == GROUP || (data[i+2] & 1) == 0) return false;
        if (role == 3 && (data[i+2] & SECRET) == 0 && args != null) {
            if (action == ACTION_SET_TEXT) {
                CharSequence replacement = args.getCharSequence(ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE);
                if (replacement == null || replacement.length() > 1048576) return false;
                return MoiActivity.editAction(id, replacement.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8), -1, -1);
            }
            if (action == ACTION_SET_SELECTION) {
                int a = args.getInt(ACTION_ARGUMENT_SELECTION_START_INT, -1);
                int b = args.getInt(ACTION_ARGUMENT_SELECTION_END_INT, -1);
                String value = strings[i/STRIDE*4+1];
                return a >= 0 && b >= a && b <= value.length() &&
                       MoiActivity.editAction(id, value.getBytes(java.nio.charset.StandardCharsets.UTF_8), a, b);
            }
        }
        if (role == CHOICE && (data[i+2] & 1) != 0 &&
                action == ((data[i+2] & 4) == 0 ? ACTION_EXPAND : ACTION_COLLAPSE))
            return MoiActivity.controlAction(id, true);
        if ((role == 4 || role == SLIDER) && action != ACTION_FOCUS) {
            int flags = data[i+2];
            if ((flags & 1) == 0) return false;
            if (role == SLIDER && action == AccessibilityAction.ACTION_SET_PROGRESS.getId() &&
                    args != null && args.containsKey(ACTION_ARGUMENT_PROGRESS_VALUE))
                return MoiActivity.progressAction(id, args.getFloat(ACTION_ARGUMENT_PROGRESS_VALUE));
            if (action == ACTION_SCROLL_FORWARD && (flags & 32) != 0)
                return MoiActivity.scrollAction(id, true);
            if (action == ACTION_SCROLL_BACKWARD && (flags & 16) != 0)
                return MoiActivity.scrollAction(id, false);
            return false;
        }
        if ((action == ACTION_CLICK || action == ACTION_FOCUS) && data[i+1] != 0 && (data[i+2] & 1) != 0)
            return MoiActivity.controlAction(id, action == ACTION_CLICK);
        return false;
    }
}
