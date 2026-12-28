// Cree IME installer front end. The NSIS engine owns all installation actions.
// Only UI messages cross to the window thread. No timer invents installation progress.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <windowsx.h>
#include <commctrl.h>
#include <shobjidl.h>
#include <objidl.h>
#include <process.h>
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>
using std::min;
using std::max;
#include <gdiplus.h>
#pragma comment(lib,"gdiplus")
#pragma comment(lib,"user32")
#pragma comment(lib,"gdi32")
#pragma comment(lib,"ole32")
#pragma comment(lib,"uuid")
#pragma comment(lib,"comctl32")
#pragma comment(lib,"dwmapi")
#include <dwmapi.h>

namespace {
using namespace Gdiplus;
using std::wstring;
constexpr int W=680,H=450;
constexpr UINT Change=WM_APP+46;
constexpr wchar_t Class[]=L"CreeIME.Setup";
constexpr wchar_t Version[]=L"V0.43 Beta";
constexpr ARGB Ink=0xff102c52, Dim=0xff506784, Blue=0xff1965dc, White=0xffffffff;
enum class Page { Start, License, Busy, Done, Error, Retry };
enum class Mode { Fresh, Upgrade, Remove };
enum Control { Go=1, Close, Terms, Agree, PathBox, Browse, Status, CopyInfo };
struct Update { Page page; wstring description; int progress; };
HINSTANCE module;
HANDLE answer,worker;
HWND window;
bool accepted;

struct UI {
  Mode mode=Mode::Fresh;
  Page page=Page::Start;
  HWND item[CopyInfo+1]{};
  HFONT font=nullptr;
  HBRUSH inputBrush=nullptr;
  float scale=1;
  int hover=0,progress=5,scroll=0,maxScroll=0;
  bool agree=false,keyboard=false;
  wstring path,prior,detail,license;
  int px(float n)const{return static_cast<int>(std::lround(n*scale));}
  bool fresh()const{return mode==Mode::Fresh;}
  bool update()const{return mode==Mode::Upgrade;}
  const wchar_t* verb()const{return fresh()?L"安装":update()?L"更新":L"卸载";}
  wstring title()const{
    switch(page){
      case Page::Start:return verb();
      case Page::License:return L"使用许可";
      case Page::Busy:return wstring(L"正在")+verb();
      case Page::Done:return wstring(verb())+L"完成";
      case Page::Retry:return L"等待退出";
      default:return wstring(L"无法")+verb();
    }
  }
  void show(Page next,const wstring& text=L"");
  void layout();
  void paint(HDC dc,bool print);
  void control(HDC dc,int id,bool down,bool focused);
  void click(int id);
} ui;

void rounded(Graphics& g,Brush& brush,float x,float y,float w,float h,float r,ARGB border=0){
  if(w<=0 || h<=0)return;
  const float d=min(2*r,min(w,h));
  GraphicsPath p;
  p.AddArc(x,y,d,d,180.f,90.f);
  p.AddArc(x+w-d,y,d,d,270.f,90.f);
  p.AddArc(x+w-d,y+h-d,d,d,0.f,90.f);
  p.AddArc(x,y+h-d,d,d,90.f,90.f);
  p.CloseFigure();
  g.FillPath(&brush,&p);
  if(border){Pen pen(Color(border),1.f);g.DrawPath(&pen,&p);}
}
void box(Graphics& g,ARGB c,float x,float y,float w,float h,float r,ARGB border=0){
  SolidBrush b{Color(c)};rounded(g,b,x,y,w,h,r,border);
}
void label(Graphics& g,const wstring& text,float x,float y,float w,float h,float pt,
           ARGB color=Ink,bool bold=false,bool center=false,bool wrap=false,
           const wchar_t* face=L"Microsoft YaHei UI"){
  Gdiplus::Font font(face,pt,bold?FontStyleBold:FontStyleRegular,UnitPixel);
  StringFormat fmt;
  fmt.SetAlignment(center?StringAlignmentCenter:StringAlignmentNear);
  fmt.SetLineAlignment(wrap?StringAlignmentNear:StringAlignmentCenter);
  fmt.SetFormatFlags(wrap?0:StringFormatFlagsNoWrap);
  fmt.SetTrimming(StringTrimmingEllipsisCharacter);
  SolidBrush b{Color(color)};
  g.DrawString(text.c_str(),static_cast<int>(text.size()),&font,RectF(x,y,w,h),&fmt,&b);
}
void line(Graphics& g,ARGB c,float x,float y,float x2,float y2,float width=1.8f){
  Pen pen(Color(c),width);
  pen.SetStartCap(LineCapRound);pen.SetEndCap(LineCapRound);
  g.DrawLine(&pen,x,y,x2,y2);
}
void keycap(Graphics& g,float x,float y,float n,float angle,const wchar_t* s,bool main){
  const auto save=g.Save();
  g.TranslateTransform(x,y);
  g.RotateTransform(angle);
  const float a=-n*.5f;
  for(int k=10;k>0;--k)box(g,0x05082e91,a-k*.7f,a+10-k*.7f,n+k*1.4f,n+k*1.4f,n*.24f+k);
  box(g,main?0xff98ceff:0xff4486ef,a,a+7,n,n,n*.25f);
  LinearGradientBrush fill(PointF(a,a),PointF(-a,-a),Color(main?0xffffffff:0xff86d3ff),
      Color(main?0xffd9edff:0xff4285f5));
  rounded(g,fill,a,a,n,n,n*.25f,0xcde2f5ff);
  label(g,s,a,a-1,n,n,n*.48f,main?0xff2169d1:White,true,true);
  g.Restore(save);
}
void artwork(Graphics& g){
  const auto save=g.Save();
  g.SetClip(RectF(0,0,228,450));
  LinearGradientBrush surface(PointF(0,0),PointF(175,450),Color(0xff266edb),Color(0xff123b9c));
  surface.SetWrapMode(WrapModeTileFlipXY);
  g.FillRectangle(&surface,0,0,228,450);
  // The clipped curves and keycaps are vector shapes at every monitor scale.
  for(int i=0;i<3;i++){
    const float y=242.f+i*32.f;
    GraphicsPath wave;
    wave.AddBezier(-25.f,y,65.f,y+125.f,145.f,y-88.f,263.f,y-28.f);
    wave.AddLine(263.f,y-28.f,263.f,510.f);wave.AddLine(263.f,510.f,-25.f,510.f);wave.CloseFigure();
    LinearGradientBrush b(PointF(-20,y),PointF(195,450),Color(i==0?0x7735c6ff:0x705baaff),
                          Color(i==2?0xb50b3596:0x240c2c8d));
    b.SetWrapMode(WrapModeTileFlipXY);
    g.FillPath(&b,&wave);
  }
  for(int i=0;i<7;i++){
    Pen path(Color(35,220,241,255),1.f);
    const float y=290.f+i*6.f;
    g.DrawBezier(&path,-4.f,y,92.f,y+46.f,164.f,y-87.f,236.f,y-83.f);
  }
  LinearGradientBrush tile(PointF(24,24),PointF(72,72),Color(0xffd1eeff),Color(0xff88c5f6));
  rounded(g,tile,24,24,48,48,13,0xaaf1faff);
  label(g,L"Cree",24,24,48,48,15,0xff113c62,true,true,false,L"Segoe UI");
  label(g,L"Cree IME",82,22,130,52,21,White,true,false,false,L"Segoe UI");
  keycap(g,147,185,81,13,L"A",false);
  keycap(g,88,246,100,-11,L"中",true);
  for(auto a:{PointF(50,160),PointF(182,275),PointF(151,316)}){
    const float r=(a.X==50)?8.f:5.f;
    line(g,0xc0e5f9ff,a.X-r,a.Y,a.X+r,a.Y,2.4f);
    line(g,0xc0e5f9ff,a.X,a.Y-r,a.X,a.Y+r,2.4f);
  }
  label(g,Version,24,384,170,44,14,0xffe3f3ff,false,false,false,L"Segoe UI");
  g.Restore(save);
}

void UI::control(HDC dc,int id,bool down,bool focused){
  RECT rc{};GetClientRect(item[id],&rc);
  const bool enabled=IsWindowEnabled(item[id])!=FALSE,over=hover==id;
  const float w=rc.right/scale,h=rc.bottom/scale;
  Graphics g(dc);
  g.SetSmoothingMode(SmoothingModeAntiAlias);g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
  g.ScaleTransform(scale,scale);
  g.Clear(Color(White));
  wchar_t text[160]{};GetWindowTextW(item[id],text,_countof(text));
  if(id==Go){
    LinearGradientBrush fill(PointF(0,0),PointF(w,h),Color(!enabled?0xffb5cdec:down?0xff104db3:over?0xff155ad0:0xff277bef),
                               Color(!enabled?0xff9abcea:over?0xff0b45b7:0xff155ccd));
    rounded(g,fill,1,1,w-2,h-2,13);
    label(g,text,1,down?1.f:0.f,w-2,h,16,White,true,true);
  }else if(id==Close){
    if(over)box(g,0xffedf3fe,1,1,w-2,h-2,10);
    line(g,Dim,w/2-5,h/2-5,w/2+5,h/2+5);
    line(g,Dim,w/2+5,h/2-5,w/2-5,h/2+5);
  }else if(id==Agree){
    const float y=h/2-9;
    box(g,agree?Blue:White,1,y,18,18,5,agree?Blue:over?Blue:0xff9aaec8);
    if(agree){
      line(g,White,5,y+9,9,y+13,2);
      line(g,White,9,y+13,15,y+5,2);
    }
    label(g,text,25,0,w-25,h,14,Dim);
  }else if(id==Terms){
    label(g,text,0,0,w,h,14,over?0xff0644aa:Blue,false,true);
    if(over)line(g,Blue,5,h-6,w-5,h-6,1);
  }else{
    box(g,over?0xffd8e8ff:0xffeef5ff,1,1,w-2,h-2,10);
    label(g,text,1,0,w-2,h,14,Blue,true,true);
  }
  if(focused&&keyboard){
    SolidBrush empty(Color(0,0,0,0));
    rounded(g,empty,3,3,w-6,h-6,9,id==Go?0xaaffffff:0x884584db);
  }
}

void UI::paint(HDC dc,bool print){
  RECT r{};GetClientRect(window,&r);
  if(!r.right||!r.bottom)return;
  HDC mem=CreateCompatibleDC(dc);
  HBITMAP image=CreateCompatibleBitmap(dc,r.right,r.bottom);
  HGDIOBJ old=SelectObject(mem,image);
  {
    Graphics g(mem);
    g.Clear(Color(White));g.ScaleTransform(scale,scale);
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
    artwork(g);
    auto heading=[&](const wstring& s){label(g,s,262,55,380,50,26,Ink,true);};
    auto note=[&](const wstring& s){label(g,s,263,114,381,72,15,Dim,false,false,true);};
    if(page==Page::Start){
      if(fresh()){
        heading(L"安装 Cree IME");
        note(L"为 Windows 安装中文输入法和设置中心。");
        label(g,L"安装位置",263,164,380,30,14,Ink,true);
        box(g,0xfff5f8fd,264,199,296,44,11,GetFocus()==item[PathBox]?Blue:0xffd8e4f3);
        if(!detail.empty())label(g,detail,264,250,380,44,13,0xffb24138,false,false,true);
      }else{
        heading(update()?L"更新 Cree IME":L"卸载 Cree IME");
        note(update()?L"请先保存正在编辑的内容。继续后，安装程序会自动关闭旧版设置窗口和输入服务。":
                      L"仅移除本机的输入法程序。个人词库、姓名和设置会保留在当前用户目录。");
        box(g,0xfff1f6ff,264,189,380,111,16);
        if(update()){
          label(g,prior,284,203,133,42,22,Dim,true);
          line(g,Blue,414,224,440,224,2);
          line(g,Blue,433,217,440,224,2);line(g,Blue,433,231,440,224,2);
          label(g,Version,463,203,166,42,22,Blue,true);
          label(g,L"更新前会备份词库、姓名和个人设置。",284,249,350,34,14,Dim);
        }else{
          label(g,L"将移除的程序",284,202,336,34,15,Ink,true);
          label(g,path,284,241,336,50,14,Dim,false,false,true);
        }
      }
    }else if(page==Page::License){
      heading(L"使用许可");
      box(g,0xfff5f8fd,264,116,380,219,12,0xffdce6f3);
      const auto saved=g.Save();
      g.SetClip(RectF(278,128,346,194));
      Gdiplus::Font lf(L"Segoe UI",13.f,FontStyleRegular,UnitPixel);
      StringFormat fmt;fmt.SetFormatFlags(StringFormatFlagsLineLimit);
      SolidBrush dark{Color(Dim)};
      RectF target(278,128.f-scroll,344,50000),extent;
      g.MeasureString(license.c_str(),-1,&lf,target,&fmt,&extent);
      maxScroll=max(0,static_cast<int>(std::ceil(extent.Height))-191);
      g.DrawString(license.c_str(),-1,&lf,target,&fmt,&dark);
      g.Restore(saved);
      if(maxScroll){
        box(g,0xffdae6f5,632,128,4,194,2);
        box(g,0xff669ee7,632,128+166.f*scroll/maxScroll,4,28,2);
      }
    }else if(page==Page::Busy){
      heading(wstring(L"正在")+verb()+L" Cree IME");
      note(L"完成前请不要关闭电脑。");
      label(g,detail,264,192,380,48,16,Ink,true,false,true);
      box(g,0xffe7f0fd,264,248,380,10,5);
      LinearGradientBrush b(PointF(264,248),PointF(644,248),Color(0xff2276f0),Color(0xff31abe9));
      rounded(g,b,264,248,3.8f*progress,10,5);
      if(mode!=Mode::Remove){
        const wchar_t* steps[]={L"准备",L"安装组件",L"部署词库",L"检查服务"};
        const int phases[]={5,40,70,88};
        for(int i=0;i<4;++i){
          float x=264.f+float(i)*99;
          bool active=progress>=phases[i];
          box(g,active?Blue:0xffc6d6eb,x,294,7,7,3.5f);
          label(g,steps[i],x+13,282,71,31,13,active?Blue:Dim,active);
        }
      }
    }else if(page==Page::Done){
      box(g,0xffe4f1ff,264,62,65,65,32);
      line(g,Blue,281,95,292,105,4);line(g,Blue,292,105,312,83,4);
      label(g,wstring(verb())+L"完成",262,144,380,47,27,Ink,true);
      label(g,detail,263,202,381,111,15,Dim,false,false,true);
    }else{
      heading(title());
      label(g,detail,263,119,381,199,15,Dim,false,false,true);
    }
  }
  if(print){
    for(int id:{Go,Close,Terms,Agree,PathBox,Browse,CopyInfo}){
      HWND child=item[id]; if(!IsWindowVisible(child))continue;
      RECT pos{};GetWindowRect(child,&pos);MapWindowPoints(nullptr,window,(POINT*)&pos,2);
      int saved=SaveDC(mem);SetViewportOrgEx(mem,pos.left,pos.top,nullptr);
      IntersectClipRect(mem,0,0,pos.right-pos.left,pos.bottom-pos.top);
      if(id==PathBox)SendMessageW(child,WM_PRINTCLIENT,(WPARAM)mem,PRF_CLIENT|PRF_ERASEBKGND);
      else control(mem,id,false,false);
      RestoreDC(mem,saved);
    }
  }
  BitBlt(dc,0,0,r.right,r.bottom,mem,0,0,SRCCOPY);
  SelectObject(mem,old);DeleteObject(image);DeleteDC(mem);
}

void UI::layout(){
  auto place=[&](int id,int x,int y,int w,int h){
    SetWindowPos(item[id],nullptr,px(float(x)),px(float(y)),px(float(w)),px(float(h)),
                 SWP_NOZORDER|SWP_NOACTIVATE);
  };
  place(Go,264,362,380,48);place(Close,631,12,36,36);
  place(Agree,264,293,133,32);place(Terms,397,293,104,32);
  place(PathBox,277,209,270,24);place(Browse,570,199,74,44);
  place(CopyInfo,264,310,145,37);
  auto freshFont=CreateFontW(-px(15),0,0,0,FW_NORMAL,FALSE,FALSE,FALSE,DEFAULT_CHARSET,
      OUT_DEFAULT_PRECIS,CLIP_DEFAULT_PRECIS,CLEARTYPE_QUALITY,DEFAULT_PITCH,L"Microsoft YaHei UI");
  SendMessageW(item[PathBox],WM_SETFONT,(WPARAM)freshFont,TRUE);
  if(font)DeleteObject(font);
  font=freshFont;
  const int radius=max(4,px(21));
  SetWindowRgn(window,CreateRoundRectRgn(0,0,px(W)+1,px(H)+1,radius,radius),TRUE);
}

void UI::show(Page next,const wstring& text){
  page=next;detail=text;hover=0;
  bool setup=page==Page::Start && fresh();
  const bool busy=page==Page::Busy;
  wstring caption=wstring(L"Cree IME ")+Version+L" - "+title();
  const wstring status=(page==Page::Start && update())?prior+L" → "+Version:detail;
  SetWindowTextW(item[Status],status.c_str());
  for(int id:{Agree,Terms,PathBox,Browse})ShowWindow(item[id],setup?SW_SHOWNA:SW_HIDE);
  ShowWindow(item[Close],busy?SW_HIDE:SW_SHOWNA);
  ShowWindow(item[CopyInfo],page==Page::Error?SW_SHOWNA:SW_HIDE);
  ShowWindow(item[Go],busy?SW_HIDE:SW_SHOWNA);
  const wstring action=next==Page::License?L"返回":next==Page::Error?L"关闭":next==Page::Retry?L"重试":
      next==Page::Done?L"完成":wstring(L"立即")+verb();
  SetWindowTextW(item[Go],action.c_str());
  EnableWindow(item[Go],!busy&&(!setup||agree));
  SetWindowTextW(window,caption.c_str());
  if(IsWindowVisible(window))SetFocus(busy?window:setup&&!agree?item[Agree]:item[Go]);
  RedrawWindow(window,nullptr,nullptr,RDW_INVALIDATE|RDW_UPDATENOW|RDW_ALLCHILDREN);
}
void endUI(bool ok){
  accepted=ok;
  DestroyWindow(window);
}
void UI::click(int id){
  if(page==Page::Busy)return;
  if(id==Close){
    if(page==Page::License){show(Page::Start);return;}
    endUI(false);return;
  }
  if(id==CopyInfo && page==Page::Error){
    if(OpenClipboard(window)){
      const auto bytes=(detail.size()+1)*sizeof(wchar_t);
      HGLOBAL block=GlobalAlloc(GMEM_MOVEABLE,bytes);
      void* target=block?GlobalLock(block):nullptr;
      if(target){
        memcpy(target,detail.c_str(),bytes);GlobalUnlock(block);
        if(EmptyClipboard() && SetClipboardData(CF_UNICODETEXT,block)){
          block=nullptr;SetWindowTextW(item[CopyInfo],L"已复制");
        }
      }
      if(block)GlobalFree(block);
      CloseClipboard();
    }
    return;
  }
  if(page==Page::Start && fresh()){
    if(id==Agree){
      agree=!agree;
      EnableWindow(item[Go],agree);
      InvalidateRect(item[Agree],nullptr,FALSE);
      return;
    }
    if(id==Terms){scroll=0;show(Page::License);return;}
    if(id==Browse){
      IFileOpenDialog* dialog=nullptr;
      if(SUCCEEDED(CoCreateInstance(CLSID_FileOpenDialog,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&dialog)))){
        DWORD options=0;dialog->GetOptions(&options);
        dialog->SetOptions(options|FOS_PICKFOLDERS|FOS_FORCEFILESYSTEM|FOS_PATHMUSTEXIST|FOS_DONTADDTORECENT);
        dialog->SetTitle(L"选择安装位置的上级文件夹");
        IShellItem* chosen=nullptr;
        if(SUCCEEDED(dialog->Show(window))&&SUCCEEDED(dialog->GetResult(&chosen))){
          PWSTR dir=nullptr;
          if(SUCCEEDED(chosen->GetDisplayName(SIGDN_FILESYSPATH,&dir))){
            wstring selected(dir);CoTaskMemFree(dir);
            if(!selected.empty()&&selected.back()!=L'\\')selected+=L"\\";
            selected+=L"Cree IME";
            if(selected.size()<=180)SetWindowTextW(item[PathBox],selected.c_str());
            else show(Page::Start,L"路径太长，请选择更短的路径。");
          }
          chosen->Release();
        }
        dialog->Release();
      }
      return;
    }
  }
  if(id!=Go)return;
  if(page==Page::Done||page==Page::Error){endUI(true);return;}
  if(page==Page::License){show(Page::Start);return;}
  if(page==Page::Start&&fresh()){
    if(!agree)return;
    wchar_t value[256]{};GetWindowTextW(item[PathBox],value,_countof(value));
    if(!*value || wcslen(value)>180){show(Page::Start,L"请输入有效的安装目录，最多 180 个字符。");return;}
    path=value;
  }
  accepted=true;
  show(Page::Busy,page==Page::Retry?L"正在重新检查运行状态":L"正在检查安装环境");
  SetEvent(answer);
}

