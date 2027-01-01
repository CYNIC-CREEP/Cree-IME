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
& ".\tsf_host.exe" --undo-learning
if($LASTEXITCODE){throw 'Undo-learning TSF verification failed'}
$failed=@()
foreach($mode in 'chinese','western_plain','western','chinese_assist'){
 $punctuation=$mode.Split('_')[0]
 Copy-Item -LiteralPath '.\tsf_host.exe' -Destination "$mode.exe"
 Write-Host "Testing $mode.exe"
 & ".\$mode.exe" "--$punctuation"
 if($LASTEXITCODE){$failed+=$mode}
}
if($failed.Count){throw "Input mode checks failed for $failed"}
& ".\tsf_host.exe" --name-menu
if($LASTEXITCODE){throw 'TSF personal name draft failed'}
$exe=Join-Path $env:ProgramFiles 'Cree IME\CreeIMESettings.exe'
$check=Start-Process -FilePath $exe -ArgumentList '--ci-personal' -PassThru -WindowStyle Hidden
if(!$check.WaitForExit(420000) -or $check.ExitCode){
  $detail=Join-Path $env:RUNNER_TEMP 'cree-personal-check.txt'
  if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail -Encoding utf8 | Out-Host}
  throw 'Personal vocabulary, import, export or actual deployment failed'
}
Write-Host 'PASS: personal names, CSV import, TSV backup, conflict protection, add/remove, quick word and U/V toggle after deployment'
& ".\tsf_host.exe" --name-initials
if($LASTEXITCODE){throw 'Name initials did not update after explicit TSF selection'}
. (Join-Path $PSScriptRoot 'ci-service.ps1')
$service=Join-Path $env:ProgramFiles 'Cree IME\CreeIMEServer.exe'
$previous=@(Get-Process -Name CreeIMEServer)
if($previous.Count -ne 1 -or $previous[0].Path -ne $service){throw 'Wrong test service'}
$quit=Start-CreeFixtureCommand -File $service -Mode '/quit'
if(!$quit.WaitForExit(15000) -or $quit.ExitCode -or !$previous[0].WaitForExit(30000)){throw 'Service did not shut down'}
$next=Start-CreeFixtureCommand -File $service -Mode '/ensure'
$ready=Start-CreeFixtureCommand -File $service -Mode '/ready'
if(!$ready.WaitForExit(60000) -or $ready.ExitCode -or $next.HasExited){throw 'Profile restart failed'}
& ".\tsf_host.exe" --learned-initials
if($LASTEXITCODE){throw 'Name initials ranking was lost on restart'}
# Reset only this job's synthetic learning data. A personal name is not a
# learning record. Its stored file must survive unchanged and the test's
# initially lower-ranked homophone must be back in its original slot.
$namesFile=Join-Path $data 'cree_names.yaml'
$hashBefore=(Get-FileHash -LiteralPath $namesFile -Algorithm SHA256).Hash
if(!(Test-Path -LiteralPath (Join-Path $data 'cree_name_frequency.userdb') -PathType Container)){
    throw 'Missing name frequency database after confirmed selections'
}
$reset=Start-Process -FilePath $service -ArgumentList '/reset-learning' -PassThru -WindowStyle Hidden
if(!$reset.WaitForExit(120000) -or $reset.ExitCode){throw 'Could not reset the isolated profile'}
if((Get-FileHash -LiteralPath $namesFile -Algorithm SHA256).Hash -ne $hashBefore){throw 'Name directory changed during reset'}
$backups=@(Get-ChildItem -LiteralPath $data -Directory -Filter 'cree-learning-backup-*' |
    Where-Object {Test-Path -LiteralPath (Join-Path $_.FullName 'cree_name_frequency.userdb') -PathType Container})
if(!$backups.Count){throw 'No backup for name frequency records'}
& ".\tsf_host.exe" --name-initials
if($LASTEXITCODE){throw 'Original order or ability to learn was not restored'}
Write-Host 'PASS: name directory preserved, frequency backed up, original order restored and selection learned again'
