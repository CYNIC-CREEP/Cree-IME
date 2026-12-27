#include "stdafx.h"
#include <CreeNativeWindowTrace.h>
#include "CreePanel.h"
#include <CreeInputPolicy.h>
#include <CreePanelHighlight.h>
#include "CreeDpiScope.h"

#include <utility>
#include <ShellScalingApi.h>
#include <VersionHelpers.hpp>
#include <CreeIPCData.h>

#include "VerticalLayout.h"
#include "HorizontalLayout.h"
#include "FullScreenLayout.h"
#include "VHorizontalLayout.h"

// for IDI_ZH, IDI_EN
#include <resource.h>
#define COLORTRANSPARENT(color) ((color & 0xff000000) == 0)
#define COLORNOTTRANSPARENT(color) ((color & 0xff000000) != 0)
#define TRANS_COLOR 0x00000000
#define GDPCOLOR_FROM_COLORREF(color)                                \
  Gdiplus::Color::MakeARGB(((color >> 24) & 0xff), GetRValue(color), \
                           GetGValue(color), GetBValue(color))
#define HALF_ALPHA_COLOR(color) \
  ((((color & 0xff000000) >> 25) & 0xff) << 24) | (color & 0x00ffffff)

#pragma comment(lib, "Shcore.lib")

template <class t0, class t1, class t2>
inline void LoadIconNecessary(t0& a, t1& b, t2& c, int d) {
  if (a == b)
    return;
  a = b;
  if (b.empty())
    c.LoadIconW(d, STATUS_ICON_SIZE, STATUS_ICON_SIZE, LR_DEFAULTCOLOR);
  else
    c = (HICON)LoadImage(NULL, b.c_str(), IMAGE_ICON, STATUS_ICON_SIZE,
                         STATUS_ICON_SIZE, LR_LOADFROMFILE);
}

static inline void ReconfigRoundInfo(IsToRoundStruct& rd,
                                     const int& i,
                                     const int& m_candidateCount) {
  if (i == 0 && m_candidateCount > 1) {
    std::swap(rd.IsTopLeftNeedToRound, rd.IsBottomLeftNeedToRound);
    std::swap(rd.IsTopRightNeedToRound, rd.IsBottomRightNeedToRound);
  }
  if (i == m_candidateCount - 1) {
    std::swap(rd.IsTopLeftNeedToRound, rd.IsBottomLeftNeedToRound);
    std::swap(rd.IsTopRightNeedToRound, rd.IsBottomRightNeedToRound);
  }
}

CreePanel::CreePanel(cree::UI& ui, HWND focus)
    : m_layout(NULL),
      m_ctx(ui.ctx()),
      m_octx(ui.octx()),
      m_status(ui.status()),
      m_style(ui.style()),
      m_ostyle(ui.ostyle()),
      m_candidateCount(0),
      m_current_zhung_icon(),
      m_inputPos(0,0,0,0),
      m_sticky(false),
      dpi(96),
      hide_candidates(false),
      pDWR(ui.pdwr()),
      _UICallback(ui.uiCallback()),
      m_candidateMenu(ui.candidateMenu),
      _m_gdiplusToken(0) {
  m_iconDisabled.LoadIconW(IDI_RELOAD, STATUS_ICON_SIZE, STATUS_ICON_SIZE,
                           LR_DEFAULTCOLOR);
  m_iconEnabled.LoadIconW(IDI_ZH, STATUS_ICON_SIZE, STATUS_ICON_SIZE,
                          LR_DEFAULTCOLOR);
  m_iconAlpha.LoadIconW(IDI_EN, STATUS_ICON_SIZE, STATUS_ICON_SIZE,
                        LR_DEFAULTCOLOR);
  m_iconFull.LoadIconW(IDI_FULL_SHAPE, STATUS_ICON_SIZE, STATUS_ICON_SIZE,
                       LR_DEFAULTCOLOR);
  m_iconHalf.LoadIconW(IDI_HALF_SHAPE, STATUS_ICON_SIZE, STATUS_ICON_SIZE,
                       LR_DEFAULTCOLOR);
  // for gdi+ drawings, initialization
  GdiplusStartup(&_m_gdiplusToken, &_m_gdiplusStartupInput, NULL);

  // Initial text resources only. StagePosition always validates actual
  // caret monitor and DPI before the first visible bitmap.
  HMONITOR hMonitor = focus ? MonitorFromWindow(focus, MONITOR_DEFAULTTONEAREST)
                            : MonitorFromRect(m_inputPos, MONITOR_DEFAULTTONEAREST);
  UINT dpiX = 96, dpiY = 96;
  if (hMonitor) {
    GetDpiForMonitor(hMonitor, MDT_EFFECTIVE_DPI, &dpiX, &dpiY);
    m_hMonitor = hMonitor;
    m_anchorMonitor = hMonitor;
  }
  dpi = dpiX;
  _InitFontRes();
  m_ostyle = m_style;
}

void CreePanel::PrimeText() {
  if (!pDWR || !pDWR->pDWFactory || !pDWR->pTextFormat) return;
  // Resolve fallback fonts using a constant glyph pair. Never render a
  // dummy frame or include user input in the preparation.
  if (SUCCEEDED(pDWR->CreateTextLayout(L"\u4e2dA",2,pDWR->pTextFormat.Get(),256,128))) {
    DWRITE_TEXT_METRICS metrics{};
    pDWR->GetLayoutMetrics(&metrics);
    pDWR->ResetLayout();
  }
}

CreePanel::~CreePanel() {
  ReleasePaintSurface();
  Gdiplus::GdiplusShutdown(_m_gdiplusToken);
  delete m_layout;
  m_layout = NULL;
  // pDWR.reset();
}

void CreePanel::_CreateLayout() {
  if (m_layout != NULL)
    delete m_layout;

  Layout* layout = NULL;
  if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT) {
    layout = new VHorizontalLayout(m_style, m_ctx, m_status, pDWR);
  } else {
    if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL ||
        m_style.layout_type == UIStyle::LAYOUT_VERTICAL_FULLSCREEN) {
      layout = new VerticalLayout(m_style, m_ctx, m_status, pDWR);
    } else if (m_style.layout_type == UIStyle::LAYOUT_HORIZONTAL ||
               m_style.layout_type == UIStyle::LAYOUT_HORIZONTAL_FULLSCREEN) {
      layout = new HorizontalLayout(m_style, m_ctx, m_status, pDWR);
    }

    if (IS_FULLSCREENLAYOUT(m_style)) {
      layout = new FullScreenLayout(m_style, m_ctx, m_status, m_inputPos,
                                    layout, pDWR);
    }
  }
  m_layout = layout;
}

// 更新界面
void CreePanel::Refresh() {
  cree_window_trace::DurationScope phase(cree_window_trace::PanelRefresh);
  CreeDpiScope dpiScope;
  if (m_refreshing || m_painting) return;
  if (m_status.composing && !m_hasAnchor) { if (IsWindowVisible()) ShowWindow(SW_HIDE); m_frameDirty=true; return; }
  struct RefreshGuard { bool& value; explicit RefreshGuard(bool& v):value(v){value=true;} ~RefreshGuard(){value=false;} } guard(m_refreshing);
  bool should_show_icon =
      (m_status.ascii_mode || !m_status.composing || !m_ctx.aux.empty());
  m_candidateCount = (BYTE)m_ctx.cinfo.candies.size();
  // check if to hide candidates window
  // show tips status, two kind of situation: 1) only aux strings, don't care
  // icon status; 2)only icon(ascii mode switching)
  bool show_tips =
      (!m_ctx.aux.empty() && m_ctx.cinfo.empty() && m_ctx.preedit.empty()) ||
      (m_ctx.empty() && should_show_icon);
  // show schema menu status: schema_id == L".default"
  bool show_schema_menu = m_status.schema_id == L".default";
  bool margin_negative =
      (DPI_SCALE(m_style.margin_x) < 0 || DPI_SCALE(m_style.margin_y) < 0);
  // when to hide_cadidates?
  // 1. margin_negative, and not in show tips mode( ascii switching / half-full
  // switching / simp-trad switching / error tips), and not in schema menu
  // 2. inline preedit without candidates
  bool inline_no_candidates =
      (m_style.inline_preedit && m_candidateCount == 0) && !show_tips;
  hide_candidates = inline_no_candidates ||
                    (margin_negative && !show_tips && !show_schema_menu);

  if (hide_candidates) { if (IsWindowVisible()) ShowWindow(SW_HIDE); m_frameDirty=true; return; }
  // only RedrawWindow if no need to hide candidates window, or
  // inline_no_candidates
  if (!hide_candidates || inline_no_candidates) {
    const bool style_changed=m_ostyle!=m_style;
    const UINT previous_dpi=dpi;
    if (style_changed) m_popupPlacement.reset();
    _InitFontRes();
    if (dpi!=previous_dpi) m_popupPlacement.reset();
    if (!m_dpiReady || !pDWR || !pDWR->pRenderTarget) { m_frameDirty=true; return; }
    _CreateLayout();

    CDCHandle dc = GetDC();
    {
      cree_perf::Scope timing(cree_perf::Layout);
      m_layout->DoLayout(dc, pDWR);
    }
    ReleaseDC(dc);
    _RepositionWindow();
    if (!PrepareHiddenMonitor()) { m_frameDirty=true; return; }
    if (m_frameDirty || m_ctx != m_octx || style_changed || dpi!=previous_dpi ||
        !m_hasDrawStatus || !(m_lastDrawStatus==m_status)) {
      RedrawWindow();
      if (!m_frameDirty) {
        m_octx = m_ctx;
        m_lastDrawStatus=m_status;
        m_hasDrawStatus=true;
      }
    }
  }
}

