#include "stdafx.h"

#include <CreeIPCData.h>
#include <thread>
#include <shellapi.h>
#include "CreeTSF.h"
#include "CandidateList.h"
#include "LanguageBar.h"
#include "Compartment.h"
#include "ResponseParser.h"
#include <CreePerfTrace.h>
#include <CreePerfCounters.h>

static void error_message(const WCHAR* msg) {
  static DWORD next_tick = 0;
  DWORD now = GetTickCount();
  if (now > next_tick) {
    next_tick = now + 10000;  // (ms)
    MessageBox(NULL, msg, get_cree_ime_name().c_str(), MB_ICONERROR | MB_OK);
  }
}

CreeTSF::CreeTSF() {
  _cRef = 1;

  _dwThreadMgrEventSinkCookie = TF_INVALID_COOKIE;

  _dwTextEditSinkCookie = TF_INVALID_COOKIE;
  _dwTextLayoutSinkCookie = TF_INVALID_COOKIE;
  _dwThreadFocusSinkCookie = TF_INVALID_COOKIE;
  _fTestKeyDownPending = FALSE;
  _fTestKeyUpPending = FALSE;

  _fCUASWorkaroundTested = _fCUASWorkaroundEnabled = FALSE;

  DllAddRef();
}

CreeTSF::~CreeTSF() {
  DllRelease();
}

STDAPI CreeTSF::QueryInterface(REFIID riid, void** ppvObject) {
  if (ppvObject == NULL)
    return E_INVALIDARG;

  *ppvObject = NULL;

  if (IsEqualIID(riid, IID_IUnknown) ||
      IsEqualIID(riid, IID_ITfTextInputProcessor))
    *ppvObject = (ITfTextInputProcessor*)this;
  else if (IsEqualIID(riid, IID_ITfTextInputProcessorEx))
    *ppvObject = (ITfTextInputProcessorEx*)this;
  else if (IsEqualIID(riid, IID_ITfThreadMgrEventSink))
    *ppvObject = (ITfThreadMgrEventSink*)this;
  else if (IsEqualIID(riid, IID_ITfTextEditSink))
    *ppvObject = (ITfTextEditSink*)this;
  else if (IsEqualIID(riid, IID_ITfTextLayoutSink))
    *ppvObject = (ITfTextLayoutSink*)this;
  else if (IsEqualIID(riid, IID_ITfKeyEventSink))
    *ppvObject = (ITfKeyEventSink*)this;
  else if (IsEqualIID(riid, IID_ITfCompositionSink))
    *ppvObject = (ITfCompositionSink*)this;
  else if (IsEqualIID(riid, IID_ITfEditSession))
    *ppvObject = (ITfEditSession*)this;
  else if (IsEqualIID(riid, IID_ITfThreadFocusSink))
    *ppvObject = (ITfThreadFocusSink*)this;
  else if (IsEqualIID(riid, IID_ITfDisplayAttributeProvider))
    *ppvObject = (ITfDisplayAttributeProvider*)this;

  if (*ppvObject) {
    AddRef();
    return S_OK;
  }
  return E_NOINTERFACE;
}

STDAPI_(ULONG) CreeTSF::AddRef() {
  return ++_cRef;
}

STDAPI_(ULONG) CreeTSF::Release() {
  LONG cr = --_cRef;

  assert(_cRef >= 0);

  if (_cRef == 0)
    delete this;

  return cr;
}

STDAPI CreeTSF::Activate(ITfThreadMgr* pThreadMgr, TfClientId tfClientId) {
  return ActivateEx(pThreadMgr, tfClientId, 0U);
}

STDAPI CreeTSF::Deactivate() {
  CreePerfScope trace(L"tsf.deactivate",0);
  if (!_pThreadMgr || _deactivating) return S_OK;
  com_ptr<CreeTSF> keepAlive(this);
  _deactivating=true;
  _cand->CancelPreparation();
  _positionReads.cancel();
  ++_editEpoch;
  _pendingResponse.reset();
  _lastInlinePreeditValid=false;
  m_client.Disconnect();
  _nextReconnect=0;
  _nextServiceLaunch=0;
  _pComposition = nullptr;
  _compositionContext = nullptr;
  _pEditSessionContext = nullptr;
  _fTestKeyDownPending = _fTestKeyUpPending = FALSE;
  _async_edit = FALSE;

  _InitTextEditSink(com_ptr<ITfDocumentMgr>());

  _UninitThreadMgrEventSink();

  _UninitKeyEventSink();
  _UninitPreservedKey();

  _UninitLanguageBar();

  _UninitCompartment();

  _UninitThreadFocusSink();

  _cand->EndUI();
  _pThreadMgr = NULL;

  _tfClientId = TF_CLIENTID_NULL;

  _cand->DestroyAll();
  _cand->DisconnectService();
  _deactivating=false;

  return S_OK;
}