void scrollLicense(int dy){
  ui.scroll=std::clamp(ui.scroll+dy,0,ui.maxScroll);
  InvalidateRect(window,nullptr,FALSE);
}
LRESULT CALLBACK actionProc(HWND h,UINT msg,WPARAM wp,LPARAM lp,UINT_PTR,DWORD_PTR){
  const int id=GetDlgCtrlID(h);
  if(msg==WM_MOUSEMOVE && id!=PathBox && ui.hover!=id){
    ui.hover=id;
    TRACKMOUSEEVENT t{sizeof(t),TME_LEAVE,h,0};TrackMouseEvent(&t);InvalidateRect(h,nullptr,FALSE);
  }
  if(msg==WM_MOUSELEAVE&&ui.hover==id){ui.hover=0;InvalidateRect(h,nullptr,FALSE);}
  if(msg==WM_SETFOCUS||msg==WM_KILLFOCUS)InvalidateRect(window,nullptr,FALSE);
  if(msg==BM_SETSTYLE && id!=PathBox){
    // IsDialogMessage must never convert owner-drawn controls into a
    // standard default button while focus moves between pages.
    if(lp)InvalidateRect(h,nullptr,FALSE);
    return 0;
  }
  if(msg==WM_SETCURSOR&&id!=PathBox&&IsWindowEnabled(h)){SetCursor(LoadCursorW(nullptr,IDC_HAND));return TRUE;}
  return DefSubclassProc(h,msg,wp,lp);
}
LRESULT CALLBACK procedure(HWND h,UINT msg,WPARAM wp,LPARAM lp){
  switch(msg){
    case WM_NCHITTEST:{
      POINT p{GET_X_LPARAM(lp),GET_Y_LPARAM(lp)};ScreenToClient(h,&p);
      if(p.y<ui.px(48)&&p.x<ui.px(625))return HTCAPTION;
      return HTCLIENT;
    }
    case WM_DPICHANGED:{
      auto* rect=reinterpret_cast<RECT*>(lp);
      ui.scale=HIWORD(wp)/96.f;
      MONITORINFO m{sizeof(m)};
      if(GetMonitorInfoW(MonitorFromRect(rect,MONITOR_DEFAULTTONEAREST),&m)){
        ui.scale=min(ui.scale,min((m.rcWork.right-m.rcWork.left-16.f)/W,(m.rcWork.bottom-m.rcWork.top-16.f)/H));
      }
      SetWindowPos(h,nullptr,rect->left,rect->top,ui.px(W),ui.px(H),SWP_NOZORDER|SWP_NOACTIVATE);
      if(ui.item[Go])ui.layout();return 0;
    }
    case WM_COMMAND:
      if(HIWORD(wp)==BN_CLICKED)ui.click(LOWORD(wp));
      return 0;
    case WM_MOUSEWHEEL:
      if(ui.page==Page::License)scrollLicense(-GET_WHEEL_DELTA_WPARAM(wp)*60/WHEEL_DELTA);
      return 0;
    case WM_LBUTTONDOWN:
      if(ui.page==Page::License&&GET_X_LPARAM(lp)>=ui.px(615)&&GET_Y_LPARAM(lp)>ui.px(115)&&GET_Y_LPARAM(lp)<ui.px(332)){
        SetCapture(h);scrollLicense(int((GET_Y_LPARAM(lp)/ui.scale-142)*ui.maxScroll/166.f)-ui.scroll);
      }
      return 0;
    case WM_MOUSEMOVE:
      if(ui.page==Page::License&&GetCapture()==h)scrollLicense(int((GET_Y_LPARAM(lp)/ui.scale-142)*ui.maxScroll/166.f)-ui.scroll);
      return 0;
    case WM_LBUTTONUP:if(GetCapture()==h)ReleaseCapture();return 0;
    case WM_CLOSE:ui.click(Close);return 0;
    case WM_DESTROY:PostQuitMessage(0);return 0;
    case WM_ERASEBKGND:return TRUE;
    case WM_PAINT:{PAINTSTRUCT p{};HDC dc=BeginPaint(h,&p);ui.paint(dc,false);EndPaint(h,&p);return 0;}
    case WM_PRINT:case WM_PRINTCLIENT:ui.paint(reinterpret_cast<HDC>(wp),true);return 0;
    case WM_CTLCOLOREDIT:{
      auto dc=reinterpret_cast<HDC>(wp);
      SetBkColor(dc,RGB(245,248,253));SetTextColor(dc,RGB(16,44,82));
      return reinterpret_cast<LRESULT>(ui.inputBrush);
    }
    case WM_DRAWITEM:{
      auto d=reinterpret_cast<DRAWITEMSTRUCT*>(lp);
      if(d->CtlType==ODT_BUTTON){
        ui.control(d->hDC,static_cast<int>(d->CtlID),(d->itemState&ODS_SELECTED)!=0,
                   (d->itemState&ODS_FOCUS)&&!(d->itemState&ODS_NOFOCUSRECT));return TRUE;
      }
      break;
    }
    case Change:{
      const auto* value=reinterpret_cast<const Update*>(lp);
      ui.progress=std::clamp(value->progress,5,100);
      ui.show(value->page,value->description);return 1;
    }
  }
  return DefWindowProcW(h,msg,wp,lp);
}
wstring readTerms(){
  HRSRC res=FindResourceW(module,MAKEINTRESOURCEW(101),RT_RCDATA);
  if(!res)return {};
  auto body=static_cast<const char*>(LockResource(LoadResource(module,res)));
  const DWORD bytes=SizeofResource(module,res);
  if(!body||bytes>256*1024)return {};
  int n=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,body,bytes,nullptr,0);
  if(!n)return {};
  wstring text(n,0);MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,body,bytes,text.data(),n);
  return text;
}

