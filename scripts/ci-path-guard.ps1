# Disposable hosted runner only. Uses the production NSIS guard and section prefix;
# never installs software, changes registry, or creates the selected target.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable hosted runner required'}
$root=Split-Path -Parent $PSScriptRoot
$log=Join-Path $root 'path-guard-diagnostics'
New-Item -ItemType Directory -Force $log|Out-Null
Start-Transcript -Path (Join-Path $log 'guard.log')
$source=Join-Path $root 'weasel/output/install-cree.nsi'
$probe=Join-Path (Split-Path $source) 'ci-path-guard-probe.nsi'
$exe=Join-Path $env:RUNNER_TEMP 'cree-path-guard-probe.exe'
$seen=Join-Path $env:RUNNER_TEMP 'cree-path-guard-seen.txt'
$report=Join-Path $log 'validator-report.txt'
$nsis=Join-Path ${env:ProgramFiles(x86)} 'NSIS/Bin/makensis.exe'
try{
  if(!(Test-Path -LiteralPath $nsis)){throw 'NSIS not installed on runner'}
  $src=Get-Content -LiteralPath $source -Raw -Encoding UTF8
  $guard=[regex]::Match($src,'(?ms)^Function ValidateProgramPath\r?\n.*?^FunctionEnd').Value
  $init=[regex]::Match($src,'(?ms)^Function \.onInit\r?\n.*?^FunctionEnd').Value
  $section=[regex]::Match($src,'(?ms)^Section "Cree IME"\r?\n.*?^path_validated:\r?$').Value
  if(!$guard -or !$init -or !$section){throw 'Production guard extraction failed'}
  $head=@'
Unicode true
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
!include "StrFunc.nsh"
${StrStr}
Name "Cree Path Guard CI Probe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
Var UpgradeFrom
Var InPlace
Var UpgradeGuard
Var BackupRoot
Var InstallStage
Var ChildResult
Var StageDir
Var PreviousDir
Var WelcomeMessage
Var FinishMessage
Var PathMode
'@
  $tail=@'
  FileOpen $0 "__SEEN__" w
  IfErrors probe_failed
  FileWriteUTF16LE /BOM $0 "$INSTDIR"
  FileClose $0
  SetErrorLevel 0
  Quit
probe_failed:
  SetErrorLevel 22
  Quit
SectionEnd
'@
  # Capture the private validator result before the probe exits, only in CI.
  $capture='  CopyFiles /SILENT "$PLUGINSDIR\cree-path-report.txt" "{0}"' -f $report
  $section=$section.Replace('  Call ValidateProgramPath',('  Call ValidateProgramPath'+[Environment]::NewLine+$capture))
  $content=@($head,('OutFile "{0}"' -f $exe),$guard,$init,$section,$tail.Replace('__SEEN__',$seen)) -join [Environment]::NewLine
  Set-Content -LiteralPath $probe -Value $content -Encoding utf8BOM
  & $nsis $probe
  if($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $exe)){throw 'Probe compilation failed'}
  $default=Join-Path $env:ProgramFiles 'Cree IME'
  $custom=Join-Path $env:ProgramFiles ('Cree IME '+[char]0x6D4B+[char]0x8BD5+' CI')
  function Test-Guard([string]$label,[string]$target,[string]$arguments,[int]$expected){
    Write-Host "CASE $label : $target"
    & "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'validate-install-path.ps1') -Target $target -Mode Fresh
    $want=if($expected -eq 0){0}else{1}
    if($LASTEXITCODE -ne $want){throw "Direct path policy returned $LASTEXITCODE; expected $want"}
    Remove-Item -LiteralPath $seen,$report -ErrorAction SilentlyContinue
    $psi=[System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=$exe
    $psi.Arguments=$arguments
    $psi.UseShellExecute=$false
    $p=[System.Diagnostics.Process]::Start($psi)
    try{
      if(!$p.WaitForExit(180000)){$p.Kill($true);throw "Probe timeout: $label"}
      if(Test-Path -LiteralPath $report){Get-Content -LiteralPath $report|Out-Host}
      if($p.ExitCode -ne $expected){throw "NSIS $label returned $($p.ExitCode), expected $expected (20=policy, 21=execution, 22=evidence)"}
    }finally{$p.Dispose()}
    if($expected -eq 0){
      $actual=Get-Content -LiteralPath $seen -Raw -Encoding Unicode
      if($actual -cne $target){throw "NSIS path mismatch: $actual vs $target"}
      if(Test-Path -LiteralPath $target){throw 'Probe modified target'}
    }elseif(Test-Path -LiteralPath $seen){throw 'Rejected path reached successful installation branch'}
    Write-Host "PASS $label"
  }
  Test-Guard 'default silent' $default '/S' 0
  Test-Guard 'Unicode and spaces silent' $custom "/S /D=$custom" 0
  $unsafe=Join-Path $env:LOCALAPPDATA 'Cree Guard CI'
  Test-Guard 'user-data location rejected' $unsafe "/S /D=$unsafe" 20
  $unsafe=Join-Path $env:WINDIR 'Cree Guard CI'
  Test-Guard 'Windows directory rejected' $unsafe "/S /D=$unsafe" 20
  $existing=Join-Path $env:ProgramFiles 'Cree Guard Existing CI'
  if(Test-Path -LiteralPath $existing){throw 'Unexpected existing test fixture'}
  New-Item -ItemType Directory -Path $existing|Out-Null
  try{
    $sentinel=Join-Path $existing 'unrelated.txt'
    Set-Content -LiteralPath $sentinel 'keep'
    Test-Guard 'existing directory refused at init' $existing "/S /D=$existing" 2
    if((Get-Content -LiteralPath $sentinel -Raw).Trim() -ne 'keep'){throw 'Existing fixture changed'}
  }finally{
    Remove-Item -LiteralPath (Join-Path $existing 'unrelated.txt') -Force -ErrorAction SilentlyContinue
    [IO.Directory]::Delete($existing,$false)
  }
}finally{
  Remove-Item -LiteralPath $probe,$exe,$seen -Force -ErrorAction SilentlyContinue
  Stop-Transcript
}
