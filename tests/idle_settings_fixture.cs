// A tiny test-only Win32 message loop with no top-level window or WebView.
using System;
using System.Runtime.InteropServices;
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
    public static int Main(string[] args) {
        var h=CreateWindowExW(0,"STATIC",null,0,0,0,0,0,new IntPtr(-3),IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
        if(h==IntPtr.Zero || SetTimer(h,new UIntPtr(1),args.Length==0?45000u:27000u,IntPtr.Zero)==UIntPtr.Zero)return 1;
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