STDAPI CreeTSF::ActivateEx(ITfThreadMgr* pThreadMgr,
                             TfClientId tfClientId,
                             DWORD dwFlags) {
  CreePerfScope trace(L"tsf.activate",0);
  _nextReconnect=0;
  _nextServiceLaunch=0;
  _fTestKeyDownPending = _fTestKeyUpPending = FALSE;
  com_ptr<ITfDocumentMgr> pDocMgrFocus;
  if (!pThreadMgr) return E_INVALIDARG;
  if (_pThreadMgr || _deactivating) return E_UNEXPECTED;
  // A factory-only instance must not own an object holding it alive.
  // Host-held UI elements from a previous activation stay disconnected.
  _cand.Attach(new CCandidateList(this));
  _activateFlags = dwFlags;

  _pThreadMgr = pThreadMgr;
  _tfClientId = tfClientId;

  if (!_InitThreadMgrEventSink())
    goto ExitError;

  if ((_pThreadMgr->GetFocus(&pDocMgrFocus) == S_OK) &&
      (pDocMgrFocus != NULL)) {
    _InitTextEditSink(pDocMgrFocus);
  }

  if (!_InitKeyEventSink())
    goto ExitError;

  // if (!_InitDisplayAttributeGuidAtom())
  //	goto ExitError;
  //	some app might init failed because it not provide DisplayAttributeInfo,
  // like some opengl stuff
  _InitDisplayAttributeGuidAtom();

  if (!_InitPreservedKey())
    goto ExitError;

  if (!_InitLanguageBar())
    goto ExitError;

  if (!_IsKeyboardOpen())
    _SetKeyboardOpen(TRUE);

  if (!_InitCompartment())
    goto ExitError;
  if (!_InitThreadFocusSink())
    goto ExitError;

  _EnsureServerConnected();

  return S_OK;

ExitError:
  Deactivate();
  return E_FAIL;
}

STDMETHODIMP CreeTSF::OnSetThreadFocus() {
  CreePerfScope trace(L"tsf.thread_focus",0);
  std::wstring _ToggleImeOnOpenClose{};
  RegGetStringValue(HKEY_CURRENT_USER, L"Software\\CreeIME\\InputMethod",
                    L"ToggleImeOnOpenClose", _ToggleImeOnOpenClose);
  _isToOpenClose = (_ToggleImeOnOpenClose == L"yes");
  _fTestKeyDownPending = _fTestKeyUpPending = FALSE;
  _nextReconnect=0;
  if (_EnsureServerConnected()) _RefreshStatus();
  return S_OK;
}
STDMETHODIMP CreeTSF::OnKillThreadFocus() {
  if (_cand) _cand->CancelPreparation();
  _AbortComposition();
  return S_OK;
}
BOOL CreeTSF::_InitThreadFocusSink() {
  com_ptr<ITfSource> pSource;
  if (FAILED(_pThreadMgr->QueryInterface(&pSource)))
    return FALSE;
  if (FAILED(pSource->AdviseSink(IID_ITfThreadFocusSink,
                                 (ITfThreadFocusSink*)this,
                                 &_dwThreadFocusSinkCookie)))
    return FALSE;
  return TRUE;
}
void CreeTSF::_UninitThreadFocusSink() {
  if (!_pThreadMgr || _dwThreadFocusSinkCookie == TF_INVALID_COOKIE) return;
  com_ptr<ITfSource> pSource;
  if (SUCCEEDED(_pThreadMgr->QueryInterface(&pSource)))
    pSource->UnadviseSink(_dwThreadFocusSinkCookie);
  _dwThreadFocusSinkCookie = TF_INVALID_COOKIE;
}

STDMETHODIMP CreeTSF::OnActivated(REFCLSID clsid,
                                    REFGUID guidProfile,
                                    BOOL isActivated) {
  if (!IsEqualCLSID(clsid, c_clsidTextService)) {
    return S_OK;
  }

  if (isActivated) {
    _ShowLanguageBar(TRUE);
    if (_EnsureServerConnected()) _RefreshStatus();
  } else {
    _DeleteCandidateList();
    _ShowLanguageBar(FALSE);
  }
  return S_OK;
}

bool CreeTSF::_RefreshStatus() {
  if (!m_client.QueryStatus()) return false;
  auto status = _status;
  cree::ResponseParser parser(NULL, NULL, &status, NULL, &_cand->style());
  if (!m_client.GetResponseData(std::ref(parser))) return false;
  _status = status;
  _UpdateLanguageBar(_status);
  if (_cand && !_deactivating && !_status.disabled && !_status.composing && !_status.ascii_mode)
    _cand->SchedulePreparation();
  return true;
}
void CreeTSF::_Reconnect() {
  cree_perf::add(cree_perf::Reconnect);
  CreePerfScope trace(L"tsf.reconnect",0);
  m_client.Disconnect();
  if (!m_client.Connect(NULL)) return;
  m_client.StartSession();
  auto status = _status;
  cree::ResponseParser parser(NULL, NULL, &status, NULL, &_cand->style());
  if (m_client.GetResponseData(std::ref(parser))) {
    _status = status;
    _UpdateLanguageBar(_status);
  }
}

bool CreeTSF::_EnsureServerConnected(bool forKey) {
  cree_perf::Scope phase(cree_perf::Ensure);
  CreePerfScope trace(L"tsf.ensure");
  if (forKey ? m_client.EchoForKey() : m_client.Echo()) {_nextReconnect=0;return true;}
  const auto retryNow=GetTickCount64();
  if(retryNow<_nextReconnect) return false;
  _nextReconnect=retryNow+150;
  _Reconnect(); // COM / IPC stay on the owning TSF thread.
  if (m_client.Echo()) {_nextReconnect=0;return true;}
  const auto now = GetTickCount64();
  if (now >= _nextServiceLaunch) {
    _nextServiceLaunch = now + 2000;
    HANDLE mutex = CreateMutexW(NULL, TRUE, L"CreeIMEDeployerExclusiveMutex");
    const DWORD error = GetLastError();
    if (mutex && error != ERROR_ALREADY_EXISTS) {
      const auto dir = _GetRootDir();
      if (!dir.empty())
        ShellExecuteW(NULL, L"open", (dir + L"\\CreeIMEServer.exe").c_str(),
                      L"/ensure", dir.c_str(), SW_HIDE);
      ReleaseMutex(mutex);
    }
    if (mutex) CloseHandle(mutex);
  }
  // No detached callback or sleep in a host application. The next event
  // reconnects once the independent service is available; keys pass through.
  return false;
}
