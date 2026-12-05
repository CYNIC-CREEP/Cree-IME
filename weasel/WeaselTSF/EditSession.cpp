#include "stdafx.h"
#include "WeaselTSF.h"
#include "CandidateList.h"
#include "ResponseParser.h"
#include "EditSession.h"
#include <CreePerfTrace.h>

// Snapshot the pipe response before any later key, focus or position command
// can reuse the buffer. The queued TSF session owns both its data and context.
class CCreeResponseSession : public CEditSession {
 public:
  CCreeResponseSession(WeaselTSF* service, ITfContext* context,
      const std::wstring& commit, std::shared_ptr<weasel::Context> response,
      weasel::Status status, weasel::Config config, unsigned long epoch)
      : CEditSession(service, context), commit_(commit), response_(response),
        status_(status), config_(config), epoch_(epoch) {}
  STDMETHODIMP DoEditSession(TfEditCookie ec) override {
    CreePerfScope trace(L"tsf.apply_edit");
    return _pTextService->_ApplyEditResponse(ec, _pContext, commit_, response_,
                                            status_, config_, epoch_);
  }
 private:
  std::wstring commit_;
  std::shared_ptr<weasel::Context> response_;
  weasel::Status status_;
  weasel::Config config_;
  unsigned long epoch_;
};

void WeaselTSF::_UpdateComposition(com_ptr<ITfContext> ctx) {
  if (!ctx || !_pThreadMgr) return;
  std::wstring commit;
  auto response = std::make_shared<weasel::Context>();
  auto status = _status;
  weasel::Config config;
  weasel::ResponseParser parser(&commit, response.get(), &status, &config,
                                &_cand->style());
  if (!m_client.GetResponseData(std::ref(parser))) return;
  if (_pEditSessionContext != ctx) {
    ++_editEpoch;
    if (_IsComposing() && _compositionContext)
      _EndComposition(_compositionContext, TRUE);
    _pEditSessionContext = ctx;
  }
  com_ptr<CCreeResponseSession> session;
  session.Attach(new CCreeResponseSession(this, ctx, commit, response, status,
                                          config, _editEpoch));
  HRESULT result = E_FAIL;
  CreePerfScope trace(L"tsf.request_edit");
  HRESULT request = ctx->RequestEditSession(_tfClientId, session,
                        TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
  _async_edit = SUCCEEDED(request) && result == TF_S_ASYNC;
  if (FAILED(request) || FAILED(result))
    OutputDebugStringW(L"Cree IME: edit session request failed\n");
}

// Retained for the existing ITfEditSession interface; response sessions now
// carry their own immutable payload and never dispatch through this object.
STDAPI WeaselTSF::DoEditSession(TfEditCookie) { return E_NOTIMPL; }
