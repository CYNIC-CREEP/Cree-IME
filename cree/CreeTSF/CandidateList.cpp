#include "stdafx.h"
#include <commctrl.h>
#pragma comment(lib,"comctl32.lib")
#include <CreeNativeWindowTrace.h>
#include <CreePerfCounters.h>
#include <CreeName.h>

#include "CreeTSF.h"
#include "CandidateList.h"
#include "../CreeUI/CreeDpiScope.h"
#include <KeyEvent.h>
#include <math.h>

using namespace std;
using namespace cree;

CCandidateList::CCandidateList(com_ptr<CreeTSF> pTextService)
    : _ui(make_unique<UI>()), _tsf(pTextService), _pbShow(TRUE) {
  _cRef = 1;
  DllAddRef();
}

CCandidateList::~CCandidateList() {
  CancelPreparation();
  DllRelease();
}

// A single low-priority WM_TIMER on the TSF owner thread. This is a
// message-only window, never an input/candidate surface. A first key
// arriving sooner takes the normal synchronous path with no waiting.
void CCandidateList::SchedulePreparation() {
  if (!_tsf || prepared_ || preparationWindow_ || _uiElementBegun ||
      _style.font_point<=0 || !GetFocus()) return;
  com_ptr<CCandidateList> hold(this);
  HWND h=CreateWindowExW(0,L"STATIC",nullptr,0,0,0,0,0,HWND_MESSAGE,nullptr,nullptr,nullptr);
  if (!h) return;
  if (!_tsf || prepared_ || preparationWindow_ ||
      !SetWindowSubclass(h,OnPrepare,1,reinterpret_cast<DWORD_PTR>(this))) {
    DestroyWindow(h);
    return;
  }
  preparationWindow_=h;
  if (!SetTimer(h,1,60,nullptr)) CancelPreparation();
}

void CCandidateList::CancelPreparation() {
  HWND h=preparationWindow_;
  if (!h) return;
  preparationWindow_=nullptr;
  KillTimer(h,1);
  RemoveWindowSubclass(h,OnPrepare,1);
  DestroyWindow(h);
}

LRESULT CALLBACK CCandidateList::OnPrepare(HWND h,UINT message,WPARAM id,LPARAM lp,
                                          UINT_PTR subclass,DWORD_PTR data) {
  auto* self=reinterpret_cast<CCandidateList*>(data);
  if (message==WM_NCDESTROY) {
    if (self->preparationWindow_==h) self->preparationWindow_=nullptr;
    RemoveWindowSubclass(h,OnPrepare,subclass);
  }
  if (message!=WM_TIMER || id!=1 || self->preparationWindow_!=h)
    return DefSubclassProc(h,message,id,lp);
  com_ptr<CCandidateList> hold(self);
  self->CancelPreparation();
  HWND focus=GetFocus();
  if (!self->_tsf || self->prepared_ || self->_uiElementBegun || !focus ||
      !IsWindowVisible(focus) || GetAncestor(focus,GA_ROOT)!=GetForegroundWindow() ||
      GetInputState()) return 0;
  self->prepared_=true;
  try {
    const auto start=cree_perf::Clock::now();
    self->_ui->style()=self->_style;
    self->_ui->PrepareText(focus);
    cree_perf::add(cree_perf::PreparationMicros,std::chrono::duration_cast<std::chrono::microseconds>(
        cree_perf::Clock::now()-start).count());
    cree_perf::add(cree_perf::Preparations);
  } catch (...) {
    // A failed optimization must never stop ordinary candidate creation.
  }
  return 0;
}

void CCandidateList::DisconnectService() {
  CancelPreparation();
  ++menuGeneration;
  _ui->candidateMenu={};
  _tsf.Release();
}

STDMETHODIMP CCandidateList::QueryInterface(REFIID riid, void** ppvObj) {
  if (ppvObj == nullptr) {
    return E_INVALIDARG;
  }

  *ppvObj = nullptr;

  if (IsEqualIID(riid, IID_ITfUIElement) ||
      IsEqualIID(riid, IID_ITfCandidateListUIElement) ||
      IsEqualIID(riid, IID_ITfCandidateListUIElementBehavior)) {
    *ppvObj = (ITfCandidateListUIElementBehavior*)this;
  } else if (IsEqualIID(riid, IID_IUnknown) ||
             IsEqualIID(riid,
                        __uuidof(ITfIntegratableCandidateListUIElement))) {
    *ppvObj = (ITfIntegratableCandidateListUIElement*)this;
  }

  if (*ppvObj) {
    AddRef();
    return S_OK;
  }

  return E_NOINTERFACE;
}

