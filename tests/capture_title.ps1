param([int]$WindowProcess,[ValidateSet('conflicts','report','countdown','manual','all','mine','phrases','appearance','draft','recovered','light','dark','reopened','system','new','edit','max','small','initial','restore-window','drag','double','colors','restored','library','lts','about')][string]$Stage)
$ErrorActionPreference='Stop'
if($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:CREE_DISPOSABLE_TSF_TEST -ne '1'){throw 'Disposable CI account only'}
$ui=Get-Process -Id $WindowProcess
if($ui.Path -ne (Join-Path $env:ProgramFiles 'Cree IME\CreeIMESettings.exe') -or !$ui.MainWindowHandle){throw 'Expected installed test settings'}
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class FrameProof {
  [StructLayout(LayoutKind.Sequential)]public struct Point{public int x,y;}
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h,int cmd);
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
  [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w, uint flags);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x,int y);
  [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h,ref Point p);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern void mouse_event(uint flags,uint dx,uint dy,uint data,UIntPtr extra);
  [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h,[Out]int[] rect);
  [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
  public static void MinimizeButton(IntPtr h){
    SetForegroundWindow(h);
    System.Threading.Thread.Sleep(450);
    var rect=new int[4];
    if(!GetClientRect(h,rect))throw new Exception("Client rectangle");
    var scale=GetDpiForWindow(h)/96.0;
    var p=new Point{x=rect[2]-(int)(115*scale),y=(int)(15*scale)};
    if(!ClientToScreen(h,ref p)||!SetCursorPos(p.x,p.y))throw new Exception("Point");
    System.Threading.Thread.Sleep(250);
    if(GetAncestor(WindowFromPoint(p),2)!=h)throw new Exception("Incorrect settings window before button click");
    mouse_event(2,0,0,0,UIntPtr.Zero);
    try { System.Threading.Thread.Sleep(85); }
    finally { mouse_event(4,0,0,0,UIntPtr.Zero); }
    int seen=0;
    for(int i=0;i<80;i++) {
      System.Threading.Thread.Sleep(25);
      if(IsIconic(h))seen++;
    }
    Console.WriteLine("Minimize verified for "+seen+" of 80 samples");
  }
  public static void TestCaption(IntPtr h,bool dbl) {
    var p=new Point{x=320,y=17};
    SetForegroundWindow(h);
    System.Threading.Thread.Sleep(250);
    if(!ClientToScreen(h,ref p)||!SetCursorPos(p.x,p.y))throw new Exception("test desktop unavailable");
    System.Threading.Thread.Sleep(120);
    for(int i=0;i<(dbl?2:1);i++){
      if(GetAncestor(WindowFromPoint(p),2)!=h)throw new Exception("wrong foreground target");
      mouse_event(2,0,0,0,UIntPtr.Zero);
      try {
        System.Threading.Thread.Sleep(dbl?45:260);
        if(!dbl){
          for(int j=0;j<10;j++){
            SetCursorPos(p.x+4*(j+1),p.y+2*(j+1));
            System.Threading.Thread.Sleep(28);
          }
        }
      }finally{mouse_event(4,0,0,0,UIntPtr.Zero);}
      System.Threading.Thread.Sleep(75);
    }
  }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, [Out] int[] rect);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h,IntPtr dc,uint mode);
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h,int id,out int value,int size);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@
[void][FrameProof]::SetProcessDPIAware()
$handle=$ui.MainWindowHandle
$rect=New-Object int[] 4
if(![FrameProof]::GetWindowRect($handle,$rect)){throw 'Window rect'}
$width=$rect[2]-$rect[0];$height=$rect[3]-$rect[1]
if($width -le 0 -or $width -gt 5000 -or $height -le 0 -or $height -gt 4200){throw 'Window bounds'}
if($Stage -eq 'restore-window'){
  [FrameProof]::MinimizeButton($handle)
  if(![FrameProof]::IsIconic($handle)){throw "Expected minimized"}
  [void][FrameProof]::ShowWindowAsync($handle,9)
  Start-Sleep -Milliseconds 800
  if([FrameProof]::IsIconic($handle)){throw "Remained minimized"}
  Write-Host 'PASS: minimize and restore'
  exit 0
}
if($Stage -in 'double','drag'){
  [FrameProof]::TestCaption($handle,$Stage -eq 'double')
  Start-Sleep -Milliseconds 500
  $after=New-Object int[] 4
  if(![FrameProof]::GetWindowRect($handle,$after)){throw 'Window rect'}
  if($Stage -eq 'drag'){
    if($rect[0] -eq $after[0] -or $rect[1] -eq $after[1]){throw 'Actual move was not observed'}
    Write-Host ('PASS: actual drag by {0} x {1}' -f ($after[0]-$rect[0]),($after[1]-$rect[1]))
  }
  exit 0
}
$flag=-1
$hr=[FrameProof]::DwmGetWindowAttribute($handle,20,[ref]$flag,4)
$bitmap=New-Object System.Drawing.Bitmap($width,$height)
try {
  $graphics=[Drawing.Graphics]::FromImage($bitmap)
  try {
    $hdc=$graphics.GetHdc()
    try {$printed=[FrameProof]::PrintWindow($handle,$hdc,2)}
    finally {$graphics.ReleaseHdc($hdc)}
  }finally{$graphics.Dispose()}
  if(!$printed){throw 'PrintWindow failed'}
  $c=$bitmap.GetPixel([int]($width/2),18)
  $dest=Join-Path (Resolve-Path 'settings-proof') ("frame-"+$Stage+".png")
  $bitmap.Save($dest,[Drawing.Imaging.ImageFormat]::Png)
  Write-Host "Windows title $Stage dwm-result=$hr flag=$flag caption-rgb=$($c.R),$($c.G),$($c.B)"
  if ($Stage -in 'light','dark','reopened','colors','restored') {
    $expected=if ($Stage -eq 'light'){0}else{1}
    # Borderless windows paint the top row themselves. Check actual pixels below.
    $observed=([int]$c.R+[int]$c.G+[int]$c.B) -lt 384
    if ($observed -ne [bool]$expected){throw "Wrong caption pixels in $Stage"}
  }
} finally {$bitmap.Dispose()}
