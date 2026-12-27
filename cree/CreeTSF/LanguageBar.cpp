#include "stdafx.h"
#include <resource.h>
#include <thread>
#include <shellapi.h>
#include "CreeTSF.h"
#include "LanguageBar.h"
#include "CandidateList.h"
#include <CreeUtility.h>

static const DWORD LANGBARITEMSINK_COOKIE = 0x42424242;

static HMENU LoadLanguageBarMenu() {
  const LANGID lang = get_language_id();
  const UINT id = lang == TEXTSERVICE_LANGID_HANS ? IDR_MENU_POPUP_HANS
                : lang == TEXTSERVICE_LANGID_HANT ? IDR_MENU_POPUP_HANT
                                                  : IDR_MENU_POPUP;
  return LoadMenuW(g_hInst, MAKEINTRESOURCEW(id));
}

static HRESULT HMENU2ITfMenu(HMENU menu, ITfMenu* target) {
  const int count = GetMenuItemCount(menu);
  if (count <= 0) return E_FAIL;
  for (int i = 0; i < count; ++i) {
    wchar_t label[128]{};
    MENUITEMINFOW item{sizeof(item)};
    item.fMask = MIIM_FTYPE | MIIM_ID | MIIM_STRING;
    item.dwTypeData = label;
    item.cch = _countof(label);
    if (!GetMenuItemInfoW(menu, i, TRUE, &item)) return E_FAIL;
    const bool separator = (item.fType & MFT_SEPARATOR) != 0;
    const auto hr = target->AddMenuItem(
        item.wID, separator ? TF_LBMENUF_SEPARATOR : 0, nullptr, nullptr,
        separator ? nullptr : label, separator ? 0 : item.cch, nullptr);
    if (FAILED(hr)) return hr;
  }
  return S_OK;
}

static LPCWSTR GetCreeRegName() {
  LPCWSTR CREE_REG_NAME_;
  if (is_wow64())
    CREE_REG_NAME_ = L"Software\\WOW6432Node\\CreeIME\\InputMethod";
  else
    CREE_REG_NAME_ = L"Software\\CreeIME\\InputMethod";

  return CREE_REG_NAME_;
}

static bool open(const std::wstring& path) {
  return (uintptr_t)ShellExecuteW(NULL, L"open", path.c_str(), NULL, NULL,
                                  SW_SHOWNORMAL) > 32;
}

static bool explore(const std::wstring& path) {
  std::wstring quoted_path = L"\"" + path + L"\"";
  return (uintptr_t)ShellExecuteW(NULL, L"explore", quoted_path.c_str(), NULL,
                                  NULL, SW_SHOWNORMAL) > 32;
}

CLangBarItemButton::CLangBarItemButton(com_ptr<CreeTSF> pTextService,
                                       REFGUID guid,
                                       cree::UIStyle& style)
    : _status(0),
      _current_schema_zhung_icon(style.current_zhung_icon),
      _current_schema_ascii_icon(style.current_ascii_icon) {
  DllAddRef();

  _pLangBarItemSink = NULL;
  _cRef = 1;
  _pTextService = pTextService;
  _guid = guid;
  ascii_mode = false;
}

CLangBarItemButton::~CLangBarItemButton() {
  DllRelease();
}

STDAPI CLangBarItemButton::QueryInterface(REFIID riid, void** ppvObject) {
  if (ppvObject == NULL)
    return E_INVALIDARG;

  *ppvObject = NULL;
  if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_ITfLangBarItem) ||
      IsEqualIID(riid, IID_ITfLangBarItemButton))
    *ppvObject = (ITfLangBarItemButton*)this;
  else if (IsEqualIID(riid, IID_ITfSource))
    *ppvObject = (ITfSource*)this;

  if (*ppvObject) {
    AddRef();
    return S_OK;
  }
  return E_NOINTERFACE;
}

STDAPI_(ULONG) CLangBarItemButton::AddRef() {
  return ++_cRef;
}

STDAPI_(ULONG) CLangBarItemButton::Release() {
  LONG cr = --_cRef;
  assert(_cRef >= 0);
  if (_cRef == 0)
    delete this;
  return cr;
}

