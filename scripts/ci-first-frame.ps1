param([Parameter(Mandatory=$true)][string]$Baseline,[string]$Update)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable Windows runner required'}
$data=Join-Path $env:APPDATA 'CreeIME'
if(Test-Path -LiteralPath $data){throw 'Expected a clean user profile'}
New-Item -ItemType Directory -Path $data,frames|Out-Null
@'
patch:
  "app_options/inline.exe/inline_preedit": true
  "app_options/external.exe/inline_preedit": false
'@ | Set-Content -LiteralPath (Join-Path $data 'cree.custom.yaml') -Encoding ascii
$vs=& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products '*' -property installationPath
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments "-arch=x64 -host_arch=x64"
cl.exe /nologo /O2 /utf-8 /EHsc /std:c++17 /MT tests\tsf_host.cpp
if($LASTEXITCODE){throw 'Host compilation failed'}
$env:CREE_DISPOSABLE_TSF_TEST='1'
foreach($app in 'inline','external'){Copy-Item -LiteralPath '.\tsf_host.exe' -Destination "$app.exe"}
function Measure-CreeFirstFrame([string]$installer,[string]$release){
  $p=Start-Process -FilePath $installer -ArgumentList '/S' -PassThru -WindowStyle Hidden
  if(!$p.WaitForExit(420000) -or $p.ExitCode){throw 'First frame install failed'}
  $server=Get-Process CreeIMEServer
  if($server.Count -ne 1 -or $server.Path -ne "$env:ProgramFiles\Cree IME\CreeIMEServer.exe"){throw 'Service mismatch'}
  $env:CREE_TEST_PID=[string]$server.Id
  $registered=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME').DisplayVersion
  if($registered -ne $release){throw 'Unexpected installer version'}
  for($trial=0;$trial -lt 5;$trial++){
    foreach($app in 'inline','external'){
      Write-Host "TEST $release $app $trial"
      & ".\$app.exe" --first-frame | Tee-Object -FilePath "frames/$release-$app-$trial.txt"
      if($LASTEXITCODE -or $server.HasExited){throw "First frame failed $release $app $trial"}
    }
  }
}
Measure-CreeFirstFrame $Baseline 'V0.44.1 Beta 1'
if($Update){Measure-CreeFirstFrame $Update 'V0.44.1 Beta 2'}
