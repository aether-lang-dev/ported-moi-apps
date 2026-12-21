#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "automation.h"
#include <ole2.h>
#include <UIAutomation.h>
#include <algorithm>
#include <memory>
#include <unordered_map>
#include <cmath>

namespace automation {

// COM callbacks can run on a worker thread. Pin one immutable frame per
// request, never a pointer into the SDL thread's mutable MSAA array.
struct Scene {
    HWND window;
    Control root{};
    std::vector<Control> children;
    std::unordered_map<int, size_t> byId;
    Scene(HWND hwnd, const std::vector<Control>& items) : window(hwnd), children(items) {
        root.flags = MOI_ENABLED;
        for (size_t i = 0; i < items.size(); ++i) byId.emplace(items[i].id, i);
    }
    const Control *get(int id) const {
        if (!id) return &root;
        auto at = byId.find(id);
        return at == byId.end() ? nullptr : &children[at->second];
    }
};
using Frame = std::shared_ptr<const Scene>;
struct Bridge { Frame frame; };
static std::shared_ptr<Bridge> host;

bool edit(int id, const wchar_t *text, int length, int start, int end) {
    if (!text || length < 0 || length > 1048576 || wmemchr(text, 0, length)) return false;
    int bytes = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text, length, nullptr, 0, nullptr, nullptr);
    if ((!bytes && length) || bytes > 1048576) return false;
    std::string utf8(bytes, '\0');
    if (bytes && !WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, text, length, utf8.data(), bytes, nullptr, nullptr))
        return false;
    return moi_access_edit(id, utf8.c_str(), start, end);
}
static HRESULT arrayOfOne(IUnknown *item, SAFEARRAY **out) {
    *out = SafeArrayCreateVector(VT_UNKNOWN, 0, item ? 1 : 0);
    LONG index = 0;
    if (!*out) return E_OUTOFMEMORY;
    return item ? SafeArrayPutElement(*out, &index, item) : S_OK;
}
static bool focusable(const Control &c) {
    return c.role != MOI_LABEL && c.role != MOI_GROUP && c.role != MOI_PROGRESS;
}
static HRESULT stringValue(VARIANT *out, const std::wstring &s) {
    out->vt = VT_BSTR;
    out->bstrVal = SysAllocString(s.c_str());
    return out->bstrVal ? S_OK : E_OUTOFMEMORY;
}
static HRESULT boolValue(VARIANT *out, bool b) {
    out->vt = VT_BOOL;
    out->boolVal = b ? VARIANT_TRUE : VARIANT_FALSE;
    return S_OK;
}

class Element final : public IRawElementProviderSimple, public IRawElementProviderFragment,
        public IRawElementProviderFragmentRoot, public IInvokeProvider, public IToggleProvider,
        public IValueProvider, public IRangeValueProvider, public IScrollProvider, public ITextProvider {
    LONG refs = 1;
    // COM requires a fixed set of interfaces for the lifetime of an object.
    // Keep that set even when a row retires. Operations recheck the live frame.
    int patternRole = -1;
    HRESULT number(double Control::*field, double *out) {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        *out = c->*field;
        return S_OK;
    }
    HRESULT scrollInfo(bool horizontal, double *percent, double *size, BOOL *enabled) {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        bool active = c->high > 0 && horizontal == !!(c->flags & MOI_HORIZONTAL);
        if (percent) *percent = active ? std::clamp(100 * c->current / c->high, 0., 100.) : -1;
        if (size) *size = active ? 100 * c->step / (c->high + c->step) : 100;
        if (enabled) *enabled = active;
        return S_OK;
    }
    HRESULT action(bool activate) {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!(c->flags & MOI_ENABLED)) return UIA_E_ELEMENTNOTENABLED;
        if (!focusable(*c)) return UIA_E_INVALIDOPERATION;
        return moi_access_action(id, activate) ? S_OK : E_FAIL;
    }
