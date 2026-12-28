# Disposable hosted runner only. Uses the production NSIS guard and section prefix;
# never installs software, changes registry, or creates the selected target.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable hosted runner required'}
$root=Split-Path -Parent $PSScriptRoot
$log=Join-Path $root 'path-guard-diagnostics'
New-Item -ItemType Directory -Force $log|Out-Null
Start-Transcript -Path (Join-Path $log 'guard.log')
$source=Join-Path $root 'cree/output/install-cree.nsi'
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
!include "CreeWizard.nsh"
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
  function Test-Guard([string]$label,[string]$target,[string]$arguments,[int]$expected,[string]$reason=''){
    Write-Host "CASE $label : $target"
    $directReport=Join-Path $log 'direct-report.txt'
    Remove-Item -LiteralPath $directReport -ErrorAction SilentlyContinue
    & "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'validate-install-path.ps1') -Target $target -Mode Fresh -Report $directReport
    $want=if($expected -eq 0){0}else{1}
    if($LASTEXITCODE -ne $want){throw "Direct path policy returned $LASTEXITCODE; expected $want"}
    $directText=Get-Content -LiteralPath $directReport -Raw
    if($expected -eq 0 -and $directText -cne 'OK: Fresh; host=x64; PS=5.1'){throw "Unexpected direct host: $directText"}
    if($reason -and $directText -notlike "*$reason*"){throw "Unexpected direct rejection: $directText"}
    Remove-Item -LiteralPath $seen,$report -ErrorAction SilentlyContinue
    $psi=[System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=$exe
    $psi.Arguments=$arguments
    $psi.UseShellExecute=$false
    $p=[System.Diagnostics.Process]::Start($psi)
    try{
      if(!$p.WaitForExit(180000)){$p.Kill($true);throw "Probe timeout: $label"}
      if(Test-Path -LiteralPath $report){
        $actualReport=Get-Content -LiteralPath $report -Raw
        Write-Host $actualReport
        if($expected -eq 0 -and $actualReport -cne 'OK: Fresh; host=x64; PS=5.1'){throw "Unexpected NSIS host: $actualReport"}
        if($expected -eq 20 -and $reason -and $actualReport -notlike "*$reason*"){throw "Unexpected NSIS rejection: $actualReport"}
      }elseif($expected -ne 2){throw 'Missing NSIS guard report'}
      if($p.ExitCode -ne $expected){throw "NSIS $label returned $($p.ExitCode), expected $expected (20=policy, 21=execution, 22=evidence)"}
    }finally{$p.Dispose()}
    if($expected -eq 0){
      $actual=Get-Content -LiteralPath $seen -Raw -Encoding Unicode
      if($actual -cne $target){throw "NSIS path mismatch: $actual vs $target"}
      if(Test-Path -LiteralPath $target){throw 'Probe modified target'}
    }elseif(Test-Path -LiteralPath $seen){throw 'Rejected path reached successful installation branch'}
    Write-Host "PASS $label"
  }
  # Deliberately reproduce PS7 module inheritance through the x86 NSIS process.
  $oldModulePath=$env:PSModulePath
  $env:PSModulePath=Join-Path $PSHOME 'Modules'
  try{
  Test-Guard 'default silent' $default '/S' 0
  Test-Guard 'Unicode and spaces silent' $custom "/S /D=$custom" 0
  $unsafe=Join-Path $env:LOCALAPPDATA 'Cree Guard CI'
  Test-Guard 'user-data location rejected' $unsafe "/S /D=$unsafe" 20 'System or user-data directory is not allowed'
  $unsafe=Join-Path $env:WINDIR 'Cree Guard CI'
  Test-Guard 'Windows directory rejected' $unsafe "/S /D=$unsafe" 20 'System or user-data directory is not allowed'
  $existing=Join-Path $env:ProgramFiles 'Cree Guard Existing CI'
  if(Test-Path -LiteralPath $existing){throw 'Unexpected existing test fixture'}
  New-Item -ItemType Directory -Path $existing|Out-Null
  try{
    $sentinel=Join-Path $existing 'unrelated.txt'
    Set-Content -LiteralPath $sentinel 'keep'
    Test-Guard 'existing directory refused at init' $existing "/S /D=$existing" 2 'Choose a new, unused program directory'
    if((Get-Content -LiteralPath $sentinel -Raw).Trim() -ne 'keep'){throw 'Existing fixture changed'}
  }finally{
    Remove-Item -LiteralPath (Join-Path $existing 'unrelated.txt') -Force -ErrorAction SilentlyContinue
    [IO.Directory]::Delete($existing,$false)
  }
  }finally{$env:PSModulePath=$oldModulePath}
}finally{
  Remove-Item -LiteralPath $probe,$exe,$seen -Force -ErrorAction SilentlyContinue
  Stop-Transcript
}

# All assertions and cleanup above must complete without a terminating error.
# The final deliberately rejected validator subprocess returns 1. Do not let
# the Actions pwsh wrapper propagate that expected native exit code as a job failure.
Write-Host 'PASS: all real NSIS silent path guard cases'
exit 0