STDMETHODIMP_(ULONG) CCandidateList::AddRef(void) {
  return ++_cRef;
}

STDMETHODIMP_(ULONG) CCandidateList::Release(void) {
  LONG cr = --_cRef;

  assert(_cRef >= 0);

  if (_cRef == 0) {
    delete this;
  }

  return cr;
}

STDMETHODIMP CCandidateList::GetDescription(BSTR* pbstr) {
  if (!pbstr) return E_INVALIDARG;
  *pbstr = SysAllocString(L"Candidate List");
  return *pbstr ? S_OK : E_OUTOFMEMORY;
}

STDMETHODIMP CCandidateList::GetGUID(GUID* pguid) {
  /// 36c3c795-7159-45aa-ab12-30229a51dbd3
  *pguid = {0x36c3c795,
            0x7159,
            0x45aa,
            {0xab, 0x12, 0x30, 0x22, 0x9a, 0x51, 0xdb, 0xd3}};
  return S_OK;
}

STDMETHODIMP CCandidateList::Show(BOOL showCandidateWindow) {
  _visibility.request(showCandidateWindow != FALSE && _pbShow != FALSE);
  if (!_visibility.requested) _caretLease.reset();
  if (_visibility.visible())
    _ui->Show();
  else
    _ui->Hide();
  return S_OK;
}

STDMETHODIMP CCandidateList::IsShown(BOOL* pIsShow) {
  *pIsShow = _ui->IsShown();
  return S_OK;
}

STDMETHODIMP CCandidateList::GetUpdatedFlags(DWORD* pdwFlags) {
  if (!pdwFlags)
    return E_INVALIDARG;

  *pdwFlags = TF_CLUIE_DOCUMENTMGR | TF_CLUIE_COUNT | TF_CLUIE_SELECTION |
              TF_CLUIE_STRING | TF_CLUIE_CURRENTPAGE;
  return S_OK;
}

STDMETHODIMP CCandidateList::GetDocumentMgr(ITfDocumentMgr** ppdim) {
  *ppdim = nullptr;
  if (!_tsf) return TF_E_DISCONNECTED;
  auto pThreadMgr = _tsf->_GetThreadMgr();
  if (pThreadMgr == nullptr) {
    return E_FAIL;
  }
  if (FAILED(pThreadMgr->GetFocus(ppdim)) || (*ppdim == nullptr)) {
    return E_FAIL;
  }
  return S_OK;
}

STDMETHODIMP CCandidateList::GetCount(UINT* pCandidateCount) {
  *pCandidateCount = static_cast<UINT>(_ui->ctx().cinfo.candies.size());
  return S_OK;
}

STDMETHODIMP CCandidateList::GetSelection(UINT* pSelectedCandidateIndex) {
  *pSelectedCandidateIndex = _ui->ctx().cinfo.highlighted;
  return S_OK;
}

STDMETHODIMP CCandidateList::GetString(UINT uIndex, BSTR* pbstr) {
  if (!pbstr) return E_INVALIDARG;
  *pbstr = nullptr;
  auto& cinfo = _ui->ctx().cinfo;
  if (uIndex >= cinfo.candies.size())
    return E_INVALIDARG;

  auto& str = cinfo.candies[uIndex].str;
  *pbstr = SysAllocStringLen(str.c_str(), static_cast<UINT>(str.size()));
  return *pbstr ? S_OK : E_OUTOFMEMORY;
}

STDMETHODIMP CCandidateList::GetPageIndex(UINT* pIndex,
                                          UINT uSize,
                                          UINT* puPageCnt) {
  if (!puPageCnt)
    return E_INVALIDARG;
  *puPageCnt = 1;
  if (pIndex) {
    if (uSize < *puPageCnt) {
      return E_INVALIDARG;
    }
    *pIndex = 0;
  }
  return S_OK;
}

STDMETHODIMP CCandidateList::SetPageIndex(UINT* pIndex, UINT uPageCnt) {
  if (!pIndex)
    return E_INVALIDARG;
  return S_OK;
}

STDMETHODIMP CCandidateList::GetCurrentPage(UINT* puPage) {
  *puPage = 0;
  return S_OK;
}

STDMETHODIMP CCandidateList::SetSelection(UINT nIndex) {
  _ui->ctx().cinfo.highlighted = nIndex;
  return S_OK;
}