bool initWindow(){
  WNDCLASSEXW type{sizeof(type)};
  type.lpfnWndProc=procedure;type.hInstance=module;type.lpszClassName=Class;
  type.hCursor=LoadCursorW(nullptr,IDC_ARROW);
  type.hIcon=LoadIconW(module,MAKEINTRESOURCEW(102));type.hIconSm=type.hIcon;
  if(!RegisterClassExW(&type))return false;
  POINT pointer{};GetCursorPos(&pointer);
  MONITORINFO monitor{sizeof(monitor)};
  if(!GetMonitorInfoW(MonitorFromPoint(pointer,MONITOR_DEFAULTTONEAREST),&monitor))return false;
  const auto a=monitor.rcWork;
  HDC screen=GetDC(nullptr);ui.scale=GetDeviceCaps(screen,LOGPIXELSX)/96.f;ReleaseDC(nullptr,screen);
  window=CreateWindowExW(WS_EX_APPWINDOW,Class,L"Cree IME",WS_POPUP|WS_CLIPCHILDREN,
      a.left+20,a.top+20,1,1,nullptr,nullptr,module,nullptr);
  if(!window)return false;
  const auto dpi=reinterpret_cast<UINT(WINAPI*)(HWND)>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"),"GetDpiForWindow"));
  if(dpi)ui.scale=dpi(window)/96.f;
  ui.scale=min(ui.scale,min((a.right-a.left-16.f)/W,(a.bottom-a.top-16.f)/H));
  if(ui.scale<.5f)return false;
  SetWindowPos(window,nullptr,(a.left+a.right-ui.px(W))/2,(a.top+a.bottom-ui.px(H))/2,ui.px(W),ui.px(H),SWP_NOZORDER);
  ui.inputBrush=CreateSolidBrush(RGB(245,248,253));
  auto add=[](int id,LPCWSTR cls,LPCWSTR text,DWORD style){
    ui.item[id]=CreateWindowExW(0,cls,text,WS_CHILD|style,0,0,1,1,window,
                               reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)),module,nullptr);
    if(!ui.item[id])return false;
    if(id!=Status&&!SetWindowSubclass(ui.item[id],actionProc,1,0))return false;
    return true;
  };
  constexpr DWORD button=BS_OWNERDRAW|WS_TABSTOP;
  if(!add(PathBox,L"EDIT",ui.path.c_str(),WS_TABSTOP|ES_AUTOHSCROLL)
     ||!add(Browse,L"BUTTON",L"浏览",button)
     ||!add(Agree,L"BUTTON",L"我已阅读并同意",button)
     ||!add(Terms,L"BUTTON",L"《使用许可》",button)
     ||!add(Go,L"BUTTON",L"立即安装",button)
     ||!add(Close,L"BUTTON",L"关闭",button)
     ||!add(Status,L"STATIC",L"",0)
     ||!add(CopyInfo,L"BUTTON",L"复制错误信息",button))return false;
  SendMessageW(ui.item[PathBox],EM_SETLIMITTEXT,240,0);
  ui.layout();
  ui.show(ui.page,ui.detail);
  ShowWindow(window,SW_SHOWNORMAL);
  UpdateWindow(window);SetForegroundWindow(window);
  SetFocus(ui.page==Page::Start&&ui.fresh()?ui.item[Agree]:ui.item[Go]);
  return true;
}
unsigned __stdcall uiLoop(void*){
  const auto dpi=reinterpret_cast<HANDLE(WINAPI*)(HANDLE)>(
       GetProcAddress(GetModuleHandleW(L"user32.dll"),"SetThreadDpiAwarenessContext"));
  if(dpi)dpi(reinterpret_cast<HANDLE>(-4));
  const HRESULT com=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
  ULONG_PTR token=0;GdiplusStartupInput setup;
  if(GdiplusStartup(&token,&setup,nullptr)!=Ok)return 1;
  ui.license=readTerms();
  if(!ui.license.empty() && initWindow()){
    MSG m{};
    while(GetMessageW(&m,nullptr,0,0)>0){
      if(m.message==WM_LBUTTONDOWN)ui.keyboard=false;
      if(m.message==WM_KEYDOWN){
        if(m.wParam==VK_TAB)ui.keyboard=true;
        if(m.wParam==VK_ESCAPE){ui.click(Close);continue;}
        if(m.wParam==VK_RETURN){
          int id=GetDlgCtrlID(GetFocus());
          ui.click(id==Browse||id==Terms||id==Close||id==CopyInfo?id:Go);continue;
        }
        if(ui.page==Page::License){
          if(m.wParam==VK_NEXT||m.wParam==VK_DOWN){scrollLicense(m.wParam==VK_NEXT?178:20);continue;}
          if(m.wParam==VK_PRIOR||m.wParam==VK_UP){scrollLicense(m.wParam==VK_PRIOR?-178:-20);continue;}
          if(m.wParam==VK_HOME||m.wParam==VK_END){scrollLicense(m.wParam==VK_HOME?-50000:50000);continue;}
        }
      }
      if(!IsDialogMessageW(window,&m)){TranslateMessage(&m);DispatchMessageW(&m);}
    }
  }
  if(IsWindow(window))DestroyWindow(window);
  UnregisterClassW(Class,module);
  if(ui.font)DeleteObject(ui.font);
  if(ui.inputBrush)DeleteObject(ui.inputBrush);
  GdiplusShutdown(token);
  if(SUCCEEDED(com))CoUninitialize();
  return 0;
}
bool launch(){
  answer=CreateEventW(nullptr,FALSE,FALSE,nullptr);
  if(!answer)return false;
  worker=reinterpret_cast<HANDLE>(_beginthreadex(nullptr,0,uiLoop,nullptr,0,nullptr));
  if(!worker){CloseHandle(answer);answer=nullptr;}
  return worker!=nullptr;
}
void join(){
  if(worker){WaitForSingleObject(worker,INFINITE);CloseHandle(worker);worker=nullptr;}
  if(answer){CloseHandle(answer);answer=nullptr;}
  window=nullptr;
}
bool choice(){
  HANDLE waits[]={answer,worker};
  if(worker&&WaitForMultipleObjects(2,waits,FALSE,INFINITE)==WAIT_OBJECT_0)return accepted;
  join();return false;
}
void change(Page page,const wstring& detail,int progress=5){
  Update next{page,detail,progress};
  if(window)SendMessageW(window,Change,0,reinterpret_cast<LPARAM>(&next));
}

