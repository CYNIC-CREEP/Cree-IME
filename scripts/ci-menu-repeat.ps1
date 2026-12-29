param([Parameter(Mandatory=$true)][string]$Installer)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable Windows runner required'}
$data=Join-Path $env:APPDATA 'CreeIME'
if(Test-Path -LiteralPath $data){throw 'Expected a clean user profile'}
New-Item -ItemType Directory -Path $data | Out-Null
@'
patch:
  "app_options/western.exe/ascii_mode": false
  "app_options/western.exe/ascii_punct": true
  "app_options/western.exe/cree_english_completion": true
  "app_options/chinese.exe/ascii_mode": false
  "app_options/chinese.exe/ascii_punct": false
  "app_options/chinese.exe/cree_english_completion": false
  "app_options/western_plain.exe/ascii_mode": false
  "app_options/western_plain.exe/ascii_punct": true
  "app_options/western_plain.exe/cree_english_completion": false
  "app_options/chinese_assist.exe/ascii_mode": false
  "app_options/chinese_assist.exe/ascii_punct": false
  "app_options/chinese_assist.exe/cree_english_completion": true
'@ | Set-Content -LiteralPath (Join-Path $data 'cree.custom.yaml') -Encoding ascii
$p=Start-Process -FilePath $Installer -ArgumentList '/S' -PassThru -WindowStyle Hidden
if(!$p.WaitForExit(420000) -or $p.ExitCode){throw 'Mode probe install failed'}
$vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products '*' -property installationPath
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments "-arch=x64 -host_arch=x64"
cl.exe /nologo /utf-8 /EHsc /std:c++17 /MT tests\tsf_host.cpp
if($LASTEXITCODE){throw 'Host compilation failed'}
$env:CREE_DISPOSABLE_TSF_TEST='1'

Copy-Item -LiteralPath '.\tsf_host.exe' -Destination 'chinese.exe'
for($trial=1;$trial -le 10;$trial++){
  Write-Host "Trial $trial"
  & '.\chinese.exe' --chinese
  if($LASTEXITCODE){
    Get-Process -Name CreeIMESettings -ErrorAction SilentlyContinue | Select-Object Responding,Id,MainWindowTitle,Handles,StartTime | Format-Table
    throw "Immediate close failed on trial $trial"
  }
}
