// Synthetic Win32 loops only. Never run or attach to the installed settings app.
using System;
using System.Runtime.InteropServices;
using System.Threading;
public static class ClosedSettingsWindow {
    [StructLayout(LayoutKind.Sequential)]
    struct Message { public IntPtr hwnd; public uint id; public UIntPtr w; public IntPtr l; public uint time; public int x,y; public uint extra; }
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]
    static extern IntPtr CreateWindowExW(int style,string type,string title,int flags,int x,int y,int w,int h,
                                         IntPtr parent,IntPtr menu,IntPtr module,IntPtr data);
    [DllImport("user32.dll")] static extern UIntPtr SetTimer(IntPtr hwnd,UIntPtr id,uint duration,IntPtr proc);
    [DllImport("user32.dll")] static extern int GetMessageW(out Message msg,IntPtr hwnd,uint lo,uint hi);
    [DllImport("user32.dll")] static extern IntPtr DispatchMessageW(ref Message msg);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr hwnd);
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
    struct Class {
        public uint style;
        public IntPtr proc;
        public int clsExtra,wndExtra;
        public IntPtr instance,icon,cursor,background,menu;
        public string name;
    }
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern IntPtr GetModuleHandleW(string module);
    [DllImport("kernel32.dll",CharSet=CharSet.Ansi,ExactSpelling=true)] static extern IntPtr GetProcAddress(IntPtr module,string name);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern ushort RegisterClassW(ref Class cls);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]
    static extern IntPtr FindWindowExW(IntPtr parent,IntPtr after,string cls,string name);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w,out int pid);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();

    static IntPtr Make(string name,bool messageOnly) {
        var cls=new Class {name=name,instance=GetModuleHandleW(null),
            proc=GetProcAddress(GetModuleHandleW("user32.dll"),"DefWindowProcW")};
        if(cls.proc==IntPtr.Zero || RegisterClassW(ref cls)==0)return IntPtr.Zero;
        return CreateWindowExW(0,name,null,0,0,0,0,0,messageOnly?new IntPtr(-3):IntPtr.Zero,
                               IntPtr.Zero,cls.instance,IntPtr.Zero);
    }

    static bool Helpers(string mode) {
        if(Make("GDI+ Hook Window Class",false)==IntPtr.Zero)return false;
        // User32 may already have created a default IME for this thread.
        IntPtr hwnd=IntPtr.Zero;
        int owner;
        do {
            hwnd=FindWindowExW(IntPtr.Zero,hwnd,"IME",null);
        } while(hwnd!=IntPtr.Zero && GetWindowThreadProcessId(hwnd,out owner)!=GetCurrentThreadId());
        if(hwnd==IntPtr.Zero && Make("IME",false)==IntPtr.Zero)return false;
        return mode!="editor" || Make("Cree test hidden editor",false)!=IntPtr.Zero;
    }

    public static int Main(string[] args) {
        string mode=Environment.GetEnvironmentVariable("CREE_IDLE_FIXTURE");
        IntPtr h;
        if(String.IsNullOrEmpty(mode) || mode=="unknown-pump"){
            h=CreateWindowExW(0,"STATIC",null,0,0,0,0,0,new IntPtr(-3),IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
        }else{
            h=Make("OleMainThreadWndClass",true);
            if(Make("CicMarshalWndClass",true)==IntPtr.Zero ||
               Make("SystemUserAdapterWindowClass",true)==IntPtr.Zero)return 3;
        }
        if(mode=="same-thread"){
            if(!Helpers(mode))return 4;
        }else if(!String.IsNullOrEmpty(mode)){
            var ready=new ManualResetEvent(false);
            bool ok=false;
            var worker=new Thread(delegate(){
                ok=Helpers(mode);
                ready.Set();
                Message m;
                while(GetMessageW(out m,IntPtr.Zero,0,0)>0)DispatchMessageW(ref m);
            });
            worker.IsBackground=true;
            worker.Start();
            if(!ready.WaitOne(3000) || !ok)return 5;
        }
        // The blocked CLI and negative controls must outlive all observation
        // windows, including repeated WMI calls on a busy shared runner.
        if(h==IntPtr.Zero || SetTimer(h,new UIntPtr(1),60000u,IntPtr.Zero)==UIntPtr.Zero)return 1;
        try {
            Message msg;
            while(true) {
                int code=GetMessageW(out msg,IntPtr.Zero,0,0);
                if(code==0)return 0;
                if(code<0 || msg.id==0x0113)return 2;
                DispatchMessageW(ref msg);
            }
        } finally { DestroyWindow(h); }
    }
}