public:
    const std::shared_ptr<Bridge> bridge;
    const int id;
    Element(std::shared_ptr<Bridge> owner, int key) : bridge(owner), id(key) {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (c && !(c->flags & MOI_SECRET)) patternRole = c->role;
    }
    Frame read() const { return std::atomic_load(&bridge->frame); }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override {
        LONG n = InterlockedDecrement(&refs);
        if (!n) delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **out) override {
        *out = nullptr;
        if (iid == IID_IUnknown || iid == __uuidof(IRawElementProviderSimple)) *out = static_cast<IRawElementProviderSimple*>(this);
        else if (iid == __uuidof(IRawElementProviderFragment)) *out = static_cast<IRawElementProviderFragment*>(this);
        else if (!id && iid == __uuidof(IRawElementProviderFragmentRoot)) *out = static_cast<IRawElementProviderFragmentRoot*>(this);
        else if (iid == __uuidof(IInvokeProvider) &&
                 (patternRole == MOI_BUTTON || patternRole == MOI_RADIO || patternRole == MOI_CHOICE))
            *out = static_cast<IInvokeProvider*>(this);
        else if (iid == __uuidof(IToggleProvider) && (patternRole == MOI_CHECKBOX || patternRole == MOI_SWITCH))
            *out = static_cast<IToggleProvider*>(this);
        else if (iid == __uuidof(IValueProvider) && patternRole == MOI_FIELD) *out = static_cast<IValueProvider*>(this);
        else if (iid == __uuidof(IRangeValueProvider) && (patternRole == MOI_SLIDER || patternRole == MOI_PROGRESS))
            *out = static_cast<IRangeValueProvider*>(this);
        else if (iid == __uuidof(IScrollProvider) && patternRole == MOI_SCROLL) *out = static_cast<IScrollProvider*>(this);
        else if (iid == __uuidof(ITextProvider) && patternRole == MOI_FIELD) *out = static_cast<ITextProvider*>(this);
        else return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_ProviderOptions(ProviderOptions *out) override {
        *out = ProviderOptions_ServerSideProvider;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_HostRawElementProvider(IRawElementProviderSimple **out) override {
        *out = nullptr;
        auto frame = read();
        if (!frame) return UIA_E_ELEMENTNOTAVAILABLE;
        return id ? S_OK : UiaHostProviderFromHwnd(frame->window, out);
    }
    HRESULT STDMETHODCALLTYPE GetPatternProvider(PATTERNID pattern, IUnknown **out) override {
        *out = nullptr;
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (c->role != patternRole) return S_OK;
        int role = c->role;
        if (pattern == UIA_InvokePatternId && (role == MOI_BUTTON || role == MOI_RADIO || role == MOI_CHOICE))
            *out = static_cast<IInvokeProvider*>(this);
        if (pattern == UIA_TogglePatternId && (role == MOI_CHECKBOX || role == MOI_SWITCH))
            *out = static_cast<IToggleProvider*>(this);
        if (pattern == UIA_RangeValuePatternId && (role == MOI_SLIDER || role == MOI_PROGRESS))
            *out = static_cast<IRangeValueProvider*>(this);
        if (pattern == UIA_ScrollPatternId && role == MOI_SCROLL) *out = static_cast<IScrollProvider*>(this);
        if (role == MOI_FIELD && !(c->flags & MOI_SECRET)) {
            if (pattern == UIA_ValuePatternId) *out = static_cast<IValueProvider*>(this);
            if (pattern == UIA_TextPatternId) *out = static_cast<ITextProvider*>(this);
        }
        if (*out) AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetPropertyValue(PROPERTYID property, VARIANT *out) override {
        VariantInit(out);
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!id) return S_OK; // let the host supply window properties
        static const int types[] = {UIA_TextControlTypeId, UIA_ButtonControlTypeId, UIA_CheckBoxControlTypeId,
            UIA_EditControlTypeId, UIA_PaneControlTypeId, UIA_CheckBoxControlTypeId, UIA_RadioButtonControlTypeId,
            UIA_SliderControlTypeId, UIA_ProgressBarControlTypeId, UIA_ComboBoxControlTypeId, UIA_GroupControlTypeId};
        switch (property) {
        case UIA_ControlTypePropertyId: out->vt = VT_I4; out->lVal = types[c->role]; break;
        case UIA_NamePropertyId: return stringValue(out, c->name);
        case UIA_AutomationIdPropertyId: return stringValue(out, L"moi-" + std::to_wstring(id));
        case UIA_FrameworkIdPropertyId: return stringValue(out, L"moi");
        case UIA_HelpTextPropertyId: return stringValue(out, c->description);
        case UIA_ItemStatusPropertyId: return stringValue(out, c->error.empty() ?
            (c->role == MOI_CHOICE ? c->value : (c->flags & MOI_SELECTED) ? L"Selected" : L"") : c->error);
        case UIA_IsDataValidForFormPropertyId: return boolValue(out, !(c->flags & MOI_INVALID));
        case UIA_IsEnabledPropertyId: return boolValue(out, c->flags & MOI_ENABLED);
        case UIA_IsPasswordPropertyId: return boolValue(out, c->flags & MOI_SECRET);
        case UIA_HasKeyboardFocusPropertyId: return boolValue(out, c->flags & MOI_FOCUSED);
        case UIA_IsKeyboardFocusablePropertyId: return boolValue(out, focusable(*c) && (c->flags & MOI_ENABLED));
        case UIA_IsContentElementPropertyId: case UIA_IsControlElementPropertyId: return boolValue(out, true);
        case UIA_LiveSettingPropertyId: out->vt = VT_I4; out->lVal = (c->flags & MOI_LIVE) ? 1 : 0; break;
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Navigate(NavigateDirection dir, IRawElementProviderFragment **out) override {
        *out = nullptr;
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (dir == NavigateDirection_Parent) {
            if (id) *out = new Element(bridge, c->parent);
            return S_OK;
        }
        bool child = dir == NavigateDirection_FirstChild || dir == NavigateDirection_LastChild;
        if (!child && !id) return S_OK;
        bool reverse = dir == NavigateDirection_LastChild || dir == NavigateDirection_PreviousSibling;
        auto &list = frame->children;
        int i = child ? (reverse ? (int)list.size() - 1 : 0) : (int)(c - list.data()) + (reverse ? -1 : 1);
        for (; i >= 0 && i < (int)list.size(); i += reverse ? -1 : 1) {
            if (list[i].parent == (child ? id : c->parent)) {
                *out = new Element(bridge, list[i].id);
                break;
            }
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetRuntimeId(SAFEARRAY **out) override {
        *out = nullptr;
        if (!id) return S_OK;
        *out = SafeArrayCreateVector(VT_I4, 0, 2);
        if (!*out) return E_OUTOFMEMORY;
        LONG i = 0, prefix = UiaAppendRuntimeId, key = id;
        SafeArrayPutElement(*out, &i, &prefix);
        ++i;
        return SafeArrayPutElement(*out, &i, &key);
    }
    HRESULT STDMETHODCALLTYPE get_BoundingRectangle(UiaRect *out) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        POINT p{};
        if (!c || !ClientToScreen(frame->window, &p)) return UIA_E_ELEMENTNOTAVAILABLE;
        auto b = c->bounds;
        if (!id) {
            RECT rect{};
            GetClientRect(frame->window, &rect);
            b.w = rect.right; b.h = rect.bottom;
        }
        *out = {double(p.x+b.x),double(p.y+b.y),double(b.w),double(b.h)};
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetEmbeddedFragmentRoots(SAFEARRAY **out) override { *out = nullptr; return S_OK; }
    HRESULT STDMETHODCALLTYPE SetFocus() override { return action(false); }
    HRESULT STDMETHODCALLTYPE get_FragmentRoot(IRawElementProviderFragmentRoot **out) override {
        *out = new Element(bridge,0);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ElementProviderFromPoint(double x,double y,IRawElementProviderFragment **out) override {
        *out = nullptr;
        auto frame = read();
        POINT p{(LONG)x,(LONG)y};
        if (!frame || !ScreenToClient(frame->window,&p)) return UIA_E_ELEMENTNOTAVAILABLE;
        for (auto it = frame->children.rbegin(); it != frame->children.rend(); ++it) {
            auto b = it->bounds;
            if (p.x >= b.x && p.x < b.x+b.w && p.y >= b.y && p.y < b.y+b.h) {
                *out = new Element(bridge, it->id);
                break;
            }
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetFocus(IRawElementProviderFragment **out) override {
        *out = nullptr;
        auto frame = read();
        if (!frame) return UIA_E_ELEMENTNOTAVAILABLE;
        for (const auto &c : frame->children) if (c.flags & MOI_FOCUSED) { *out = new Element(bridge,c.id); break; }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Invoke() override { return action(true); }
    HRESULT STDMETHODCALLTYPE Toggle() override { return action(true); }
    HRESULT STDMETHODCALLTYPE get_ToggleState(ToggleState *out) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        *out = (c->flags & MOI_CHECKED) ? ToggleState_On : ToggleState_Off;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE get_IsReadOnly(BOOL *out) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        *out = c->role == MOI_PROGRESS || !(c->flags & MOI_ENABLED) || (c->flags & MOI_SECRET);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE SetValue(LPCWSTR value) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!(c->flags & MOI_ENABLED)) return UIA_E_ELEMENTNOTENABLED;
        if (c->role != MOI_FIELD || (c->flags & MOI_SECRET)) return UIA_E_INVALIDOPERATION;
        return value && edit(id,value,(int)wcslen(value)) ? S_OK : E_INVALIDARG;
    }
    HRESULT STDMETHODCALLTYPE get_Value(BSTR *out) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (c->flags & MOI_SECRET) return E_ACCESSDENIED;
        *out = SysAllocString(c->value.c_str());
        return *out ? S_OK : E_OUTOFMEMORY;
    }
    HRESULT STDMETHODCALLTYPE SetValue(double value) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!(c->flags & MOI_ENABLED)) return UIA_E_ELEMENTNOTENABLED;
        if (c->role != MOI_SLIDER) return UIA_E_INVALIDOPERATION;
        return value >= c->low && value <= c->high && moi_access_progress(id,(float)value) ? S_OK : E_INVALIDARG;
    }
    HRESULT STDMETHODCALLTYPE get_Value(double *out) override { return number(&Control::current,out); }
    HRESULT STDMETHODCALLTYPE get_Minimum(double *out) override { return number(&Control::low,out); }
    HRESULT STDMETHODCALLTYPE get_Maximum(double *out) override { return number(&Control::high,out); }
    HRESULT STDMETHODCALLTYPE get_SmallChange(double *out) override { return number(&Control::step,out); }
    HRESULT STDMETHODCALLTYPE get_LargeChange(double *out) override {
        HRESULT hr = number(&Control::step,out);
        if (SUCCEEDED(hr)) *out *= 10;
        return hr;
    }
    HRESULT STDMETHODCALLTYPE Scroll(ScrollAmount x, ScrollAmount y) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!(c->flags & MOI_ENABLED)) return UIA_E_ELEMENTNOTENABLED;
        auto amount = (c->flags & MOI_HORIZONTAL) ? x : y;
        if (amount == ScrollAmount_NoAmount) return UIA_E_INVALIDOPERATION;
        bool forward = amount == ScrollAmount_LargeIncrement || amount == ScrollAmount_SmallIncrement;
        if (!(c->flags & (forward ? MOI_FORWARD : MOI_BACKWARD))) return UIA_E_INVALIDOPERATION;
        if (amount == ScrollAmount_SmallIncrement || amount == ScrollAmount_SmallDecrement) {
            if (c->high <= 0) return UIA_E_INVALIDOPERATION;
            double next = c->current + (forward ? 1 : -1) * c->step / 8;
            return moi_access_percent(id,(float)std::clamp(100 * next / c->high,0.,100.)) ? S_OK : E_FAIL;
        }
        return moi_access_scroll(id,forward) ? S_OK : E_FAIL;
    }
    HRESULT STDMETHODCALLTYPE SetScrollPercent(double x, double y) override {
        auto frame = read();
        auto c = frame ? frame->get(id) : nullptr;
        if (!c) return UIA_E_ELEMENTNOTAVAILABLE;
        if (!(c->flags & MOI_ENABLED)) return UIA_E_ELEMENTNOTENABLED;
        double percent = c->flags & MOI_HORIZONTAL ? x : y;
        return percent >= 0 && percent <= 100 && moi_access_percent(id,(float)percent) ? S_OK : E_INVALIDARG;
    }
    HRESULT STDMETHODCALLTYPE get_HorizontalScrollPercent(double *v) override { return scrollInfo(true,v,nullptr,nullptr); }
    HRESULT STDMETHODCALLTYPE get_VerticalScrollPercent(double *v) override { return scrollInfo(false,v,nullptr,nullptr); }
    HRESULT STDMETHODCALLTYPE get_HorizontalViewSize(double *v) override { return scrollInfo(true,nullptr,v,nullptr); }
    HRESULT STDMETHODCALLTYPE get_VerticalViewSize(double *v) override { return scrollInfo(false,nullptr,v,nullptr); }
    HRESULT STDMETHODCALLTYPE get_HorizontallyScrollable(BOOL *v) override { return scrollInfo(true,nullptr,nullptr,v); }
    HRESULT STDMETHODCALLTYPE get_VerticallyScrollable(BOOL *v) override { return scrollInfo(false,nullptr,nullptr,v); }
    HRESULT STDMETHODCALLTYPE GetSelection(SAFEARRAY **out) override;
    HRESULT STDMETHODCALLTYPE GetVisibleRanges(SAFEARRAY **out) override;
    HRESULT STDMETHODCALLTYPE RangeFromChild(IRawElementProviderSimple*,ITextRangeProvider **out) override { *out = nullptr; return E_INVALIDARG; }
    HRESULT STDMETHODCALLTYPE RangeFromPoint(UiaPoint,ITextRangeProvider **out) override;
    HRESULT STDMETHODCALLTYPE get_DocumentRange(ITextRangeProvider **out) override;
    HRESULT STDMETHODCALLTYPE get_SupportedTextSelection(SupportedTextSelection *out) override {
        *out = SupportedTextSelection_Single;
        return S_OK;
    }
};

// A range belongs to one text revision. Reject old offsets instead of
// applying an assistive selection to replacement text or a secure field.
class Range final : public ITextRangeProvider {
    LONG refs = 1;
    Element *owner;
    const std::wstring value;
    int a, b;
    bool valid() const {
        auto frame = owner->read();
        auto c = frame ? frame->get(owner->id) : nullptr;
        return c && c->role == MOI_FIELD && !(c->flags & MOI_SECRET) && c->value == value;
    }
    int length() const { return (int)value.size(); }
    int endpoint(TextPatternRangeEndpoint end) const { return end == TextPatternRangeEndpoint_Start ? a : b; }
    void set(TextPatternRangeEndpoint end, int pos) {
        if (end == TextPatternRangeEndpoint_Start) { a = pos; b = std::max(a,b); }
        else { b = pos; a = std::min(a,b); }
    }
    Range *other(ITextRangeProvider *p) {
        auto r = dynamic_cast<Range*>(p);
        return r && r->owner->id == owner->id && r->owner->bridge == owner->bridge && r->value == value ? r : nullptr;
    }
    bool boundary(TextUnit unit, int i) const {
        if (!i || i == length()) return true;
        if (IS_LOW_SURROGATE(value[i]) && IS_HIGH_SURROGATE(value[i-1])) return false;
        switch (unit) {
        case TextUnit_Character: return true;
        case TextUnit_Word: return iswspace(value[i-1]) && !iswspace(value[i]);
        case TextUnit_Line: case TextUnit_Paragraph: return value[i-1] == L'\n';
        default: return false;
        }
    }
    int move(int &index, TextUnit unit, int count) const {
        int n = 0, step = count < 0 ? -1 : 1;
        while (n != count && (step < 0 ? index > 0 : index < length())) {
            do { index += step; } while (!boundary(unit,index));
            n += step;
        }
        return n;
    }
public:
    Range(Element *element, const std::wstring &s, int start, int end) :
        owner(element), value(s), a(start), b(end) { owner->AddRef(); }
    ~Range() { owner->Release(); }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override {
        LONG n = InterlockedDecrement(&refs);
        if (!n) delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **out) override {
        *out = nullptr;
        if (iid != IID_IUnknown && iid != __uuidof(ITextRangeProvider)) return E_NOINTERFACE;
        *out = static_cast<ITextRangeProvider*>(this);
        AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Clone(ITextRangeProvider **out) override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        *out = new Range(owner,value,a,b);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Compare(ITextRangeProvider *p, BOOL *out) override {
        auto r = other(p);
        *out = r && r->a == a && r->b == b;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE CompareEndpoints(TextPatternRangeEndpoint e, ITextRangeProvider *p,
                                             TextPatternRangeEndpoint f, int *out) override {
        auto r = other(p);
        if (!r) return E_INVALIDARG;
        *out = endpoint(e) - r->endpoint(f);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ExpandToEnclosingUnit(TextUnit unit) override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        if (a == length() && a) --a;
        while (!boundary(unit,a)) --a;
        b = a;
        move(b,unit,1);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE FindAttribute(TEXTATTRIBUTEID,VARIANT,BOOL,ITextRangeProvider **out) override {
        *out = nullptr;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE FindText(BSTR text, BOOL reverse, BOOL ignore, ITextRangeProvider **out) override {
        *out = nullptr;
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        int n = (int)SysStringLen(text);
        if (n <= 0) return E_INVALIDARG;
        for (int i = 0; i <= b-a-n; ++i) {
            int p = reverse ? b-n-i : a+i;
            if (CompareStringOrdinal(value.c_str()+p,n,text,n,ignore) == CSTR_EQUAL) {
                *out = new Range(owner,value,p,p+n);
                break;
            }
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetAttributeValue(TEXTATTRIBUTEID key, VARIANT *out) override {
        VariantInit(out);
        if (key == UIA_IsReadOnlyAttributeId) {
            BOOL ro;
            HRESULT hr = owner->get_IsReadOnly(&ro);
            return FAILED(hr) ? hr : boolValue(out,ro);
        }
        out->vt = VT_UNKNOWN;
        return UiaGetReservedNotSupportedValue(&out->punkVal);
    }
    HRESULT STDMETHODCALLTYPE GetBoundingRectangles(SAFEARRAY **out) override {
        // Character layout is private to the renderer. Do not invent glyph boxes.
        *out = SafeArrayCreateVector(VT_R8,0,0);
        return *out ? S_OK : E_OUTOFMEMORY;
    }
    HRESULT STDMETHODCALLTYPE GetEnclosingElement(IRawElementProviderSimple **out) override {
        *out = owner;
        owner->AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE GetText(int limit, BSTR *out) override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        int n = limit < 0 ? b-a : std::min(b-a,limit);
        if (n && a+n < length() && IS_LOW_SURROGATE(value[a+n])) --n;
        *out = SysAllocStringLen(value.c_str()+a,n);
        return *out ? S_OK : E_OUTOFMEMORY;
    }
    HRESULT STDMETHODCALLTYPE Move(TextUnit unit, int count, int *out) override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        bool span = a != b;
        if (span) ExpandToEnclosingUnit(unit);
        *out = move(a,unit,count);
        if (span && a == length() && *out > 0) { move(a,unit,-1); --*out; }
        b = a;
        if (span) move(b,unit,1);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE MoveEndpointByUnit(TextPatternRangeEndpoint e,TextUnit unit,int count,int *out) override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        int pos = endpoint(e);
        *out = move(pos,unit,count);
        set(e,pos);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE MoveEndpointByRange(TextPatternRangeEndpoint e,ITextRangeProvider *p,
                                                  TextPatternRangeEndpoint f) override {
        auto r = other(p);
        if (!r) return E_INVALIDARG;
        set(e,r->endpoint(f));
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Select() override {
        if (!valid()) return UIA_E_ELEMENTNOTAVAILABLE;
        BOOL ro;
        if (FAILED(owner->get_IsReadOnly(&ro)) || ro) return UIA_E_ELEMENTNOTENABLED;
        return edit(owner->id,value.c_str(),length(),a,b) ? S_OK : E_FAIL;
    }
    HRESULT STDMETHODCALLTYPE AddToSelection() override { return UIA_E_INVALIDOPERATION; }
    HRESULT STDMETHODCALLTYPE RemoveFromSelection() override { return UIA_E_INVALIDOPERATION; }
    HRESULT STDMETHODCALLTYPE ScrollIntoView(BOOL) override { return UIA_E_NOTSUPPORTED; }
    HRESULT STDMETHODCALLTYPE GetChildren(SAFEARRAY **out) override { return arrayOfOne(nullptr,out); }
};

HRESULT Element::get_DocumentRange(ITextRangeProvider **out) {
    auto frame = read();
    auto c = frame ? frame->get(id) : nullptr;
    if (!c || c->role != MOI_FIELD || (c->flags & MOI_SECRET)) return UIA_E_ELEMENTNOTAVAILABLE;
    *out = new Range(this,c->value,0,(int)c->value.size());
    return S_OK;
}
HRESULT Element::GetSelection(SAFEARRAY **out) {
    auto frame = read();
    auto c = frame ? frame->get(id) : nullptr;
    if (!c || c->role != MOI_FIELD || (c->flags & MOI_SECRET)) return UIA_E_ELEMENTNOTAVAILABLE;
    if (c->start < 0 || c->end < c->start) return arrayOfOne(nullptr,out);
    auto range = new Range(this,c->value,c->start,c->end);
    auto hr = arrayOfOne(range,out);
    range->Release();
    return hr;
}
HRESULT Element::GetVisibleRanges(SAFEARRAY **out) {
    ITextRangeProvider *range = nullptr;
    auto hr = get_DocumentRange(&range);
    if (FAILED(hr)) return hr;
    hr = arrayOfOne(range,out);
    range->Release();
    return hr;
}
HRESULT Element::RangeFromPoint(UiaPoint,ITextRangeProvider **out) {
    *out = nullptr;
    return UIA_E_NOTSUPPORTED;
}

LRESULT provider(HWND hwnd, WPARAM wp, LPARAM lp) {
    if (!host) return 0;
    auto root = new Element(host,0);
    auto result = UiaReturnRawElementProvider(hwnd,wp,lp,root);
    root->Release();
    return result;
}
void publish(HWND hwnd, const std::vector<Control>& children) {
    if (!host) host = std::make_shared<Bridge>();
    Frame current = std::make_shared<Scene>(hwnd,children);
    auto old = std::atomic_exchange(&host->frame,current);
    if (!UiaClientsAreListening()) return;
    bool changed = !old || old->children.size() != children.size();
    size_t i = 0;
    for (const auto &c : children) {
        auto before = old ? old->get(c.id) : nullptr;
        changed = changed || !before || before->parent != c.parent || old->children[i].id != c.id;
        ++i;
        if (!before && !(c.flags & MOI_FOCUSED)) continue;
        if (before && before->flags == c.flags && before->name == c.name && before->value == c.value &&
            before->error == c.error && before->start == c.start && before->end == c.end &&
            before->current == c.current) continue;
        auto node = new Element(host,c.id);
        if ((c.flags & MOI_FOCUSED) && (!before || !(before->flags & MOI_FOCUSED)))
            UiaRaiseAutomationEvent(node,UIA_AutomationFocusChangedEventId);
        if (before) {
            if ((c.role == MOI_SWITCH || c.role == MOI_CHECKBOX) && ((before->flags ^ c.flags) & MOI_CHECKED)) {
                VARIANT a{},b{};
                a.vt = b.vt = VT_I4;
                a.lVal = before->flags & MOI_CHECKED ? ToggleState_On : ToggleState_Off;
                b.lVal = c.flags & MOI_CHECKED ? ToggleState_On : ToggleState_Off;
                UiaRaiseAutomationPropertyChangedEvent(node,UIA_ToggleToggleStatePropertyId,a,b);
            }
            if ((c.role == MOI_SLIDER || c.role == MOI_PROGRESS) && before->current != c.current) {
                VARIANT a{},b{};
                a.vt = b.vt = VT_R8;
                a.dblVal = before->current; b.dblVal = c.current;
                UiaRaiseAutomationPropertyChangedEvent(node,UIA_RangeValueValuePropertyId,a,b);
            }
            if ((c.flags & MOI_LIVE) && before->name != c.name)
                UiaRaiseAutomationEvent(node,UIA_LiveRegionChangedEventId);
            if (c.role == MOI_FIELD && !(c.flags & MOI_SECRET)) {
                if (before->value != c.value) UiaRaiseAutomationEvent(node,UIA_Text_TextChangedEventId);
                if (before->start != c.start || before->end != c.end)
                    UiaRaiseAutomationEvent(node,UIA_Text_TextSelectionChangedEventId);
            }
            if (before->error != c.error) {
                VARIANT a{},b{};
                stringValue(&a,before->error); stringValue(&b,c.error);
                UiaRaiseAutomationPropertyChangedEvent(node,UIA_ItemStatusPropertyId,a,b);
                VariantClear(&a); VariantClear(&b);
            }
        }
        node->Release();
    }
    if (changed) {
        auto root = new Element(host,0);
        UiaRaiseStructureChangedEvent(root,StructureChangeType_ChildrenInvalidated,nullptr,0);
        root->Release();
    }
}
void close() {
    if (host) std::atomic_store(&host->frame,Frame{});
    host.reset();
}
} // namespace automation
