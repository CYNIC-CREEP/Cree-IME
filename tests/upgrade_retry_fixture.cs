// Disposable, file-scoped test processes only. No TSF registration, user
// configuration, IPC endpoints or external applications are involved.
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public static class CreeUpgradeRetryFixture {
    [StructLayout(LayoutKind.Sequential)]
    struct Message {
        public IntPtr hwnd;
        public uint id;
        public UIntPtr w;
        public IntPtr l;
        public uint time;
        public int x, y;
        public uint extra;
    }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern IntPtr CreateWindowExW(int ex, string type, string name, int flags,
        int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr module, IntPtr data);
    [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int n);
    [DllImport("user32.dll")] static extern UIntPtr SetTimer(IntPtr hwnd, UIntPtr id, uint ms, IntPtr proc);
    [DllImport("user32.dll")] static extern int GetMessageW(out Message msg, IntPtr hwnd, uint lo, uint hi);
    [DllImport("user32.dll")] static extern IntPtr DispatchMessageW(ref Message msg);

    public static int Main(string[] args) {
        string root=AppDomain.CurrentDomain.BaseDirectory;
        if (!File.Exists(Path.Combine(root,"only-fixture"))) return 1;
        if (args.Length>0 && args[0]=="/quit") {
            string first=Path.Combine(root,"failed-once");
            if (!File.Exists(first)) {
                File.WriteAllText(first,"1");
                return 3;
            }
            File.WriteAllText(Path.Combine(root,"quit"),"2");
            return 0;
        }
        if (args.Length>0 && args[0]=="server") {
            Stopwatch clock=Stopwatch.StartNew();
            while (clock.ElapsedMilliseconds < 20000) {
                if (File.Exists(Path.Combine(root,"quit"))) return 0;
                Thread.Sleep(40);
            }
            return 2;
        }
        if (args.Length>0 && args[0]=="delayed") Thread.Sleep(1800);
        // Reproduce a visible main HWND without interrupting the user's desktop.
        IntPtr zero=IntPtr.Zero;
        IntPtr win=CreateWindowExW(0x08000080,"STATIC","Cree isolated upgrade",
            unchecked((int)0x80000000),-30000,-30000,1,1,zero,zero,zero,zero);
        if (win==zero || SetTimer(win,new UIntPtr(1),16500,zero)==UIntPtr.Zero) return 1;
        try {
            ShowWindow(win,4);
            ShowWindow(win,4);
            string marker=Path.Combine(root,Process.GetCurrentProcess().Id+".requests");
            int requests=0;
            Message msg;
            for (;;) {
                int code=GetMessageW(out msg,zero,0,0);
                if (code<=0 || msg.id==0x0113) return 2;
                if (msg.id==0x0010) {
                    File.AppendAllText(marker,"1");
                    if (++requests>=2) return 0;
                    continue; // refuse the first WM_CLOSE as if finishing a write
                }
                DispatchMessageW(ref msg);
            }
        } finally { DestroyWindow(win); }
    }
}