STDMETHODIMP CCandidateList::Finalize(void) {
  Destroy();
  return S_OK;
}

STDMETHODIMP CCandidateList::Abort(void) {
  if (!_tsf) return TF_E_DISCONNECTED;
  _tsf->_AbortComposition(true);
  Destroy();
  return S_OK;
}

STDMETHODIMP CCandidateList::SetIntegrationStyle(GUID guidIntegrationStyle) {
  return S_OK;
}

STDMETHODIMP CCandidateList::GetSelectionStyle(
    TfIntegratableCandidateListSelectionStyle* ptfSelectionStyle) {
  *ptfSelectionStyle = _selectionStyle;
  return S_OK;
}

STDMETHODIMP CCandidateList::OnKeyDown(WPARAM wParam,
                                       LPARAM lParam,
                                       BOOL* pIsEaten) {
  *pIsEaten = TRUE;
  return S_OK;
}

STDMETHODIMP CCandidateList::ShowCandidateNumbers(BOOL* pIsShow) {
  *pIsShow = TRUE;
  return S_OK;
}

STDMETHODIMP CCandidateList::FinalizeExactCompositionString() {
  if (!_tsf) return TF_E_DISCONNECTED;
  _tsf->_AbortComposition(false);
  return E_NOTIMPL;
}

void CCandidateList::UpdateUI(const Context& ctx, const Status& status) {
  ++menuGeneration;
  _ui->style().inline_preedit=_style.inline_preedit;
  if (_ui->style().inline_preedit) {
    _ui->style().client_caps |= cree::INLINE_PREEDIT_CAPABLE;
  } else {
    _ui->style().client_caps &= ~cree::INLINE_PREEDIT_CAPABLE;
  }

  /// In UWP, candidate window will only be shown
  /// if it is owned by active view window
  //_UpdateOwner();
  _ui->Update(ctx, status);
  if (_pbShow == FALSE)
    _UpdateUIElement();

  if (status.composing)
    Show(_pbShow);
  else
    Show(FALSE);
}

void CCandidateList::UpdateStyle(const UIStyle& sty) {
  _ui->style() = sty;
}

