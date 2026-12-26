# Actual installer window captures; never substitute generated mockups.
param([Parameter(Mandatory=$true)][ValidateSet('fresh','upgrade','header-probe')][string]$Scenario)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable hosted Windows runner required'}
$root=Split-Path -Parent $PSScriptRoot
$out=Join-Path $root 'installer-ui-evidence'
New-Item -ItemType Directory -Force $out|Out-Null
Start-Transcript -Path (Join-Path $out 'capture.log')
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Collections.Generic;
using System.Text;
using System.Runtime.InteropServices;
public static class CreeWindow {
 [StructLayout(LayoutKind.Sequential)] public struct RECT {public int L,T,R,B;}
 public delegate bool EnumProc(IntPtr h, IntPtr data);
 [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p,IntPtr x);
 [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h,EnumProc p,IntPtr x);
 [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h,uint m,UIntPtr w,StringBuilder l,uint f,uint t,out UIntPtr result);
 [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr h,int id);
 [DllImport("user32.dll")] static extern IntPtr GetParent(IntPtr h);
 [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr h);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder name,int capacity);
 [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
 public static string ClassName(IntPtr h){
   var name=new StringBuilder(128);
   GetClassName(h,name,name.Capacity);
   return name.ToString();
 }
 static bool ReadyButton(IntPtr h,IntPtr b){
   return IsWindow(h)&&IsWindowVisible(h)&&IsWindowEnabled(h)&&b!=IntPtr.Zero&&
     IsWindow(b)&&IsWindowVisible(b)&&IsWindowEnabled(b)&&
     String.Equals(ClassName(b),"Button",StringComparison.OrdinalIgnoreCase);
 }
 public static bool CanClick(IntPtr h,int id){
   return ReadyButton(h,GetDlgItem(h,id));
 }
 // Modal refusal and wizard pages are different dialogs. Identify the actual
 // visible confirmation button by role and caption instead of assuming ID 1.
 static bool IsConfirmationCaption(string caption){
   string t=caption.Replace("&","").Trim();
   // Standard localized mnemonic suffix, e.g. 确定(O).
   if(t.Length>=3&&t[t.Length-1]==')'&&t[t.Length-3]=='(')
     t=t.Substring(0,t.Length-3).Trim();
   return String.Equals(t,"OK",StringComparison.OrdinalIgnoreCase)||
     t=="确定"||t=="確認"||t=="確定"||t=="确认";
 }
 static IntPtr Confirmation(IntPtr h){
   if(!IsWindow(h)||!IsWindowVisible(h)||!IsWindowEnabled(h)||
      ClassName(h)!="#32770")return IntPtr.Zero;
   var buttons=new List<IntPtr>();
   EnumChildWindows(h,delegate(IntPtr b,IntPtr x){
     if(ReadyButton(h,b)&&GetParent(b)==h&&IsConfirmationCaption(Text(b)))
       buttons.Add(b);
     return true;
   },IntPtr.Zero);
   return buttons.Count==1?buttons[0]:IntPtr.Zero;
 }
 public static bool CanConfirm(IntPtr h){return Confirmation(h)!=IntPtr.Zero;}
 public static string DescribeButtons(IntPtr h){
   var s=new StringBuilder();
   EnumChildWindows(h,delegate(IntPtr b,IntPtr x){
     if(String.Equals(ClassName(b),"Button",StringComparison.OrdinalIgnoreCase))
       s.Append(" id=").Append(GetDlgCtrlID(b)).Append(" caption=").Append(Text(b))
        .Append(" visible=").Append(IsWindowVisible(b)).Append(" enabled=").Append(IsWindowEnabled(b));
     return true;
   },IntPtr.Zero);
   return s.ToString();
 }
 public static void Confirm(IntPtr h){
   var b=Confirmation(h);
   if(b==IntPtr.Zero)throw new Exception("No unique enabled confirmation button:"+DescribeButtons(h));
   int id=GetDlgCtrlID(b);
   if(id<=0||id>65535)throw new Exception("Invalid confirmation control ID: "+id);
   // BN_CLICKED=0; send the actual control identifier to its own dialog.
   // Unlike BM_CLICK this does not require activation of another thread's window.
   if(!PostMessage(h,0x0111,(IntPtr)id,b))throw new Exception("Cannot post confirmation command");
 }
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h,IntPtr dc,uint f);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
 public static void Init(){SetProcessDPIAware();}
 public static string Text(IntPtr h){
   var s=new StringBuilder(2048); UIntPtr n;
   SendMessageTimeout(h,0x000D,(UIntPtr)2048,s,2,100,out n);
   return s.ToString();
 }
 public static IntPtr[] Windows(int[] ids){
   var list=new List<IntPtr>(); EnumWindows(delegate(IntPtr h,IntPtr x){
     uint pid; GetWindowThreadProcessId(h,out pid);
     if(IsWindowVisible(h)&&Array.IndexOf(ids,(int)pid)>=0) list.Add(h);
     return true;
   },IntPtr.Zero);return list.ToArray();
 }
 public static string Contents(IntPtr h){
   var s=new StringBuilder(Text(h));
   EnumChildWindows(h,delegate(IntPtr c,IntPtr x){if(IsWindowVisible(c))s.Append("\n").Append(Text(c));return true;},IntPtr.Zero);
   return s.ToString();
 }
 public static void Click(IntPtr h,int id){
   var b=GetDlgItem(h,id);
   if(!ReadyButton(h,b))throw new Exception("Button unavailable: "+id+"; "+DescribeButtons(h));
   if(!PostMessage(h,0x0111,(IntPtr)id,b))throw new Exception("Cannot post button command");
 }
 public static void AssertHeaderLogo(IntPtr h,string path){
   // MUI2 Interface.nsh initializes the bitmap at 1046; 1039 is the
   // alternative header icon background only when MUI_HEADERIMAGE is absent.
   IntPtr control=GetDlgItem(h,1046);
   RECT outer,header;
   if(control==IntPtr.Zero || !IsWindowVisible(control) || !GetWindowRect(h,out outer) || !GetWindowRect(control,out header))
      throw new Exception("Missing actual MUI2 header bitmap control (1046)");
   using(var bmp=new Bitmap(path)){
     int l=Math.Max(0,header.L-outer.L),t=Math.Max(0,header.T-outer.T);
     int r=Math.Min(bmp.Width,header.R-outer.L),b=Math.Min(bmp.Height,header.B-outer.T);
     int minX=r,minY=b,maxX=-1,maxY=-1;
     for(int y=t;y<b;++y)for(int x=l;x<r;++x){
       var c=bmp.GetPixel(x,y);
       if(c.B>135 && c.B-c.G>8 && c.G-c.R>8){
         minX=Math.Min(minX,x);minY=Math.Min(minY,y);maxX=Math.Max(maxX,x);maxY=Math.Max(maxY,y);
       }
     }
     int width=maxX-minX+1,height=maxY-minY+1;
     Console.WriteLine("Header image bounds: control="+l+","+t+","+r+","+b+
       "; blue="+minX+","+minY+","+maxX+","+maxY+"; size="+width+"x"+height);
     if(width<12 || height<12 || Math.Abs(width-height)>Math.Max(2,Math.Max(width,height)/10))
       throw new Exception("Header logo pixel bounds not square: "+width+"x"+height);
     // A roughly square but clipped image is not a pass.
     int margin=Math.Max(2,height/12);
     if(minX-l<margin || minY-t<margin || r-1-maxX<margin || b-1-maxY<margin ||
        bmp.Width-1-maxX<margin)
       throw new Exception("Header logo clipped or missing safe padding");
   }
 }
 public static void AssertSquareLogo(IntPtr h,string path){
   IntPtr logo=IntPtr.Zero;
   EnumChildWindows(h,delegate(IntPtr c,IntPtr x){
     if(GetDlgCtrlID(c)==4901 && IsWindowVisible(c))logo=c;
     return true;
   },IntPtr.Zero);
   RECT r;
   if(logo==IntPtr.Zero || !GetWindowRect(logo,out r))throw new Exception("Missing visible standalone brand icon");
   if(r.R-r.L<20 || Math.Abs((r.R-r.L)-(r.B-r.T))>1)throw new Exception("Installer logo is not square");
   var unused=new StringBuilder(1);UIntPtr image;
   if(SendMessageTimeout(logo,0x0173,UIntPtr.Zero,unused,2,500,out image)==IntPtr.Zero || image==UIntPtr.Zero)
     throw new Exception("Installer square logo has no bitmap");
   RECT outer;
   if(!GetWindowRect(h,out outer))throw new Exception("Missing parent geometry");
   using(var bmp=new Bitmap(path)){
     int l=r.L-outer.L,t=r.T-outer.T,w=r.R-r.L,height=r.B-r.T;
     if(l<0 || t<0 || l+w>bmp.Width || t+height>bmp.Height)throw new Exception("Logo outside wizard");
     int inset=Math.Max(1,w/16);
     foreach(int x in new[]{l+inset,l+w-1-inset})
       foreach(int y in new[]{t+inset,t+height-1-inset}){
         var c=bmp.GetPixel(x,y);
         if(c.R<245 || c.G<245 || c.B<245)throw new Exception("Wizard bitmap corner is not white");
       }
     int blue=0;
     for(int y=t;y<t+height;++y)for(int x=l;x<l+w;++x){
       var c=bmp.GetPixel(x,y);
       if(c.B>135 && c.B-c.G>8 && c.G-c.R>8)++blue;
     }
     if(blue<w*height/4)throw new Exception("Wizard logo lacks visible blue artwork");
     Console.WriteLine("Wizard logo: "+w+"x"+height+", white corners, blue pixels="+blue);
   }
 }
 // NSIS can expose the finish caption and enabled button before painting
 // children. A title bar alone previously satisfied the whole-window check.
 public static bool HasClientArtwork(string path){
   using(var bmp=new Bitmap(path)){
     var colors=new HashSet<int>();
     for(int y=bmp.Height/4;y<3*bmp.Height/4;y+=4)
       for(int x=bmp.Width/8;x<7*bmp.Width/8;x+=4){
         colors.Add(bmp.GetPixel(x,y).ToArgb());
         if(colors.Count>=8)return true;
       }
     return false;
   }
 }
 public static void Capture(IntPtr h,string path){
   RECT r;if(!GetWindowRect(h,out r)||r.R-r.L<120||r.B-r.T<80)throw new Exception("Invalid window rectangle");
   using(var bmp=new Bitmap(r.R-r.L,r.B-r.T)){
     using(var g=Graphics.FromImage(bmp)){IntPtr dc=g.GetHdc();bool ok;
       try{ok=PrintWindow(h,dc,2);}finally{g.ReleaseHdc(dc);}
       if(!ok)throw new Exception("PrintWindow failed");}
     var colors=new HashSet<int>();
     for(int y=0;y<bmp.Height;y+=8)for(int x=0;x<bmp.Width;x+=8)colors.Add(bmp.GetPixel(x,y).ToArgb());
     if(colors.Count<8)throw new Exception("Blank or invalid screenshot");
     bmp.Save(path,ImageFormat.Png);
   }
 }
}
'@
[CreeWindow]::Init()
$exe=Join-Path $root 'smoke-input/Cree-IME-V0.39-Setup.exe'
$old=Join-Path $root 'upgrade-old/Cree-IME-V0.38-Setup.exe'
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
  Write-Host "Verified installed version $version"
}
function Run-ActualUninstaller {
  Assert-Version 'V0.39'
  $data=Join-Path $env:APPDATA 'CreeIME'
  $marker=Join-Path $data 'ci-ui-user-data-preservation.txt'
  if(!(Test-Path -LiteralPath $data -PathType Container)){throw 'Expected deployed user data'}
  Set-Content -LiteralPath $marker -Value 'preserve UI test user data'
  $hash=(Get-FileHash -LiteralPath $marker -Algorithm SHA256).Hash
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
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-FileHash -LiteralPath $marker -Algorithm SHA256).Hash -ne $hash){throw 'User data marker missing or changed after uninstall'}
    Write-Host 'PASS: actual uninstaller exit 0, program directory, registry, TSF, DLL and processes cleared; user marker preserved'
  }finally{
    if(Test-Path -LiteralPath $copy){Remove-Item -LiteralPath $copy -Force -ErrorAction Continue}
  }
}
function GetInstallerWindows {
  $name=[IO.Path]::GetFileNameWithoutExtension($exe)
  $ids=@(Get-Process -Name $name -ErrorAction SilentlyContinue|ForEach-Object {$_.Id})
  if($ids.Count){[CreeWindow]::Windows([int[]]$ids)}
}
function FindPage([string]$pattern,[int]$seconds=60,[ValidateSet('wizard','confirmation')][string]$kind='wizard'){
  $until=(Get-Date).AddSeconds($seconds)
  do {
    foreach($h in @(GetInstallerWindows)){
      $s=[CreeWindow]::Contents($h)
      if($s -notmatch $pattern){continue}
      if($kind -eq 'confirmation'){
        if([CreeWindow]::CanConfirm($h)){return $h}
      }elseif([CreeWindow]::CanClick($h,1)){return $h}
    }
    Start-Sleep -Milliseconds 120
  }while((Get-Date) -lt $until)
  foreach($h in @(GetInstallerWindows)){
    Write-Host ("Window diagnostics: class="+[CreeWindow]::ClassName($h)+" text="+[CreeWindow]::Contents($h)+" buttons="+[CreeWindow]::DescribeButtons($h))
  }
  throw "Actual installer window with enabled $kind control not found: $pattern"
}
function SavePage([IntPtr]$h,[string]$name){
  $file=Join-Path $out ($name+'.png')
  [CreeWindow]::Capture($h,$file)
  if($name -match '-finish$'){
    $deadline=[DateTime]::UtcNow.AddSeconds(5)
    $attempt=0
    while(![CreeWindow]::HasClientArtwork($file)){
      if([DateTime]::UtcNow -ge $deadline){throw 'Installer finish client area remained blank'}
      $attempt++
      Copy-Item -LiteralPath $file -Destination (Join-Path $out "$name-unpainted-$attempt.png")
      Start-Sleep -Milliseconds 150
      if(![CreeWindow]::CanClick($h,1) -or [CreeWindow]::Contents($h) -notmatch 'Cree IME 已就绪'){
        throw 'Finish page changed before painting'
      }
      [CreeWindow]::Capture($h,$file)
    }
  }
  if($name -match '-(welcome|finish)$'){[CreeWindow]::AssertSquareLogo($h,$file);Write-Host 'PASS: actual square brand bitmap control and loaded image'}
  elseif($name -match '-(license|directory|progress-.+)$'){[CreeWindow]::AssertHeaderLogo($h,$file);Write-Host 'PASS: actual header logo pixel bounds'}
  $script:meta += [pscustomobject]@{page=$name;dpi=[CreeWindow]::GetDpiForWindow($h);text=[CreeWindow]::Contents($h);sha256=(Get-FileHash -LiteralPath $file).Hash}
  Write-Host "Captured $name"
}
function RunSilent([string]$file){
  $p=Start-Process -FilePath $file -ArgumentList '/S' -PassThru
  if(!$p.WaitForExit(420000)){throw "Timeout: $file"}
  if($p.ExitCode -ne 0){throw "Exit $($p.ExitCode): $file"}
}
function RunInteractive([bool]$upgrade){
  $p=Start-Process -FilePath $exe -PassThru
  $prefix=if($upgrade){'upgrade'}else{'fresh'}
  $pattern=if($upgrade){'从 V0\.38 更新至 V0\.39'}else{'安装 Cree IME V0\.39 Beta'}
  $h=FindPage $pattern
  SavePage $h ($prefix+'-welcome')
  [CreeWindow]::Click($h,1)
  if(!$upgrade){
    $h=FindPage '许可证|许可协议|License Agreement'
    SavePage $h 'fresh-license'
    [CreeWindow]::Click($h,1)
    $h=FindPage '选择安装目录|安装位置|Choose Install Location'
    SavePage $h 'fresh-directory'
    [CreeWindow]::Click($h,1)
  }
  $seen=@{}
  $until=(Get-Date).AddMinutes(8)
  $finished=$false
  do{
    foreach($h in @(GetInstallerWindows)){
      $s=[CreeWindow]::Contents($h)
      if(($s -match 'Cree IME 已就绪') -and [CreeWindow]::CanClick($h,1)){
        SavePage $h ($prefix+'-finish')
        [CreeWindow]::Click($h,1)
        $finished=$true
        break
      }
      $stage=$null
      if($s -match '正在验证'){$stage='verify'}
      elseif($s -match '正在部署'){$stage='deploy'}
      elseif($s -match '正在配置'){$stage='configure'}
      elseif($s -match '正在更新'){$stage='backup'}
      elseif($s -match '正在安装'){$stage='extract'}
      if($stage -and !$seen.ContainsKey($stage)){
        SavePage $h ($prefix+'-progress-'+$stage)
        $seen[$stage]=$true
      }
    }
    if($finished){break}
    if($p.HasExited){throw "Interactive installer exited unexpectedly ($($p.ExitCode))"}
    Start-Sleep -Milliseconds 150
  }while((Get-Date) -lt $until)
  if(!$finished -or $seen.Count -lt 1){throw 'Missing actual progress or finish screenshot'}
  if(!$p.WaitForExit(60000) -or $p.ExitCode -ne 0){throw 'Interactive installation did not finish successfully'}
  Assert-Version 'V0.39'
}
function Run-HeaderProbe {
  # Render the same MUI2 header/bitmap/font in a real NSIS license page,
  # before the costly native build. The probe contains no product payload.
  $output=Join-Path $root 'cree/output'
  $source=Get-Content -LiteralPath (Join-Path $output 'install-cree.nsi') -Raw -Encoding UTF8
  $defs=[regex]::Matches($source,'(?m)^(?:!define MUI_(?:HEADERIMAGE(?:_RIGHT|_BITMAP|_BITMAP_STRETCH)?|BGCOLOR|TEXTCOLOR)(?:[ \t]+[^\r\n]+)?|SetFont [^\r\n]+|ManifestDPIAware [^\r\n]+)\r?$') | ForEach-Object {$_.Value.TrimEnd()}
  if($defs.Count -ne 8){throw "Unexpected production header declarations: $($defs.Count)"}
  $script:exe=Join-Path $env:RUNNER_TEMP 'Cree-Header-Probe.exe'
  $probe=Join-Path $output 'ci-header-probe.nsi'
  $draw=[regex]::Match($source,'(?ms)^Function DrawBrandLogo\r?\n.*?^FunctionEnd').Value
  $free=[regex]::Match($source,'(?ms)^Function FreeBrandLogo\r?\n.*?^FunctionEnd').Value
  if(!$draw -or !$free){throw 'Production wizard logo functions not found'}
  $body=@(
    'Unicode true',
    '!include "MUI2.nsh"',
    'Name "Cree Header Probe"',
    ('OutFile "'+$script:exe+'"'),
    'RequestExecutionLevel user'
  )+@($defs)+@(
    'Var LayoutPage',
    'Var LayoutLogo',
    'Var LayoutLogoBitmap',
    '!define MUI_WELCOMEFINISHPAGE_BITMAP "cree-finish.bmp"',
    '!define MUI_WELCOMEPAGE_TITLE "Cree logo probe"',
    '!define MUI_PAGE_CUSTOMFUNCTION_SHOW ProbeWelcome',
    '!define MUI_PAGE_CUSTOMFUNCTION_DESTROYED FreeBrandLogo',
    '!insertmacro MUI_PAGE_WELCOME',
    '!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"',
    '!insertmacro MUI_PAGE_INSTFILES',
    '!insertmacro MUI_LANGUAGE "SimpChinese"',
    'Section',
    'SectionEnd',
    'Function ProbeWelcome',
    '  StrCpy $LayoutPage $mui.WelcomePage',
    '  Call DrawBrandLogo',
    'FunctionEnd',
    $draw,
    $free
  )
  $body | Set-Content -LiteralPath $probe -Encoding UTF8
  $nsis=Join-Path ${env:ProgramFiles(x86)} 'NSIS\makensis.exe'
  if(!(Test-Path -LiteralPath $nsis)){throw 'NSIS not installed'}
  & $nsis $probe | Out-Host
  if($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $script:exe)){throw 'Header probe compilation failed'}
  $p=Start-Process -FilePath $script:exe -PassThru
  try{
    $h=FindPage 'Cree logo probe'
    SavePage $h 'probe-welcome'
    [CreeWindow]::Click($h,1)
    $h=FindPage '许可证|许可协议|License Agreement'
    SavePage $h 'probe-license'
    [CreeWindow]::Click($h,2)
    if(!$p.WaitForExit(15000)){throw 'Header probe did not close'}
    Write-Host 'PASS: production header declarations and generated artwork rendered in real MUI2'
  }finally{
    if(!$p.HasExited){$p.Kill();$p.WaitForExit()}
    $p.Dispose()
    Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
  }
}
try{
  Write-Host "Independent installer UI scenario: $Scenario"
  if($Scenario -eq 'header-probe'){Run-HeaderProbe;return}
  Assert-Clean
  if($Scenario -eq 'fresh'){
    RunInteractive $false
    $p=Start-Process -FilePath $exe -PassThru
    $h=FindPage '检测到不支持升级的版本或安装残留' -kind confirmation
    SavePage $h 'duplicate-install-refused'
    $h=FindPage '检测到不支持升级的版本或安装残留' -kind confirmation
    Write-Host ("Refusal dialog controls:"+[CreeWindow]::DescribeButtons($h))
    [CreeWindow]::Confirm($h)
    if(!$p.WaitForExit(60000) -or $p.ExitCode -ne 2){throw 'Duplicate refusal did not return expected error'}
    Assert-Version 'V0.39'
    Run-ActualUninstaller
    Write-Host 'PASS: actual fresh welcome, license, observed progress, finish, duplicate refusal and uninstall'
  }else{
    RunSilent $old
    Assert-Version 'V0.38'
    $data=Join-Path $env:APPDATA 'CreeIME'
    $marker=Join-Path $data 'ci-ui-upgrade-marker.txt'
    Set-Content -LiteralPath $marker -Value 'preserve V0.38 user data through upgrade'
    $hash=(Get-FileHash -LiteralPath $marker -Algorithm SHA256).Hash
    $settings=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -PassThru
    $limit=[DateTime]::UtcNow.AddSeconds(40)
    while(!$settings.HasExited -and !$settings.MainWindowHandle -and [DateTime]::UtcNow -lt $limit){
      Start-Sleep -Milliseconds 150
      $settings.Refresh()
    }
    if($settings.HasExited -or !$settings.MainWindowHandle){throw 'Settings window was not visible before upgrade'}
    RunInteractive $true
    if(!$settings.HasExited){throw 'Upgrade left original settings UI running'}
    $stages=Get-Content -LiteralPath (Join-Path $dir 'cree-install-stage.log')
    if($stages -notcontains 'previous-program-retired | result=0'){
      $stages | Out-Host
      throw 'Verified old release was not retired'
    }
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-FileHash -LiteralPath $marker -Algorithm SHA256).Hash -ne $hash){throw 'Upgrade did not preserve V0.38 user marker'}
    Run-ActualUninstaller
    if(!(Test-Path -LiteralPath $marker -PathType Leaf) -or (Get-FileHash -LiteralPath $marker -Algorithm SHA256).Hash -ne $hash){throw 'Uninstall did not preserve V0.38 user marker'}
    Write-Host 'PASS: actual upgrade welcome, observed progress, finish, user data preservation and uninstall'
  }
}finally{
  ConvertTo-Json -InputObject $meta -Depth 4|Set-Content -LiteralPath (Join-Path $out 'capture.json') -Encoding UTF8
  Stop-Transcript
}
