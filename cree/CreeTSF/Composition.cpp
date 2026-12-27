#include "stdafx.h"
#include "CreeTSF.h"
#include "EditSession.h"
#include "ResponseParser.h"
#include "CandidateList.h"
#include "../CreeUI/CreeDpiScope.h"
#include <CreeTemplateCaret.h>
#include <CreeInputPolicy.h>
#include <CreeNativeWindowTrace.h>

// Notepad's RichEdit control reflows a wrapped line even for a single
// space. It supports a TSF composition over the unchanged selection.
static bool IsNotepadEditor() {
  static const bool match=[](){
    WCHAR path[MAX_PATH]{};
    DWORD n=GetModuleFileNameW(nullptr,path,_countof(path));
    if (!n || n>=_countof(path)) return false;
    const auto* slash=wcsrchr(path,L'\\');
    return _wcsicmp(slash ? slash+1 : path,L"notepad.exe")==0;
  }();
  if (!match) return false;
  // Classic Edit/CUAS controls can require the existing placeholder.
  wchar_t cls[64]{};
  return GetClassNameW(GetFocus(),cls,_countof(cls))>0 && _wcsnicmp(cls,L"RichEdit",8)==0;
}

/* Start Composition */
class CStartCompositionEditSession : public CEditSession {
 public:
  CStartCompositionEditSession(com_ptr<CreeTSF> pTextService,
                               com_ptr<ITfContext> pContext,
                               BOOL fCUASWorkaroundEnabled,
                               BOOL inlinePreeditEnabled)
      : CEditSession(pTextService, pContext),
        _inlinePreeditEnabled(inlinePreeditEnabled) {
    _fCUASWorkaroundEnabled = fCUASWorkaroundEnabled;
  }

  /* ITfEditSession */
  STDMETHODIMP DoEditSession(TfEditCookie ec);

 private:
  BOOL _fCUASWorkaroundEnabled;
  BOOL _inlinePreeditEnabled;
};

STDAPI CStartCompositionEditSession::DoEditSession(TfEditCookie ec) {
  HRESULT hr = E_FAIL;
  com_ptr<ITfInsertAtSelection> pInsertAtSelection;
  com_ptr<ITfRange> pRangeComposition;
  if (_pContext->QueryInterface(IID_ITfInsertAtSelection,
                                (LPVOID*)&pInsertAtSelection) != S_OK)
    return hr;
  if (pInsertAtSelection->InsertTextAtSelection(ec, TF_IAS_QUERYONLY, NULL, 0,
                                                &pRangeComposition) != S_OK)
    return hr;

  com_ptr<ITfContextComposition> pContextComposition;
  com_ptr<ITfComposition> pComposition;
  if (_pContext->QueryInterface(IID_ITfContextComposition,
                                (LPVOID*)&pContextComposition) != S_OK)
    return hr;
  if ((pContextComposition->StartComposition(
           ec, pRangeComposition, _pTextService, &pComposition) == S_OK) &&
      (pComposition != NULL)) {
    const bool untouched=!_inlinePreeditEnabled && IsNotepadEditor();
    _pTextService->_SetComposition(pComposition, _pContext, untouched);
    // Do not move the editing caret on every draft, or delete selected
    // text on Escape. Only the final commit replaces the composition range.
    if (untouched) return S_OK;

    /* WORKAROUND:
     *   CUAS does not provide a correct GetTextExt() position unless the
     * composition is filled with characters. So we insert a placeholder
     * here. The workaround is only needed when inline preedit is not enabled.
     *   See https://github.com/rime/weasel/pull/883#issuecomment-1567625762
     */
    if (!_inlinePreeditEnabled) {
      pRangeComposition->SetText(ec, TF_ST_CORRECTION, L" ", 1);
    }

    /* set selection */
    TF_SELECTION tfSelection;
    if (_inlinePreeditEnabled)
      pRangeComposition->Collapse(ec, TF_ANCHOR_END);
    else
      pRangeComposition->Collapse(ec, TF_ANCHOR_START);
    tfSelection.range = pRangeComposition;
    tfSelection.style.ase = TF_AE_NONE;
    tfSelection.style.fInterimChar = FALSE;
    hr = _pContext->SetSelection(ec, 1, &tfSelection);
  }

  return hr;
}

