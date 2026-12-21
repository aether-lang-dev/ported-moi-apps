// Read the release fixture through the public UIA client COM interfaces.
// The .NET Framework RawTextRange_GetText bridge faults on Server 2022
// when handed the selection returned by its legacy GetSelection wrapper.
#include <windows.h>
#include <UIAutomation.h>
#include <wrl/client.h>

using Microsoft::WRL::ComPtr;

#define CHECK(call) do { HRESULT hr = (call); if (FAILED(hr)) return hr; } while (0)

// Called on the managed probe's MTA thread. Transfer the BSTR to the caller.
extern "C" __declspec(dllexport) HRESULT WINAPI ReadSelection(HWND window, int limit, BSTR *out) {
    *out = nullptr;
    ComPtr<IUIAutomation> client;
    CHECK(CoCreateInstance(__uuidof(CUIAutomation), nullptr, CLSCTX_INPROC_SERVER,
                           IID_PPV_ARGS(&client)));
    ComPtr<IUIAutomationElement> root, email;
    CHECK(client->ElementFromHandle(window, &root));
    VARIANT name{};
    name.vt = VT_BSTR;
    name.bstrVal = SysAllocString(L"Email");
    if (!name.bstrVal) return E_OUTOFMEMORY;
    ComPtr<IUIAutomationCondition> match;
    HRESULT hr = client->CreatePropertyCondition(UIA_NamePropertyId, name, &match);
    VariantClear(&name);
    if (FAILED(hr)) return hr;
    CHECK(root->FindFirst(TreeScope_Descendants, match.Get(), &email));
    if (!email) return UIA_E_ELEMENTNOTAVAILABLE;
    ComPtr<IUIAutomationTextPattern> text;
    CHECK(email->GetCurrentPatternAs(UIA_TextPatternId, IID_PPV_ARGS(&text)));
    if (!text) return E_NOINTERFACE;
    ComPtr<IUIAutomationTextRangeArray> selection;
    CHECK(text->GetSelection(&selection));
    if (!selection) return S_FALSE;
    int count = 0;
    CHECK(selection->get_Length(&count));
    if (!count) return S_FALSE; // Focus can still be in transit.
    if (count != 1) return E_UNEXPECTED;
    ComPtr<IUIAutomationTextRange> range;
    CHECK(selection->GetElement(0, &range));
    if (!range) return E_UNEXPECTED;
    return range->GetText(limit, out);
}