STDAPI CLangBarItemButton::GetInfo(TF_LANGBARITEMINFO* pInfo) {
  pInfo->clsidService = c_clsidTextService;
  pInfo->guidItem = _guid;
  pInfo->dwStyle = TF_LBI_STYLE_BTN_BUTTON | TF_LBI_STYLE_BTN_MENU |
                   TF_LBI_STYLE_SHOWNINTRAY;
  pInfo->ulSort = 1;
  lstrcpyW(pInfo->szDescription, L"Cree IME");
  return S_OK;
}

STDAPI CLangBarItemButton::GetStatus(DWORD* pdwStatus) {
  *pdwStatus = _status;
  return S_OK;
}

STDAPI CLangBarItemButton::Show(BOOL fShow) {
  SetLangbarStatus(TF_LBI_STATUS_HIDDEN, fShow ? FALSE : TRUE);
  return S_OK;
}

static LANGID GetActiveProfileLangId() {
  CComPtr<ITfInputProcessorProfileMgr> pInputProcessorProfileMgr;
  HRESULT hr = pInputProcessorProfileMgr.CoCreateInstance(
      CLSID_TF_InputProcessorProfiles, NULL, CLSCTX_ALL);
  if (FAILED(hr))
    return MAKELANGID(LANG_CHINESE, SUBLANG_CHINESE_SIMPLIFIED);

  TF_INPUTPROCESSORPROFILE profile;
  hr = pInputProcessorProfileMgr->GetActiveProfile(GUID_TFCAT_TIP_KEYBOARD,
                                                   &profile);
  if (FAILED(hr))
    return MAKELANGID(LANG_CHINESE, SUBLANG_CHINESE_SIMPLIFIED);
  return profile.langid;
}

STDAPI CLangBarItemButton::GetTooltipString(BSTR* pbstrToolTip) {
  LANGID langid = get_language_id();
  if (langid == TEXTSERVICE_LANGID_HANS) {
    *pbstrToolTip = SysAllocString(L"左键切换模式，右键打开菜单");
  } else if (langid == TEXTSERVICE_LANGID_HANT) {
    *pbstrToolTip = SysAllocString(L"左鍵切換模式，右鍵打開菜單");
  } else {
    *pbstrToolTip = SysAllocString(
        L"Left-click to switch modes\n\nRight-click for more options");
  }

  return (*pbstrToolTip == NULL) ? E_OUTOFMEMORY : S_OK;
}

void CLangBarItemButton::DisconnectService() {
  _pTextService.Release();
  _pLangBarItemSink.Release();
}

STDAPI CLangBarItemButton::OnClick(TfLBIClick click,
                                   POINT pt,
                                   const RECT* prcArea) {
  if (!_pTextService) return TF_E_DISCONNECTED;
  if (click == TF_LBI_CLK_LEFT) {
    _pTextService->_HandleLangBarMenuSelect(
        ascii_mode ? ID_CREETRAY_DISABLE_ASCII : ID_CREETRAY_ENABLE_ASCII);
    // The text service refreshes the real server state, never flip optimistically.
  } else if (click == TF_LBI_CLK_RIGHT) {
    // Tracking pumps messages and can deactivate this TIP.
    com_ptr<CLangBarItemButton> self(this);
    auto service = _pTextService;
    HWND view = service->_GetFocusedContextWindow();
    HWND owner = view ? GetAncestor(view, GA_ROOT) : nullptr;
    // The taskbar can already have focus. Never attach the menu to Explorer
    // or reactivate an unrelated document merely to get an owner window.
    const bool temporary = !owner || owner != GetForegroundWindow() ||
        GetWindowThreadProcessId(owner, nullptr) != GetCurrentThreadId();
    if (temporary) {
      owner = CreateWindowExW(WS_EX_TOOLWINDOW, L"STATIC", L"", WS_POPUP,
                              pt.x, pt.y, 0, 0, nullptr, nullptr, g_hInst, nullptr);
      if (!owner) return E_FAIL;
      SetForegroundWindow(owner);
    }
    HMENU menu = LoadLanguageBarMenu();
    HMENU sub = menu ? GetSubMenu(menu, 0) : nullptr;
    TPMPARAMS params{sizeof(params)};
    if (prcArea) params.rcExclude = *prcArea;
    const UINT command = sub ? TrackPopupMenuEx(
        sub, TPM_NONOTIFY | TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_WORKAREA,
        pt.x, pt.y, owner, prcArea ? &params : nullptr) : 0;
    if (menu) DestroyMenu(menu);
    if (temporary) DestroyWindow(owner);
    else if (IsWindow(owner)) PostMessageW(owner, WM_NULL, 0, 0);
    if (!sub) return E_FAIL;
    if (command && _pTextService) service->_HandleLangBarMenuSelect(command);
  }
  return S_OK;
}

