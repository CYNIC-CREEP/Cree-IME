param([int]$WindowProcess,[ValidateSet('light','dark','reopened','system','beta','initial','colors','restored','library','lts','about')][string]$Stage)
$ErrorActionPreference='Stop'
if($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:CREE_DISPOSABLE_TSF_TEST -ne '1'){throw 'Disposable CI account only'}
$ui=Get-Process -Id $WindowProcess
if($ui.Path -ne (Join-Path $env:ProgramFiles 'Cree IME\CreeIMESettings.exe') -or !$ui.MainWindowHandle){throw 'Expected installed test settings'}
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class FrameProof {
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
if($width -le 0 -or $width -gt 3000 -or $height -le 0 -or $height -gt 2500){throw 'Window bounds'}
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
    if ($hr -ne 0 -or $flag -ne $expected){throw "Wrong DWM caption in $Stage"}
    $observed=([int]$c.R+[int]$c.G+[int]$c.B) -lt 384
    if ($observed -ne [bool]$expected){throw "Wrong caption pixels in $Stage"}
  }
} finally {$bitmap.Dispose()}
