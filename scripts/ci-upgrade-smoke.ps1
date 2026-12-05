$ErrorActionPreference='Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {throw 'Disposable hosted runner required'}
$root=Split-Path -Parent $PSScriptRoot
$dir=Join-Path $env:ProgramFiles 'Cree IME'
$data=Join-Path $env:APPDATA 'CreeIME'
$key='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
function Run([string]$exe,[int]$want=0){
  $p=Start-Process -FilePath $exe -ArgumentList '/S' -PassThru
  if(!$p.WaitForExit(420000)){$p.Kill($true);throw "Installer timeout: $exe"}
  if($p.ExitCode -ne $want){throw "$exe exit $($p.ExitCode), expected $want"}
}
Run (Join-Path $root 'upgrade-old/Cree-IME-V0.14-Setup.exe')
if((Get-ItemProperty $key).DisplayVersion -ne 'V0.14'){throw 'Wrong old version'}
$marker=Join-Path $data 'upgrade-test-marker.txt'
Set-Content -LiteralPath $marker 'preserve original user data'
$custom=Join-Path $data 'weasel.custom.yaml'
Set-Content -LiteralPath $custom -Encoding utf8 -Value @'
patch:
  "style/horizontal": false
  "app_options/cree-upgrade-test.exe/ascii_mode": true
'@
$customHash=(Get-FileHash -LiteralPath $custom).Hash
$personal=Join-Path $data 'cree_personal.dict.yaml'
@'
---
name: cree_personal
version: "1"
sort: by_weight
...
你好	nǐ hǎo	100
'@ | Set-Content -LiteralPath $personal -Encoding utf8
$personalHash=(Get-FileHash -LiteralPath $personal).Hash
$phrase=Join-Path $data 'custom_phrase.dict.yaml'
Copy-Item (Join-Path $dir 'data/custom_phrase.dict.yaml') $phrase -Force
$lines=Get-Content -LiteralPath $phrase -Encoding utf8
$lines=$lines | Where-Object { $_ -notmatch '\tzzbiggamma\t' }
$lines=$lines | ForEach-Object { if($_ -match '\tzzrustlet\t'){"My custom Rust template`tzzrustlet`t100"}else{$_} }
Set-Content -LiteralPath $phrase -Value $lines -Encoding utf8
$oldServer=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
Start-Sleep -Seconds 3
if($oldServer.HasExited){throw 'Old service exited'}
$bench=Join-Path $root 'benchmark/cree-native-regression.exe'
Write-Host 'V0.14 synthetic IPC baseline'
& $bench --benchmark
if($LASTEXITCODE -ne 0){throw 'Old IPC benchmark failed'}
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.15-Setup.exe')
if((Get-ItemProperty $key).DisplayVersion -ne 'V0.15'){throw 'Upgrade version mismatch'}
if((Get-Content -LiteralPath $marker -Raw).Trim() -ne 'preserve original user data'){throw 'User data not preserved'}
if((Get-FileHash -LiteralPath $custom).Hash -ne $customHash){throw 'User configuration changed during upgrade'}
if((Get-FileHash -LiteralPath $personal).Hash -ne $personalHash){throw 'Personal dictionary changed during upgrade'}
$rows=Get-Content -LiteralPath $phrase -Raw -Encoding utf8
if($rows -match '\tzzbiggamma\t'){throw 'Deleted old template resurrected'}
if($rows -notmatch 'My custom Rust template\tzzrustlet\t100'){throw 'User template changed'}
if($rows -notmatch '\tzzhookarrow\t'){throw 'New template was not migrated'}
$backupRoot=Join-Path $env:LOCALAPPDATA 'CreeIME-backups'
$backups=@(Get-ChildItem -LiteralPath $backupRoot -Recurse -File -Filter 'upgrade-test-marker.txt')
if($backups.Count -lt 1){throw 'Backup marker missing'}
foreach($name in @('CreeBrand-v005.ico','CreeIMESettings.exe','CreeIMEServer.exe')){if(!(Test-Path (Join-Path $dir $name))){throw "Missing $name"}}
$desktop=[Environment]::GetFolderPath('CommonDesktopDirectory')
if(!(Test-Path (Join-Path $desktop 'Cree IME.lnk'))){throw 'Desktop shortcut missing'}
$check=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -ArgumentList '--ci-verify-upgrade' -PassThru
if(!$check.WaitForExit(30000) -or $check.ExitCode -ne 0){throw 'Upgraded deployed settings or grave key mapping mismatch'}
$newServer=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
Start-Sleep -Seconds 3
Write-Host 'V0.15 synthetic IPC comparison'
& $bench --benchmark
if($LASTEXITCODE -ne 0){throw 'New IPC benchmark failed'}
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.15-Setup.exe') 2
Write-Host 'PASS: V0.14 to V0.15 upgrade, data and backup marker preserved, duplicate install refused'
