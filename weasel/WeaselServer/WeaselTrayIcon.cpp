#include "stdafx.h"
#include "WeaselTrayIcon.h"
#include <atlstr.h>

// nasty
#include <resource.h>

static UINT mode_icon[] = {IDI_ZH, IDI_ZH, IDI_EN, IDI_RELOAD};
static const WCHAR* mode_label[] = {NULL, /*L"中文"*/ NULL, /*L"西文"*/ NULL,
                                    L"Updating configuration"};

WeaselTrayIcon::WeaselTrayIcon(weasel::UI& ui)
    : m_style(ui.style()),
      m_status(ui.status()),
      m_mode(INITIAL),
      m_schema_zhung_icon(),
      m_schema_ascii_icon(),
      m_disabled(false) {}

namespace {
// A non-modal Win32 popup; the input server keeps its ordinary message loop.
// Use the existing command handlers and native HMENU for accessibility fallback.
struct CreePopup {
  HWND window = nullptr, target = nullptr;
  int selected = -1, dpi = 96, row = 36, pad = 8;
  bool dark = false, activated = false;
  std::wstring labels[4];
  UINT ids[4] = {ID_WEASELTRAY_SETTINGS, ID_WEASELTRAY_DEPLOY,
                 ID_WEASELTRAY_USERCONFIG, ID_WEASELTRAY_QUIT};
};
CreePopup popup;
HWND deploy_notice=nullptr;
std::wstring deploy_text;
bool deploy_terminal=false;
LRESULT CALLBACK DeployNoticeProc(HWND h,UINT msg,WPARAM w,LPARAM l){
 if(msg==WM_MOUSEACTIVATE)return MA_NOACTIVATE;
 if(msg==WM_ERASEBKGND)return 1;
 if(msg==WM_TIMER){
   if(deploy_terminal){DestroyWindow(h);return 0;}
   HANDLE mutex=OpenMutexW(SYNCHRONIZE,FALSE,L"CreeIMEDeployerMutex");
   if(mutex)CloseHandle(mutex);else DestroyWindow(h);
   return 0;
 }
 if(msg==WM_NCDESTROY){KillTimer(h,1);if(deploy_notice==h)deploy_notice=nullptr;}
 if(msg==WM_PAINT){
   PAINTSTRUCT ps;HDC dc=BeginPaint(h,&ps);RECT rc;GetClientRect(h,&rc);
   DWORD light=1,size=sizeof(light);
   RegGetValueW(HKEY_CURRENT_USER,L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",L"AppsUseLightTheme",RRF_RT_REG_DWORD,nullptr,&light,&size);
   HBRUSH bg=CreateSolidBrush(light?RGB(249,251,255):RGB(32,39,47));FillRect(dc,&rc,bg);DeleteObject(bg);
   SetBkMode(dc,TRANSPARENT);SetTextColor(dc,light?RGB(28,45,66):RGB(234,240,247));
   HFONT font=CreateFontW(-MulDiv(15,GetDeviceCaps(dc,LOGPIXELSY),96),0,0,0,FW_NORMAL,FALSE,FALSE,FALSE,DEFAULT_CHARSET,OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,L"Microsoft YaHei UI");
   HGDIOBJ old=SelectObject(dc,font);
   DrawTextW(dc,deploy_text.c_str(),-1,&rc,DT_CENTER|DT_VCENTER|DT_SINGLELINE|DT_NOPREFIX);
   SelectObject(dc,old);DeleteObject(font);EndPaint(h,&ps);return 0;
 }
 return DefWindowProcW(h,msg,w,l);
}
void SetDeployNotice(DWORD result){
 if(result==0){if(deploy_notice)DestroyWindow(deploy_notice);return;}
 deploy_terminal=result!=3;
 deploy_text=result==3?L"Cree IME · 正在修改配置中":result==1?L"Cree IME · 配置已更新":L"Cree IME · 配置更新失败";
 if(!deploy_notice){
   HINSTANCE module=GetModuleHandleW(nullptr);
   WNDCLASSW wc={};wc.style=CS_DROPSHADOW;wc.lpfnWndProc=DeployNoticeProc;wc.hInstance=module;wc.hCursor=LoadCursorW(nullptr,IDC_ARROW);wc.lpszClassName=L"CreeIME.DeployNotice";
   if(!RegisterClassW(&wc)&&GetLastError()!=ERROR_CLASS_ALREADY_EXISTS)return;
   POINT p;GetCursorPos(&p);MONITORINFO mi={sizeof(mi)};
   if(!GetMonitorInfoW(MonitorFromPoint(p,MONITOR_DEFAULTTONEAREST),&mi))return;
   HDC screen=GetDC(nullptr);int dpi=screen?GetDeviceCaps(screen,LOGPIXELSX):96;if(screen)ReleaseDC(nullptr,screen);
   int width=MulDiv(286,dpi,96),height=MulDiv(52,dpi,96),gap=MulDiv(18,dpi,96);
   deploy_notice=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_TOPMOST|WS_EX_NOACTIVATE,wc.lpszClassName,L"Cree IME",WS_POPUP,mi.rcWork.right-width-gap,mi.rcWork.bottom-height-gap,width,height,nullptr,nullptr,module,nullptr);
   if(!deploy_notice)return;
   HRGN region=CreateRoundRectRgn(0,0,width+1,height+1,MulDiv(32,dpi,96),MulDiv(32,dpi,96));
   if(region&&!SetWindowRgn(deploy_notice,region,FALSE))DeleteObject(region);
   ShowWindow(deploy_notice,SW_SHOWNOACTIVATE);
 }
 KillTimer(deploy_notice,1);
 InvalidateRect(deploy_notice,nullptr,FALSE);
 SetTimer(deploy_notice,1,deploy_terminal?2300:1500,nullptr);
}
int px(int n) { return MulDiv(n, popup.dpi, 96); }
COLORREF menu_color(int n) {
  if (popup.dark) {
    const COLORREF colors[] = {RGB(32,39,47), RGB(234,240,247), RGB(45,63,85), RGB(130,180,235)};
    return colors[n];
  }
  const COLORREF colors[] = {RGB(250,252,255), RGB(24,35,51), RGB(225,237,255), RGB(50,105,171)};
  return colors[n];
}
void choose_row(HWND h, int i) {
  if (i < 0 || i >= 4) return;
  HWND target = popup.target;
  UINT id = popup.ids[i];
  DestroyWindow(h);
  if (IsWindow(target)) PostMessageW(target, WM_COMMAND, id, 0);
}
LRESULT CALLBACK CreePopupProc(HWND h, UINT msg, WPARAM w, LPARAM l) {
  switch (msg) {
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
      PAINTSTRUCT ps;
      HDC dc = BeginPaint(h, &ps);
      RECT rc; GetClientRect(h, &rc);
      HBRUSH bg = CreateSolidBrush(menu_color(0));
      FillRect(dc, &rc, bg); DeleteObject(bg);
      SetBkMode(dc, TRANSPARENT);
      HFONT font = CreateFontW(-px(14), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
          DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH, L"Microsoft YaHei UI");
      HFONT glyph = CreateFontW(-px(16), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE,
          DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
          DEFAULT_PITCH, L"Segoe MDL2 Assets");
      HGDIOBJ old = SelectObject(dc, font);
      const wchar_t* icons[] = {L"\xE713", L"\xE72C", L"\xE838", L"\xE8BB"};
      for (int i=0;i<4;++i) {
        RECT row = {popup.pad, popup.pad+i*popup.row, rc.right-popup.pad, popup.pad+(i+1)*popup.row};
        if (i==popup.selected) {
          HBRUSH fill=CreateSolidBrush(menu_color(2));
          HGDIOBJ ob=SelectObject(dc,fill), op=SelectObject(dc,GetStockObject(NULL_PEN));
          RoundRect(dc,row.left,row.top,row.right,row.bottom,px(24),px(24));
          SelectObject(dc,op);SelectObject(dc,ob);DeleteObject(fill);
        }
        SetTextColor(dc,menu_color(3));SelectObject(dc,glyph);
        RECT ir={row.left+px(12),row.top,row.left+px(36),row.bottom};
        DrawTextW(dc,icons[i],-1,&ir,DT_SINGLELINE|DT_VCENTER|DT_NOPREFIX);
        SelectObject(dc,font);SetTextColor(dc,menu_color(1));
        RECT tr={row.left+px(40),row.top,row.right-px(10),row.bottom};
        DrawTextW(dc,popup.labels[i].c_str(),-1,&tr,DT_SINGLELINE|DT_VCENTER|DT_NOPREFIX|DT_END_ELLIPSIS);
      }
      SelectObject(dc,old);DeleteObject(font);DeleteObject(glyph);EndPaint(h,&ps);return 0;
    }
    case WM_MOUSEMOVE: {
      int y=static_cast<short>(HIWORD(l)), x=static_cast<short>(LOWORD(l));
      RECT rc;GetClientRect(h,&rc);
      int i=(y-popup.pad)/popup.row;
      if (x<popup.pad||x>=rc.right-popup.pad||y<popup.pad||i>=4) i=-1;
      if (popup.selected!=i) {popup.selected=i;InvalidateRect(h,nullptr,FALSE);}
      TRACKMOUSEEVENT track={sizeof(track),TME_LEAVE,h,0};TrackMouseEvent(&track);return 0;
    }
    case WM_MOUSELEAVE: popup.selected=-1;InvalidateRect(h,nullptr,FALSE);return 0;
    case WM_LBUTTONUP: choose_row(h,popup.selected);return 0;
    case WM_KEYDOWN:
      if (w==VK_ESCAPE) {DestroyWindow(h);return 0;}
      if (w==VK_RETURN||w==VK_SPACE) {choose_row(h,popup.selected<0?0:popup.selected);return 0;}
      if (w==VK_DOWN||w==VK_UP||w==VK_TAB) {
        int delta=w==VK_UP?-1:1;
        popup.selected=popup.selected<0?(delta>0?0:3):(popup.selected+delta+4)%4;
        InvalidateRect(h,nullptr,FALSE);return 0;
      }break;
    case WM_ACTIVATE:
      if(LOWORD(w)!=WA_INACTIVE) popup.activated=true;
      else if(popup.activated){DestroyWindow(h);return 0;}
      break;
    case WM_TIMER: {
      // Windows may reject foreground activation; mouse selection still works.
      POINT p;RECT rc;GetCursorPos(&p);GetWindowRect(h,&rc);
      if(!PtInRect(&rc,p)&&((GetAsyncKeyState(VK_LBUTTON)&0x8000)||(GetAsyncKeyState(VK_RBUTTON)&0x8000))){DestroyWindow(h);return 0;}
      if(GetAsyncKeyState(VK_ESCAPE)&0x8000){DestroyWindow(h);return 0;}
      return 0;
    }
    case WM_NCDESTROY: KillTimer(h,1);if (popup.window==h) popup.window=nullptr;break;
  }
  return DefWindowProcW(h,msg,w,l);
}
bool ShowCreePopup(HWND tray, HWND target) {
  HIGHCONTRASTW hc={sizeof(hc)};
  if ((SystemParametersInfoW(SPI_GETHIGHCONTRAST,sizeof(hc),&hc,0) &&
       (hc.dwFlags&HCF_HIGHCONTRASTON)) || (GetKeyState(VK_CONTROL)&0x8000))
    return false;
  if (popup.window) {DestroyWindow(popup.window);return true;}
  HINSTANCE module=GetModuleHandleW(nullptr);
  HMENU menu=LoadMenuW(module,MAKEINTRESOURCEW(IDR_MENU_POPUP));
  if (!menu) return false;
  HMENU sub=GetSubMenu(menu,0);
  bool labels_ok=sub!=nullptr;
  for (int i=0;i<4&&labels_ok;++i) {
    wchar_t label[128]={};
    labels_ok=GetMenuStringW(sub,popup.ids[i],label,128,MF_BYCOMMAND)>0;
    popup.labels[i]=label;
  }
  DestroyMenu(menu);
  if (!labels_ok) return false;
  WNDCLASSW wc={};wc.style=CS_DROPSHADOW;wc.lpfnWndProc=CreePopupProc;
  wc.hInstance=module;wc.hCursor=LoadCursorW(nullptr,IDC_ARROW);wc.lpszClassName=L"CreeIME.RoundedTrayMenu";
  if (!RegisterClassW(&wc)&&GetLastError()!=ERROR_CLASS_ALREADY_EXISTS) return false;
  POINT p;GetCursorPos(&p);
  HMONITOR monitor=MonitorFromPoint(p,MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi={sizeof(mi)};if(!GetMonitorInfoW(monitor,&mi))return false;
  popup.dpi=96;
  HDC screen=GetDC(nullptr);if(screen){popup.dpi=GetDeviceCaps(screen,LOGPIXELSX);ReleaseDC(nullptr,screen);}
  // Per-monitor DPI when available, without an additional import-library dependency.
  HMODULE shcore=LoadLibraryExW(L"shcore.dll",nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
  if(shcore){using GetDpi=HRESULT(WINAPI*)(HMONITOR,int,UINT*,UINT*);
    auto fn=reinterpret_cast<GetDpi>(GetProcAddress(shcore,"GetDpiForMonitor"));
    UINT dx=96,dy=96;if(fn&&SUCCEEDED(fn(monitor,0,&dx,&dy)))popup.dpi=static_cast<int>(dx);FreeLibrary(shcore);}
  popup.row=px(38);popup.pad=px(10);popup.selected=-1;popup.target=target;popup.activated=false;
  DWORD light=1, size=sizeof(light);
  RegGetValueW(HKEY_CURRENT_USER,L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"AppsUseLightTheme",RRF_RT_REG_DWORD,nullptr,&light,&size);
  popup.dark=light==0;
  const int width=px(218),height=popup.row*4+popup.pad*2;
  int x=p.x-width/2,y=p.y-height-px(5);
  if(y<mi.rcWork.top)y=p.y+px(5);
  if(x<mi.rcWork.left)x=mi.rcWork.left;if(x+width>mi.rcWork.right)x=mi.rcWork.right-width;
  if(y<mi.rcWork.top)y=mi.rcWork.top;if(y+height>mi.rcWork.bottom)y=mi.rcWork.bottom-height;
  HWND h=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_TOPMOST,wc.lpszClassName,L"Cree IME",
      WS_POPUP,x,y,width,height,tray,nullptr,module,nullptr);
  if(!h)return false;
  popup.window=h;
  HRGN region=CreateRoundRectRgn(0,0,width+1,height+1,px(40),px(40));
  if(region&&!SetWindowRgn(h,region,FALSE))DeleteObject(region);
  ShowWindow(h,SW_SHOWNOACTIVATE);
  if(SetForegroundWindow(h)){popup.activated=true;SetFocus(h);}
  SetTimer(h,1,80,nullptr);
  UpdateWindow(h);return true;
}
}
void WeaselTrayIcon::CustomizeMenu(HMENU hMenu) {}
LRESULT WeaselTrayIcon::OnTrayNotification(WPARAM wParam, LPARAM lParam) {
  if(wParam==m_tnd.uID && LOWORD(lParam)==WM_RBUTTONUP &&
     GetTargetWnd() && ShowCreePopup(GetSafeHwnd(),GetTargetWnd())) return 1;
  return CSystemTray::OnTrayNotification(wParam,lParam);
}

