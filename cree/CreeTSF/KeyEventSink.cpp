#include "stdafx.h"
#include "CreeIPC.h"
#include "CreeTSF.h"
#include <KeyEvent.h>
#include "CandidateList.h"
#include <CreePerfTrace.h>
#include <CreeNativeWindowTrace.h>

void CreeTSF::_ProcessKeyEvent(WPARAM wParam, LPARAM lParam, BOOL* pfEaten) {
  CreePerfScope trace(L"tsf.process_key");
  cree_window_trace::record(cree_window_trace::TsfKeyPath);
  *pfEaten = FALSE;
  // when _IsKeyboardDisabled don't eat the key,
  // when keyboard closable and keyboard closed, don't eat the key
  if ((_isToOpenClose && !_IsKeyboardOpen()) || _IsKeyboardDisabled()) {
    *pfEaten = FALSE;
    return;
  }

  cree::KeyEvent ke;
  GetKeyboardState(_lpbKeyState);
  if (!ConvertKeyEvent(static_cast<UINT>(wParam), lParam, _lpbKeyState, ke)) {
    /* Unknown key event */
    *pfEaten = FALSE;
  } else {
    // Unknown keys do not need a blocking Echo or reconnection.
    if (!_EnsureServerConnected(true)) return;
    // cheet key code when vertical auto reverse happened, swap up and down
    if (_cand->GetIsReposition()) {
      if (ke.keycode == ibus::Up)
        ke.keycode = ibus::Down;
      else if (ke.keycode == ibus::Down)
        ke.keycode = ibus::Up;
    }
    if (!_keyCountToSimulate)
      *pfEaten = (BOOL)m_client.ProcessKeyEvent(ke);

    if (ke.keycode == ibus::Caps_Lock) {
      if (_prevKeyEvent.keycode == ibus::Caps_Lock && _prevfEaten == TRUE &&
          (ke.mask & ibus::RELEASE_MASK) && (!_keyCountToSimulate)) {
        if ((GetKeyState(VK_CAPITAL) & 0x01)) {
          if (_committed || (!*pfEaten && _status.composing)) {
            _keyCountToSimulate = 2;
            INPUT inputs[2];
            inputs[0].type = INPUT_KEYBOARD;
            inputs[0].ki = {VK_CAPITAL, 0, 0, 0, 0};
            inputs[1].type = INPUT_KEYBOARD;
            inputs[1].ki = {VK_CAPITAL, 0, KEYEVENTF_KEYUP, 0, 0};
            ::SendInput(sizeof(inputs) / sizeof(INPUT), inputs, sizeof(INPUT));
          }
        }
        *pfEaten = TRUE;
      }
      if (_keyCountToSimulate)
        _keyCountToSimulate--;
    }

    _prevfEaten = *pfEaten;
    _prevKeyEvent = ke;
  }
}

STDAPI CreeTSF::OnSetFocus(BOOL fForeground) {
  _fTestKeyDownPending = _fTestKeyUpPending = FALSE;
  _prevKeyEvent = cree::KeyEvent{};
  _prevfEaten = FALSE;
  _keyCountToSimulate = 0;
  if (fForeground) {
    if (_EnsureServerConnected()) {
      m_client.FocusIn();
      _RefreshStatus();
    }
  } else {
    if (_cand) _cand->CancelPreparation();
    _AbortComposition();
    m_client.FocusOut();
  }

  return S_OK;
}

/* Some apps sends strange OnTestKeyDown/OnKeyDown combinations:
 *  Some sends OnKeyDown() only. (QQ2012)
 *  Some sends multiple OnTestKeyDown() for a single key event. (MS WORD 2010
 * x64)
 *
 * We assume every key event will eventually cause a OnKeyDown() call.
 * We use _fTestKeyDownPending to omit multiple OnTestKeyDown() calls,
 *  and for OnKeyDown() to check if the key has already been sent to the server.
 */

STDAPI CreeTSF::OnTestKeyDown(ITfContext* pContext,
                                WPARAM wParam,
                                LPARAM lParam,
                                BOOL* pfEaten) {
  _fTestKeyUpPending = FALSE;
  if (_fTestKeyDownPending && _pendingDown.matches(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam))) {
    *pfEaten = TRUE;
    return S_OK;
  }
  _fTestKeyDownPending=FALSE;
  cree_perf::Origin mark;
  cree_perf::Scope path(cree_perf::TsfKey);
  cree_perf::add(cree_perf::Callback);
  _ProcessKeyEvent(wParam, lParam, pfEaten);
  _UpdateComposition(pContext);
  if (*pfEaten) {
    _fTestKeyDownPending = TRUE;
    _pendingDown.remember(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam));
  }
  return S_OK;
}