// Move only a HIDDEN window to the target monitor before publishing any bitmap.
// This lets the OS finish its DPI transition without scaling visible old pixels.
bool CreePanel::PrepareHiddenMonitor() {
  if (!m_hasFramePosition || !m_anchorMonitor || !IsWindow()) return m_hasFramePosition;
  if (MonitorFromWindow(m_hWnd,MONITOR_DEFAULTTONULL)==m_anchorMonitor) return true;
  if (IsWindowVisible()) ShowWindow(SW_HIDE);
  m_hasDrawableFrame=false; m_frameDirty=true;
  MONITORINFO mi{};mi.cbSize=sizeof(mi);
  if (!GetMonitorInfo(m_anchorMonitor,&mi)) return false;
  // A 1x1 hidden placeholder cannot overlap the preceding display.
  if (!::SetWindowPos(m_hWnd,nullptr,mi.rcMonitor.left+1,mi.rcMonitor.top+1,1,1,
      SWP_NOACTIVATE|SWP_NOZORDER|SWP_NOOWNERZORDER)) return false;
  return MonitorFromWindow(m_hWnd,MONITOR_DEFAULTTONULL)==m_anchorMonitor;
}
void CreePanel::_InitFontRes(bool forced) {
  // Re-resolve from the original caret/mouse anchor after a display topology change.
  if (m_hasAnchor) m_anchorMonitor=MonitorFromRect(&m_anchorRect,MONITOR_DEFAULTTONEAREST);
  HMONITOR hMonitor = m_anchorMonitor ? m_anchorMonitor : MonitorFromRect(m_inputPos, MONITOR_DEFAULTTONEAREST);
  UINT queriedX=0, queriedY=0;
  bool queried=false;
  // Cache only a verified target-monitor DPI. Invalidate on display/DPI messages.
  if (hMonitor && hMonitor==m_dpiMonitor && m_dpiReady) { queriedX=dpi; queried=true; }
  else if (hMonitor) {
    queriedX=CreeMonitorDpi(hMonitor,nullptr);
    queried=queriedX!=0;
    if (!queried) queried=SUCCEEDED(GetDpiForMonitor(hMonitor, MDT_EFFECTIVE_DPI, &queriedX, &queriedY)) && queriedX!=0;
  }
  m_dpiReady=queried;
  if (queried) m_dpiMonitor=hMonitor;
  const UINT dpiX=CreeStableDpi(dpi,queriedX,queried);
  // prepare d2d1 resources
  // if style changed, or dpi changed, or pDWR NULL, re-initialize directwrite
  // resources
  if (forced || (pDWR == NULL) || (m_ostyle != m_style) || (dpiX != dpi)) {
    pDWR.reset();
    pDWR = std::make_shared<DirectWriteResources>(m_style, dpiX);
    if (!pDWR->pRenderTarget) { pDWR.reset(); m_dpiReady=false; return; }
    pDWR->pRenderTarget->SetTextAntialiasMode(
        (D2D1_TEXT_ANTIALIAS_MODE)m_style.antialias_mode);
  }
  m_ostyle = m_style;
  dpi = dpiX;
  dpiScaleLayout = (float)dpi / 96.0f;
}

static HBITMAP CopyDCToBitmap(HDC hDC, LPRECT lpRect) {
  if (!hDC || !lpRect || IsRectEmpty(lpRect))
    return NULL;
  HDC hMemDC;
  HBITMAP hBitmap, hOldBitmap;
  int nX, nY, nX2, nY2;
  int nWidth, nHeight;

  nX = lpRect->left;
  nY = lpRect->top;
  nX2 = lpRect->right;
  nY2 = lpRect->bottom;
  nWidth = nX2 - nX;
  nHeight = nY2 - nY;

  hMemDC = CreateCompatibleDC(hDC);
  hBitmap = CreateCompatibleBitmap(hDC, nWidth, nHeight);
  hOldBitmap = (HBITMAP)SelectObject(hMemDC, hBitmap);
  StretchBlt(hMemDC, 0, 0, nWidth, nHeight, hDC, nX, nY, nWidth, nHeight,
             SRCCOPY);
  hBitmap = (HBITMAP)SelectObject(hMemDC, hOldBitmap);

  DeleteDC(hMemDC);
  DeleteObject(hOldBitmap);
  return hBitmap;
}

void CreePanel::_CaptureRect(CRect& rect) {
  HDC ScreenDC = ::GetDC(NULL);
  CRect rc;
  GetWindowRect(&rc);
  POINT WindowPosAtScreen = {rc.left, rc.top};
  rect.OffsetRect(WindowPosAtScreen);
  // capture input window
  if (OpenClipboard()) {
    HBITMAP bmp = CopyDCToBitmap(ScreenDC, LPRECT(rect));
    EmptyClipboard();
    SetClipboardData(CF_BITMAP, bmp);
    CloseClipboard();
    DeleteObject(bmp);
  }
  ReleaseDC(ScreenDC);
}

LRESULT CreePanel::OnMouseActivate(UINT uMsg,
                                     WPARAM wParam,
                                     LPARAM lParam,
                                     BOOL& bHandled) {
  bHandled = true;
  return MA_NOACTIVATE;
}

LRESULT CreePanel::OnMouseWheel(UINT uMsg,
                                  WPARAM wParam,
                                  LPARAM lParam,
                                  BOOL& bHandled) {
  int delta = GET_WHEEL_DELTA_WPARAM(wParam);
  if (_UICallback && delta != 0) {
    bool nextpage = delta < 0;
    _UICallback(NULL, NULL, NULL, &nextpage);
  }
  bHandled = true;
  return 0;
}

LRESULT CreePanel::OnCandidateMenu(UINT,WPARAM,LPARAM lp,BOOL& handled) {
  handled=TRUE;
  if (!m_layout || !m_candidateMenu || hide_candidates || !m_status.composing) return 0;
  POINT pt{GET_X_LPARAM(lp),GET_Y_LPARAM(lp)};
  for (size_t i=0;i<m_candidateCount && i<MAX_CANDIDATES_COUNT && i<m_ctx.cinfo.candies.size();++i) {
    CRect rect=m_layout->GetCandidateRect(static_cast<int>(i));
    if (m_istorepos) rect.OffsetRect(0,m_offsetys[i]);
    rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),DPI_SCALE(m_style.hilite_padding_y));
    if (!rect.PtInRect(pt)) continue;
    if (!::ClientToScreen(m_hWnd,&pt)) return 0;
    auto callback=m_candidateMenu;
    callback(m_hWnd,i,pt);
    return 0;
  }
  return 0;
}

LRESULT CreePanel::OnLeftClickedUp(UINT uMsg,
                                     WPARAM wParam,
                                     LPARAM lParam,
                                     BOOL& bHandled) {
  if (!m_layout || hide_candidates) {
    bHandled = true;
    return 0;
  }
  CPoint point;
  point.x = GET_X_LPARAM(lParam);
  point.y = GET_Y_LPARAM(lParam);

  ::KillTimer(m_hWnd, AUTOREV_TIMER);
  bar_scale_ = 1.0;
  {
    // select by click
    CRect rect = m_layout->GetCandidateRect((int)m_ctx.cinfo.highlighted);
    if (m_istorepos)
      rect.OffsetRect(0, m_offsetys[m_ctx.cinfo.highlighted]);
    rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                     DPI_SCALE(m_style.hilite_padding_y));
    if (rect.PtInRect(point)) {
      size_t i = m_ctx.cinfo.highlighted;
      if (_UICallback) {
        m_mouse_entry = false;
        _UICallback(&i, NULL, NULL, NULL);
        if (!m_status.composing)
          DestroyWindow();
      }
    } else {
      RedrawWindow();
    }
  }
  bHandled = true;
  return 0;
}

