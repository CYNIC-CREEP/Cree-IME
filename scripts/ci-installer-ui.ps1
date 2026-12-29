# Exercise the installed product or a payload-free build of its own native
# wizard. Only a window in the process started here can receive input.
param([Parameter(Mandatory=$true)][ValidateSet('fresh','upgrade','header-probe')][string]$Scenario)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable hosted Windows runner required'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'ci-service.ps1')
$out=Join-Path $root 'installer-ui-evidence'
New-Item -ItemType Directory -Force $out|Out-Null
Start-Transcript -Path (Join-Path $out 'capture.log')
Add-Type -AssemblyName System.Drawing
$refs=@('System.Drawing')
if($PSVersionTable.PSEdition -eq 'Core'){
  $refs=@('System.Drawing.Common','System.Drawing.Primitives','System.Collections','System.ComponentModel.Primitives','System.ComponentModel.TypeConverter','System.Private.Windows.Core','System.Private.Windows.GdiPlus','System.Runtime.InteropServices') |
    ForEach-Object { Join-Path $PSHOME ($_+'.dll') } | Where-Object { Test-Path -LiteralPath $_ }
}
Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Collections.Generic;
using System.Text;
using System.Runtime.InteropServices;
public static class CreeWindow {
 [StructLayout(LayoutKind.Sequential)] private struct RECT {public int L,T,R,B;}
 private delegate bool EnumProc(IntPtr h,IntPtr data);
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p,IntPtr x);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h,uint m,UIntPtr w,StringBuilder l,uint f,uint t,out UIntPtr result);
 [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h,int id);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder name,int capacity);
 [DllImport("user32.dll",EntryPoint="GetWindowLongW")] static extern int GetStyle(IntPtr h,int index);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h,IntPtr dc,uint f);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
 public static void Init(){SetProcessDPIAware();}
 static string ClassName(IntPtr h) {
   var name=new StringBuilder(128);
   GetClassName(h,name,name.Capacity);
   return name.ToString();
 }
 public static bool IsWizard(IntPtr h,int expected){
   uint id;
   return h!=IntPtr.Zero && GetWindowThreadProcessId(h,out id)!=0 && id==(uint)expected &&
     IsWindowVisible(h) && ClassName(h)=="CreeIME.Setup";
 }
 public static IntPtr Find(int pid){
   IntPtr found=IntPtr.Zero;
   bool legacy=false;
   EnumWindows(delegate(IntPtr h,IntPtr x){
     uint owner;
     if(!IsWindowVisible(h)||GetWindowThreadProcessId(h,out owner)==0||owner!=(uint)pid)return true;
     var kind=ClassName(h);
     if(kind=="CreeIME.Setup")found=h;
     if(kind=="#32770")legacy=true;
     return true;
   },IntPtr.Zero);
   if(legacy)throw new Exception("Unexpected visible system dialog in the new installer");
   return found;
 }
 public static string Text(IntPtr h,int id) {
   var control=id==0?h:GetDlgItem(h,id);
   if(control==IntPtr.Zero)return "";
   var text=new StringBuilder(2048); UIntPtr result;
   if(SendMessageTimeout(control,0x000D,(UIntPtr)2048,text,2,300,out result)==IntPtr.Zero)return "";
   return text.ToString();
 }
 public static bool Visible(IntPtr h,int id) {
   var c=GetDlgItem(h,id);
   return c!=IntPtr.Zero && IsWindowVisible(c);
 }
 public static bool Ready(IntPtr h,int id) {
   return IsWindowEnabled(h) && Visible(h,id) && IsWindowEnabled(GetDlgItem(h,id));
 }
 public static void AssertControl(IntPtr h,int id,bool button) {
   var c=GetDlgItem(h,id);
   RECT w,r;
   if(!Visible(h,id)||!GetWindowRect(h,out w)||!GetWindowRect(c,out r)||
      r.L<w.L||r.T<w.T||r.R>w.R||r.B>w.B||r.R-r.L<8||r.B-r.T<8)
     throw new Exception("Missing or clipped installer control "+id);
   string expected=button?"Button":"Edit";
   if(!String.Equals(expected,ClassName(c),StringComparison.OrdinalIgnoreCase))
     throw new Exception("Unexpected class for "+id+": "+ClassName(c));
   if(button && ((GetStyle(c,-16)&15)!=11))throw new Exception("Standard button instead of owner drawing "+id);
   if(!button && ((GetStyle(c,-20)&0x200)!=0 || (GetStyle(c,-16)&0x800000)!=0))
     throw new Exception("System edit border on the custom directory field");
 }
 public static void Click(IntPtr h,int id,int pid) {
   var child=GetDlgItem(h,id);
   uint actual;
   if(!IsWizard(h,pid)||!Ready(h,id)||GetWindowThreadProcessId(child,out actual)==0||actual!=(uint)pid)
     throw new Exception("Button unavailable or wrong owner "+id);
   AssertControl(h,id,true);
   RECT r;
   if(!GetClientRect(child,out r))throw new Exception("No button bounds "+id);
   // Test the real hit target, including the checkbox. Do not bypass its
   // state with WM_COMMAND or move the global mouse pointer.
   var xy=(IntPtr)(((r.B/2)<<16)|(r.R/2));
   if(!PostMessage(child,0x0201,(IntPtr)1,xy)||!PostMessage(child,0x0202,IntPtr.Zero,xy))
     throw new Exception("Unable to press button "+id);
 }
 static int X(Bitmap b,int x){return (int)Math.Round(x*b.Width/680.0);}
 static int Y(Bitmap b,int y){return (int)Math.Round(y*b.Height/450.0);}
 static bool Blue(Color c){return c.B>=135 && c.B-c.R>=42 && c.B-c.G>=10;}
 static bool ActionBlue(Color c){return Blue(c) && c.R<106;}
 static bool LightBlue(Color c){return c.B>192 && c.G>=158 && c.R>=135 && c.R<210 && c.B-c.R>=13 && c.G-c.R>=3;}
 static double Coverage(Bitmap b,int left,int top,int right,int bottom,Predicate<Color> test) {
   int x0=X(b,left),y0=Y(b,top),x1=X(b,right),y1=Y(b,bottom);
   int count=0,total=0;
   for(int y=y0;y<y1;y+=2)for(int x=x0;x<x1;x+=2){
     if(test(b.GetPixel(x,y)))++count;
     ++total;
   }
   return count/(double)Math.Max(total,1);
 }
 // The new header is painted by the product, with no MUI bitmap controls.
 // Locate its actual blue tile inside an expanded search area, then verify
 // square bounds, rounded corners, dark lettering and surrounding padding.
 static void AssertSquareLogo(Bitmap b) {
   int l=X(b,18),t=Y(b,18),r=X(b,79),bottom=Y(b,79);
   int x0=r,y0=bottom,x1=-1,y1=-1;
   for(int y=t;y<bottom;++y)for(int x=l;x<r;++x){
     Color c=b.GetPixel(x,y);
     if(!LightBlue(c))continue;
     x0=Math.Min(x0,x);x1=Math.Max(x1,x);
     y0=Math.Min(y0,y);y1=Math.Max(y1,y);
   }
   int w=x1-x0+1,h=y1-y0+1;
   if(w<X(b,41)||h<Y(b,41)||Math.Abs(w-h)>Math.Max(2,w/15))
     throw new Exception("Expected a square Cree tile; found "+w+"x"+h);
   if(x0-l<X(b,2)||y0-t<Y(b,2)||r-x1<X(b,2)||bottom-y1<Y(b,2))
     throw new Exception("Header logo clipped or missing safe padding");
   if(Coverage(b,24,24,72,72,LightBlue)<0.50 ||
      Coverage(b,26,32,70,65,delegate(Color c){return c.R<100 && c.G<135 && c.B<173;})<0.02)
     throw new Exception("Cree logo or lettering missing");
   if(LightBlue(b.GetPixel(X(b,25),Y(b,25))) && LightBlue(b.GetPixel(X(b,70),Y(b,70))))
     throw new Exception("Cree logo has square corners");
 }
 [DllImport("user32.dll")] static extern int GetWindowRgn(IntPtr h,IntPtr region);
 [DllImport("gdi32.dll")] static extern IntPtr CreateRectRgn(int l,int t,int r,int b);
 [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
 [DllImport("gdi32.dll")] static extern bool PtInRegion(IntPtr h,int x,int y);
 [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h,int attribute,out int policy,int size);
 static void AssertWindowCorners(IntPtr h,int width,int height) {
   // PrintWindow excludes DWM's composed frame. Test the actual window
   // policy or every mirrored pixel in the non-composited fallback.
   var shape=CreateRectRgn(0,0,1,1);
   if(shape==IntPtr.Zero)throw new Exception("No region for frame inspection");
   try{
     if(GetWindowRgn(h,shape)==0){
       int policy;
       if(DwmGetWindowAttribute(h,33,out policy,4)!=0 || policy!=2)
         throw new Exception("Neither compositor rounding nor a fallback shape was requested");
       return;
     }
     int radius=(int)Math.Round(15.0*width/680);
     if(PtInRegion(shape,0,0)||!PtInRegion(shape,radius+1,0))
       throw new Exception("Invalid window corner inset");
     for(int x=0;x<=radius;x++)for(int y=0;y<=radius;y++){
       bool visible=PtInRegion(shape,x,y);
       if(PtInRegion(shape,width-1-x,y)!=visible ||
          PtInRegion(shape,x,height-1-y)!=visible ||
          PtInRegion(shape,width-1-x,height-1-y)!=visible)
         throw new Exception("Non-mirrored window corners");
     }
   }finally{DeleteObject(shape);}
 }
 static bool SymbolInk(Color c){return c.R<54 && c.G<100 && c.B<145;}
 static bool Sky(Color c) {
   return c.R>=221 && c.G>=232 && c.B>=248 && c.G>=c.R+2 && c.B>=c.G+4;
 }
 static void AssertBlueLayout(Bitmap b) {
   var surface=b.GetPixel(X(b,102),Y(b,113));
   if(!Sky(surface))
     throw new Exception("Expected lighter blue branding");
   if(Coverage(b,58,211,106,285,SymbolInk)<0.24 ||
      Coverage(b,121,152,181,202,SymbolInk)<0.12 ||
      Coverage(b,157,189,173,203,SymbolInk)<0.22)
     throw new Exception("Missing Chinese or terminal mode keycaps");
   if(Coverage(b,0,0,228,450,Sky)<0.76 ||
      Coverage(b,80,26,210,70,SymbolInk)<0.04 ||
      Coverage(b,24,364,204,408,Sky)<0.99 ||
      Coverage(b,244,35,665,354,delegate(Color c){return c.R>=218 && c.G>=224 && c.B>=230;})<0.50)
     throw new Exception("Brand rail or light content area missing");
   if(Coverage(b,250,40,660,354,delegate(Color c){return c.R<132 && c.G<149 && c.B<188;})<0.001)
     throw new Exception("No visible panel text");
 }
 static bool BodyInk(Color c){return c.R<146 && c.G<170 && c.B<195;}
 static void AssertPrimary(Bitmap b,bool updating) {
   int top=updating?308:362;
   if(Coverage(b,264,top,644,top+48,ActionBlue)<0.55)
     throw new Exception("Primary blue button is missing");
   if(Blue(b.GetPixel(X(b,265),Y(b,top+1))) && Blue(b.GetPixel(X(b,642),Y(b,top+46))))
     throw new Exception("Primary button is not rounded");
 }
 static void AssertUpdate(Bitmap b) {
   if(Coverage(b,264,211,426,255,BodyInk)<0.035 ||
      Coverage(b,439,223,470,243,ActionBlue)<0.04 ||
      Coverage(b,482,211,644,255,ActionBlue)<0.035)
     throw new Exception("Missing version pair or arrow");
   // The old dividers crossed both whitespace bands, including at fractional DPI.
   for(int y=Y(b,169);y<Y(b,307);y++){
     if(y>=Y(b,205) && y<Y(b,261))continue;
     int marks=0;
     for(int x=X(b,264);x<X(b,644);x++)if(b.GetPixel(x,y).R<249)++marks;
     if(marks>X(b,70))throw new Exception("Redundant update divider or text");
   }
   if(Coverage(b,263,131,644,163,BodyInk)<0.015)
     throw new Exception("Missing automatic backup and close notice");
 }
 static void AssertProgress(Bitmap b) {
   if(Coverage(b,267,236,281,244,Blue)<0.20)
     throw new Exception("No painted blue progress fill");
   int first=b.Height,last=-1;
   for(int y=Y(b,168);y<Y(b,229);y++){
     for(int x=X(b,263);x<X(b,644);x++){
       if(!BodyInk(b.GetPixel(x,y)))continue;
       first=Math.Min(y,first);last=y;break;
     }
   }
   if(last-first<Y(b,7) || last-first>Y(b,19) ||
      Coverage(b,263,178,644,208,BodyInk)<0.012 ||
      Coverage(b,263,65,644,115,BodyInk)>0.001)
     throw new Exception("Expected one compact progress line below the heading");
 }
 public static void Capture(IntPtr h,int pid,string path,bool active,bool progress) {
   RECT r;
   if(!IsWizard(h,pid)||!GetWindowRect(h,out r))throw new Exception("Wrong installer window");
   int width=r.R-r.L,height=r.B-r.T;
   if(width<500||height<340||width>3300||height>2200||Math.Abs(width*450.0/height-680)>6)
     throw new Exception("Unexpected wizard size "+width+"x"+height);
   using(var bmp=new Bitmap(width,height)){
     using(var g=Graphics.FromImage(bmp)){
       IntPtr dc=g.GetHdc();
       try{if(!PrintWindow(h,dc,0))throw new Exception("PrintWindow failed");}
       finally{g.ReleaseHdc(dc);}
     }
     // Keep the real failed image as evidence, including blank paints.
     bmp.Save(path,ImageFormat.Png);
     AssertWindowCorners(h,width,height);
     AssertSquareLogo(bmp);
     AssertBlueLayout(bmp);
     bool updating=System.IO.Path.GetFileName(path)=="upgrade-welcome.png";
     if(active)AssertPrimary(bmp,updating);
     if(Visible(h,4)){
       // A working checkbox must also visibly change state.
       double ink=Coverage(bmp,266,301,282,317,ActionBlue);
       if((active && ink<0.45)||(!active && ink>0.35))
         throw new Exception("Consent paint does not match primary button state: "+ink);
     }
     if(updating)AssertUpdate(bmp);
     if(progress)AssertProgress(bmp);
   }
 }
}
'@
[CreeWindow]::Init()
$exe=Join-Path $root 'smoke-input/Cree-IME-V0.44.1-Beta.2-Setup.exe'
$old=Join-Path $root 'upgrade-old/Cree-IME-V0.44.1-Beta.1-Setup.exe'
$dir=Join-Path $env:ProgramFiles 'Cree IME'
$meta=@()
$uninstallKey='SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
$productKey='Software\CreeIME\InputMethod'
$clsid='{E2390AC5-899F-4F8C-9D15-B3F780B6A127}'
$profile='{A9F405E1-6325-4B2D-87AF-BA2981D4E730}'
function Read-MachineValue([string]$key,[string]$name,[Microsoft.Win32.RegistryView]$view){
  $base=[Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,$view)
  try{
    $item=$base.OpenSubKey($key)
    if($null -ne $item){try{return $item.GetValue($name)}finally{$item.Dispose()}}
  }finally{$base.Dispose()}
}
function Get-Residue {
  $rows=@()
  if(Test-Path -LiteralPath $dir){$rows+="Program directory still exists: $dir"}
  foreach($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)){
    foreach($pair in @(@($uninstallKey,'UninstallString'),@($productKey,'CreeRoot'),@("Software\Classes\CLSID\$clsid\InprocServer32",''))){
      $value=Read-MachineValue $pair[0] $pair[1] $v
      if($null -ne $value -and [string]$value -ne ''){$rows+="$v $($pair[0]) $($pair[1])=$value"}
    }
  }
  if(Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$clsid\LanguageProfile\0x00000804\$profile"){$rows+='Cree TSF profile still registered'}
  foreach($folder in @('System32','SysWOW64')){
    if(Test-Path -LiteralPath (Join-Path $env:WINDIR ($folder+'\creeime.dll'))){$rows+="Cree DLL remains: $folder"}
  }
  foreach($p in @(Get-Process -Name CreeIMEServer,CreeIMESettings -ErrorAction SilentlyContinue)){$rows+="Process remains: $($p.ProcessName) PID=$($p.Id)"}
  $rows
}
function Assert-Clean {
  $residue=@(Get-Residue)
  if($residue.Count -ne 0){throw ("Cree installation residue:"+[Environment]::NewLine+($residue -join [Environment]::NewLine))}
}
function Assert-Version([string]$expected){
  $version=Read-MachineValue $uninstallKey 'DisplayVersion' ([Microsoft.Win32.RegistryView]::Registry64)
  if($version -ne $expected){throw "Unexpected installed version: $version; expected $expected"}
  if(!(Test-Path -LiteralPath (Join-Path $dir 'CreeIMESetup.exe') -PathType Leaf)){throw 'Missing actual installed native setup'}
  if($expected -eq 'V0.44.1 Beta 2'){
    $display=Read-MachineValue $uninstallKey 'DisplayName' ([Microsoft.Win32.RegistryView]::Registry64)
    if($display -ne 'Cree IME V0.44.1 Beta 2'){throw "Wrong release label: $display"}
    $info=(Get-Item -LiteralPath $exe).VersionInfo
    if($info.FileVersion -ne '0.44.1.2' -or $info.ProductVersion -ne '0.44.1.2'){throw 'Installer file version mismatch'}
  }
  Write-Host "Verified installed version $version"
}
function Run-ActualUninstaller {
  Assert-Version 'V0.44.1 Beta 2'
  $data=Join-Path $env:APPDATA 'CreeIME'
  $marker=Join-Path $data 'ci-ui-user-data-preservation.txt'
  if(!(Test-Path -LiteralPath $data -PathType Container)){throw 'Expected deployed user data'}
  Set-Content -LiteralPath $marker -Value 'preserve UI test user data'
  $hash=(Get-CreeDigest $marker)
  # NSIS normally relaunches its real uninstaller from TEMP and exits early.
  # Copy outside INSTDIR and use _?= LAST, without a leading slash or quotes.
  $copy=Join-Path $env:RUNNER_TEMP ('cree-ui-uninstall-'+[Guid]::NewGuid().ToString('N')+'.exe')
  Copy-Item -LiteralPath (Join-Path $dir 'uninstall.exe') -Destination $copy -ErrorAction Stop
  try{
    $psi=New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName=$copy
    $psi.Arguments="/S _?=$dir"
    $psi.UseShellExecute=$false
    $psi.WorkingDirectory=$env:RUNNER_TEMP
    Write-Host "Actual uninstaller arguments: $($psi.Arguments)"
    $p=[System.Diagnostics.Process]::Start($psi)
    try{
      if(!$p.WaitForExit(120000)){throw 'Actual uninstaller timeout'}
      if($p.ExitCode -ne 0){throw "Actual uninstaller exit $($p.ExitCode)"}
    }finally{$p.Dispose()}
    # A zero exit code alone is insufficient. Wait only for observed cleanup,
    # then fail closed with residue details; never manually delete product data.
    $deadline=(Get-Date).AddSeconds(30)
    do{
      $residue=@(Get-Residue)
      if($residue.Count -eq 0){break}
      Start-Sleep -Milliseconds 250
    }while((Get-Date) -lt $deadline)
    Assert-Clean
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-CreeDigest $marker) -ne $hash){throw 'User data marker missing or changed after uninstall'}
    Write-Host 'PASS: actual uninstaller exit 0, program directory, registry, TSF, DLL and processes cleared; user marker preserved'
  }finally{
    if(Test-Path -LiteralPath $copy){Remove-Item -LiteralPath $copy -Force -ErrorAction Continue}
  }
}
function FindPage([Diagnostics.Process]$Process,[string]$pattern,[int]$button=1,[int]$seconds=60){
  $until=[DateTime]::UtcNow.AddSeconds($seconds)
  $title=''
  $status=''
  do {
    if($Process.HasExited){throw "Wizard exited ($($Process.ExitCode)) while waiting for $pattern"}
    $h=[CreeWindow]::Find($Process.Id)
    if($h -ne [IntPtr]::Zero){
      $title=[CreeWindow]::Text($h,0)
      $status=[CreeWindow]::Text($h,7)
      if($title -match $pattern -and [CreeWindow]::Ready($h,$button)){return $h}
    }
    Start-Sleep -Milliseconds 100
  }while([DateTime]::UtcNow -lt $until)
  throw "No interactive page for $pattern. Last title [$title], phase [$status], expected button $button."
}
# Do not rely on module auto-discovery inherited from an unrelated host.
function Get-CreeDigest([string]$file){
  $digest=[Security.Cryptography.SHA256]::Create()
  try{
    $stream=[IO.File]::OpenRead($file)
    try{return [BitConverter]::ToString($digest.ComputeHash($stream)).Replace('-','')}
    finally{$stream.Dispose()}
  }finally{$digest.Dispose()}
}
function SavePage([Diagnostics.Process]$Process,[IntPtr]$h,[string]$name,[switch]$Inactive,[switch]$Progress){
  $file=Join-Path $out ($name+'.png')
  $title=[CreeWindow]::Text($h,0)
  $status=[CreeWindow]::Text($h,7)
  # A very short extraction step may complete after the polling loop read
  # its title but before this frame begins. Never classify finish as progress.
  if($Progress -and (!$status -or $title -notmatch ' - 正在(安装|更新)$' -or [CreeWindow]::Visible($h,1))){return}
  $active=!$Inactive -and !$Progress
  if($active){[CreeWindow]::AssertControl($h,1,$true)}
  $until=[DateTime]::UtcNow.AddSeconds(4)
  do{
    try{
      [CreeWindow]::Capture($h,$Process.Id,$file,$active,$Progress.IsPresent)
      break
    }catch{
      # Window captions and enabled states may change before WM_PAINT.
      if($Progress -and [CreeWindow]::Text($h,0) -ne $title){return}
      if([DateTime]::UtcNow -ge $until){throw}
      Start-Sleep -Milliseconds 100
    }
  }while($true)
  if($Progress -and [CreeWindow]::Text($h,0) -ne $title){return}
  if($Progress -and ($status -notmatch '^[^\r\n]{1,20}，请勿关机$' -or $status -match '请稍候|请勿关机.*请勿关机')){
    throw "Unexpected stage message [$status]"
  }
  $script:meta += [pscustomobject]@{
    page=$name
    dpi=[CreeWindow]::GetDpiForWindow($h)
    title=$title
    stage=$status
    primary=[CreeWindow]::Text($h,1)
    sha256=(Get-CreeDigest $file)
  }
  Write-Host "Captured $name [$title] [$status]"
}
function RunSilent([string]$file){
  $p=Start-Process -FilePath $file -ArgumentList '/S' -WindowStyle Hidden -PassThru
  try{
    if(!$p.WaitForExit(420000)){throw "Timeout: $file"}
    if($p.ExitCode -ne 0){throw "Exit $($p.ExitCode): $file"}
  }finally{$p.Dispose()}
}
function Assert-ReadyService {
  $servicePath=Join-Path $dir 'CreeIMEServer.exe'
  $server=@(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue)
  if($server.Count -ne 1 -or $server[0].Path -ne $servicePath){throw 'Expected one installed input service'}
  $probe=Start-CreeFixtureCommand -File $servicePath -Mode '/ready'
  try{
    if(!$probe.WaitForExit(60000) -or $probe.ExitCode -ne 0 -or $server[0].HasExited){throw 'Installed server did not answer /ready'}
  }finally{$probe.Dispose()}
  return $server[0]
}
function Assert-Location([IntPtr]$h){
  [CreeWindow]::AssertControl($h,5,$false)
  [CreeWindow]::AssertControl($h,6,$true)
  if(![CreeWindow]::Ready($h,5) -or ![CreeWindow]::Ready($h,6)){throw 'Directory editing unavailable on fresh install'}
  $value=[CreeWindow]::Text($h,5)
  if($value -ne $dir){throw "Unexpected installation folder: $value"}
}
function RunInteractive([bool]$upgrade,[bool]$preview=$false){
  $prefix=if($preview){'probe'}elseif($upgrade){'upgrade'}else{'fresh'}
  $file=if($preview){Join-Path $root 'cree/output/archives/CreeWizardProbe.exe'}else{$exe}
  $p=Start-Process -FilePath $file -PassThru
  try{
    $pattern=if($upgrade){'^Cree IME V0\.44\.1 Beta 2 - 更新$'}else{'^Cree IME V0\.44\.1 Beta 2 - 安装$'}
    $startButton=if($upgrade){1}else{3}
    $h=FindPage $p $pattern $startButton
    [CreeWindow]::AssertControl($h,2,$true)
    if($upgrade){
      if([CreeWindow]::Text($h,7) -notmatch '^V0\.44\.1 Beta 1 → V0\.44\.1 Beta 2$'){throw 'Wrong installed or target version in update details'}
      if([CreeWindow]::Ready($h,5) -or [CreeWindow]::Ready($h,6)){throw 'Upgrade path must be locked'}
      SavePage $p $h 'upgrade-welcome'
      if($oldServer.HasExited -or $settings.HasExited){throw 'The old version exited before confirming upgrade'}
    }else{
      Assert-Location $h
      [CreeWindow]::AssertControl($h,1,$true)
      [CreeWindow]::AssertControl($h,4,$true)
      if([CreeWindow]::Ready($h,1)){throw 'Install button enabled without agreement'}
      SavePage $p $h ($prefix+'-welcome') -Inactive
      [CreeWindow]::Click($h,3,$p.Id)
      $h=FindPage $p '^Cree IME V0\.44\.1 Beta 2 - 使用许可$'
      SavePage $p $h ($prefix+'-license')
      [CreeWindow]::Click($h,1,$p.Id)
      $h=FindPage $p $pattern 4
      Assert-Location $h
      if([CreeWindow]::Ready($h,1)){throw 'Reading the license must not accept it'}
      [CreeWindow]::Click($h,4,$p.Id)
      $h=FindPage $p $pattern
      Assert-Location $h
      SavePage $p $h ($prefix+'-directory')
    }
    [CreeWindow]::Click($h,1,$p.Id)
    $seen=@{}
    $until=[DateTime]::UtcNow.AddMinutes(10)
    $finished=$false
    $progressTitle=if($upgrade){'^Cree IME V0\.44\.1 Beta 2 - 正在更新$'}else{'^Cree IME V0\.44\.1 Beta 2 - 正在安装$'}
    $finishTitle=if($upgrade){'^Cree IME V0\.44\.1 Beta 2 - 更新完成$'}else{'^Cree IME V0\.44\.1 Beta 2 - 安装完成$'}
    do{
      if($p.HasExited){throw "Interactive installer exited unexpectedly ($($p.ExitCode))"}
      $h=[CreeWindow]::Find($p.Id)
      if($h -ne [IntPtr]::Zero){
        $title=[CreeWindow]::Text($h,0)
        $detail=[CreeWindow]::Text($h,7)
        if($title -match $finishTitle -and [CreeWindow]::Ready($h,1)){
          SavePage $p $h ($prefix+'-finish')
          [CreeWindow]::Click($h,1,$p.Id)
          $finished=$true
          break
        }
        if($title -match $progressTitle -and $detail -and !$seen.ContainsKey($detail) -and $seen.Count -lt 12){
          if(![CreeWindow]::Visible($h,1)){
            $page=$prefix+'-progress-'+($seen.Count+1)
            $before=$script:meta.Count
            SavePage $p $h $page -Progress
            if($script:meta.Count -gt $before){$seen[$detail]=$true}
          }
        }
        if($title -match '无法安装|无法更新|未完成|安装失败|更新失败|等待退出'){
          SavePage $p $h ($prefix+'-error') -Inactive
          throw "Installer reported [$title] [$detail]"
        }
      }
      Start-Sleep -Milliseconds 110
    }while([DateTime]::UtcNow -lt $until)
    if(!$finished -or $seen.Count -lt 1){throw 'Missing actual progress or finish screenshot'}
    if(!$p.WaitForExit(60000) -or $p.ExitCode -ne 0){throw 'Interactive installation did not finish successfully'}
  }finally{
    if($preview -and !$p.HasExited){
      for($attempt=0;$attempt -lt 4 -and !$p.HasExited;$attempt++){
        $h=[CreeWindow]::Find($p.Id)
        if($h -ne [IntPtr]::Zero -and [CreeWindow]::Ready($h,2)){
          [CreeWindow]::Click($h,2,$p.Id)
        }
        [void]$p.WaitForExit(1200)
      }
    }
    $p.Dispose()
  }
  if(!$preview){
    Assert-Version 'V0.44.1 Beta 2'
    $running=Assert-ReadyService
    $running.Dispose()
  }
}
function Run-HeaderProbe {
  # A payload-free NSIS executable loads the production native frontend.
  # Do not install a program or touch the existing desktop on this path.
  Assert-Clean
  $probe=Join-Path $root 'cree/output/archives/CreeWizardProbe.exe'
  $cancel=Start-Process -FilePath $probe -PassThru
  try{
    $h=FindPage $cancel '^Cree IME V0\.44\.1 Beta 2 - 安装$' 2
    [CreeWindow]::Click($h,2,$cancel.Id)
    if(!$cancel.WaitForExit(15000) -or $cancel.ExitCode -ne 1){throw 'Closing the wizard must cancel without starting installation'}
    Write-Host 'PASS: native preview cancel exited 1 before accepting license'
  }finally{$cancel.Dispose()}
  Assert-Clean
  RunInteractive $false $true
  Assert-Clean
  Write-Host 'PASS: native preview, real license, branded location, consent, progress and finish'
}
try{
  Write-Host "Independent installer UI scenario: $Scenario"
  if($Scenario -eq 'header-probe'){Run-HeaderProbe;return}
  Assert-Clean
  if($Scenario -eq 'fresh'){
    RunInteractive $false
    $p=Start-Process -FilePath $exe -PassThru
    try{
      $h=FindPage $p '^Cree IME V0\.44\.1 Beta 2 - 无法安装$'
      if([CreeWindow]::Text($h,7) -notmatch '不支持升级的版本或安装残留'){throw 'Wrong refusal reason'}
      SavePage $p $h 'duplicate-install-refused'
      [CreeWindow]::Click($h,1,$p.Id)
      if(!$p.WaitForExit(60000) -or $p.ExitCode -ne 2){throw 'Duplicate refusal did not return expected error'}
    }finally{$p.Dispose()}
    Assert-Version 'V0.44.1 Beta 2'
    Run-ActualUninstaller
    Write-Host 'PASS: actual fresh welcome, license, observed progress, finish, duplicate refusal and uninstall'
  }else{
    RunSilent $old
    Assert-Version 'V0.44.1 Beta 1'
    $data=Join-Path $env:APPDATA 'CreeIME'
    $marker=Join-Path $data 'ci-ui-upgrade-marker.txt'
    Set-Content -LiteralPath $marker -Value 'preserve V0.44.1 Beta 1 user data through upgrade' -Encoding UTF8
    $hash=(Get-CreeDigest $marker)
    $oldServer=Assert-ReadyService
    $settings=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -PassThru
    try{
      $limit=[DateTime]::UtcNow.AddSeconds(40)
      while(!$settings.HasExited -and !$settings.MainWindowHandle -and [DateTime]::UtcNow -lt $limit){
        Start-Sleep -Milliseconds 150
        $settings.Refresh()
      }
      if($settings.HasExited -or !$settings.MainWindowHandle){throw 'Settings window was not visible before upgrade'}
      if($oldServer.HasExited){throw 'Old service stopped before interactive upgrade'}
      Write-Host "Updating with old service PID $($oldServer.Id) and open settings PID $($settings.Id)"
      RunInteractive $true
      if(!$settings.WaitForExit(5000)){throw 'Upgrade left original settings UI running'}
      if(!$oldServer.WaitForExit(5000)){throw 'Upgrade left original input service running'}
    }finally{$settings.Dispose();$oldServer.Dispose()}
    $stages=Get-Content -LiteralPath (Join-Path $dir 'cree-install-stage.log')
    if($stages -notcontains 'previous-program-retired | result=0'){
      $stages | Out-Host
      throw 'Verified old release was not retired'
    }
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-CreeDigest $marker) -ne $hash){throw 'Upgrade did not preserve V0.44.1 Beta 1 user marker'}
    Run-ActualUninstaller
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-CreeDigest $marker) -ne $hash){throw 'Uninstall did not preserve V0.44.1 Beta 1 user marker'}
    Write-Host 'PASS: actual upgrade welcome, observed progress, finish, user data preservation and uninstall'
  }
}finally{
  ConvertTo-Json -InputObject $meta -Depth 4|Set-Content -LiteralPath (Join-Path $out 'capture.json') -Encoding UTF8
  Stop-Transcript
}
