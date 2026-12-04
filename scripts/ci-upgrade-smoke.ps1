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
Run (Join-Path $root 'upgrade-old/Cree-IME-V0.04-Setup.exe')
if((Get-ItemProperty $key).DisplayVersion -ne 'V0.04'){throw 'Wrong old version'}
$marker=Join-Path $data 'upgrade-test-marker.txt'
Set-Content -LiteralPath $marker 'preserve original user data'
$oldServer=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
Start-Sleep -Seconds 3
if($oldServer.HasExited){throw 'Old service exited'}
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.05-Setup.exe')
if((Get-ItemProperty $key).DisplayVersion -ne 'V0.05'){throw 'Upgrade version mismatch'}
if((Get-Content -LiteralPath $marker -Raw).Trim() -ne 'preserve original user data'){throw 'User data not preserved'}
$backupRoot=Join-Path $env:LOCALAPPDATA 'CreeIME-backups'
$backups=@(Get-ChildItem -LiteralPath $backupRoot -Recurse -File -Filter 'upgrade-test-marker.txt')
if($backups.Count -lt 1){throw 'Backup marker missing'}
foreach($name in @('CreeBrand-v005.ico','CreeIMESettings.exe','CreeIMEServer.exe')){if(!(Test-Path (Join-Path $dir $name))){throw "Missing $name"}}
$desktop=[Environment]::GetFolderPath('CommonDesktopDirectory')
if(!(Test-Path (Join-Path $desktop 'Cree IME.lnk'))){throw 'Desktop shortcut missing'}
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.05-Setup.exe') 2
Write-Host 'PASS: V0.04 to V0.05 upgrade, data and backup marker preserved, duplicate install refused'
