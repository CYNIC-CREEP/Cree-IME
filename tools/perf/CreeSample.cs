using System;
using System.Diagnostics;
using System.IO;
using System.IO.MemoryMappedFiles;
using System.Runtime.InteropServices;

public static class CreeSample {
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
    [DllImport("user32.dll", SetLastError=true)] static extern uint GetGuiResources(IntPtr p, uint type);
    [DllImport("kernel32.dll")] static extern bool IsWow64Process2(IntPtr p, out ushort process, out ushort system);
    [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(uint rights, bool inherit, int pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr h, IntPtr address, byte[] dest, UIntPtr size, out UIntPtr n);
    public static int Foreground() {
        int id;
        GetWindowThreadProcessId(GetForegroundWindow(), out id);
        return id;
    }
    public static string Arch(int pid) {
        var h=OpenProcess(0x1000,false,pid);
        if(h==IntPtr.Zero) return "unknown";
        try {
            ushort process,system;
            if(!IsWow64Process2(h,out process,out system)) return "unknown";
            switch(process==0?system:process) {
                case 0x8664:return "x64";
                case 0x14c:return "x86";
                case 0xaa64:return "arm64";
                default:return "other";
            }
        } catch (EntryPointNotFoundException) {return "unknown";}
        finally {CloseHandle(h);}
    }
    public static long? Gui(int pid, uint kind) {
        var h=OpenProcess(0x1000,false,pid);
        if(h==IntPtr.Zero) return null;
        try {
            var count=GetGuiResources(h,kind);
            if(count==0) return null; // zero can also mean inaccessible
            return count;
        } finally {CloseHandle(h);}
    }
    public static string Hash(string path) {
        using(var input=File.OpenRead(path))
        using(var hash=System.Security.Cryptography.SHA256.Create())
            return BitConverter.ToString(hash.ComputeHash(input));
    }
    public static long[] Counters(int pid) {
        using(var m=MemoryMappedFile.OpenExisting(@"Local\CreeIME.Perf.v035."+pid,MemoryMappedFileRights.Read))
        using(var v=m.CreateViewAccessor(0,704*8,MemoryMappedFileAccess.Read)) {
            var a=new long[704];
            if(v.ReadArray(0,a,0,a.Length)!=704 || (a[0]!=35 && a[0]!=36 && a[0]!=37 && a[0]!=38 && a[0]!=39 && a[0]!=40 && a[0]!=41 && a[0]!=42 && a[0]!=43 && a[0]!=44)) throw new InvalidDataException();
            return a;
        }
    }
    static string Header(byte[] b) {
        if(BitConverter.ToUInt16(b,0)!=0x5a4d) return null;
        int p=BitConverter.ToInt32(b,60);
        if(p<64 || p>b.Length-92 || BitConverter.ToUInt32(b,p)!=0x4550) return null;
        return String.Format("{0:x4}/{1:x8}/{2:x8}/{3:x8}", BitConverter.ToUInt16(b,p+4),
            BitConverter.ToUInt32(b,p+8), BitConverter.ToUInt32(b,p+80), BitConverter.ToUInt32(b,p+88));
    }
    // Only read the PE header of a known Cree module, never document memory.
    public static string Identity(Process process) {
        try {
            bool seen=false;
            foreach(ProcessModule m in process.Modules) {
                var name=m.ModuleName.ToLowerInvariant();
                if(name!="creeime.dll" && !name.StartsWith("creeime.dll.") &&
                   name!="creeime.ime" && !name.StartsWith("creeime.ime.")) continue;
                seen=true;
                var h=OpenProcess(0x1010,false,process.Id);
                if(h==IntPtr.Zero) return "unknown";
                byte[] ram=new byte[4096], disk=new byte[4096];
                try {
                    UIntPtr n;
                    if(!ReadProcessMemory(h,m.BaseAddress,ram,(UIntPtr)4096,out n) || n.ToUInt64()!=4096) return "unknown";
                } finally {CloseHandle(h);}
                var identity=Header(ram);
                if(identity==null) return "unknown";
                string folder=identity.StartsWith("014c")?"SysWOW64":"System32";
                string file=name.StartsWith("creeime.dll")?"creeime.dll":"creeime.ime";
                string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),folder,file);
                using(var stream=File.OpenRead(path)) if(stream.Read(disk,0,disk.Length)!=4096) return "unknown";
                if(Header(disk)==null) return "unknown";
                if(Header(disk)!=identity) return "stale-header";
            }
            return seen?"matching-header":"not-observed";
        } catch {return "unknown";}
    }
}
