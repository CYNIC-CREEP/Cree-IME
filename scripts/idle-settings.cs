// Used only by the verified installer, for a GUI process whose last window
// has already disappeared. WM_QUIT is a request to the original event loop.
using System;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;

public sealed class CreeIdleSettings {
    delegate bool Enumerate(IntPtr hwnd, IntPtr arg);
    [DllImport("user32.dll")] static extern bool EnumWindows(Enumerate cb, IntPtr arg);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern IntPtr FindWindowExW(IntPtr parent, IntPtr after, string cls, string name);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out int pid);
    [DllImport("user32.dll")] static extern bool PostThreadMessageW(uint tid, uint msg, UIntPtr param, IntPtr data);

    readonly int session;
    readonly string exe;
    readonly string modelLock;
    string lastState;
    long quietSince;
    bool requested;
    readonly Stopwatch clock=Stopwatch.StartNew();

    public CreeIdleSettings(string target, int desktop, string profile) {
        exe=Path.Combine(target,"CreeIMESettings.exe");
        session=desktop;
        modelLock=Path.Combine(profile,"cree-model-transfer.lock");
    }

    static bool MessageLoopOnly(int pid, uint thread) {
        // MainWindowHandle == 0 alone also describes startup, hidden editors
        // and modal dialogs. Treat any top-level window as a veto.
        if(!EnumWindows(delegate(IntPtr hwnd,IntPtr arg) {
            int owner;
            return GetWindowThreadProcessId(hwnd,out owner)!=0 && owner!=pid;
        },IntPtr.Zero))return false;
        IntPtr last=IntPtr.Zero;
        for(int i=0;i<4096;++i) {
            last=FindWindowExW(new IntPtr(-3),last,null,null);
            if(last==IntPtr.Zero)break;
            int owner;
            if(GetWindowThreadProcessId(last,out owner)==thread && owner==pid)return true;
        }
        return false;
    }

    // Return an activity fingerprint, never a command line or input content.
    string Snapshot(Process app,out uint thread) {
        thread=0;
        app.Refresh();
        if(app.HasExited || app.SessionId!=session || app.MainWindowHandle!=IntPtr.Zero ||
           !String.Equals(app.MainModule.FileName,exe,StringComparison.OrdinalIgnoreCase) ||
           DateTime.UtcNow-app.StartTime.ToUniversalTime()<TimeSpan.FromSeconds(10))return null;
        DateTime first=DateTime.MaxValue;
        foreach(ProcessThread t in app.Threads) {
            if(t.StartTime<first){first=t.StartTime;thread=(uint)t.Id;}
        }
        if(thread==0 || !MessageLoopOnly(app.Id,thread))return null;
        string state=null;
        // Reject WebView2, downloads, helper children, and CLI invocations
        // (deployment, diagnosis, template migration and configuration).
        using(var search=new ManagementObjectSearcher(
            "SELECT ProcessId,CommandLine,ReadOperationCount,WriteOperationCount FROM Win32_Process WHERE ProcessId="
            +app.Id+" OR ParentProcessId="+app.Id)) {
            search.Options.Timeout=TimeSpan.FromSeconds(2);
            using(var rows=search.Get()) foreach(ManagementObject row in rows) using(row) {
                if(Convert.ToInt32(row["ProcessId"])!=app.Id)return null;
                string cmd=(row["CommandLine"] as string ?? "").Trim();
                if(!String.Equals(cmd,"\""+exe+"\"",StringComparison.OrdinalIgnoreCase) &&
                   !String.Equals(cmd,exe,StringComparison.OrdinalIgnoreCase))return null;
                if(row["ReadOperationCount"]==null || row["WriteOperationCount"]==null)return null;
                state=app.StartTime.Ticks+"/"+thread+"/"+app.TotalProcessorTime.Ticks+"/"+
                      row["ReadOperationCount"]+"/"+row["WriteOperationCount"];
            }
        }
        return state;
    }

    public bool Observe(Process app) {
        if(requested)return false;
        try {
            uint thread;
            string current=Snapshot(app,out thread);
            if(current==null || current!=lastState) {
                lastState=current;
                quietSince=clock.ElapsedMilliseconds;
                return false;
            }
            if(clock.ElapsedMilliseconds-quietSince<2000)return false;
            // Existing files only. A held model-transfer lock also vetoes exit.
            if(File.Exists(modelLock)) {
                if((File.GetAttributes(modelLock)&FileAttributes.ReparsePoint)!=0)return false;
                using(File.Open(modelLock,FileMode.Open,FileAccess.Read,FileShare.None)){}
            }
            app.Refresh();
            if(app.HasExited || !MessageLoopOnly(app.Id,thread))return false;
            requested=PostThreadMessageW(thread,0x0012,UIntPtr.Zero,IntPtr.Zero);
            return requested;
        } catch(Exception) {
            // No permission, changing process or unavailable WMI: wait and
            // report the blocker instead of assuming the process is idle.
            lastState=null;
            return false;
        }
    }
}