void CreeTSF::_StartComposition(com_ptr<ITfContext> pContext,
                                  BOOL fCUASWorkaroundEnabled) {
  com_ptr<CStartCompositionEditSession> pStartCompositionEditSession;
  pStartCompositionEditSession.Attach(new CStartCompositionEditSession(
      this, pContext, fCUASWorkaroundEnabled, _cand->style().inline_preedit));
  _cand->StartUI();
  if (pStartCompositionEditSession != nullptr) {
    HRESULT hr;
    pContext->RequestEditSession(_tfClientId, pStartCompositionEditSession,
                                 TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &hr);
  }
}

/* End Composition */
class CEndCompositionEditSession : public CEditSession {
 public:
  CEndCompositionEditSession(com_ptr<CreeTSF> pTextService,
                             com_ptr<ITfContext> pContext,
                             com_ptr<ITfComposition> pComposition,
                             BOOL clear = TRUE)
      : CEditSession(pTextService, pContext), _clear(clear) {
    _pComposition = pComposition;
  }

  /* ITfEditSession */
  STDMETHODIMP DoEditSession(TfEditCookie ec);

 private:
  com_ptr<ITfComposition> _pComposition;
  BOOL _clear;
};

STDAPI CEndCompositionEditSession::DoEditSession(TfEditCookie ec) {
  /* Clear the dummy text we set before, if any. */
  if (_pComposition == nullptr)
    return S_OK;

  if (!_pTextService->_OwnsComposition(_pComposition))
    return S_OK; // delayed end of an old context must not touch the new one
  const bool untouched=_pTextService->_UntouchedExternal();
  if (!untouched) _pTextService->_ClearCompositionDisplayAttributes(ec, _pContext);
  _pTextService->_FinalizeComposition(_pComposition);
  com_ptr<ITfRange> range;
  HRESULT hr = S_OK;
  if (_clear && !untouched) {
    hr = _pComposition->GetRange(&range);
    if (SUCCEEDED(hr)) hr = range->SetText(ec, 0, L"", 0);
  }
  const HRESULT end = _pComposition->EndComposition(ec);
  return FAILED(hr) ? hr : end;
}

void CreeTSF::_EndComposition(com_ptr<ITfContext> pContext, BOOL clear) {
  CEndCompositionEditSession* pEditSession;
  HRESULT hr;

  _cand->EndUI();
  if ((pEditSession = new CEndCompositionEditSession(
           this, pContext, _pComposition, clear)) != NULL) {
    pContext->RequestEditSession(_tfClientId, pEditSession,
                                 TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &hr);
    pEditSession->Release();
  }
}

/* Get Text Extent */
class CGetTextExtentEditSession : public CEditSession {
 public:
  CGetTextExtentEditSession(com_ptr<CreeTSF> pTextService,
                            com_ptr<ITfContext> pContext,
                            com_ptr<ITfContextView> pContextView,
                            com_ptr<ITfComposition> pComposition,
                            bool enhancedPosition, bool stageOnly=false, std::uint64_t ticket=0)
      : CEditSession(pTextService, pContext), _stageOnly(stageOnly), _ticket(ticket) {
    _pContextView = pContextView;
    _pComposition = pComposition;
    _enhancedPosition = enhancedPosition;
  }

  /* ITfEditSession */
  STDMETHODIMP DoEditSession(TfEditCookie ec);

 private:
  com_ptr<ITfContextView> _pContextView;
  com_ptr<ITfComposition> _pComposition;
  bool _enhancedPosition;
  bool _stageOnly;
  std::uint64_t _ticket;
 public:
  RECT position{};
  HWND viewWindow=nullptr;
  bool positioned = false;
  bool clipped = false;
};

