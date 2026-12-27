param([Parameter(Mandatory=$true)][string]$Baseline,[string]$Update)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable Windows runner required'}
$data=Join-Path $env:APPDATA 'CreeIME'
if(Test-Path -LiteralPath $data){throw 'Expected a clean user profile'}
New-Item -ItemType Directory -Path $data,wrap-fixtures|Out-Null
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
# These are test harnesses using process-name rules. No system binary is modified.
foreach($app in 'inline','external','notepad'){Copy-Item -LiteralPath '.\tsf_host.exe' -Destination "wrap-fixtures/$app.exe"}
function Test-CreeWrap([string]$installer,[string]$version){
  $p=Start-Process -FilePath $installer -ArgumentList '/S' -PassThru -WindowStyle Hidden
  if(!$p.WaitForExit(420000) -or $p.ExitCode){throw 'Wrap fixture install failed'}
  $failed=@()
  foreach($app in 'inline','external','notepad'){
    Write-Host "RICHEDIT $version $app"
    $mode=if($version -eq 'V0.40' -and $app -eq 'notepad'){'--stable-wrap'}else{'--wrap'}
    & ".\wrap-fixtures\$app.exe" $mode
    if($LASTEXITCODE){$failed+=$app}
  }
  if($failed.Count){throw "Host failures $failed"}
}
Test-CreeWrap $Baseline 'V0.39'
if($Update){Test-CreeWrap $Update 'V0.40'}