LRESULT CreePanel::OnLeftClickedDown(UINT uMsg,
                                       WPARAM wParam,
                                       LPARAM lParam,
                                       BOOL& bHandled) {
  if (!m_layout || hide_candidates) {
    bHandled = true;
    return 0;
  }
  CPoint point;
  point.x = GET_X_LPARAM(lParam);
  point.y = GET_Y_LPARAM(lParam);

  // capture
  if (m_style.click_to_capture) {
    CRect recth = m_layout->GetCandidateRect((int)m_ctx.cinfo.highlighted);
    if (m_istorepos)
      recth.OffsetRect(0, m_offsetys[m_ctx.cinfo.highlighted]);
    recth.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                      DPI_SCALE(m_style.hilite_padding_y));
    // capture widow
    if (recth.PtInRect(point))
      _CaptureRect(recth);
    else {
      // if shadow_color transparent, decrease the capture rectangle size
      if (COLORTRANSPARENT(m_style.shadow_color) &&
          DPI_SCALE(m_style.shadow_radius) != 0) {
        CRect crc(rcw);
        int shadow_gap = (DPI_SCALE(m_style.shadow_offset_x) == 0 &&
                          DPI_SCALE(m_style.shadow_offset_y) == 0)
                             ? 2 * DPI_SCALE(m_style.shadow_radius)
                             : DPI_SCALE(m_style.shadow_radius) +
                                   DPI_SCALE(m_style.shadow_radius) / 2;
        int ofx = DPI_SCALE(m_style.hilite_padding_x) +
                              abs(DPI_SCALE(m_style.shadow_offset_x)) +
                              shadow_gap >
                          abs(DPI_SCALE(m_style.margin_x))
                      ? DPI_SCALE(m_style.hilite_padding_x) +
                            abs(DPI_SCALE(m_style.shadow_offset_x)) +
                            shadow_gap - abs(DPI_SCALE(m_style.margin_x))
                      : 0;
        int ofy = DPI_SCALE(m_style.hilite_padding_y) +
                              abs(DPI_SCALE(m_style.shadow_offset_y)) +
                              shadow_gap >
                          abs(DPI_SCALE(m_style.margin_y))
                      ? DPI_SCALE(m_style.hilite_padding_y) +
                            abs(DPI_SCALE(m_style.shadow_offset_y)) +
                            shadow_gap - abs(DPI_SCALE(m_style.margin_y))
                      : 0;
        crc.DeflateRect(m_layout->offsetX - ofx, m_layout->offsetY - ofy);
        _CaptureRect(crc);
      } else {
        _CaptureRect(rcw);
      }
    }
  }
  {
    if (!m_style.inline_preedit && m_candidateCount != 0 &&
        COLORNOTTRANSPARENT(m_style.prevpage_color) &&
        COLORNOTTRANSPARENT(m_style.nextpage_color)) {
      // click prepage
      if (m_ctx.cinfo.currentPage != 0) {
        CRect prc = m_layout->GetPrepageRect();
        if (m_istorepos)
          prc.OffsetRect(0, m_offsety_preedit);
        if (prc.PtInRect(point)) {
          bool nextPage = false;
          if (_UICallback)
            _UICallback(NULL, NULL, &nextPage, NULL);
          bHandled = true;
          return 0;
        }
      }
      // click nextpage
      if (!m_ctx.cinfo.is_last_page) {
        CRect prc = m_layout->GetNextpageRect();
        if (m_istorepos)
          prc.OffsetRect(0, m_offsety_preedit);
        if (prc.PtInRect(point)) {
          bool nextPage = true;
          if (_UICallback)
            _UICallback(NULL, NULL, &nextPage, NULL);
          bHandled = true;
          return 0;
        }
      }
    }
    // select by click relative actions
    for (size_t i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
      CRect rect = m_layout->GetCandidateRect((int)i);
      if (m_istorepos)
        rect.OffsetRect(0, m_offsetys[i]);
      rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                       DPI_SCALE(m_style.hilite_padding_y));
      if (rect.PtInRect(point)) {
        bar_scale_ = 0.8f;
        // modify highlighted
        if (i != m_ctx.cinfo.highlighted) {
          if (_UICallback)
            _UICallback(NULL, &i, NULL, NULL);
        } else {
          RedrawWindow();
        }
        ::SetTimer(m_hWnd, AUTOREV_TIMER, 1000, nullptr);
        bHandled = true;
        return 0;
      }
    }
  }
  bHandled = true;
  return 0;
}

// Keep the pressed marker with its HWND. A process-wide pointer could
// redraw a different panel or point at a destroyed composition.
LRESULT CreePanel::OnBarTimer(UINT, WPARAM id, LPARAM, BOOL& handled) {
  if (id!=AUTOREV_TIMER) { handled=FALSE; return 0; }
  ::KillTimer(m_hWnd,AUTOREV_TIMER);
  handled=TRUE;
  if (bar_scale_!=1.0f) {
    bar_scale_=1.0f;
    if (m_layout && IsWindowVisible()) RedrawWindow();
  }
  return 0;
}

LRESULT CreePanel::OnMouseMove(UINT uMsg,
                                 WPARAM wParam,
                                 LPARAM lParam,
                                 BOOL& bHandled) {
  if (!m_layout || m_style.hover_type == UIStyle::NONE)
    return 0;
  if (m_mouse_entry == false) {
    TRACKMOUSEEVENT tme;
    tme.cbSize = sizeof(TRACKMOUSEEVENT);
    tme.dwFlags = TME_LEAVE;
    tme.dwHoverTime = 20;  // unit: ms
    tme.hwndTrack = m_hWnd;
    TrackMouseEvent(&tme);
  }
  bHandled = true;
  m_mouse_entry = true;
  CPoint point;
  point.x = GET_X_LPARAM(lParam);
  point.y = GET_Y_LPARAM(lParam);

  for (size_t i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
    CRect rect = m_layout->GetCandidateRect((int)i);
    if (m_istorepos)
      rect.OffsetRect(0, m_offsetys[i]);
    rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                     DPI_SCALE(m_style.hilite_padding_y));
    if (rect.PtInRect(point)) {
      if (i != m_ctx.cinfo.highlighted) {
        if (m_style.hover_type == UIStyle::HoverType::HILITE) {
          if (_UICallback)
            _UICallback(NULL, &i, NULL, NULL);
        } else if (m_hoverIndex != i) {
          m_hoverIndex = static_cast<int>(i);
          InvalidateRect(&rcw, true);
        }
      } else if (m_style.hover_type == UIStyle::HoverType::SEMI_HILITE &&
                 m_hoverIndex != -1) {
        m_hoverIndex = -1;
        InvalidateRect(&rcw, true);
      }
    }
  }
  return 0;
}

LRESULT CreePanel::OnMouseLeave(UINT uMsg,
                                  WPARAM wParam,
                                  LPARAM lParam,
                                  BOOL& bHandled) {
  m_hoverIndex = -1;
  InvalidateRect(&rcw, true);
  m_mouse_entry = false;
  return 0;
}

void CreePanel::_HighlightText(CDCHandle& dc,
                                 const CRect& bounds,
                                 const COLORREF& color,
                                 const COLORREF& shadowColor,
                                 const int& radius,
                                 const BackType& type = BackType::TEXT,
                                 const IsToRoundStruct& rd = IsToRoundStruct(),
                                 const COLORREF& bordercolor = TRANS_COLOR) {
  // External composition and the first candidate used to meet at a
  // shared square edge. Keep a gutter between independently rounded fills.
  const bool stacked = m_candidateCount && !m_ctx.preedit.str.empty() &&
      !m_layout->IsInlinePreedit() && (m_style.layout_type == UIStyle::LAYOUT_HORIZONTAL ||
                                     m_style.layout_type == UIStyle::LAYOUT_VERTICAL);
  const bool separate = stacked && type != BackType::BACKGROUND;
  const auto inset = CreePanelHighlightInsets(separate, DPI_SCALE(2),
      DPI_SCALE(m_style.hilite_padding_x), DPI_SCALE(m_style.hilite_padding_y));
  CRect rc(bounds);
  rc.DeflateRect(inset.x, inset.y);
  if (rc.IsRectEmpty()) return;

  // Graphics obj with SmoothingMode
  Gdiplus::Graphics g_back(dc);
  g_back.SetSmoothingMode(Gdiplus::SmoothingMode::SmoothingModeHighQuality);

  // blur buffer
  int blurMarginX = m_layout->offsetX;
  int blurMarginY = m_layout->offsetY;

  GraphicsRoundRectPath* hiliteBackPath;
  if (!separate && rd.Hemispherical && type != BackType::BACKGROUND &&
      NOT_FULLSCREENLAYOUT(m_style))
    hiliteBackPath = new GraphicsRoundRectPath(
        rc,
        DPI_SCALE(m_style.round_corner_ex) -
            (DPI_SCALE(m_style.border) % 2 ? DPI_SCALE(m_style.border) / 2 : 0),
        rd.IsTopLeftNeedToRound, rd.IsTopRightNeedToRound,
        rd.IsBottomRightNeedToRound, rd.IsBottomLeftNeedToRound);
  else  // background or current candidate background not out of window
        // background
    hiliteBackPath = new GraphicsRoundRectPath(rc, radius);

  // 必须shadow_color都是非完全透明色才做绘制, 全屏状态不绘制阴影保证响应速度
  if (DPI_SCALE(m_style.shadow_radius) && COLORNOTTRANSPARENT(shadowColor) &&
      NOT_FULLSCREENLAYOUT(m_style)) {
    CRect rect(blurMarginX + DPI_SCALE(m_style.shadow_offset_x),
               blurMarginY + DPI_SCALE(m_style.shadow_offset_y),
               rc.Width() + blurMarginX + DPI_SCALE(m_style.shadow_offset_x),
               rc.Height() + blurMarginY + DPI_SCALE(m_style.shadow_offset_y));
    BYTE r = GetRValue(shadowColor);
    BYTE g = GetGValue(shadowColor);
    BYTE b = GetBValue(shadowColor);
    BYTE alpha = (BYTE)((shadowColor >> 24) & 255);
    if (stacked) {
      // Softer outer shadow; internal shading must not join adjacent rows.
      alpha = static_cast<BYTE>(separate ? alpha / 3 : alpha * 3 / 4);
    }
    Gdiplus::Color shadow_color = Gdiplus::Color::MakeARGB(alpha, r, g, b);
    Gdiplus::Bitmap dropShadow((INT)rc.Width() + blurMarginX * 2,
                                            (INT)rc.Height() + blurMarginY * 2,
                                            PixelFormat32bppPARGB);

    Gdiplus::Graphics g_shadow(&dropShadow);
    g_shadow.SetSmoothingMode(Gdiplus::SmoothingModeHighQuality);
    // dropshadow, draw a roundrectangle to blur
    if (DPI_SCALE(m_style.shadow_offset_x) != 0 ||
        DPI_SCALE(m_style.shadow_offset_y) != 0) {
      GraphicsRoundRectPath shadow_path(rect, radius);
      Gdiplus::SolidBrush shadow_brush(shadow_color);
      g_shadow.FillPath(&shadow_brush, &shadow_path);
    }
    // round shadow, draw multilines as base round line
    else {
      int step = alpha / DPI_SCALE(m_style.shadow_radius) / 2;
      Gdiplus::Pen pen_shadow(shadow_color, (Gdiplus::REAL)1);
      for (int i = 0; i < DPI_SCALE(m_style.shadow_radius); i++) {
        GraphicsRoundRectPath round_path(rect, radius + 1 + i);
        g_shadow.DrawPath(&pen_shadow, &round_path);
        shadow_color = Gdiplus::Color::MakeARGB(alpha - i * step, r, g, b);
        pen_shadow.SetColor(shadow_color);
        rect.InflateRect(1, 1);
      }
    }
    DoGaussianBlur(&dropShadow, (float)DPI_SCALE(m_style.shadow_radius),
                   (float)DPI_SCALE(m_style.shadow_radius));

    g_back.DrawImage(&dropShadow, rc.left - blurMarginX,
                     rc.top - blurMarginY);

  }

  // 必须back_color非完全透明才绘制
  if (COLORNOTTRANSPARENT(color)) {
    Gdiplus::Color back_color = GDPCOLOR_FROM_COLORREF(color);
    Gdiplus::SolidBrush back_brush(back_color);
    g_back.FillPath(&back_brush, hiliteBackPath);
  }
  // draw border, for bordercolor not transparent and border valid
  if (COLORNOTTRANSPARENT(bordercolor) && DPI_SCALE(m_style.border) > 0) {
    Gdiplus::Color border_color = GDPCOLOR_FROM_COLORREF(bordercolor);
    Gdiplus::Pen gPenBorder(border_color,
                            (Gdiplus::REAL)DPI_SCALE(m_style.border));
    // candidate window border
    if (type == BackType::BACKGROUND) {
      GraphicsRoundRectPath bgPath(rc, DPI_SCALE(m_style.round_corner_ex));
      g_back.DrawPath(&gPenBorder, &bgPath);
    } else if (type !=
               BackType::TEXT)  // hilited_candidate_border / candidate_border
      g_back.DrawPath(&gPenBorder, hiliteBackPath);
  }
  // free memory
  delete hiliteBackPath;
  hiliteBackPath = NULL;
}