void CCandidateList::InvalidateInputPosition(bool retainRequest) {
  const bool requested=retainRequest && _visibility.requested;
  _visibility.reset();
  _visibility.request(requested);
  _caretLease.reset();
  _ui->InvalidateInputPosition();
}
namespace {
// Never hold a cached position when the view moved, is hidden, lost foreground,
// or spans monitors. Valid fresh coordinates can still be accepted in those views.
bool CreeViewBounds(HWND view,HMONITOR monitor,CreeRect& bounds) {
  if (!view || !monitor || !IsWindowVisible(view)) return false;
  const HWND root=GetAncestor(view,GA_ROOT);
  const HWND foreground=GetForegroundWindow();
  if (!root || !foreground || IsIconic(root) || root!=GetAncestor(foreground,GA_ROOT)) return false;
  RECT rect{}; MONITORINFO info{};info.cbSize=sizeof(info);
  if (!GetClientRect(view,&rect) || !GetMonitorInfo(monitor,&info)) return false;
  POINT lt{rect.left,rect.top},rb{rect.right,rect.bottom};
  if (!ClientToScreen(view,&lt) || !ClientToScreen(view,&rb) ||
      lt.x<info.rcMonitor.left || lt.y<info.rcMonitor.top ||
      rb.x>info.rcMonitor.right || rb.y>info.rcMonitor.bottom) return false;
  bounds=CreeRect{lt.x,lt.y,rb.x,rb.y};
  return rb.x>lt.x && rb.y>lt.y;
}
}
bool CCandidateList::HoldInputPosition(HWND view) const {
  CreeDpiScope dpiScope;
  if (!view || !_uiElementBegun || !_visibility.visible()) return false;
  CreeRect bounds{};
  const auto monitor=MonitorFromWindow(view,MONITOR_DEFAULTTONULL);
  return CreeViewBounds(view,monitor,bounds) &&
    _caretLease.may_hold(reinterpret_cast<std::uintptr_t>(view),
      reinterpret_cast<std::uintptr_t>(monitor),bounds);
}
bool CCandidateList::DeferInputPosition(RECT const& rc, HWND view) const {
  CreeDpiScope dpiScope;
  if (!HoldInputPosition(view) || reinterpret_cast<std::uintptr_t>(MonitorFromRect(&rc,MONITOR_DEFAULTTONEAREST))!=_caretLease.monitor)
    return false;
  const auto& old=_caretLease.anchor;
  // A key response can see intermediate inline layout; read changed positions
  // after the write lock is released. Never defer a first or cross-screen frame.
  if (_style.layout_type==UIStyle::LAYOUT_VERTICAL_TEXT)
    return !CreeNearCaret(rc.left,rc.top,rc.right,rc.bottom,old.l,old.t,old.r,old.b);
  return !CreeSameCompositionLine(old,CreeRect{rc.left,rc.top,rc.right,rc.bottom});
}
void CCandidateList::NoteAsyncPositionMiss(HWND view,bool clipped) {
  if (clipped || !HoldInputPosition(view) || !_caretLease.retain_after_async_miss())
    InvalidateInputPosition(true);
}
bool CCandidateList::RecordInputPosition(RECT const& rc, HWND view) {
  CreeDpiScope dpiScope;
  const auto monitor=MonitorFromRect(&rc,MONITOR_DEFAULTTONEAREST);
  const auto v=reinterpret_cast<std::uintptr_t>(view);
  const auto mon=reinterpret_cast<std::uintptr_t>(monitor);
  CreeRect bounds{};
  const bool safe=CreeViewBounds(view,monitor,bounds);
  const auto& old=_caretLease.anchor;
  const CreeRect sample{rc.left,rc.top,rc.right,rc.bottom};
  const bool sameView=_caretLease.valid && v==_caretLease.view && mon==_caretLease.monitor;
  const bool duplicate=sameView && (sample==old ||
    (safe && _style.layout_type!=UIStyle::LAYOUT_VERTICAL_TEXT &&
     _caretLease.may_hold(v,mon,bounds) && (CreeSameCompositionLine(old,sample) ||
        (!_style.inline_preedit && CreeExternalCaretJitter(old,sample)))));
  _caretLease.view=v;_caretLease.monitor=mon;_caretLease.viewport=bounds;
  _caretLease.safe_view=safe;_caretLease.valid=true;_caretLease.confirmed();
  if (!duplicate) _caretLease.anchor=CreeRect{rc.left,rc.top,rc.right,rc.bottom};
  const auto& accepted=_caretLease.anchor;
  cree_window_trace::record(duplicate?cree_window_trace::Suppressed:cree_window_trace::Accepted,
      accepted.l,accepted.t,accepted.r,accepted.b,safe?1:0);
  return !duplicate;
}
bool CCandidateList::StageInputPosition(RECT const& rc, HWND view) {
  if (!CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom) || rc.top==rc.bottom) return false;
  const bool changed=RecordInputPosition(rc,view);
  if (changed) _ui->StageInputPosition(rc);
  if (_uiElementBegun && _pbShow) _visibility.located();
  return changed;
}
bool CCandidateList::UpdateInputPosition(RECT const& rc, HWND view) {
  if (!CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom) || rc.top==rc.bottom) return false;
  const bool changed=RecordInputPosition(rc,view);
  if (changed) _ui->UpdateInputPosition(rc);
  if (_uiElementBegun && _pbShow) {
    _visibility.located();
    if (_visibility.visible()) _ui->Show();
  }
  return changed;
}

void CCandidateList::Destroy() {
  // EndUI();
  Show(FALSE);
  _DisposeUIWindow();
}

void CCandidateList::DestroyAll() {
  CancelPreparation();
  // EndUI();
  Show(FALSE);
  _DisposeUIWindowAll();
}
UIStyle& CCandidateList::style() {
  // return _ui->style();
  return _style;
}

HWND CCandidateList::_GetActiveWnd() {
  com_ptr<ITfDocumentMgr> pDocumentMgr;
  com_ptr<ITfContext> pContext;
  com_ptr<ITfContextView> pContextView;
  com_ptr<ITfThreadMgr> pThreadMgr = _tsf->_GetThreadMgr();

  HWND w = NULL;

  // Reset current context
  _pContextDocument = nullptr;

  if (pThreadMgr != nullptr && SUCCEEDED(pThreadMgr->GetFocus(&pDocumentMgr)) &&
      SUCCEEDED(pDocumentMgr->GetTop(&pContext)) &&
      SUCCEEDED(pContext->GetActiveView(&pContextView))) {
    // Set current context
    _pContextDocument = pContext;
    pContextView->GetWnd(&w);
  }

  if (w == NULL)
    w = ::GetFocus();
  return w;
}

