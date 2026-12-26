#include "stdafx.h"
#include "CreeTSF.h"
#include "CandidateList.h"
#include "ResponseParser.h"
#include "EditSession.h"
#include <CreePerfTrace.h>
#include <CreeNativeWindowTrace.h>

// Only pure composing snapshots may be replaced while a TSF write session
// is pending. Commit/cancel/context/style/mode boundaries are never merged.
struct CreePendingResponse {
  std::wstring commit;
  std::shared_ptr<cree::Context> response;
  cree::Status status;
  cree::Config config;
  cree::UIStyle style;
  unsigned long epoch;
  cree_window_trace::TraceClock::time_point queuedAt=cree_window_trace::TraceClock::now();
  cree_perf::Clock::time_point latest=queuedAt;
  cree_perf::Clock::time_point origin=cree_perf::origin;
  bool replaceable() const { return commit.empty() && status.composing; }
};

class CCreeResponseSession : public CEditSession {
 public:
  CCreeResponseSession(CreeTSF* service, ITfContext* context,
      std::shared_ptr<CreePendingResponse> payload)
      : CEditSession(service, context), payload_(payload) { cree_perf::enter(cree_perf::Pending); }
  ~CCreeResponseSession() override {
    if (!begun_) {
      cree_perf::add(cree_perf::Pending,-1);
      cree_perf::add(cree_perf::Abandoned);
    }
  }
  STDMETHODIMP DoEditSession(TfEditCookie ec) override {
    if (!begun_) cree_perf::add(cree_perf::Pending,-1);
    begun_=true;
    cree_perf::Origin mark(payload_->origin);
    cree_perf::elapsed(cree_perf::Latest,payload_->latest);
    CreePerfScope trace(L"tsf.apply_edit");
    cree_window_trace::duration(cree_window_trace::EditQueue,payload_->queuedAt);
    cree_window_trace::DurationScope phase(cree_window_trace::EditApply);
    _pTextService->_BeginPendingResponse(payload_);
    return _pTextService->_ApplyEditResponse(ec, _pContext, payload_->commit,
      payload_->response, payload_->status, payload_->config, payload_->epoch);
  }
 private:
  bool begun_=false;
  std::shared_ptr<CreePendingResponse> payload_;
};

void CreeTSF::_BeginPendingResponse(const std::shared_ptr<CreePendingResponse>& response) {
  if (_pendingResponse==response) _pendingResponse.reset();
}

void CreeTSF::_UpdateComposition(com_ptr<ITfContext> ctx) {
  if (!ctx || !_pThreadMgr) return;
  std::wstring commit;
  auto response = std::make_shared<cree::Context>();
  auto status = _status;
  cree::Config config;
  cree::ResponseParser parser(&commit, response.get(), &status, &config,
                                &_cand->style());
  {
    cree_perf::Scope phase(cree_perf::Parse);
    if (!m_client.GetResponseData(std::ref(parser))) return;
  }
  // Mode feedback belongs to the newest successful response. An older
  // asynchronous text lock must not repaint the previous language icon.
  _status=status;
  _UpdateLanguageBar(_status);
  if (!_pThreadMgr) return;
  if (_pEditSessionContext != ctx) {
    _positionReads.cancel();
    _pendingResponse.reset();
    ++_editEpoch;
    if (_IsComposing() && _compositionContext)
      _EndComposition(_compositionContext, TRUE);
    _pEditSessionContext = ctx;
  }
  auto next=std::make_shared<CreePendingResponse>();
  next->commit=commit;next->response=response;next->status=status;
  next->config=config;next->style=_cand->style();next->epoch=_editEpoch;
  if (_pendingResponse && _pendingResponse->replaceable() && next->replaceable() &&
      _pendingResponse->epoch==next->epoch &&
      _pendingResponse->status==next->status &&
      _pendingResponse->config.inline_preedit==next->config.inline_preedit &&
      !(_pendingResponse->style!=next->style)) {
    _pendingResponse->response=response;
    _pendingResponse->latest=next->latest;
    _pendingResponse->origin=next->origin;
    cree_perf::add(cree_perf::Merged);
    return;
  }
  // Never merge across a commit, cancellation or style transition.
  _pendingResponse.reset();
  if (next->replaceable()) _pendingResponse=next;
  com_ptr<CCreeResponseSession> session;
  session.Attach(new CCreeResponseSession(this, ctx, next));
  HRESULT result = E_FAIL;
  CreePerfScope trace(L"tsf.request_edit");
  cree_window_trace::DurationScope phase(cree_window_trace::EditRequest);
  HRESULT request = ctx->RequestEditSession(_tfClientId, session,
                        TF_ES_ASYNCDONTCARE | TF_ES_READWRITE, &result);
  _async_edit = SUCCEEDED(request) && result == TF_S_ASYNC;
  if (FAILED(request) || FAILED(result)) {
    cree_perf::add(cree_perf::Rejected);
    _BeginPendingResponse(next);
    OutputDebugStringW(L"Cree IME: edit session request failed\n");
  }
}

STDAPI CreeTSF::DoEditSession(TfEditCookie) { return E_NOTIMPL; }
