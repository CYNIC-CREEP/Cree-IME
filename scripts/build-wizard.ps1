param([switch]$Probe)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -all -products '*' -property installationPath
if(!$vs){throw 'x86 build tools missing'}
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x86 -host_arch=x64' | Out-Null
Push-Location -LiteralPath "$root\cree\wizard"
try {
  New-Item -ItemType Directory -Path bin -Force|Out-Null
  rc.exe /nologo /fo bin\CreeWizard.res CreeWizard.rc
  if($LASTEXITCODE){throw 'Installer resource compilation failed'}
  cl.exe /nologo /utf-8 /DUNICODE /D_UNICODE /std:c++17 /EHsc /O2 /MT /LD /Fo:bin\CreeWizard.obj CreeWizard.cpp bin\CreeWizard.res /link /DEF:CreeWizard.def /OUT:bin\CreeWizard.dll /IMPLIB:bin\CreeWizard.lib /DYNAMICBASE /NXCOMPAT
  if($LASTEXITCODE){throw 'Installer UI build failed'}
  if($Probe){
    $nsis=Join-Path ${env:ProgramFiles(x86)} 'NSIS\Bin\makensis.exe'
    if(!(Test-Path -LiteralPath $nsis)){ $nsis=Join-Path $env:LOCALAPPDATA 'tauri\NSIS\Bin\makensis.exe' }
    New-Item -ItemType Directory -Path '..\output\archives' -Force|Out-Null
    & $nsis /V2 /INPUTCHARSET UTF8 '..\output\cree-wizard-probe.nsi'
    if($LASTEXITCODE){throw 'NSIS UI probe failed'}
  }
}finally{Pop-Location}