HRESULT CCandidateList::_UpdateUIElement() {
  if (!_uiElementBegun) return S_OK;
  HRESULT hr = S_OK;

  com_ptr<ITfUIElementMgr> pUIElementMgr;
  com_ptr<ITfThreadMgr> pThreadMgr = _tsf->_GetThreadMgr();
  if (nullptr == pThreadMgr) {
    return S_OK;
  }
  hr = pThreadMgr->QueryInterface(IID_ITfUIElementMgr, (void**)&pUIElementMgr);

  if (hr == S_OK) {
    pUIElementMgr->UpdateUIElement(uiid);
  }

  return S_OK;
}

void CCandidateList::StartUI() {
  CancelPreparation();
  prepared_=true;
  if (_uiElementBegun || !_tsf) return;
  com_ptr<CCandidateList> keepAlive(this);
  _visibility.reset();
  _caretLease.reset();
  _ui->InvalidateInputPosition();
  com_ptr<ITfThreadMgr> pThreadMgr = _tsf->_GetThreadMgr();
  if (!pThreadMgr) {
    return;
  }

  com_ptr<ITfUIElementMgr> pUIElementMgr;
  auto hr = pThreadMgr->QueryInterface(&pUIElementMgr);
  if (FAILED(hr))
    return;

  if (pUIElementMgr == NULL) {
    return;
  }

  _ui->candidateMenu=[this](HWND owner,size_t index,POINT point) {
    OpenMenu(owner,index,point);
  };
  if (!_ui->uiCallback())
    _ui->SetUICallBack([this](size_t* const sel, size_t* const hov,
                              bool* const next, bool* const scroll_next) {
      if (_tsf) _tsf->HandleUICallback(sel, hov, next, scroll_next);
    });
  if (FAILED(pUIElementMgr->BeginUIElement(this, &_pbShow, &uiid))) return;
  if (!_tsf) {
    pUIElementMgr->EndUIElement(uiid);
    return;
  }
  _uiElementBegun=true;
  cree_window_trace::record(cree_window_trace::HostUI,0,0,0,0,_pbShow?1:0);
  // pUIElementMgr->UpdateUIElement(uiid);
  if (_pbShow) {
    _ui->style() = _style;
    _MakeUIWindow();
  }
}

void CCandidateList::EndUI() {
  ++menuGeneration;
  if (!_tsf) return;
  com_ptr<CCandidateList> keepAlive(this);
  _visibility.reset();
  _caretLease.reset();
  _ui->InvalidateInputPosition();
  com_ptr<ITfThreadMgr> pThreadMgr = _tsf->_GetThreadMgr();
  if (_uiElementBegun) {
    _uiElementBegun=false;
    if (pThreadMgr) {
      com_ptr<ITfUIElementMgr> emgr;
      if (SUCCEEDED(pThreadMgr->QueryInterface(&emgr)) && emgr != NULL)
        emgr->EndUIElement(uiid);
    }
  }
  _pContextDocument=nullptr;
  _DisposeUIWindow();
}

com_ptr<ITfContext> CCandidateList::GetContextDocument() {
  return _pContextDocument;
}

void CCandidateList::_DisposeUIWindow() {
  _visibility.reset();
  _caretLease.reset();
  if (_ui == nullptr) {
    return;
  }

  _ui->Destroy();
}

void CCandidateList::_DisposeUIWindowAll() {
  _visibility.reset();
  _caretLease.reset();
  if (_ui == nullptr) {
    return;
  }

  // call _ui->Destroy(true) to clean resources
  _ui->Destroy(true);
}

void CCandidateList::_MakeUIWindow() {
  HWND p = _GetActiveWnd();
  _ui->Create(p);
}

void CreeTSF::_UpdateUI(const Context& ctx, const Status& status) {
  _cand->UpdateUI(ctx, status);
}

void CreeTSF::_StartUI() {
  _cand->StartUI();
}

void CreeTSF::_EndUI() {
  _cand->EndUI();
}

void CreeTSF::_ShowUI() {
  _cand->Show(TRUE);
}

void CreeTSF::_HideUI() {
  _cand->Show(FALSE);
}

com_ptr<ITfContext> CreeTSF::_GetUIContextDocument() {
  return _cand->GetContextDocument();
}

void CreeTSF::_DeleteCandidateList() {
  _cand->Destroy();
}