STDAPI CGetTextExtentEditSession::DoEditSession(TfEditCookie ec) {
  com_ptr<ITfRange> pRange;
  com_ptr<ITfRange> selected;
  RECT rc{};
  BOOL fClipped = FALSE;
  TF_SELECTION selection{};
  ULONG nSelection = 0;
  if (_ticket && !_pTextService->_CompletePositionRead(_ticket)) return S_OK;
  if (!_pTextService->_IsCurrentEditContext(_pContext)) return S_OK;
  // A queued read from a completed composition must not move the next one.
  if (!_pTextService->_MatchesPositionComposition(_pComposition)) return S_OK;
  if (_ticket) {
    com_ptr<ITfContextView> active;
    if (_pContext->GetActiveView(&active) != S_OK || !active) {
      _pTextService->_OnAsyncPositionMiss(nullptr,true);
      return S_OK;
    }
    _pContextView=active;
  }
  _pContextView->GetWnd(&viewWindow);
  if (!viewWindow) viewWindow=GetFocus(); // windowless TSF view in the same GUI thread
  auto missed=[&](){if(!_stageOnly)_pTextService->_OnAsyncPositionMiss(viewWindow,clipped);};
  // Composition range is authoritative. Avoid a redundant GetSelection on
  // every key when the active composition already has a usable start range.
  if (_pComposition != nullptr && _pTextService->_OwnsComposition(_pComposition) &&
      _pComposition->GetRange(&pRange) == S_OK && pRange) {
    if (FAILED(pRange->Collapse(ec, TF_ANCHOR_START))) {missed();return S_OK;}
  } else {
    if (FAILED(_pContext->GetSelection(ec, TF_DEFAULT_SELECTION, 1, &selection,
                                       &nSelection)) || nSelection != 1 || !selection.range) {
      missed();return S_OK;
    }
    selected.Attach(selection.range);
    pRange=selected;
  }

  // Obtain and interpret both the TSF extent and any Win32 fallback in
  // the same coordinate space, including on a secondary scaled monitor.
  CreeDpiScope extentDpi;
  const auto extentStart=cree_window_trace::TraceClock::now();
  const HRESULT extentResult=_pContextView->GetTextExt(ec, pRange, &rc, &fClipped);
  cree_window_trace::duration(cree_window_trace::HostTextExtent,extentStart);
  cree_window_trace::record(_stageOnly?cree_window_trace::RawSync:cree_window_trace::RawAsync,
      rc.left,rc.top,rc.right,rc.bottom,fClipped,extentResult);
  clipped=extentResult==S_OK && fClipped!=FALSE;
  if (extentResult == S_OK &&
      CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom)) {
    // get the foreground window pos and check if rc from GetTextExt is out of
    // window
    if (_enhancedPosition) {
      HWND hwnd = GetForegroundWindow();
      RECT rcForegroundWindow{};

      if (hwnd && ::GetWindowRect(hwnd, &rcForegroundWindow) &&
          (rc.left < rcForegroundWindow.left ||
          rc.left > rcForegroundWindow.right ||
          rc.top < rcForegroundWindow.top ||
          rc.top > rcForegroundWindow.bottom)) {
        // The old window-corner fallback could visibly jump across monitors.
        // Use only a real caret in the current view; otherwise wait for layout.
        if (!viewWindow) {missed();return S_OK;}
        GUITHREADINFO info{};
        info.cbSize = sizeof(info);
        const DWORD tid = GetWindowThreadProcessId(viewWindow, nullptr);
        if (!tid || !GetGUIThreadInfo(tid, &info) || !info.hwndCaret ||
            (info.hwndCaret != viewWindow && !IsChild(viewWindow, info.hwndCaret))) {
          missed();return S_OK;
        }
        rc = info.rcCaret;
        POINT pt{rc.left,rc.top}, end{rc.right,rc.bottom};
        if (!ClientToScreen(info.hwndCaret,&pt) || !ClientToScreen(info.hwndCaret,&end)) {
          missed();return S_OK;
        }
        rc = RECT{pt.x,pt.y,end.x,end.y};
      }
    }
    if (CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom)) {
      positioned = rc.top != rc.bottom;
      if (positioned) position=rc;
      // Partial clipping is not absence of a caret. Keep the legacy CUAS
      // zero-height probe, but it cannot publish a candidate rectangle.
      if (!_stageOnly) _pTextService->_SetCompositionPosition(rc,viewWindow);
    }
  }
  if (!positioned) missed();
  return S_OK;
}