// draw preedit text, text only
bool CreePanel::_DrawPreedit(const Text& text,
                               CDCHandle dc,
                               const CRect& rc) {
  bool drawn = false;
  std::wstring const& t = text.str;
  IDWriteTextFormat1* txtFormat = pDWR->pPreeditTextFormat.Get();

  if (!t.empty()) {
    cree::TextRange range = m_layout->GetPreeditRange();

    if (range.start < range.end) {
      CSize beforeSz = m_layout->GetBeforeSize();
      CSize hilitedSz = m_layout->GetHilitedSize();
      CSize afterSz = m_layout->GetAfterSize();

      int x = rc.left;
      int y = rc.top;

      if (range.start > 0) {
        // zzz
        std::wstring str_before(t.substr(0, range.start));
        CRect rc_before;
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          rc_before = CRect(rc.left, y, rc.right, y + beforeSz.cy);
        else
          rc_before = CRect(x, rc.top, rc.left + beforeSz.cx, rc.bottom);
        _TextOut(rc_before, str_before.c_str(), str_before.length(),
                 m_style.text_color, txtFormat);
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          y += beforeSz.cy + DPI_SCALE(m_style.hilite_spacing);
        else
          x += beforeSz.cx + DPI_SCALE(m_style.hilite_spacing);
      }
      {
        // zzz[yyy]
        std::wstring str_highlight(
            t.substr(range.start, (size_t)range.end - range.start));
        CRect rc_hi;

        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          rc_hi = CRect(rc.left, y, rc.right, y + hilitedSz.cy);
        else
          rc_hi = CRect(x, rc.top, x + hilitedSz.cx, rc.bottom);
        _TextOut(rc_hi, str_highlight.c_str(), str_highlight.length(),
                 CreePanelInk(m_style.hilited_text_color, m_style.hilited_back_color,
                              m_style.text_color), txtFormat);
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          y += rc_hi.Height() + DPI_SCALE(m_style.hilite_spacing);
        else
          x += rc_hi.Width() + DPI_SCALE(m_style.hilite_spacing);
      }
      if (range.end < static_cast<int>(t.length())) {
        // zzz[yyy]xxx
        std::wstring str_after(t.substr(range.end));
        CRect rc_after;
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          rc_after = CRect(rc.left, y, rc.right, y + afterSz.cy);
        else
          rc_after = CRect(x, rc.top, x + afterSz.cx, rc.bottom);
        _TextOut(rc_after, str_after.c_str(), str_after.length(),
                 m_style.text_color, txtFormat);
      }
    } else {
      CRect rcText(rc.left, rc.top, rc.right, rc.bottom);
      _TextOut(rcText, t.c_str(), t.length(), m_style.text_color, txtFormat);
    }
    // draw pager mark if not inline_preedit if necessary
    if (m_candidateCount && !m_style.inline_preedit &&
        COLORNOTTRANSPARENT(m_style.prevpage_color) &&
        COLORNOTTRANSPARENT(m_style.nextpage_color)) {
      const std::wstring pre = L"<";
      const std::wstring next = L">";
      CRect prc = m_layout->GetPrepageRect();
      // clickable color / disabled color
      int color =
          m_ctx.cinfo.currentPage ? m_style.prevpage_color : m_style.text_color;
      if (m_istorepos)
        prc.OffsetRect(0, m_offsety_preedit);
      _TextOut(prc, pre.c_str(), pre.length(), color, txtFormat);

      CRect nrc = m_layout->GetNextpageRect();
      // clickable color / disabled color
      color = m_ctx.cinfo.is_last_page ? m_style.text_color
                                       : m_style.nextpage_color;
      if (m_istorepos)
        nrc.OffsetRect(0, m_offsety_preedit);
      _TextOut(nrc, next.c_str(), next.length(), color, txtFormat);
    }
    drawn = true;
  }
  return drawn;
}

// draw hilited back color, back only
bool CreePanel::_DrawPreeditBack(const Text& text,
                                   CDCHandle dc,
                                   const CRect& rc) {
  bool drawn = false;
  std::wstring const& t = text.str;
  IDWriteTextFormat1* txtFormat = pDWR->pPreeditTextFormat.Get();

  if (!t.empty()) {
    cree::TextRange range = m_layout->GetPreeditRange();

    if (range.start < range.end) {
      CSize beforeSz = m_layout->GetBeforeSize();
      CSize hilitedSz = m_layout->GetHilitedSize();

      int x = rc.left;
      int y = rc.top;

      if (range.start > 0) {
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          y += beforeSz.cy + DPI_SCALE(m_style.hilite_spacing);
        else
          x += beforeSz.cx + DPI_SCALE(m_style.hilite_spacing);
      }
      {
        CRect rc_hi;
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          rc_hi = CRect(rc.left, y, rc.right, y + hilitedSz.cy);
        else
          rc_hi = CRect(x, rc.top, x + hilitedSz.cx, rc.bottom);
        // if preedit rect size smaller than icon, fill the gap to
        // STATUS_ICON_SIZE
        if (m_layout->ShouldDisplayStatusIcon()) {
          if ((m_style.layout_type == UIStyle::LAYOUT_HORIZONTAL ||
               m_style.layout_type == UIStyle::LAYOUT_VERTICAL) &&
              hilitedSz.cy < STATUS_ICON_SIZE)
            rc_hi.InflateRect(0, (STATUS_ICON_SIZE - hilitedSz.cy) / 2);
          if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT &&
              hilitedSz.cx < STATUS_ICON_SIZE)
            rc_hi.InflateRect((STATUS_ICON_SIZE - hilitedSz.cx) / 2, 0);
        }

        rc_hi.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                          DPI_SCALE(m_style.hilite_padding_y));
        IsToRoundStruct rd = m_layout->GetTextRoundInfo();
        if (m_istorepos) {
          std::swap(rd.IsTopLeftNeedToRound, rd.IsBottomLeftNeedToRound);
          std::swap(rd.IsTopRightNeedToRound, rd.IsBottomRightNeedToRound);
        }
        _HighlightText(dc, rc_hi, m_style.hilited_back_color,
                       m_style.hilited_shadow_color,
                       DPI_SCALE(m_style.round_corner), BackType::TEXT, rd);
      }
    }
    drawn = true;
  }
  return drawn;
}