void CreeTSF::_SelectCandidateOnCurrentPage(size_t index) {
  m_client.SelectCandidateOnCurrentPage(index);
  // simulate a VK_SELECT presskey to get data back and DoEditSession
  // the simulated keycode must be the one make TranslateKeycode Non-Zero return
  // fix me: are there any better ways?
  INPUT inputs[2];
  inputs[0].type = INPUT_KEYBOARD;
  inputs[0].ki = {VK_SELECT, 0, 0, 0, 0};
  inputs[1].type = INPUT_KEYBOARD;
  inputs[1].ki = {VK_SELECT, 0, KEYEVENTF_KEYUP, 0, 0};
  ::SendInput(sizeof(inputs) / sizeof(INPUT), inputs, sizeof(INPUT));
}

void CreeTSF::_HandleMousePageEvent(bool* const nextPage,
                                      bool* const scrollNextPage) {
  // from scrolling event
  if (scrollNextPage) {
    if (_cand->style().paging_on_scroll)
      m_client.ChangePage(!(*scrollNextPage));
    else {
      UINT current_select = 0, cand_count = 0;
      _cand->GetSelection(&current_select);
      _cand->GetCount(&cand_count);
      bool is_reposition = _cand->GetIsReposition();
      int offset = *scrollNextPage ? 1 : -1;
      offset = offset * (is_reposition ? -1 : 1);
      int index = (int)current_select + offset;
      if (index >= 0 && index < (int)cand_count)
        m_client.HighlightCandidateOnCurrentPage((size_t)index);
      else {
        KeyEvent ke{0, 0};
        ke.keycode = (index < 0) ? ibus::Up : ibus::Down;
        m_client.ProcessKeyEvent(ke);
      }
    }
  } else {  // from click event
    m_client.ChangePage(!(*nextPage));
  }
  _UpdateComposition(_pEditSessionContext);
}

void CreeTSF::_HandleMouseHoverEvent(const size_t index) {
  UINT current_select = 0;
  _cand->GetSelection(&current_select);

  if (index != current_select) {
    m_client.HighlightCandidateOnCurrentPage(index);
    _UpdateComposition(_pEditSessionContext);
  }
}

void CCandidateList::OpenMenu(HWND owner,size_t index,POINT point) {
  if (!_tsf || !_uiElementBegun || !_pbShow || !_ui || !IsWindow(owner)) return;
  com_ptr<CCandidateList> self(this);
  auto service=_tsf;
  const auto& candidates=_ui->ctx().cinfo;
  if (index>=candidates.candies.size() || _ui->status().ascii_mode) return;
  const auto generation=menuGeneration;
  const auto body=std::to_wstring(candidates.currentPage)+L"\t"+candidates.candies[index].str;
  const auto focus=GetFocus();
  HMENU menu=CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu,MF_STRING,1,L"置顶");
  AppendMenuW(menu,MF_STRING,2,L"降低优先级");
  AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
  AppendMenuW(menu,MF_STRING,3,L"此拼音下不再显示");
  AppendMenuW(menu,MF_STRING,4,L"清除此词的学习记录");
  if (CreeNameEligible(candidates.candies[index].str)) {
    AppendMenuW(menu,MF_SEPARATOR,0,nullptr);
    AppendMenuW(menu,MF_STRING,5,L"加入姓名库");
  }
  const UINT command=TrackPopupMenuEx(menu,TPM_RETURNCMD|TPM_NONOTIFY|TPM_RIGHTBUTTON,
                                     point.x,point.y,owner,nullptr);
  DestroyMenu(menu);
  // Menu tracking pumps messages. Never act on a new document or a new page.
  if (!command || !_tsf || generation!=menuGeneration || !_uiElementBegun ||
      !IsWindow(owner) || GetFocus()!=focus) return;
  if (!service->ApplyCandidateRule(MAKELONG(command,index),body))
    MessageBeep(MB_ICONWARNING);
}

bool CreeTSF::ApplyCandidateRule(DWORD action,const std::wstring& body) {
  auto ctx=_pEditSessionContext;
  if (!ctx || !_IsComposing() || _compositionContext!=ctx || !_pThreadMgr ||
      _pendingResponse || !m_client.CandidateRule(action,body)) return false;
  _UpdateComposition(ctx);
  return true;
}

void CreeTSF::HandleUICallback(size_t* const sel,
                                 size_t* const hov,
                                 bool* const next,
                                 bool* const scroll_next) {
  if (sel)
    _SelectCandidateOnCurrentPage(*sel);
  else if (hov)
    _HandleMouseHoverEvent(*hov);
  else if (next || scroll_next)
    _HandleMousePageEvent(next, scroll_next);
}