/* Composition Window Handling */
BOOL CreeTSF::_UpdateCompositionWindow(com_ptr<ITfContext> pContext) {
  com_ptr<ITfContextView> pContextView;
  if (!pContext || !_IsCurrentEditContext(pContext) || !_IsComposing()) return FALSE;
  if (_positionReads.pending) return TRUE;
  if (pContext->GetActiveView(&pContextView) != S_OK || !pContextView)
    return FALSE;
  const auto ticket=_positionReads.begin();
  if (!ticket) return TRUE;
  com_ptr<CGetTextExtentEditSession> pEditSession;
  pEditSession.Attach(
      new CGetTextExtentEditSession(this, pContext, pContextView, _pComposition,
                                    _cand->style().enhanced_position,false,ticket));
  if (pEditSession == NULL) {
    _positionReads.finish(ticket);
    return FALSE;
  }
  HRESULT hr = E_FAIL;
  const HRESULT request = pContext->RequestEditSession(_tfClientId, pEditSession,
                               TF_ES_ASYNC | TF_ES_READ, &hr);
  if (FAILED(request) || FAILED(hr)) _positionReads.finish(ticket);
  return SUCCEEDED(request) && SUCCEEDED(hr);
}

void CreeTSF::_OnAsyncPositionMiss(HWND view,bool clipped) {
  cree_window_trace::record(cree_window_trace::Miss,0,0,0,0,clipped);
  if (_IsComposing()) _cand->NoteAsyncPositionMiss(view,clipped);
}

void CreeTSF::_SetCompositionPosition(const RECT& rc, HWND view) {
  /* Test if rect is valid.
   * If it is invalid during CUAS test, we need to apply CUAS workaround */
  if (!_fCUASWorkaroundTested) {
    _fCUASWorkaroundTested = TRUE;
    if (rc.top == rc.bottom) {
      _fCUASWorkaroundEnabled = TRUE;
      return;
    }
  }
  if (_cand->UpdateInputPosition(rc,view))
    m_client.UpdateInputPosition(rc);
}

/* Inline Preedit */
class CInlinePreeditEditSession : public CEditSession {
 public:
  CInlinePreeditEditSession(com_ptr<CreeTSF> pTextService,
                            com_ptr<ITfContext> pContext,
                            com_ptr<ITfComposition> pComposition,
                            const std::shared_ptr<cree::Context> context)
      : CEditSession(pTextService, pContext),
        _pComposition(pComposition),
        _context(context) {}

  /* ITfEditSession */
  STDMETHODIMP DoEditSession(TfEditCookie ec);

 private:
  com_ptr<ITfComposition> _pComposition;
  const std::shared_ptr<cree::Context> _context;
};

STDAPI CInlinePreeditEditSession::DoEditSession(TfEditCookie ec) {
  cree_window_trace::DurationScope phase(cree_window_trace::HostInlineWrite);
  std::wstring preedit = _context->preedit.str;

  com_ptr<ITfRange> pRangeComposition;
  if (_pComposition == nullptr || !_pTextService->_OwnsComposition(_pComposition))
    return E_FAIL;
  if ((_pComposition->GetRange(&pRangeComposition)) != S_OK)
    return E_FAIL;

  if ((pRangeComposition->SetText(ec, 0, preedit.c_str(),
                                  static_cast<LONG>(preedit.length()))) != S_OK)
    return E_FAIL;

  /* TODO: Check the availability and correctness of these values */
  int sel_cursor = -1;
  for (size_t i = 0; i < _context->preedit.attributes.size(); i++) {
    if (_context->preedit.attributes.at(i).type == cree::HIGHLIGHTED) {
      sel_cursor = _context->preedit.attributes.at(i).range.cursor;
      break;
    }
  }

  _pTextService->_PreeditWritten();
  _pTextService->_SetCompositionDisplayAttributes(ec, _pContext,
                                                  pRangeComposition);

  /* Set caret */
  LONG cch;
  TF_SELECTION tfSelection;
  if (sel_cursor < 0) {
    pRangeComposition->Collapse(ec, TF_ANCHOR_END);
  } else {
    pRangeComposition->Collapse(ec, TF_ANCHOR_START);
    pRangeComposition->ShiftStart(ec, min(sel_cursor, static_cast<int>(preedit.size())), &cch, NULL);
    pRangeComposition->Collapse(ec, TF_ANCHOR_START);
  }
  tfSelection.range = pRangeComposition;
  tfSelection.style.ase = TF_AE_NONE;
  tfSelection.style.fInterimChar = FALSE;
  return _pContext->SetSelection(ec, 1, &tfSelection);
}