bool CreePanel::_DrawCandidates(CDCHandle& dc, bool back) {
  bool drawn = false;
  const std::vector<Text>& candidates(m_ctx.cinfo.candies);
  const std::vector<Text>& comments(m_ctx.cinfo.comments);
  const std::vector<Text>& labels(m_ctx.cinfo.labels);
  // Font resources belong to Refresh/_InitFontRes, never recreate a
  // render target inside an active D2D drawing transaction.
  ComPtr<IDWriteTextFormat1> txtFormat = pDWR->pTextFormat;
  ComPtr<IDWriteTextFormat1> labeltxtFormat = pDWR->pLabelTextFormat;
  ComPtr<IDWriteTextFormat1> commenttxtFormat = pDWR->pCommentTextFormat;
  BackType bkType = BackType::CAND;

  CRect rect;
  // draw back color and shadow color, with gdi+
  if (back) {
    // if candidate_shadow_color not transparent, draw candidate shadow first
    if (COLORNOTTRANSPARENT(m_style.candidate_shadow_color)) {
      for (auto i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
        if (i == m_ctx.cinfo.highlighted || i == m_hoverIndex)
          continue;  // draw non hilited candidates only
        rect = m_layout->GetCandidateRect((int)i);
        IsToRoundStruct rd = m_layout->GetRoundInfo(i);
        if (m_istorepos) {
          rect.OffsetRect(0, m_offsetys[i]);
          ReconfigRoundInfo(rd, i, m_candidateCount);
        }
        rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                         DPI_SCALE(m_style.hilite_padding_y));
        _HighlightText(dc, rect, 0x00000000, m_style.candidate_shadow_color,
                       DPI_SCALE(m_style.round_corner), bkType, rd);
        drawn = true;
      }
    }
    // draw non highlighted candidates, without shadow
    if ((COLORNOTTRANSPARENT(m_style.candidate_back_color) ||
         COLORNOTTRANSPARENT(m_style.candidate_border_color))) {
      for (auto i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
        if (i == m_ctx.cinfo.highlighted || i == m_hoverIndex)
          continue;
        rect = m_layout->GetCandidateRect((int)i);
        IsToRoundStruct rd = m_layout->GetRoundInfo(i);
        if (m_istorepos) {
          rect.OffsetRect(0, m_offsetys[i]);
          ReconfigRoundInfo(rd, i, m_candidateCount);
        }
        rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                         DPI_SCALE(m_style.hilite_padding_y));
        _HighlightText(dc, rect, m_style.candidate_back_color, 0x00000000,
                       DPI_SCALE(m_style.round_corner), bkType, rd,
                       m_style.candidate_border_color);
        drawn = true;
      }
    }
    // draw semi-hilite background and shadow
    if (m_hoverIndex >= 0) {
      rect = m_layout->GetCandidateRect(m_hoverIndex);
      IsToRoundStruct rd = m_layout->GetRoundInfo(m_hoverIndex);
      if (m_istorepos) {
        rect.OffsetRect(0, m_offsetys[m_hoverIndex]);
        ReconfigRoundInfo(rd, m_hoverIndex, m_candidateCount);
      }
      rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                       DPI_SCALE(m_style.hilite_padding_y));
      _HighlightText(dc, rect,
                     HALF_ALPHA_COLOR(m_style.hilited_candidate_back_color),
                     HALF_ALPHA_COLOR(m_style.hilited_candidate_shadow_color),
                     DPI_SCALE(m_style.round_corner), bkType, rd,
                     HALF_ALPHA_COLOR(m_style.hilited_candidate_border_color));
    }
    // draw highlighted background and shadow
    {
      rect = m_layout->GetHighlightRect();
      bool markSt = bar_scale_ == 1.0 || (!m_style.mark_text.empty());
      IsToRoundStruct rd = m_layout->GetRoundInfo(m_ctx.cinfo.highlighted);
      if (m_istorepos) {
        rect.OffsetRect(0, m_offsetys[m_ctx.cinfo.highlighted]);
        ReconfigRoundInfo(rd, m_ctx.cinfo.highlighted, m_candidateCount);
      }
      rect.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                       DPI_SCALE(m_style.hilite_padding_y));
      _HighlightText(dc, rect, m_style.hilited_candidate_back_color,
                     markSt ? m_style.hilited_candidate_shadow_color : 0,
                     DPI_SCALE(m_style.round_corner), bkType, rd,
                     m_style.hilited_candidate_border_color);
      if (m_style.mark_text.empty() &&
          COLORNOTTRANSPARENT(m_style.hilited_mark_color)) {
        int height =
            min(rect.Height() - DPI_SCALE(m_style.hilite_padding_y) * 2,
                rect.Height() - DPI_SCALE(m_style.round_corner) * 2);
        int width = min(rect.Width() - DPI_SCALE(m_style.hilite_padding_x) * 2,
                        rect.Width() - DPI_SCALE(m_style.round_corner) * 2);
        width = min(width, static_cast<int>(rect.Width() * 0.618));
        height = min(height, static_cast<int>(rect.Height() * 0.618));
        if (bar_scale_ != 1.0f) {
          width = static_cast<int>(width * bar_scale_);
          height = static_cast<int>(height * bar_scale_);
        }
        Gdiplus::Graphics g_back(dc);
        g_back.SetSmoothingMode(
            Gdiplus::SmoothingMode::SmoothingModeHighQuality);
        Gdiplus::Color mark_color =
            GDPCOLOR_FROM_COLORREF(m_style.hilited_mark_color);
        Gdiplus::SolidBrush mk_brush(mark_color);
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT) {
          int x = rect.left + (rect.Width() - width) / 2;
          CRect mkrc{x, rect.top, x + width, rect.top + m_layout->mark_height};
          GraphicsRoundRectPath mk_path(mkrc, mkrc.Height() / 2);
          g_back.FillPath(&mk_brush, &mk_path);
        } else {
          int y = rect.top + (rect.Height() - height) / 2;
          CRect mkrc{rect.left, y, rect.left + m_layout->mark_width,
                     y + height};
          GraphicsRoundRectPath mk_path(mkrc, mkrc.Width() / 2);
          g_back.FillPath(&mk_brush, &mk_path);
        }
      }
      drawn = true;
    }
  }
  // draw text with direct write
  else {
    // begin draw candidate texts
    int label_text_color, candidate_text_color, comment_text_color;
    for (auto i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
      if (i == m_ctx.cinfo.highlighted || i == m_hoverIndex) {
        label_text_color = m_style.hilited_label_text_color;
        candidate_text_color = m_style.hilited_candidate_text_color;
        comment_text_color = m_style.hilited_comment_text_color;
        if (!m_layout->IsInlinePreedit() && !m_ctx.preedit.str.empty()) {
          const auto fill = m_style.hilited_candidate_back_color;
          const auto ink = m_style.candidate_text_color;
          label_text_color = CreePanelInk(label_text_color, fill, ink);
          candidate_text_color = CreePanelInk(candidate_text_color, fill, ink);
          comment_text_color = CreePanelInk(comment_text_color, fill, ink);
        }
      } else {
        label_text_color = m_style.label_text_color;
        candidate_text_color = m_style.candidate_text_color;
        comment_text_color = m_style.comment_text_color;
      }
      // Draw label
      std::wstring label = m_layout->GetLabelText(
          labels, (int)i, m_style.label_text_format.c_str());
      if (!label.empty()) {
        rect = m_layout->GetCandidateLabelRect((int)i);
        if (m_istorepos)
          rect.OffsetRect(0, m_offsetys[i]);
        _TextOut(rect, label.c_str(), label.length(), label_text_color,
                 labeltxtFormat.Get());
      }
      // Draw text
      std::wstring text = candidates.at(i).str;
      if (!text.empty()) {
        rect = m_layout->GetCandidateTextRect((int)i);
        if (m_istorepos)
          rect.OffsetRect(0, m_offsetys[i]);
        _TextOut(rect, text.c_str(), text.length(), candidate_text_color,
                 txtFormat.Get());
      }
      // Draw comment
      std::wstring comment = comments.at(i).str;
      if (!comment.empty() && COLORNOTTRANSPARENT(comment_text_color)) {
        rect = m_layout->GetCandidateCommentRect((int)i);
        if (m_istorepos)
          rect.OffsetRect(0, m_offsetys[i]);
        _TextOut(rect, comment.c_str(), comment.length(), comment_text_color,
                 commenttxtFormat.Get());
      }
      drawn = true;
    }
    // draw highlight mark
    {
      if (!m_style.mark_text.empty() &&
          COLORNOTTRANSPARENT(m_style.hilited_mark_color)) {
        CRect rc = m_layout->GetHighlightRect();
        if (m_istorepos)
          rc.OffsetRect(0, m_offsetys[m_ctx.cinfo.highlighted]);
        rc.InflateRect(DPI_SCALE(m_style.hilite_padding_x),
                       DPI_SCALE(m_style.hilite_padding_y));
        int vgap = m_layout->mark_height
                       ? (rc.Height() - m_layout->mark_height) / 2
                       : 0;
        int hgap =
            m_layout->mark_width ? (rc.Width() - m_layout->mark_width) / 2 : 0;
        CRect hlRc;
        if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT)
          hlRc = CRect(rc.left + hgap,
                       rc.top + DPI_SCALE(m_style.hilite_padding_y),
                       rc.left + hgap + m_layout->mark_width,
                       rc.top + DPI_SCALE(m_style.hilite_padding_y) +
                           m_layout->mark_height);
        else
          hlRc = CRect(rc.left + DPI_SCALE(m_style.hilite_padding_x),
                       rc.top + vgap,
                       rc.left + DPI_SCALE(m_style.hilite_padding_x) +
                           m_layout->mark_width,
                       rc.bottom - vgap);
        _TextOut(hlRc, m_style.mark_text.c_str(), m_style.mark_text.length(),
                 m_style.hilited_mark_color, pDWR->pTextFormat.Get());
      }
    }
  }
  return drawn;
}

// Reuse a bounded, rounded-up DIB allocation while candidates grow/shrink.
 // The source rectangle published to ULW is still the exact content size.
