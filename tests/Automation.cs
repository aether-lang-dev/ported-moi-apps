// UI Automation client for tests/accessibility.moi, running outside the SDL process.
using System;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Automation;
using System.Windows.Automation.Text;

class Probe {
    [DllImport("MoiSelection.dll", ExactSpelling=true, PreserveSig=false)]
    [return: MarshalAs(UnmanagedType.BStr)]
    static extern string ReadSelection(IntPtr window, int limit);
    static AutomationElement root;
    static AutomationElement Find(string name) {
        return root.FindFirst(TreeScope.Descendants, new AndCondition(new PropertyCondition(AutomationElement.NameProperty,name), new PropertyCondition(AutomationElement.FrameworkIdProperty,"moi")));
    }
    static void Check(bool ok,string label) { if (!ok) throw new Exception(label); }
    static void Until(Func<bool> test,string label) {
        for (int i=0;i<80;i++) {
            try { if (test()) return; } catch (ElementNotAvailableException) {}
            Thread.Sleep(65);
        }
        throw new Exception("Timed out waiting for " + label);
    }
    static void Click(string name) {
        ((InvokePattern)Find(name).GetCurrentPattern(InvokePattern.Pattern)).Invoke();
    }
    [MTAThread]
    static void Main(string[] args) {
        var window = new IntPtr(long.Parse(args[0]));
        if (args.Length > 1) { Console.WriteLine(MoiAccessTest.Read(window,false)); return; }
        root = AutomationElement.FromHandle(window);
        Until(() => Find("Email") != null,"Email");
        var email = Find("Email");
        var parent = TreeWalker.RawViewWalker.GetParent(email);
        Check(parent.Current.Name == "Contact" && parent.Current.ControlType == ControlType.Group,"Group");
        Check(email.Current.HelpText == "For receipts","Description");
        Check(root.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.NameProperty,"Contact")).Count == 1,"Decorative label");
        var pin = Find("PIN");
        object ignored;
        Check(pin.Current.IsPassword && !pin.TryGetCurrentPattern(ValuePattern.Pattern,out ignored) &&
              !pin.TryGetCurrentPattern(TextPattern.Pattern,out ignored),"Protected field");
        var value = (ValuePattern)email.GetCurrentPattern(ValuePattern.Pattern);
        var text = (TextPattern)email.GetCurrentPattern(TextPattern.Pattern);
        value.SetValue("a\U0001F642b");
        Until(() => value.Current.Value == "a\U0001F642b","Unicode value");
        var range = text.DocumentRange.FindText("\U0001F642",false,false);
        Check(range != null,"Range lookup");
        range.Select();
        Until(() => ReadSelection(window,-1)=="\U0001F642","UTF-16 selection");
        Check(ReadSelection(window,1)=="","Do not split a surrogate pair");
        Check(ReadSelection(window,2)=="\U0001F642","Bounded selection");
        var caret = text.DocumentRange;
        caret.MoveEndpointByUnit(TextPatternRangeEndpoint.End,TextUnit.Document,-1);
        caret.Select();
        Until(() => ReadSelection(window,-1)=="","Collapsed selection");
        text.DocumentRange.Select();
        Until(() => ReadSelection(window,-1)=="a\U0001F642b","Entire document");
        range.Select();
        Until(() => ReadSelection(window,-1)=="\U0001F642","Reselection");
        Click("Save");
        Until(() => email.Current.ItemStatus == "Include an @ sign","Validation");
        value.SetValue("");
        Until(() => value.Current.Value == "","Clear");
        value.SetValue("me@example.org");
        Until(() => email.Current.ItemStatus == "" && value.Current.Value == "me@example.org","Correction");
        bool stale = false;
        try {range.Select();} catch (ElementNotAvailableException) {stale=true;}
        Check(stale,"Stale range");
        var toggle = (TogglePattern)Find("Alerts").GetCurrentPattern(TogglePattern.Pattern);
        toggle.Toggle();
        Until(() => toggle.Current.ToggleState == ToggleState.On,"Toggle");
        var slider = (RangeValuePattern)Find("Level").GetCurrentPattern(RangeValuePattern.Pattern);
        slider.SetValue(8);
        Until(() => slider.Current.Value == 8,"Slider");
        var scroll = (ScrollPattern)Find("Records").GetCurrentPattern(ScrollPattern.Pattern);
        var old = (InvokePattern)Find("Row 0").GetCurrentPattern(InvokePattern.Pattern);
        scroll.SetScrollPercent(ScrollPattern.NoScroll,100);
        Until(() => Find("Row 9999") != null && Find("Row 0") == null,"Virtual scroll");
        stale=false;
        try {old.Invoke();} catch (ElementNotAvailableException) {stale=true;}
        Check(stale,"Retired row");
        Click("Row 9999");
        Until(() => Find("Selected 9999") != null,"Selection");
        Click("Save");
        Until(() => Find("Saved") != null && Find("Email")==null,"Modal isolation");
        Click("Close");
        Until(() => Find("Save") != null && Find("Saved")==null,"Modal dismissed");
        Until(() => MoiAccessTest.Read(window,false).Contains("|Save/43/1048580"),"Focus restored");
        Console.WriteLine("PASS UI Automation");
    }
}