BOOL CreeTSF::_ShowInlinePreedit(
    com_ptr<ITfContext> pContext,
    const std::shared_ptr<cree::Context> context) {
  com_ptr<CInlinePreeditEditSession> pEditSession;
  pEditSession.Attach(
      new CInlinePreeditEditSession(this, pContext, _pComposition, context));
  if (pEditSession != NULL) {
    HRESULT hr;
    pContext->RequestEditSession(_tfClientId, pEditSession,
                                 TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &hr);
  }
  return TRUE;
}

/* Update Composition */
class CInsertTextEditSession : public CEditSession {
 public:
  CInsertTextEditSession(com_ptr<CreeTSF> pTextService,
                         com_ptr<ITfContext> pContext,
                         com_ptr<ITfComposition> pComposition,
                         const std::wstring& text)
      : CEditSession(pTextService, pContext),
        _text(text),
        _pComposition(pComposition) {}

  /* ITfEditSession */
  STDMETHODIMP DoEditSession(TfEditCookie ec);

 private:
  std::wstring _text;
  com_ptr<ITfComposition> _pComposition;
};

STDMETHODIMP CInsertTextEditSession::DoEditSession(TfEditCookie ec) {
  com_ptr<ITfRange> pRange;
  TF_SELECTION tfSelection;
  if (_pComposition == nullptr || !_pTextService->_OwnsComposition(_pComposition))
    return E_FAIL;
  if (FAILED(_pComposition->GetRange(&pRange)))
    return E_FAIL;

  if (FAILED(pRange->SetText(ec, 0, _text.c_str(),
                             static_cast<LONG>(_text.length()))))
    return E_FAIL;

  /* update the selection to an insertion point just past the inserted text. */
  pRange->Collapse(ec, TF_ANCHOR_END);

  tfSelection.range = pRange;
  tfSelection.style.ase = TF_AE_NONE;
  tfSelection.style.fInterimChar = FALSE;

  // Text is already committed. Never retry it merely because caret placement failed.
  if (FAILED(_pContext->SetSelection(ec, 1, &tfSelection)))
    OutputDebugStringW(L"Cree IME: committed text; selection update failed\n");
  return S_OK;
}

BOOL CreeTSF::_InsertText(com_ptr<ITfContext> pContext,
                            const std::wstring& text) {
  CInsertTextEditSession* pEditSession;
  HRESULT hr;

  if ((pEditSession = new CInsertTextEditSession(this, pContext, _pComposition,
                                                 text)) != NULL) {
    pContext->RequestEditSession(_tfClientId, pEditSession,
                                 TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &hr);
    pEditSession->Release();
  }

  return TRUE;
}

// Best-effort caret positioning after EndComposition, in the same write cookie.
static void CreePlaceTemplateCaret(TfEditCookie ec, ITfContext* ctx,
                                    ITfRange* inserted, const std::wstring& text) {
  const LONG back=CreeTemplateCaretBack(text);
  if (!back || !inserted || !ctx) return;
  // Terminals may not expose a reliable editable range; never synthesize keys.
  wchar_t image[MAX_PATH]={};
  GetModuleFileNameW(NULL,image,MAX_PATH);
  const wchar_t* name=wcsrchr(image,L'\\');
  name=name?name+1:image;
  if (!_wcsicmp(name,L"WindowsTerminal.exe")||!_wcsicmp(name,L"conhost.exe")||
      !_wcsicmp(name,L"OpenConsole.exe")||!_wcsicmp(name,L"cmd.exe")||
      !_wcsicmp(name,L"powershell.exe")||!_wcsicmp(name,L"pwsh.exe")) return;
  // Do not move outside the actual committed range if a host rewrote the text.
  wchar_t actual[64]={};
  ULONG count=0;
  if (FAILED(inserted->GetText(ec,0,actual,64,&count))) return;
  std::wstring observed(actual,count);
  const LONG observedBack=CreeTemplateCaretBack(observed);
  if (!observedBack || (observed!=text &&
      !(text==L"$$\n\n$$"&&observed==L"$$\r\n\r\n$$") &&
      !(text==L"\\[\n\n\\]"&&observed==L"\\[\r\n\r\n\\]"))) return;
  com_ptr<ITfRange> caret;
  if (FAILED(inserted->Clone(&caret))||!caret) return;
  if (FAILED(caret->Collapse(ec,TF_ANCHOR_END))) return;
  LONG moved=0;
  if (FAILED(caret->ShiftStart(ec,-observedBack,&moved,NULL))||moved!=-observedBack) return;
  if (FAILED(caret->Collapse(ec,TF_ANCHOR_START))) return;
  TF_SELECTION selection{};
  selection.range=caret;
  selection.style.ase=TF_AE_NONE;
  selection.style.fInterimChar=FALSE;
  if (FAILED(ctx->SetSelection(ec,1,&selection)))
    OutputDebugStringW(L"Cree IME: host refused template caret; text retained\n");
}