BOOL WeaselTrayIcon::Create(HWND hTargetWnd) {
  HMODULE hModule = GetModuleHandle(NULL);
  CIcon icon;
  icon.LoadIconW(IDI_WEASEL);
  BOOL bRet =
      CSystemTray::Create(hModule, NULL, WM_WEASEL_TRAY_NOTIFY,
                          get_weasel_ime_name().c_str(), icon, IDR_MENU_POPUP);
  if (hTargetWnd) {
    SetTargetWnd(hTargetWnd);
  }
  if (!m_style.display_tray_icon) {
    RemoveIcon();
  } else {
    AddIcon();
  }
  return bRet;
}

void WeaselTrayIcon::DeploymentNotice(DWORD result) {SetDeployNotice(result);}
void WeaselTrayIcon::Refresh() {
  if (!m_style.display_tray_icon &&
      !m_status.disabled)  // display notification when deploying
  {
    if (m_mode != INITIAL) {
      RemoveIcon();
      m_mode = INITIAL;
    }
    // EndMaintenance delivers the terminal/close event for the existing window.
    m_disabled = false;
    return;
  }
  WeaselTrayMode mode = m_status.disabled     ? DISABLED
                        : m_status.ascii_mode ? ASCII
                                              : ZHUNG;
  /* change icon, when
          1,mode changed
          2,icon changed
          3,both m_schema_zhung_icon and m_style.current_zhung_icon empty(for
     initialize) 4,both m_schema_ascii_icon and m_style.current_ascii_icon
     empty(for initialize)
  */
  if (mode != m_mode || m_schema_zhung_icon != m_style.current_zhung_icon ||
      (m_schema_zhung_icon.empty() && m_style.current_zhung_icon.empty()) ||
      m_schema_ascii_icon != m_style.current_ascii_icon ||
      (m_schema_ascii_icon.empty() && m_style.current_ascii_icon.empty())) {
    ShowIcon();
    m_mode = mode;
    m_schema_zhung_icon = m_style.current_zhung_icon;
    m_schema_ascii_icon = m_style.current_ascii_icon;
    // Tray is the product entry, not a second Chinese/English indicator.
    SetIcon(mode == DISABLED ? IDI_RELOAD : IDI_WEASEL);

    if (mode_label[mode] && m_disabled == false) {
      SetTooltipText(L"Cree IME - 正在修改配置中");
      SetDeployNotice(3);
      m_disabled = true;
    }
    if (m_mode != DISABLED) {
      if(m_disabled) SetTooltipText(get_weasel_ime_name().c_str());
      m_disabled = false;
    }
  } else if (!Visible()) {
    ShowIcon();
  }
}