STDAPI CLangBarItemButton::InitMenu(ITfMenu* pMenu) {
  if (!pMenu) return E_POINTER;
  if (!_pTextService) return TF_E_DISCONNECTED;
  HMENU menu = LoadLanguageBarMenu();
  if (!menu) return E_FAIL;
  const HRESULT result = HMENU2ITfMenu(GetSubMenu(menu, 0), pMenu);
  DestroyMenu(menu);
  return result;
}

STDAPI CLangBarItemButton::OnMenuSelect(UINT wID) {
  if (!_pTextService) return TF_E_DISCONNECTED;
  _pTextService->_HandleLangBarMenuSelect(wID);
  return S_OK;
}

STDAPI CLangBarItemButton::GetIcon(HICON* phIcon) {
  if (ascii_mode) {
    if (_current_schema_ascii_icon.empty())
      *phIcon = (HICON)LoadImageW(g_hInst, MAKEINTRESOURCEW(IDI_EN), IMAGE_ICON,
                                  GetSystemMetrics(SM_CXSMICON),
                                  GetSystemMetrics(SM_CYSMICON), 0);
    else
      *phIcon =
          (HICON)LoadImageW(NULL, _current_schema_ascii_icon.c_str(), IMAGE_ICON,
                            GetSystemMetrics(SM_CXSMICON),
                            GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE);
  } else {
    if (_current_schema_zhung_icon.empty())
      *phIcon = (HICON)LoadImageW(g_hInst, MAKEINTRESOURCEW(IDI_ZH), IMAGE_ICON,
                                  GetSystemMetrics(SM_CXSMICON),
                                  GetSystemMetrics(SM_CYSMICON), 0);
    else
      *phIcon =
          (HICON)LoadImageW(NULL, _current_schema_zhung_icon.c_str(), IMAGE_ICON,
                            GetSystemMetrics(SM_CXSMICON),
                            GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE);
  }
  // Cree: a stale or unreadable schema icon must not suppress the fallback.
  if (*phIcon == NULL) {
    *phIcon = (HICON)LoadImageW(
        g_hInst, MAKEINTRESOURCEW(ascii_mode ? IDI_EN : IDI_ZH), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0);
  }
  return (*phIcon == NULL) ? E_FAIL : S_OK;
}

STDAPI CLangBarItemButton::GetText(BSTR* pbstrText) {
  *pbstrText = SysAllocString(L"Cree IME");
  return (*pbstrText == NULL) ? E_OUTOFMEMORY : S_OK;
}

STDAPI CLangBarItemButton::AdviseSink(REFIID riid,
                                      IUnknown* punk,
                                      DWORD* pdwCookie) {
  if (!IsEqualIID(riid, IID_ITfLangBarItemSink))
    return CONNECT_E_CANNOTCONNECT;
  if (_pLangBarItemSink != NULL)
    return CONNECT_E_ADVISELIMIT;

  if (punk->QueryInterface(IID_ITfLangBarItemSink,
                           (LPVOID*)&_pLangBarItemSink) != S_OK) {
    _pLangBarItemSink = NULL;
    return E_NOINTERFACE;
  }
  _statusNotified=false;
  *pdwCookie = LANGBARITEMSINK_COOKIE;
  return S_OK;
}