// The outer write edit session already owns the context lock. Do not request
// nested asynchronous edit sessions for start/insert/end of the same response.
HRESULT CreeTSF::_ApplyEditResponse(TfEditCookie ec, com_ptr<ITfContext> ctx,
    const std::wstring& commit, const std::shared_ptr<cree::Context>& response,
    const cree::Status& status, const cree::Config& config, unsigned long epoch) {
  if (epoch != _editEpoch || !_IsCurrentEditContext(ctx)) return S_OK;
  if (_pComposition && _compositionContext != ctx) {
    OutputDebugStringW(L"Cree IME: previous composition not closed\n");
    return E_FAIL;
  }
  struct Applying { bool& flag; explicit Applying(bool& v):flag(v){flag=true;} ~Applying(){flag=false;} } applying(_applyingResponse);
  _cand->style().inline_preedit=config.inline_preedit;
  HRESULT hr = S_OK;
  _committed = FALSE;
  if (!commit.empty()) {
    cree_perf::Scope writing(cree_perf::CommitWrite);
    com_ptr<ITfRange> templateRange;
    const bool moveCaret=!status.composing && CreeTemplateCaretBack(commit)!=0;
    if (_IsComposing()) {
      auto composition = _pComposition;
      CInsertTextEditSession insert(this, ctx, composition, commit);
      hr = insert.DoEditSession(ec);
      if (SUCCEEDED(hr)) {
        _committed = TRUE;
        if (moveCaret) composition->GetRange(&templateRange);
        CEndCompositionEditSession finish(this, ctx, composition, FALSE);
        hr = finish.DoEditSession(ec);
        _cand->EndUI();
      }
    } else {
      // Direct commit without a preedit range: no dummy text or second write lock.
      com_ptr<ITfInsertAtSelection> insert;
      com_ptr<ITfRange> range;
      hr = ctx->QueryInterface(IID_ITfInsertAtSelection, (void**)&insert);
      if (SUCCEEDED(hr)) {
        hr = insert->InsertTextAtSelection(ec, 0, commit.c_str(),
                                         static_cast<LONG>(commit.size()), &range);
        if (SUCCEEDED(hr)) {
          _committed = TRUE;
          if (moveCaret && range) range->Clone(&templateRange);
          if (range && SUCCEEDED(range->Collapse(ec, TF_ANCHOR_END))) {
            TF_SELECTION selection{};
            selection.range = range;
            selection.style.ase = TF_AE_NONE;
            selection.style.fInterimChar = FALSE;
            ctx->SetSelection(ec, 1, &selection);
          }
        }
      }
    }
    if (FAILED(hr)) {
      OutputDebugStringW(L"Cree IME: commit/end edit failed\n");
      return hr; // no duplicate insertion on failure
    }
    if (_committed) {
      cree_perf::add(cree_perf::Commits);
      cree_perf::since_key(cree_perf::KeyToCommit);
    }
    if (moveCaret && templateRange) CreePlaceTemplateCaret(ec,ctx,templateRange,commit);
  }
  const bool firstExternal=status.composing && !_IsComposing() && !config.inline_preedit;
  if (status.composing && !_IsComposing()) {
    CStartCompositionEditSession start(this, ctx,
      _fCUASWorkaroundEnabled && !config.inline_preedit, config.inline_preedit);
    hr = start.DoEditSession(ec);
    if (FAILED(hr)) return hr;
    _cand->StartUI();
  } else if (!status.composing && _IsComposing()) {
    CEndCompositionEditSession finish(this, ctx, _pComposition, TRUE);
    hr = finish.DoEditSession(ec);
    _cand->EndUI();
    if (FAILED(hr)) return hr;
  }
  if (_IsComposing() && config.inline_preedit) {
    if (!_lastInlinePreeditValid || _lastInlinePreedit!=response->preedit) {
      CInlinePreeditEditSession preedit(this, ctx, _pComposition, response);
      hr = preedit.DoEditSession(ec);
      if (FAILED(hr)) {_lastInlinePreeditValid=false;return hr;}
      _lastInlinePreedit=response->preedit;
      _lastInlinePreeditValid=true;
    }
  } else {
    _lastInlinePreeditValid=false;
  }
  // Obtain the current caret before publishing candidate content.
  bool positioned=false, clipped=false;
  RECT firstFallback{};
  bool hasFirstFallback=false;
  HWND currentView=nullptr;
  if (status.composing) {
    com_ptr<ITfContextView> view;
    if (ctx->GetActiveView(&view)==S_OK && view) {
      CGetTextExtentEditSession extent(this,ctx,view,_pComposition,
                                       _cand->style().enhanced_position,true);
      extent.DoEditSession(ec);
      currentView=extent.viewWindow;
      clipped=extent.clipped && !extent.positioned;
      // Creating the external composition inserts a placeholder and can
      // synchronously expose the old text layout. Publish the first frame
      // from the post-write read, not that intermediate rectangle.
      if (firstExternal && extent.positioned && !_untouchedExternal) {
        firstFallback=extent.position;hasFirstFallback=true;
        cree_window_trace::record(cree_window_trace::FirstDeferred,
          firstFallback.left,firstFallback.top,firstFallback.right,firstFallback.bottom);
      } else if (extent.positioned && !_cand->DeferInputPosition(extent.position,currentView)) {
        _positionReads.cancel();
        if (_cand->StageInputPosition(extent.position,currentView))
          m_client.UpdateInputPosition(extent.position);
        positioned=true;
      }
    }
    if (!positioned && (clipped || !_cand->HoldInputPosition(currentView))) _cand->InvalidateInputPosition(true);
  }
  _UpdateUI(*response, status);
  if (!positioned && status.composing && _IsComposing()) {
    const bool queued=_UpdateCompositionWindow(ctx)!=FALSE;
    // If the host rejects the asynchronous read entirely, preserve the
    // existing synchronous fallback rather than losing single-letter input.
    if (!queued && firstExternal && hasFirstFallback && _IsComposing())
      _SetCompositionPosition(firstFallback,currentView);
  }
  return S_OK;
}