void CreePanel::ReleasePaintSurface() {
  if(m_paintDC && m_paintOriginal) ::SelectObject(m_paintDC,m_paintOriginal);
  if(m_paintDC) ::DeleteDC(m_paintDC);
  if(m_paintBitmap) ::DeleteObject(m_paintBitmap);
  m_paintDC=nullptr;m_paintBitmap=nullptr;m_paintOriginal=nullptr;
  m_paintPixels=nullptr;m_paintWidth=0;m_paintHeight=0;
}
bool CreePanel::EnsurePaintSurface(HDC source,int width,int height) {
  if(width<=0||height<=0)return false;
  if(m_paintDC && m_paintPixels && width<=m_paintWidth && height<=m_paintHeight) return true;
  const int w=width<=8192?(width+63)/64*64:width;
  const int h=height<=8192?(height+31)/32*32:height;
  // A corrupted or excessive layout must not allocate an unbounded bitmap.
  if(static_cast<std::uint64_t>(w)*h>32ull*1024*1024)return false;
  ReleasePaintSurface();
  HDC memDC=::CreateCompatibleDC(source);
  if(!memDC)return false;
  BITMAPINFO info{};
  info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth=w;info.bmiHeader.biHeight=-h;
  info.bmiHeader.biPlanes=1;info.bmiHeader.biBitCount=32;
  info.bmiHeader.biCompression=BI_RGB;
  void* pixels=nullptr;
  HBITMAP bitmap=::CreateDIBSection(source,&info,DIB_RGB_COLORS,&pixels,nullptr,0);
  if(!bitmap||!pixels){::DeleteDC(memDC);if(bitmap)::DeleteObject(bitmap);return false;}
  HGDIOBJ original=::SelectObject(memDC,bitmap);
  if(!original||original==HGDI_ERROR){::DeleteDC(memDC);::DeleteObject(bitmap);return false;}
  m_paintDC=memDC;m_paintBitmap=bitmap;m_paintOriginal=original;
  m_paintPixels=pixels;m_paintWidth=w;m_paintHeight=h;return true;
}
// draw client area
void CreePanel::DoPaint(CDCHandle dc) {
  cree_window_trace::DurationScope phase(cree_window_trace::PanelPaint);
  CreeDpiScope dpiScope;
  if (!m_dpiReady || (m_status.composing && !m_hasAnchor)) return;
  if (m_painting || !m_layout || !m_hasFramePosition || !pDWR) return;
  struct PaintGuard { bool& value; explicit PaintGuard(bool& v):value(v){value=true;} ~PaintGuard(){value=false;} } guard(m_painting);
  m_frameDirty=true;
  // Render at the destination layout size, not the old HWND client size.
  const CSize size=m_layout->GetContentSize();
  if (size.cx<=0 || size.cy<=0) { ShowWindow(SW_HIDE); return; }
  // turn off WS_EX_TRANSPARENT, for better resp performance
  ModifyStyleEx(WS_EX_TRANSPARENT, WS_EX_LAYERED);
  rcw.SetRect(0,0,size.cx,size.cy);
  if (!dc || !EnsurePaintSurface(dc,size.cx,size.cy)) return;
  CDCHandle memDC=m_paintDC;
  const int savedDC=::SaveDC(memDC);
  if(!savedDC)return;
  struct RestorePaintDC {HDC dc;int state;~RestorePaintDC(){::RestoreDC(dc,state);}} restore{memDC,savedDC};
  ::IntersectClipRect(memDC,0,0,size.cx,size.cy);
  // Flush batched GDI before CPU writes to the DIB, then clear all pixels
  // including the unused allocation margin (no previous-frame alpha residue).
  ::GdiFlush();
  void* pixels=m_paintPixels;
  ZeroMemory(pixels,static_cast<size_t>(m_paintWidth)*m_paintHeight*4);
  bool renderOk=true;
  bool drawn = false;
  if (!hide_candidates) {
    CRect auxrc = m_layout->GetAuxiliaryRect();
    CRect preeditrc = m_layout->GetPreeditRect();
    if (m_istorepos) {
      CRect* rects = new CRect[m_candidateCount];
      int* btmys = new int[m_candidateCount];
      for (auto i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
        rects[i] = m_layout->GetCandidateRect(i);
        btmys[i] = rects[i].bottom;
      }
      if (m_candidateCount) {
        if (!m_layout->IsInlinePreedit() && !m_ctx.preedit.str.empty())
          m_offsety_preedit =
              rects[m_candidateCount - 1].bottom - preeditrc.bottom;
        if (!m_ctx.aux.str.empty())
          m_offsety_aux = rects[m_candidateCount - 1].bottom - auxrc.bottom;
      } else {
        m_offsety_preedit = 0;
        m_offsety_aux = 0;
      }
      int base_gap = 0;
      if (!m_ctx.aux.str.empty())
        base_gap = auxrc.Height() + m_style.spacing;
      else if (!m_layout->IsInlinePreedit() && !m_ctx.preedit.str.empty())
        base_gap = preeditrc.Height() + m_style.spacing;

      for (auto i = 0; i < m_candidateCount && i < MAX_CANDIDATES_COUNT; ++i) {
        if (i == 0)
          m_offsetys[i] =
              btmys[m_candidateCount - i - 1] - base_gap - rects[i].bottom;
        else
          m_offsetys[i] = (rects[i - 1].top + m_offsetys[i - 1] -
                           DPI_SCALE(m_style.candidate_spacing)) -
                          rects[i].bottom;
      }
      delete[] rects;
      delete[] btmys;
    }
    // background and candidates back, hilite back drawing start
    if ((!m_ctx.empty() && !m_style.inline_preedit) ||
        (m_style.inline_preedit && (m_candidateCount || !m_ctx.aux.empty()))) {
      CRect backrc = m_layout->GetContentRect();
      _HighlightText(memDC, backrc, m_style.back_color, m_style.shadow_color,
                     DPI_SCALE(m_style.round_corner_ex), BackType::BACKGROUND,
                     IsToRoundStruct(), m_style.border_color);
    }
    if (!m_ctx.aux.str.empty()) {
      if (m_istorepos)
        auxrc.OffsetRect(0, m_offsety_aux);
      drawn |= _DrawPreeditBack(m_ctx.aux, memDC, auxrc);
    }
    if (!m_layout->IsInlinePreedit() && !m_ctx.preedit.str.empty()) {
      if (m_istorepos)
        preeditrc.OffsetRect(0, m_offsety_preedit);
      drawn |= _DrawPreeditBack(m_ctx.preedit, memDC, preeditrc);
    }
    if (m_candidateCount)
      drawn |= _DrawCandidates(memDC, true);
    // background and candidates back, hilite back drawing end

    // Status icons and backgrounds are GDI/GDI+ only. An empty D2D
    // BindDC/BeginDraw/EndDraw sequence can retain driver allocations
    // (upstream issue #1940). Do not clear the already-painted GDI background.
    const bool auxText=!m_ctx.aux.str.empty() && pDWR->pPreeditTextFormat.Get()!=nullptr;
    const bool preeditText=!m_layout->IsInlinePreedit() && !m_ctx.preedit.str.empty() &&
                           pDWR->pPreeditTextFormat.Get()!=nullptr;
    const bool candidateText=m_candidateCount &&
        (pDWR->pTextFormat.Get()!=nullptr || pDWR->pLabelTextFormat.Get()!=nullptr ||
         pDWR->pCommentTextFormat.Get()!=nullptr);
    if (CreeNeedsD2DText(auxText,preeditText,candidateText)) {
      if (!pDWR->pRenderTarget || FAILED(pDWR->pRenderTarget->BindDC(memDC, &rcw))) {
        renderOk=false;
      } else {
        // Hold this exact target through EndDraw; no resource recreation
        // inside the drawing helpers.
        auto target=pDWR->pRenderTarget;
        target->BeginDraw();
        cree_perf::add(cree_perf::DrawBegin);
        cree_window_trace::record(cree_window_trace::D2DTextPass);
        struct EndTextDraw {
          ID2D1DCRenderTarget* target;
          bool& ok;
          ~EndTextDraw(){
            const HRESULT result=target->EndDraw();
            cree_perf::add(cree_perf::DrawEnd);
            if (result==D2DERR_RECREATE_TARGET) cree_perf::add(cree_perf::TargetLost);
            if (FAILED(result)) ok=false;
          }
        } end{target.Get(),renderOk};
        if (auxText) drawn |= _DrawPreedit(m_ctx.aux, memDC, auxrc);
        if (preeditText) drawn |= _DrawPreedit(m_ctx.preedit, memDC, preeditrc);
        if (candidateText) drawn |= _DrawCandidates(memDC);
      }
    } else {
      cree_window_trace::record(cree_window_trace::D2DTextSkipped);
    }

    // status icon (I guess Metro IME stole my idea :)
    if (m_layout->ShouldDisplayStatusIcon()) {
      // decide if custom schema zhung icon to show
      LoadIconNecessary(m_current_zhung_icon, m_style.current_zhung_icon,
                        m_iconEnabled, IDI_ZH);
      LoadIconNecessary(m_current_ascii_icon, m_style.current_ascii_icon,
                        m_iconAlpha, IDI_EN);
      LoadIconNecessary(m_current_half_icon, m_style.current_half_icon,
                        m_iconHalf, IDI_HALF_SHAPE);
      LoadIconNecessary(m_current_full_icon, m_style.current_full_icon,
                        m_iconFull, IDI_FULL_SHAPE);
      CRect iconRect(m_layout->GetStatusIconRect());
      if (m_istorepos && !m_ctx.aux.str.empty())
        iconRect.OffsetRect(0, m_offsety_aux);
      else if (m_istorepos && !m_layout->IsInlinePreedit() &&
               !m_ctx.preedit.str.empty())
        iconRect.OffsetRect(0, m_offsety_preedit);

      CIcon& icon(
          m_status.disabled ? m_iconDisabled
          : m_status.ascii_mode
              ? m_iconAlpha
              : (m_status.type == SCHEMA
                     ? m_iconEnabled
                     : (m_status.full_shape ? m_iconFull : m_iconHalf)));
      memDC.DrawIconEx(iconRect.left, iconRect.top, icon, 0, 0);
      drawn = true;
    }
    /* Nothing drawn, hide candidate window */
    if (renderOk && !drawn)
      ShowWindow(SW_HIDE);
  }
  if (renderOk && drawn && !hide_candidates) {
    m_frameDirty=!_LayerUpdate(rcw, memDC);
    m_hasDrawableFrame=!m_frameDirty;
  } else {
    m_hasDrawableFrame=false;
    if (IsWindowVisible()) ShowWindow(SW_HIDE);
  }
  // Revalidate notifications delivered synchronously by the compositor.
  if (m_dpiPending) {
    m_dpiPending=false;
    const UINT actual=m_anchorMonitor?CreeMonitorDpi(m_anchorMonitor,nullptr):0;
    if (actual && actual!=dpi) {
      m_dpiReady=false; m_frameDirty=true;
      if (IsWindowVisible()) ShowWindow(SW_HIDE);
    }
  }

  // The DIB remains owned by this panel. UpdateLayeredWindow copies it.
  if (!renderOk) {
    // Existing resources are invalid; next Refresh rebuilds them and layout together.
    pDWR.reset();
  }
}

