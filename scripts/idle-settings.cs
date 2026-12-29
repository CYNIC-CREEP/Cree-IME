// Used only by the verified installer, for a GUI process whose last window
// has already disappeared. WM_QUIT is a request to the original event loop.
using System;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Threading;

public sealed class CreeIdleSettings {
    delegate bool Enumerate(IntPtr hwnd, IntPtr arg);
    [DllImport("user32.dll")] static extern bool EnumWindows(Enumerate cb, IntPtr arg);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern IntPtr FindWindowExW(IntPtr parent, IntPtr after, string cls, string name);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out int pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]
    static extern int GetClassNameW(IntPtr hwnd,StringBuilder buffer,int length);
    [DllImport("user32.dll")] static extern bool PostThreadMessageW(uint tid, uint msg, UIntPtr param, IntPtr data);

    readonly int session;
    readonly string exe;
    readonly string modelLock;
    readonly string namesLock;
    string lastState;
    long quietSince;
    bool requested;
    readonly Stopwatch clock=Stopwatch.StartNew();

    public CreeIdleSettings(string target, int desktop, string profile) {
        exe=Path.Combine(target,"CreeIMESettings.exe");
        session=desktop;
        modelLock=Path.Combine(profile,"cree-model-transfer.lock");
        namesLock=Path.Combine(profile,"cree-names.lock");
    }

    static string ClassName(IntPtr hwnd) {
        var buffer=new StringBuilder(256);
        int n=GetClassNameW(hwnd,buffer,buffer.Capacity);
        return n>0 && n<buffer.Capacity-1 ? buffer.ToString() : null;
    }

    static bool MessageLoopOnly(int pid,uint thread,out string windows) {
        // V0.44 can leave two invisible OS helpers on one secondary thread.
        // Only accept this exact pair and the observed main-thread COM pump.
        // A hidden editor, dialog, unknown class or different owner vetoes exit.
        windows=null;
        uint helper=0;
        IntPtr hook=IntPtr.Zero,ime=IntPtr.Zero;
        if(!EnumWindows(delegate(IntPtr hwnd,IntPtr arg) {
            int owner;
            uint tid=GetWindowThreadProcessId(hwnd,out owner);
            if(tid==0)return false;
            if(owner!=pid)return true;
            if(IsWindowVisible(hwnd) || tid==thread || (helper!=0 && helper!=tid))return false;
            helper=tid;
            switch(ClassName(hwnd)) {
                case "GDI+ Hook Window Class":
                    if(hook!=IntPtr.Zero)return false;
                    hook=hwnd;return true;
                case "IME":
                    if(ime!=IntPtr.Zero)return false;
                    ime=hwnd;return true;
                default:return false;
            }
        },IntPtr.Zero))return false;
        if(helper!=0 && (hook==IntPtr.Zero || ime==IntPtr.Zero))return false;
        IntPtr ole=IntPtr.Zero,marshal=IntPtr.Zero,system=IntPtr.Zero;
        IntPtr last=IntPtr.Zero;
        for(int i=0;i<4096;++i) {
            last=FindWindowExW(new IntPtr(-3),last,null,null);
            if(last==IntPtr.Zero){
                if(ole==IntPtr.Zero || marshal==IntPtr.Zero || system==IntPtr.Zero)return false;
                windows=helper+"/"+hook+"/"+ime+"/"+ole+"/"+marshal+"/"+system;
                return true;
            }
            int owner;
            uint tid=GetWindowThreadProcessId(last,out owner);
            if(tid==0)return false;
            if(owner!=pid)continue;
            if(helper==0){
                // Preserve the original no-top-level-window case.
                if(tid!=thread)continue;
                windows=last.ToString();
                return true;
            }
            if(tid!=thread || IsWindowVisible(last))return false;
            switch(ClassName(last)) {
                case "OleMainThreadWndClass":
                    if(ole!=IntPtr.Zero)return false;
                    ole=last;break;
                case "CicMarshalWndClass":
                    if(marshal!=IntPtr.Zero)return false;
                    marshal=last;break;
                case "SystemUserAdapterWindowClass":
                    if(system!=IntPtr.Zero)return false;
                    system=last;break;
                default:return false;
            }
        }
        return false;
    }

    // Return an activity fingerprint, never a command line or input content.
    string Snapshot(Process app,out uint thread,out string windows) {
        thread=0;
        windows=null;
        app.Refresh();
        if(app.HasExited || app.SessionId!=session || app.MainWindowHandle!=IntPtr.Zero ||
           !String.Equals(app.MainModule.FileName,exe,StringComparison.OrdinalIgnoreCase) ||
           DateTime.UtcNow-app.StartTime.ToUniversalTime()<TimeSpan.FromSeconds(10))return null;
        DateTime first=DateTime.MaxValue;
        foreach(ProcessThread t in app.Threads) {
            if(t.StartTime<first){first=t.StartTime;thread=(uint)t.Id;}
        }
        if(thread==0 || !MessageLoopOnly(app.Id,thread,out windows))return null;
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
                      row["ReadOperationCount"]+"/"+row["WriteOperationCount"]+"/"+windows;
            }
        }
        return state;
    }

    static bool SameUser(int pid) {
        // Only query the owner of an otherwise eligible, quiet GUI. Projected
        // WMI rows lack an object path on Windows PowerShell 5.1.
        using(var identity=WindowsIdentity.GetCurrent())
        using(var instance=new ManagementObject("Win32_Process.Handle='"+pid+"'"))
        using(var result=instance.InvokeMethod("GetOwnerSid",null,null)){
            return result!=null && result["ReturnValue"]!=null && Convert.ToUInt32(result["ReturnValue"])==0 &&
                   identity.User!=null && identity.User.Value==(result["Sid"] as string);
        }
    }

    static bool Marker(string name) {
        try {
            using(Mutex.OpenExisting(name,MutexRights.Synchronize))return true;
        }catch(WaitHandleCannotBeOpenedException){return false;}
    }

    static bool Unlocked(string file) {
        try{
            if((File.GetAttributes(file)&FileAttributes.ReparsePoint)!=0)return false;
            using(File.Open(file,FileMode.Open,FileAccess.Read,FileShare.None))return true;
        }catch(FileNotFoundException){return true;}
    }

    public bool Observe(Process app) {
        if(requested)return false;
        try {
            uint thread;
            string windows;
            string current=Snapshot(app,out thread,out windows);
            if(current==null || current!=lastState) {
                lastState=current;
                quietSince=clock.ElapsedMilliseconds;
                return false;
            }
            if(clock.ElapsedMilliseconds-quietSince<2000)return false;
            // Recheck after the WMI call, including any newly created child,
            // edited data, pending work or changed HWNDs. Only ask the main loop.
            uint finalThread;
            string checkedWindows;
            if(!SameUser(app.Id) || current!=Snapshot(app,out finalThread,out checkedWindows) ||
               finalThread!=thread || Marker("CreeIMESettingsDraft-"+app.Id) ||
               Marker("CreeIMEDeployerMutex") || !Unlocked(modelLock) || !Unlocked(namesLock) ||
               !MessageLoopOnly(app.Id,thread,out checkedWindows) || checkedWindows!=windows || app.HasExited){
                lastState=null;
                return false;
            }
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