STDAPI CLangBarItemButton::UnadviseSink(DWORD dwCookie) {
  if (dwCookie != LANGBARITEMSINK_COOKIE || _pLangBarItemSink == NULL)
    return CONNECT_E_NOCONNECTION;
  _pLangBarItemSink = NULL;
  return S_OK;
}

void CLangBarItemButton::UpdateCreeStatus(cree::Status stat,
                                            const cree::UIStyle& style) {
  const bool changed=!_statusNotified || stat.ascii_mode!=ascii_mode ||
    _current_schema_zhung_icon!=style.current_zhung_icon ||
    _current_schema_ascii_icon!=style.current_ascii_icon;
  if (stat.ascii_mode != ascii_mode) {
    ascii_mode = stat.ascii_mode;
  }
  if (_current_schema_zhung_icon != style.current_zhung_icon) {
    _current_schema_zhung_icon = style.current_zhung_icon;
  }
  if (_current_schema_ascii_icon != style.current_ascii_icon) {
    _current_schema_ascii_icon = style.current_ascii_icon;
  }
  if (changed && _pLangBarItemSink) {
    _statusNotified=true;
    _pLangBarItemSink->OnUpdate(TF_LBI_STATUS | TF_LBI_ICON);
  }
}

void CLangBarItemButton::SetLangbarStatus(DWORD dwStatus, BOOL fSet) {
  BOOL isChange = FALSE;

  if (fSet) {
    if (!(_status & dwStatus)) {
      _status |= dwStatus;
      isChange = TRUE;
    }
  } else {
    if (_status & dwStatus) {
      _status &= ~dwStatus;
      isChange = TRUE;
    }
  }

  if (isChange && _pLangBarItemSink) {
    _pLangBarItemSink->OnUpdate(TF_LBI_STATUS | TF_LBI_ICON);
  }

  return;
}

std::wstring CreeTSF::_GetRootDir() {
  std::wstring dir{};
  RegGetStringValue(HKEY_LOCAL_MACHINE, GetCreeRegName(), L"CreeRoot", dir);
  return dir;
}

void CreeTSF::_HandleLangBarMenuSelect(UINT wID) {
  std::wstring dir{};
  switch (wID) {
    case ID_CREETRAY_SETTINGS: {
      // Settings belongs to the installation. A stale composition session
      // after a service restart must not block this independent command.
      cree::Client command;
      if (command.Connect()) {
        command.TrayCommand(wID);
      } else {
        dir = _GetRootDir();
        if (!dir.empty())
          ShellExecuteW(nullptr, L"open", (dir + L"\\CreeIMESettings.exe").c_str(),
                        nullptr, dir.c_str(), SW_SHOWNORMAL);
      }
      break;
    }
    case ID_CREETRAY_RERUN_SERVICE:
    case ID_CREETRAY_INSTALLDIR:
      if (RegGetStringValue(HKEY_LOCAL_MACHINE, GetCreeRegName(),
                            L"CreeRoot", dir) == ERROR_SUCCESS) {
        if (wID == ID_CREETRAY_RERUN_SERVICE) {
          std::thread th([dir]() {
            ShellExecuteW(NULL, L"open", (dir + L"\\start_service.bat").c_str(),
                          NULL, dir.c_str(), SW_HIDE);
          });
          th.detach();
        } else
          explore(dir);
      }
      break;
    case ID_CREETRAY_USERCONFIG:
      if (FAILED(RegGetStringValue(HKEY_CURRENT_USER, L"Software\\CreeIME\\InputMethod",
                                   L"RimeUserDir", dir)) ||
          dir.empty()) {
        WCHAR _path[MAX_PATH] = {0};
        ExpandEnvironmentStringsW(L"%APPDATA%\\CreeIME", _path, _countof(_path));
        dir = std::wstring(_path);
      }
      if (!dir.empty() && fs::exists(dir))
        explore(dir);
      else
        MessageBoxW(NULL, (L"Not found: " + dir).c_str(), L"RimeUserDir",
                    MB_ICONERROR | MB_OK);
      break;
    case ID_CREETRAY_LOGDIR:
      explore(CreeLogPath().wstring());
      break;
    case ID_CREETRAY_WIKI:
      open(L"https://rime.im/docs/");
      break;
    case ID_CREETRAY_FORUM:
      open(L"https://rime.im/discuss/");
      break;
    default:
      if (wID) {
        m_client.TrayCommand(wID);
        if (wID == ID_CREETRAY_ENABLE_ASCII || wID == ID_CREETRAY_DISABLE_ASCII)
          _RefreshStatus();
      }
      break;
  }
}