/* Composition State */
STDAPI CreeTSF::OnCompositionTerminated(TfEditCookie ecWrite,
                                          ITfComposition* pComposition) {
  // NOTE:
  // This will be called when an edit session ended up with an empty composition
  // string, Even if it is closed normally. Silly M$.

  // Normal EndComposition detaches the matching object before notifying TSF.
  // A late termination for a different context cannot cancel the current one.
  if (_OwnsComposition(pComposition)) {
    _FinalizeComposition(pComposition);
    if (_applyingResponse) return S_OK;
    m_client.ClearComposition();
    _cand->EndUI();
    _cand->Destroy();
    ++_editEpoch;
  }
  return S_OK;
}

void CreeTSF::_AbortComposition(bool clear) {
  _positionReads.cancel();
  _pendingResponse.reset();
  _lastInlinePreeditValid=false;
  ++_editEpoch;
  m_client.ClearComposition();
  if (_IsComposing() && _compositionContext) {
    _EndComposition(_compositionContext, clear);
  }
  _committed = TRUE;
  _cand->Destroy();
}

void CreeTSF::_FinalizeComposition(ITfComposition* expected) {
  if (_OwnsComposition(expected)) {
    _positionReads.cancel();
    _pComposition = nullptr;
    _compositionContext = nullptr;
    _untouchedExternal=false;
    _lastInlinePreeditValid=false;
  }
}

void CreeTSF::_SetComposition(com_ptr<ITfComposition> pComposition, com_ptr<ITfContext> context,
                              bool untouchedExternal) {
  _untouchedExternal=untouchedExternal;
  _positionReads.cancel();
  _pComposition = pComposition;
  _compositionContext = context;
  _lastInlinePreeditValid=false;
}

BOOL CreeTSF::_IsComposing() {
  return _pComposition != NULL;
}