// 由于某些软件并不依赖 WM_PAINT 消息来重绘，在消息循环中直接忽略掉了 WM_PAINT
// 消息， 导致 DoPaint() 永远不会被调用，这里手动调用 DoPaint() 强制重绘
void CreePanel::RedrawWindow() {
  CreeDpiScope dpiScope;
  if (m_painting) return;
  if (!pDWR) {
    if (!m_refreshing) Refresh();
    return;
  }
  HDC hdc = GetDC();
  if (!hdc) { m_frameDirty=true; return; }
  DoPaint(hdc);
  ReleaseDC(hdc);
}

bool CreePanel::_LayerUpdate(const CRect& rc, CDCHandle dc) {
  HDC ScreenDC = ::GetDC(NULL);
  if (!ScreenDC) return false;
  POINT WindowPosAtScreen = m_framePosition;
  POINT PointOriginal = {0, 0};
  SIZE sz = {rc.Width(), rc.Height()};

  BLENDFUNCTION bf = {AC_SRC_OVER, 0, 0XFF, AC_SRC_ALPHA};
  // Position, size and pixels are published in the same Win32 operation.
  const auto publishStart=cree_perf::Clock::now();
  const BOOL ok=UpdateLayeredWindow(m_hWnd, ScreenDC, &WindowPosAtScreen, &sz, dc,
                      &PointOriginal, RGB(0, 0, 0), &bf, ULW_ALPHA);
  cree_perf::elapsed(cree_perf::Publish,publishStart);
  cree_perf::add(ok ? cree_perf::Frames : cree_perf::PublishFailed);
  if (ok) cree_perf::since_key(cree_perf::KeyToFrame);
  ReleaseDC(ScreenDC);
  if (cree_window_trace::record(cree_window_trace::Frame,WindowPosAtScreen.x,WindowPosAtScreen.y,sz.cx,sz.cy,dpi,ok)) {
    RECT actual{};
    if (ok && GetWindowRect(&actual))
      cree_window_trace::record(cree_window_trace::ActualFrame,actual.left,actual.top,
        actual.right-actual.left,actual.bottom-actual.top,dpi,1);
  }
  if (m_traceWindow) m_windowCounters.frame(ok!=FALSE,WindowPosAtScreen.x,WindowPosAtScreen.y,sz.cx,sz.cy);
  // Opt-in diagnostics contain only geometry and DPI, never input content.
  static const bool trace=[](){wchar_t value[4]{};return GetEnvironmentVariableW(L"CREE_IME_DPI_TRACE",value,4)==1 && value[0]==L'1';}();
  if (trace) {
    wchar_t line[256]{};
    swprintf_s(line,L"Cree DPI frame: anchor=%p dpi=%u x=%ld y=%ld w=%ld h=%ld ok=%d\n",
      m_anchorMonitor,dpi,WindowPosAtScreen.x,WindowPosAtScreen.y,sz.cx,sz.cy,ok);
    OutputDebugStringW(line);
  }
  return ok!=FALSE;
}

LRESULT CreePanel::OnCreate(UINT uMsg,
                              WPARAM wParam,
                              LPARAM lParam,
                              BOOL& bHandled) {
  m_windowCounters=CreeFrameCounters{};
  m_popupPlacement.reset();
  // A non-sensitive marker lets the settings diagnostic locate actual
  // candidate HWNDs without reading window titles or host process names.
  SetPropW(m_hWnd,L"CreeIME.CandidateWindow",reinterpret_cast<HANDLE>(1));
  wchar_t trace[4]{};
  m_traceWindow=GetEnvironmentVariableW(L"CREE_IME_WINDOW_TRACE",trace,4)==1 && trace[0]==L'1';
  m_mouse_entry = false;
  m_hoverIndex = -1;
  // WM_CREATE runs before the current TSF response has supplied the caret
  // and candidates. UI::Update or MoveTo will publish the first real frame.
  m_frameDirty=true;
  m_hasDrawableFrame=false;
  return TRUE;
}

LRESULT CreePanel::OnShowWindow(UINT, WPARAM show, LPARAM, BOOL& bHandled) {
  cree_perf::add(show ? cree_perf::Shown : cree_perf::Hidden);
  cree_window_trace::record(show?cree_window_trace::Visible:cree_window_trace::Hidden);
  if (m_traceWindow) m_windowCounters.visibility(show!=0);
  bHandled=FALSE;
  return 0;
}
LRESULT CreePanel::OnDestroy(UINT uMsg,
                               WPARAM wParam,
                               LPARAM lParam,
                               BOOL& bHandled) {
  if (m_traceWindow) {
    wchar_t line[256]{};
    const auto& c=m_windowCounters;
    swprintf_s(line,L"Cree window summary: shows=%llu hides=%llu paints=%llu moves=%llu resizes=%llu failures=%llu\n",
      static_cast<unsigned long long>(c.shows),static_cast<unsigned long long>(c.hides),
      static_cast<unsigned long long>(c.paints),static_cast<unsigned long long>(c.moves),
      static_cast<unsigned long long>(c.resizes),static_cast<unsigned long long>(c.failures));
    OutputDebugStringW(line);
  }
  ::KillTimer(m_hWnd,AUTOREV_TIMER);
  bar_scale_=1.0f;
  RemovePropW(m_hWnd,L"CreeIME.CandidateWindow");
  ReleasePaintSurface();
  m_popupPlacement.reset();
  m_hoverIndex = -1;
  m_sticky = false;
  m_hasCaret=false;
  m_hasDrawStatus=false;
  m_hasAnchor=false;
  m_anchorMonitor=nullptr;
  m_hMonitor=nullptr;
  m_dpiMonitor=nullptr;
  m_dpiReady=false;
  m_hasFramePosition=false;
  m_hasDrawableFrame=false;
  m_frameDirty=true;
  delete m_layout;
  m_layout = NULL;
  return 0;
}

LRESULT CreePanel::OnDpiChanged(UINT uMsg,
                                  WPARAM wParam,
                                  LPARAM lParam,
                                  BOOL& bHandled) {
  // UpdateLayeredWindow itself can synchronously deliver WM_DPICHANGED.
  // The anchor is the source of scale and position, not the suggested rectangle.
  bHandled=TRUE;
  if (m_refreshing || m_painting) m_dpiPending=true;
  if (!m_refreshing && !m_painting) {
    m_dpiReady=false;
    m_frameDirty=true;
    Refresh();
  }
  return LRESULT();
}