STDAPI CreeTSF::OnKeyDown(ITfContext* pContext,
                            WPARAM wParam,
                            LPARAM lParam,
                            BOOL* pfEaten) {
  _fTestKeyUpPending = FALSE;
  if (_fTestKeyDownPending && _pendingDown.matches(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam))) {
    _fTestKeyDownPending = FALSE;
    *pfEaten = TRUE;
  } else {
    _fTestKeyDownPending=FALSE;
    cree_perf::Origin mark;
    cree_perf::Scope path(cree_perf::TsfKey);
    cree_perf::add(cree_perf::Callback);
    _ProcessKeyEvent(wParam, lParam, pfEaten);
    _UpdateComposition(pContext);
  }
  return S_OK;
}

STDAPI CreeTSF::OnTestKeyUp(ITfContext* pContext,
                              WPARAM wParam,
                              LPARAM lParam,
                              BOOL* pfEaten) {
  _fTestKeyDownPending = FALSE;
  if (_fTestKeyUpPending && _pendingUp.matches(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam))) {
    *pfEaten = TRUE;
    return S_OK;
  }
  _fTestKeyUpPending=FALSE;
  cree_perf::Origin mark;
  cree_perf::Scope path(cree_perf::TsfKey);
  cree_perf::add(cree_perf::Callback);
  _ProcessKeyEvent(wParam, lParam, pfEaten);
  _UpdateComposition(pContext);
  if (*pfEaten) {
    _fTestKeyUpPending = TRUE;
    _pendingUp.remember(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam));
  }
  return S_OK;
}

STDAPI CreeTSF::OnKeyUp(ITfContext* pContext,
                          WPARAM wParam,
                          LPARAM lParam,
                          BOOL* pfEaten) {
  _fTestKeyDownPending = FALSE;
  if (_fTestKeyUpPending && _pendingUp.matches(wParam,reinterpret_cast<std::uintptr_t>(pContext),static_cast<std::uint32_t>(lParam))) {
    _fTestKeyUpPending = FALSE;
    *pfEaten = TRUE;
  } else {
    _fTestKeyUpPending=FALSE;
    cree_perf::Origin mark;
    cree_perf::Scope path(cree_perf::TsfKey);
    cree_perf::add(cree_perf::Callback);
    _ProcessKeyEvent(wParam, lParam, pfEaten);
    // Consume every received response, even if an older write is queued.
    _UpdateComposition(pContext);
  }
  return S_OK;
}

STDAPI CreeTSF::OnPreservedKey(ITfContext* pContext,
                                 REFGUID rguid,
                                 BOOL* pfEaten) {
  *pfEaten = FALSE;
  return S_OK;
}

BOOL CreeTSF::_InitKeyEventSink() {
  com_ptr<ITfKeystrokeMgr> pKeystrokeMgr;
  HRESULT hr;

  if (_pThreadMgr->QueryInterface(&pKeystrokeMgr) != S_OK)
    return FALSE;

  hr = pKeystrokeMgr->AdviseKeyEventSink(_tfClientId, (ITfKeyEventSink*)this,
                                         TRUE);

  return (hr == S_OK);
}

void CreeTSF::_UninitKeyEventSink() {
  com_ptr<ITfKeystrokeMgr> pKeystrokeMgr;

  if (_pThreadMgr->QueryInterface(&pKeystrokeMgr) != S_OK)
    return;

  pKeystrokeMgr->UnadviseKeyEventSink(_tfClientId);
}

BOOL CreeTSF::_InitPreservedKey() {
  return TRUE;
#if 0
	com_ptr<ITfKeystrokeMgr> pKeystrokeMgr;
	if (_pThreadMgr->QueryInterface(pKeystrokeMgr.GetAddressOf()) != S_OK)
	{
		return FALSE;
	}
	TF_PRESERVEDKEY preservedKeyImeMode;

	/* Define SHIFT ONLY for now */
	preservedKeyImeMode.uVKey = VK_SHIFT;
	preservedKeyImeMode.uModifiers = TF_MOD_ON_KEYUP;

	auto hr = pKeystrokeMgr->PreserveKey(
		_tfClientId,
		GUID_IME_MODE_PRESERVED_KEY,
		&preservedKeyImeMode, L"", 0);
	
	return SUCCEEDED(hr);
#endif
}

void CreeTSF::_UninitPreservedKey() {}