HWND CreeTSF::_GetFocusedContextWindow() {
  HWND hwnd = NULL;
  if (!_pThreadMgr) return nullptr;
  ITfDocumentMgr* pDocMgr;
  if (_pThreadMgr->GetFocus(&pDocMgr) == S_OK && pDocMgr != NULL) {
    ITfContext* pContext;
    if (pDocMgr->GetTop(&pContext) == S_OK && pContext != NULL) {
      ITfContextView* pContextView;
      if (pContext->GetActiveView(&pContextView) == S_OK &&
          pContextView != NULL) {
        pContextView->GetWnd(&hwnd);
        pContextView->Release();
      }
      pContext->Release();
    }
    pDocMgr->Release();
  }

  return hwnd;
}

BOOL CreeTSF::_InitLanguageBar() {
  com_ptr<ITfLangBarItemMgr> pLangBarItemMgr;
  BOOL fRet = FALSE;

  if (_pThreadMgr->QueryInterface(&pLangBarItemMgr) != S_OK)
    return FALSE;

  _pLangBarButton.Attach(new CLangBarItemButton(this, GUID_LBI_INPUTMODE,
                                              _cand->style()));

  if (pLangBarItemMgr->AddItem(_pLangBarButton) != S_OK) {
    _pLangBarButton->DisconnectService();
    _pLangBarButton = NULL;
    return FALSE;
  }

  _pLangBarButton->Show(TRUE);
  fRet = TRUE;

  return fRet;
}

void CreeTSF::_UninitLanguageBar() {
  com_ptr<ITfLangBarItemMgr> pLangBarItemMgr;

  if (_pLangBarButton == NULL)
    return;

  if (_pThreadMgr->QueryInterface(&pLangBarItemMgr) == S_OK) {
    pLangBarItemMgr->RemoveItem(_pLangBarButton);
  }

  _pLangBarButton->DisconnectService();
  _pLangBarButton = NULL;
}

void CreeTSF::_UpdateLanguageBar(cree::Status stat) {
  if (!_pLangBarButton)
    return;
  if (_updatingLanguageBar) return;
  _updatingLanguageBar = true;
  DWORD flags = 0;
  const HRESULT read = _GetCompartmentDWORD(flags, GUID_COMPARTMENT_KEYBOARD_INPUTMODE_CONVERSION);
  const DWORD oldFlags = flags;
  if (stat.ascii_mode)
    flags &= (~TF_CONVERSIONMODE_NATIVE);
  else
    flags |= TF_CONVERSIONMODE_NATIVE;
  if (stat.full_shape)
    flags |= TF_CONVERSIONMODE_FULLSHAPE;
  else
    flags &= (~TF_CONVERSIONMODE_FULLSHAPE);
  if (SUCCEEDED(read) && flags != oldFlags)
    _SetCompartmentDWORD(flags, GUID_COMPARTMENT_KEYBOARD_INPUTMODE_CONVERSION);

  if (_pLangBarButton) _pLangBarButton->UpdateCreeStatus(stat, _cand->style());
  _updatingLanguageBar = false;
}

void CreeTSF::_ShowLanguageBar(BOOL show) {
  if (!_pLangBarButton)
    return;
  _pLangBarButton->Show(show);
}

void CreeTSF::_EnableLanguageBar(BOOL enable) {
  if (!_pLangBarButton)
    return;
  _pLangBarButton->SetLangbarStatus(TF_LBI_STATUS_DISABLED, !enable);
}