void CreePanel::ResetAnchor() {
  m_popupPlacement.reset();
  if (IsWindowVisible()) ShowWindow(SW_HIDE);
  m_hasAnchor=false; m_hasCaret=false; m_hasFramePosition=false;
  m_anchorMonitor=nullptr; m_hMonitor=nullptr; m_dpiMonitor=nullptr;
  m_dpiReady=false; m_dpiPending=false; m_hasDrawStatus=false;
  m_hasDrawableFrame=false; m_istorepos=false; m_sticky=false; m_frameDirty=true;
  m_inputPos.SetRectEmpty();
}
void CreePanel::StagePosition(RECT const& rc) {
  CreeDpiScope dpiScope;
  if (!CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom)) return;
  const auto monitor=MonitorFromRect(&rc,MONITOR_DEFAULTTONEAREST);
  if (!m_hasAnchor || monitor!=m_anchorMonitor) {
    if (IsWindowVisible()) ShowWindow(SW_HIDE);
    m_popupPlacement.reset();
    m_dpiReady=false; m_hasDrawableFrame=false; m_sticky=false; m_istorepos=false;
  }
  if (m_hasCaret && m_hasAnchor && monitor==m_anchorMonitor &&
      CreeNearCaret(rc.left,rc.top,rc.right,rc.bottom,m_lastCaret.left,m_lastCaret.top,m_lastCaret.right,m_lastCaret.bottom)) return;
  if (!m_hasCaret || !EqualRect(&m_lastCaret,&rc) || !m_hasAnchor) m_frameDirty=true;
  if (m_hasAnchor && !CreeSameCompositionLine(
        CreeRect{m_anchorRect.left,m_anchorRect.top,m_anchorRect.right,m_anchorRect.bottom},
        CreeRect{rc.left,rc.top,rc.right,rc.bottom})) m_sticky=false;
  m_lastCaret=rc; m_hasCaret=true; m_anchorRect=rc; m_hasAnchor=true;
  m_anchorMonitor=monitor; m_inputPos=rc; m_inputPos.OffsetRect(0,6);
}
void CreePanel::MoveTo(RECT const& rc) {
  CreeDpiScope dpiScope;
  if (m_painting || m_refreshing) return;
  if (!CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom)) return;
  // A composing frame uses precisely the same anchor, DPI and geometry path
  // whether its position came from a key response or a layout notification.
  if (m_status.composing) {
    StagePosition(rc);
    if (m_frameDirty) Refresh();
    return;
  }
  if (!m_layout) {
    // A position can arrive before the first layout. Retain it for that layout.
    if (CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom)) {
      m_lastCaret=rc; m_hasCaret=true; m_inputPos=rc;
      m_inputPos.OffsetRect(0,6);
      m_anchorRect=rc; m_hasAnchor=true;
      m_anchorMonitor=MonitorFromRect(&m_anchorRect,MONITOR_DEFAULTTONEAREST);
      m_frameDirty=true;
      Refresh();
    }
    return;
  }
  m_redraw_by_monitor_change = false;
  const auto monitor=MonitorFromRect(&rc,MONITOR_DEFAULTTONEAREST);
  if (!m_hasAnchor || monitor!=m_anchorMonitor) {
    if (IsWindowVisible()) ShowWindow(SW_HIDE);
    m_dpiReady=false; m_hasDrawableFrame=false; m_frameDirty=true;
  }
  const bool same=m_hasCaret && CreeNearCaret(rc.left,rc.top,rc.right,rc.bottom,
       m_lastCaret.left,m_lastCaret.top,m_lastCaret.right,m_lastCaret.bottom);
  if (same && monitor==m_hMonitor && !m_layout->ShouldDisplayStatusIcon() && m_ctx.aux.empty()) {
    if (m_frameDirty) Refresh();
    return;
  }
  const RECT previousCaret=m_lastCaret;
  const bool hadCaret=m_hasCaret;
  // Compare with last accepted position so slow movement cannot be suppressed forever.
  // if ascii_tip_follow_cursor set, move tip icon to mouse cursor
  if (m_style.ascii_tip_follow_cursor && m_ctx.empty() &&
      (!m_status.composing) && m_layout->ShouldDisplayStatusIcon()) {
    // ascii icon follow cursor
    POINT p;
    ::GetCursorPos(&p);
    RECT irc{p.x - STATUS_ICON_SIZE, p.y - STATUS_ICON_SIZE, p.x, p.y};
    if(hadCaret && monitor==m_hMonitor && EqualRect(&irc,&m_inputPos) && m_ctx.aux.empty()) return;
    m_lastCaret=rc;m_hasCaret=true;
    m_inputPos = irc;
    m_anchorRect=RECT{p.x,p.y,p.x,p.y}; m_hasAnchor=true;
    m_anchorMonitor=MonitorFromPoint(p,MONITOR_DEFAULTTONEAREST);
    if (m_anchorMonitor!=m_hMonitor) { m_sticky=false; Refresh(); return; }
    _RepositionWindow();
    RedrawWindow();
  } else if (!(hadCaret && monitor==m_hMonitor && rc.left == previousCaret.left && rc.bottom != previousCaret.bottom &&
               abs(rc.bottom - previousCaret.bottom) < 3) ||
             m_layout->ShouldDisplayStatusIcon()) {
    // in some apps like word 2021, with inline_preedit set,
    // bottom of rc would flicker 1 px or 2, make the candidate flickering
    m_lastCaret=rc;m_hasCaret=true;
    m_inputPos = rc;
    m_anchorRect=rc; m_hasAnchor=true;
    m_anchorMonitor = monitor;
    m_inputPos.OffsetRect(0, 6);
    if (!hadCaret || monitor!=m_hMonitor) m_sticky=false;
    // Recreate font metrics and layout on the destination monitor before showing.
    if (!hadCaret || monitor!=m_hMonitor || !m_dpiReady) { m_frameDirty=true; Refresh(); return; }
    // buffer current m_istorepos status
    bool m_istorepos_buf = m_istorepos;
    // with parameter to avoid vertical flicker
    _RepositionWindow();
    // m_istorepos status changed by _RepositionWindow, or tips to show,
    // redrawing is required
    if (m_frameDirty || m_istorepos != m_istorepos_buf || !m_ctx.aux.empty() ||
        m_layout->ShouldDisplayStatusIcon() || m_redraw_by_monitor_change)
      RedrawWindow();
  }
}

void CreePanel::_RepositionWindow() {
  m_hasFramePosition=false;
  RECT rcWorkArea;
  memset(&rcWorkArea, 0, sizeof(rcWorkArea));
  HMONITOR hMonitor = m_anchorMonitor ? m_anchorMonitor : MonitorFromRect(m_inputPos, MONITOR_DEFAULTTONEAREST);
  if (hMonitor) {
    MONITORINFO info;
    info.cbSize = sizeof(MONITORINFO);
    if (!GetMonitorInfo(hMonitor, &info)) { m_frameDirty=true; return; }
    rcWorkArea = info.rcWork;
    if (hMonitor != m_hMonitor) {
      m_hMonitor = hMonitor;
      m_redraw_by_monitor_change = true;
    }
  } else { m_frameDirty=true; return; }
  if (!m_layout) return;
  RECT rcWindow{};
  const bool haveWindow=GetWindowRect(&rcWindow)!=FALSE;
  const CSize size=m_layout->GetContentSize();
  const int width=size.cx, height=size.cy;
  // Keep the true work area separate from the size-dependent legal origin.
  const CreeRect work{rcWorkArea.left,rcWorkArea.top,rcWorkArea.right,rcWorkArea.bottom};
  rcWorkArea.right -= width;
  rcWorkArea.bottom -= height;
  int x = m_inputPos.left;
  int y = m_inputPos.bottom;
  if (DPI_SCALE(m_style.shadow_radius)) {
    x -= (DPI_SCALE(m_style.shadow_offset_x) >= 0 ||
          COLORTRANSPARENT(m_style.shadow_color))
             ? m_layout->offsetX
             : (m_layout->offsetX / 2);
    y -= (DPI_SCALE(m_style.shadow_offset_y) > 0 ||
            COLORTRANSPARENT(m_style.shadow_color))
               ? m_layout->offsetY
               : (m_layout->offsetY / 2);
  }
  // for vertical text layout, flow right to left, make window left side
  if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT &&
      !m_style.vertical_text_left_to_right) {
    x += m_layout->offsetX - width;
    if (DPI_SCALE(m_style.shadow_offset_x) < 0)
      x += m_layout->offsetX;
  }
  m_istorepos = false;
  const CreeRect anchor{m_anchorRect.left,m_anchorRect.top,m_anchorRect.right,m_anchorRect.bottom};
  const bool stable=m_status.composing && m_hasAnchor &&
      m_style.layout_type!=UIStyle::LAYOUT_VERTICAL_TEXT && !IS_FULLSCREENLAYOUT(m_style);
  x=m_popupPlacement.horizontal(x,width,anchor,work,stable);
  // show panel above the input focus if we're around the bottom
  if (y > rcWorkArea.bottom || m_sticky) {
    m_sticky = true;
    y = m_inputPos.top - height - 6;  // over workarea bottom
    if (DPI_SCALE(m_style.shadow_radius) &&
        DPI_SCALE(m_style.shadow_offset_y) > 0)
      y -= DPI_SCALE(m_style.shadow_offset_y);
    m_istorepos = (m_style.vertical_auto_reverse &&
                   m_style.layout_type == UIStyle::LAYOUT_VERTICAL);
    if (DPI_SCALE(m_style.shadow_radius) > 0)
      y += (DPI_SCALE(m_style.shadow_offset_y) < 0 ||
            COLORTRANSPARENT(m_style.shadow_color))
               ? m_layout->offsetY
               : (m_layout->offsetY / 2);
  }
  if (y < rcWorkArea.top)
    y = rcWorkArea.top;  // over workarea top
  // Never feed the clamped popup position back into the input anchor.
  // m_sticky retains the above-caret placement independently.
  m_framePosition=POINT{x,y};
  m_hasFramePosition=true;
  // Do not resize or move a visible window with its previous bitmap.
  if (!haveWindow || rcWindow.left!=x || rcWindow.top!=y ||
      rcWindow.right-rcWindow.left!=width || rcWindow.bottom-rcWindow.top!=height)
    m_frameDirty=true;
}

void CreePanel::_TextOut(const CRect& rc,
                           const std::wstring& psz,
                           const size_t& cch,
                           const int& inColor,
                           IDWriteTextFormat1* const pTextFormat) {
  if (pTextFormat == NULL)
    return;
  float r = (float)(GetRValue(inColor)) / 255.0f;
  float g = (float)(GetGValue(inColor)) / 255.0f;
  float b = (float)(GetBValue(inColor)) / 255.0f;
  float alpha = (float)((inColor >> 24) & 255) / 255.0f;
  HRESULT hr = S_OK;
  if (pDWR->pBrush == NULL) {
    HR(pDWR->CreateBrush(D2D1::ColorF(r, g, b, alpha)));
  } else
    pDWR->SetBrushColor(D2D1::ColorF(r, g, b, alpha));

  HR(pDWR->CreateTextLayout(psz.c_str(), (int)cch, pTextFormat,
                            (float)rc.Width(), (float)rc.Height()));
  if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT) {
    DWRITE_FLOW_DIRECTION flow = m_style.vertical_text_left_to_right
                                     ? DWRITE_FLOW_DIRECTION_LEFT_TO_RIGHT
                                     : DWRITE_FLOW_DIRECTION_RIGHT_TO_LEFT;
    HR(pDWR->SetLayoutReadingDirection(DWRITE_READING_DIRECTION_TOP_TO_BOTTOM));
    HR(pDWR->SetLayoutFlowDirection(flow));
  }

  // offsetx for font glyph over left
  float offsetx = (float)rc.left;
  float offsety = (float)rc.top;
  // prepare for space when first character overhanged
  DWRITE_OVERHANG_METRICS omt;
  HR(pDWR->GetLayoutOverhangMetrics(&omt));
  if (m_style.layout_type != UIStyle::LAYOUT_VERTICAL_TEXT && omt.left > 0)
    offsetx += omt.left;
  if (m_style.layout_type == UIStyle::LAYOUT_VERTICAL_TEXT && omt.top > 0)
    offsety += omt.top;

  if (pDWR->pTextLayout != NULL) {
    pDWR->DrawTextLayoutAt({offsetx, offsety});
    cree_perf::add(cree_perf::DrawText);
#if 0
    D2D1_RECT_F rectf =  D2D1::RectF(offsetx, offsety, offsetx + rc.Width(), offsety + rc.Height());
    pDWR->DrawRect(&rectf);
#endif
  }
}
