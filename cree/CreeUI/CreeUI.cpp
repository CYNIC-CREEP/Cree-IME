#include "stdafx.h"
#include <CreeUI.h>
#include "CreePanel.h"
#include "CreeDpiScope.h"

using namespace cree;

class cree::UIImpl {
 public:
  CreePanel panel;

  UIImpl(cree::UI& ui, HWND focus) : panel(ui,focus), shown(false) {}
  ~UIImpl() {}
  void Refresh() {
    if (!panel.IsWindow())
      return;
    // Refreshing a transient tip does not cancel its scheduled hide.
    panel.Refresh();
  }
  void Show();
  void Hide();
  void ShowWithTimeout(size_t millisec);
  bool IsShown() const { return panel.IsWindow() && panel.IsWindowVisible(); }

  static VOID CALLBACK OnTimer(_In_ HWND hwnd,
                               _In_ UINT uMsg,
                               _In_ UINT_PTR idEvent,
                               _In_ DWORD dwTime);
  static const int AUTOHIDE_TIMER = 20121220;
  bool timer=false;
  ULONGLONG deadline=0;
  void CancelTimer() {
    if (!timer && !deadline) return;
    if (panel.IsWindow()) {
      KillTimer(panel.m_hWnd,AUTOHIDE_TIMER);
      RemovePropW(panel.m_hWnd,L"CreeIME.UI.AutoHide");
    }
    timer=false;deadline=0;
  }
  bool shown;
  bool showRequested=false;
};

void UIImpl::Show() {
  CreeDpiScope dpiScope;
  showRequested=true;
  CancelTimer();
  if (!panel.IsWindow())
    return;
  if (!panel.CanShowFrame()) { if (panel.IsWindowVisible()) panel.ShowWindow(SW_HIDE); shown=false; return; }
  if (!panel.IsWindowVisible()) panel.ShowWindow(SW_SHOWNA);
  shown = panel.IsWindowVisible()!=FALSE;
}

void UIImpl::Hide() {
  showRequested=false;
  CancelTimer();
  if (!panel.IsWindow())
    return;
  if (panel.IsWindowVisible()) panel.ShowWindow(SW_HIDE);
  shown = false;
}

void UIImpl::ShowWithTimeout(size_t millisec) {
  CreeDpiScope dpiScope;
  if (!panel.IsWindow())
    return;
  showRequested=false;
  DLOG(INFO) << "ShowWithTimeout: " << millisec;
  if (!panel.CanShowFrame()) { if (panel.IsWindowVisible()) panel.ShowWindow(SW_HIDE); shown=false; return; }
  if (!panel.IsWindowVisible()) panel.ShowWindow(SW_SHOWNA);
  shown = panel.IsWindowVisible()!=FALSE;
  CancelTimer();
  deadline=GetTickCount64()+millisec;
  if (!SetPropW(panel.m_hWnd,L"CreeIME.UI.AutoHide",reinterpret_cast<HANDLE>(this)) ||
      !SetTimer(panel.m_hWnd,AUTOHIDE_TIMER,static_cast<UINT>(millisec),&UIImpl::OnTimer)) {
    Hide();return;
  }
  timer=true;
}
VOID CALLBACK UIImpl::OnTimer(_In_ HWND hwnd,
                              _In_ UINT uMsg,
                              _In_ UINT_PTR idEvent,
                              _In_ DWORD dwTime) {
  DLOG(INFO) << "OnTimer:";
  auto* self=reinterpret_cast<UIImpl*>(GetPropW(hwnd,L"CreeIME.UI.AutoHide"));
  if (!self || !self->timer || self->panel.m_hWnd!=hwnd) {KillTimer(hwnd,idEvent);return;}
  if (GetTickCount64()<self->deadline) return;
  self->Hide();
}

// Only the owning thread may prepare or use a panel. No candidate HWND,
// layout of user text, or presentation occurs during idle preparation.
void UI::PrepareText(HWND focus) {
  if (pimpl_ || !focus) return;
  CreeDpiScope dpiScope;
  auto prepared=std::make_unique<UIImpl>(*this,focus);
  prepared->panel.PrimeText();
  if (!pimpl_) pimpl_=prepared.release();
}

bool UI::Create(HWND parent) {
  CreeDpiScope dpiScope;
  if (pimpl_) {
    if (pimpl_->panel.IsWindow()) return true;
    pimpl_->panel.Create(
        parent, 0, 0, WS_POPUP,
        WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT,
        0U, 0);
    return true;
  }

  pimpl_ = new UIImpl(*this,parent);
  if (!pimpl_)
    return false;

  pimpl_->panel.Create(
      parent, 0, 0, WS_POPUP,
      WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT,
      0U, 0);
  return true;
}

void UI::Destroy(bool full) {
  if (pimpl_) {
    // destroy panel
    if (pimpl_->panel.IsWindow()) {
      pimpl_->Hide();
      pimpl_->panel.ResetAnchor();
      pimpl_->panel.DestroyWindow();
    }
    if (full) {
      delete pimpl_;
      pimpl_ = 0;
      pDWR.reset();
    }
  }
}

bool UI::GetIsReposition() {
  if (pimpl_)
    return pimpl_->panel.GetIsReposition();
  else
    return false;
}

void UI::Show() {
  if (pimpl_) {
    pimpl_->Show();
  }
}

void UI::Hide() {
  if (pimpl_) {
    pimpl_->Hide();
  }
}

void UI::ShowWithTimeout(size_t millisec) {
  if (pimpl_) {
    pimpl_->ShowWithTimeout(millisec);
  }
}

bool UI::IsCountingDown() const {
  return pimpl_ && pimpl_->timer != 0;
}

bool UI::IsShown() const {
  return pimpl_ && pimpl_->IsShown();
}

void UI::Refresh() {
  if (pimpl_) {
    pimpl_->Refresh();
  }
}

void UI::InvalidateInputPosition() {
  if (pimpl_ && pimpl_->panel.IsWindow()) {
    pimpl_->Hide();
    pimpl_->panel.ResetAnchor();
  }
}
void UI::StageInputPosition(RECT const& rc) {
  if (pimpl_ && pimpl_->panel.IsWindow()) pimpl_->panel.StagePosition(rc);
}
void UI::UpdateInputPosition(RECT const& rc) {
  if (pimpl_ && pimpl_->panel.IsWindow()) {
    pimpl_->panel.MoveTo(rc);
    // A composing Show may have arrived before the first valid caret/frame.
    if (pimpl_->showRequested && pimpl_->panel.CanShowFrame()) pimpl_->Show();
  }
}

void UI::Update(const Context& ctx, const Status& status) {
  if (ctx_ == ctx && status_ == status && !(style_ != ostyle_)) {
    if (pimpl_ && !pimpl_->panel.CanShowFrame()) Refresh();
    return;
  }
  ctx_ = ctx;
  status_ = status;
  if (style_.candidate_abbreviate_length > 0) {
    for (auto& c : ctx_.cinfo.candies) {
      if (c.str.length() > (size_t)style_.candidate_abbreviate_length) {
        c.str =
            c.str.substr(0, (size_t)style_.candidate_abbreviate_length - 1) +
            L"..." + c.str.substr(c.str.length() - 1);
      }
    }
  }
  Refresh();
}