// Unicode NSIS plug-in ABI. Transfer only explicit arguments and the return
// value. NSIS still performs all validation, extraction and rollback itself.
struct Node { Node* next; wchar_t text[1]; };
wstring pop(Node** stack){
  if(!stack||!*stack)return {};
  auto top=*stack;*stack=top->next;wstring value=top->text;GlobalFree(top);return value;
}
void push(Node** stack,int size,const wstring& result){
  auto top=static_cast<Node*>(GlobalAlloc(GPTR,sizeof(Node)+size*sizeof(wchar_t)));
  if(!top)return;
  lstrcpynW(top->text,result.c_str(),size);top->next=*stack;*stack=top;
}
}
BOOL WINAPI DllMain(HINSTANCE instance,DWORD reason,LPVOID){
  if(reason==DLL_PROCESS_ATTACH)module=instance;
  return TRUE;
}
#define ENTRY(name) extern "C" void __cdecl name(HWND,int size,wchar_t*,Node** stack,void*)
ENTRY(Open){
  const auto mode=pop(stack);
  ui.mode=mode==L"remove"?Mode::Remove:mode==L"update"?Mode::Upgrade:Mode::Fresh;
  ui.prior=pop(stack);ui.path=pop(stack);
  const bool confirmed=launch()&&choice();
  push(stack,size,confirmed?ui.path:L"");
}
ENTRY(Stage){
  const auto pct=pop(stack);
  change(Page::Busy,pop(stack),_wtoi(pct.c_str()));
}
ENTRY(ChooseAgain){
  change(Page::Start,pop(stack));
  push(stack,size,choice()?ui.path:L"");
}
ENTRY(Retry){
  change(Page::Retry,pop(stack));
  push(stack,size,choice()?L"retry":L"cancel");
}
ENTRY(Finish){
  const auto mode=pop(stack);const auto text=pop(stack);
  Page page=mode==L"ok"?Page::Done:Page::Error;
  if(worker)change(page,text,100);
  else{ui.page=page;ui.detail=text;launch();}
  join();
}
