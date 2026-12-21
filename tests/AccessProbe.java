package org.moi.probe;

import android.app.Instrumentation;
import android.app.UiAutomation;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;
import static android.view.accessibility.AccessibilityNodeInfo.*;

// Separate process, using the public accessibility service interface only.
public final class AccessProbe extends Instrumentation {
    private UiAutomation service;
    private String target;
    private static void check(boolean ok, String label) {
        if (!ok) throw new AssertionError(label);
    }
    private AccessibilityNodeInfo find(AccessibilityNodeInfo node, String label) {
        if (node == null) return null;
        if (target.equals(String.valueOf(node.getPackageName())) && (label.equals(String.valueOf(node.getText())) ||
                label.equals(String.valueOf(node.getContentDescription())))) return node;
        for (int i = 0; i < node.getChildCount(); ++i) {
            AccessibilityNodeInfo found = find(node.getChild(i),label);
            if (found != null) return found;
        }
        return null;
    }
    private AccessibilityNodeInfo get(String label) {
        for (int i = 0; i < 30; ++i) {
            AccessibilityNodeInfo n = find(service.getRootInActiveWindow(),label);
            if (n != null) return n;
            SystemClock.sleep(120);
        }
        throw new AssertionError("Missing " + label);
    }
    // waitForIdle only covers the Android event queue. A requested action can
    // still be in SDL or waiting for the next frame when the service is idle.
    private interface Condition { boolean ready(); }
    private void until(Condition condition, String label) {
        for (int i=0;i<40;i++) {
            if (condition.ready()) return;
            SystemClock.sleep(120);
        }
        throw new AssertionError(label);
    }
    private void run(int action, AccessibilityNodeInfo node, Bundle args) throws Exception {
        check(node.performAction(action,args),"rejected " + action);
        SystemClock.sleep(250);
        service.waitForIdle(250,4000);
    }
    private void edit(AccessibilityNodeInfo field, String text) throws Exception {
        Bundle args = new Bundle();
        args.putCharSequence(ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,text);
        run(ACTION_SET_TEXT,field,args);
        until(() -> field.refresh() && text.contentEquals(field.getText() == null ? "" : field.getText()),"replacement");
    }
    private void exercise() throws Exception {
        AccessibilityNodeInfo field = get("Email. For receipts");
        check("Contact".equals(field.getParent().getText()),"group");
        AccessibilityNodeInfo pin = get("PIN");
        check(pin.isPassword() && !pin.getText().toString().contains("secret") &&
                !pin.getActionList().contains(AccessibilityAction.ACTION_SET_TEXT),"password");
        run(ACTION_CLICK,get("Save"),null);
        until(() -> field.refresh() && field.isContentInvalid() && "Include an @ sign".equals(field.getError()),"error");
        edit(field,"a\ud83d\ude42b");
        Bundle sel = new Bundle();
        sel.putInt(ACTION_ARGUMENT_SELECTION_START_INT,1);
        sel.putInt(ACTION_ARGUMENT_SELECTION_END_INT,2);
        check(!field.performAction(ACTION_SET_SELECTION,sel),"surrogate bisected");
        sel.putInt(ACTION_ARGUMENT_SELECTION_END_INT,3);
        run(ACTION_SET_SELECTION,field,sel);
        until(() -> field.refresh() && field.getTextSelectionStart()==1 && field.getTextSelectionEnd()==3,"selection");
        edit(field,"");
        edit(field,"me@example.org");
        check(!field.isContentInvalid(),"correction");
        AccessibilityNodeInfo toggle = get("Alerts");
        run(ACTION_CLICK,toggle,null);
        until(() -> toggle.refresh() && toggle.isChecked(),"toggle");
        Bundle progress = new Bundle();
        progress.putFloat(ACTION_ARGUMENT_PROGRESS_VALUE,8);
        AccessibilityNodeInfo level = get("Level");
        run(AccessibilityAction.ACTION_SET_PROGRESS.getId(),level,progress);
        until(() -> level.refresh() && level.getRangeInfo().getCurrent()==8,"progress");
        AccessibilityNodeInfo first = get("Row 0");
        run(ACTION_SCROLL_FORWARD,get("Records"),null);
        run(ACTION_SCROLL_FORWARD,get("Records"),null);
        until(() -> !first.refresh(),"row still mounted");
        check(!first.performAction(ACTION_CLICK),"retired row");
        run(ACTION_CLICK,get("Save"),null);
        get("Saved");
        check(find(service.getRootInActiveWindow(),"Alerts")==null,"inert page");
        run(ACTION_CLICK,get("Close"),null);
        AccessibilityNodeInfo save = get("Save");
        until(() -> save.refresh() && save.isFocused(),"restored focus");
    }
    @Override public void onCreate(Bundle args) {
        target = args.getString("app");
        start();
    }
    @Override public void onStart() {
        Bundle result = new Bundle();
        try {
            service = getUiAutomation(UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES);
            exercise();
            result.putString("result","PASS Android accessibility");
        } catch (Throwable t) {
            result.putString("result",android.util.Log.getStackTraceString(t));
        }
        finish(0,result);
    }
}
