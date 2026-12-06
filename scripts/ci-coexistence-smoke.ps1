# Disposable GitHub-hosted runner only. Never run on a user's Windows installation.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') { throw 'Requires a disposable GitHub-hosted Windows runner' }
if (![Environment]::Is64BitProcess) { throw '64-bit PowerShell required' }
$root = Split-Path -Parent $PSScriptRoot
$log = Join-Path $root 'smoke-diagnostics'
New-Item -ItemType Directory -Force $log | Out-Null
$dir = Join-Path $env:ProgramFiles 'Cree IME'
$data = Join-Path $env:APPDATA 'CreeIME'
$installer = Join-Path $root 'smoke-input/Cree-IME-V0.21-Setup.exe'
$clsid = '{E2390AC5-899F-4F8C-9D15-B3F780B6A127}'
$profile = '{A9F405E1-6325-4B2D-87AF-BA2981D4E730}'
$originalClsid = '{A3F4CDED-B1E9-41EE-9CA6-7B4D0DE6CB0A}'
$uninstallKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
function Assert-True([bool]$ok,[string]$message) {
  if (!$ok) { throw $message }
  Write-Host "PASS: $message"
}
function Invoke-Checked([string]$path,[string[]]$arguments,[int]$seconds,[int]$expected=0) {
  $p = Start-Process -FilePath $path -ArgumentList $arguments -PassThru
  if (!$p.WaitForExit($seconds*1000)) {
    & taskkill.exe /PID $p.Id /T /F | Out-Host
    throw "Timeout: $path"
  }
  if ($p.ExitCode -ne $expected) { throw "$path returned $($p.ExitCode); expected $expected" }
  Write-Host "PASS: $path exit code $expected"
}
function Reg-Value([string]$key,[string]$name,[Microsoft.Win32.RegistryView]$view) {
  $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,$view)
  try {
    $k = $base.OpenSubKey($key)
    if (!$k) { return $null }
    try { return $k.GetValue($name) } finally { $k.Dispose() }
  } finally { $base.Dispose() }
}
function Snapshot-Original {
  $a = [ordered]@{}
  foreach ($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)) {
    foreach ($k in @('Software\Rime\Weasel',"Software\Classes\CLSID\$originalClsid\InprocServer32")) {
      $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,$v)
      try {
        $h = $base.OpenSubKey($k)
        if ($h) {
          try { $a["$v/$k"] = @($h.GetValueNames() | Sort-Object | ForEach-Object { "$_=$($h.GetValue($_))" }) } finally { $h.Dispose() }
        } else { $a["$v/$k"] = $null }
      } finally { $base.Dispose() }
    }
  }
  foreach ($p in @("$env:WINDIR\System32\weasel.dll","$env:WINDIR\SysWOW64\weasel.dll","$env:WINDIR\System32\weasel.ime","$env:WINDIR\SysWOW64\weasel.ime")) {
    $a[$p] = if (Test-Path -LiteralPath $p) { (Get-FileHash -LiteralPath $p).Hash } else { $null }
  }
  $a | ConvertTo-Json -Depth 5 -Compress
}
function Write-InstallFailure {
  $stage=Join-Path $dir 'cree-install-stage.log'
  if(Test-Path -LiteralPath $stage){Get-Content -LiteralPath $stage | Out-Host;Copy-Item -LiteralPath $stage -Destination $log}
  foreach($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)){
    Write-Host "Cree COM $v : $(Reg-Value "Software\Classes\CLSID\$clsid\InprocServer32" '' $v)"
  }
  $profileKey="HKLM:\SOFTWARE\Microsoft\CTF\TIP\$clsid\LanguageProfile\0x00000804\$profile"
  Write-Host "Cree profile exists: $(Test-Path -LiteralPath $profileKey)"
  foreach($file in @("$env:WINDIR\System32\creeime.dll","$env:WINDIR\SysWOW64\creeime.dll",(Join-Path $data 'build\wanxiang.schema.yaml'),(Join-Path $data 'build\weasel.yaml'))){Write-Host "$file exists: $(Test-Path -LiteralPath $file)"}
  Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue | Select-Object Id,Path | Out-Host
  $rimeLog=Join-Path $env:TEMP 'rime.cree-ime'
  if(Test-Path -LiteralPath $rimeLog){Get-ChildItem -LiteralPath $rimeLog -File | Select-Object -First 20 | Copy-Item -Destination $log -ErrorAction SilentlyContinue}
}
Start-Transcript -Path (Join-Path $log 'smoke.log')
try {
  Assert-True (Test-Path -LiteralPath $installer -PathType Leaf) 'Installer artifact exists'
  Get-FileHash -LiteralPath $installer -Algorithm SHA256 | Out-Host
  Assert-True (!(Test-Path -LiteralPath $dir)) 'Clean Cree installation directory'
  Assert-True (!(Test-Path -LiteralPath $data)) 'Clean Cree user directory'
  # Verify actual installed upstream Weasel, not just an empty registry baseline.
  $originalServer = @(Get-Process -Name WeaselServer -ErrorAction SilentlyContinue)
  Assert-True ($originalServer.Count -eq 1) 'One original Weasel server is running'
  $originalPid = $originalServer[0].Id
  $originalPath = $originalServer[0].Path
  Assert-True (Test-Path -LiteralPath $originalPath -PathType Leaf) 'Original Weasel server executable exists'
  $originalTip = "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$originalClsid\LanguageProfile\0x00000804\{3D02CAB6-2B8E-4781-BA20-1C9267529467}"
  Assert-True (Test-Path -LiteralPath $originalTip) 'Original Weasel TSF profile present'
  foreach ($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)) {
    $value = Reg-Value "Software\Classes\CLSID\$originalClsid\InprocServer32" '' $v
    Assert-True ($null -ne $value -and [IO.Path]::GetFileName([string]$value) -ieq 'weasel.dll') "Original Weasel COM registration $v"
  }
  foreach ($name in @('System32','SysWOW64')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $env:WINDIR ($name+'\weasel.dll'))) "Original $name DLL exists"
  }
  $originalData = Join-Path $env:APPDATA 'Rime'
  Assert-True (Test-Path -LiteralPath $originalData -PathType Container) 'Original Rime user directory exists'
  $originalMarker = Join-Path $originalData 'ci-original-preservation.txt'
  Set-Content -LiteralPath $originalMarker -Value 'original Weasel user data sentinel'
  $originalMarkerHash = (Get-FileHash -LiteralPath $originalMarker).Hash
  function Assert-OriginalAlive([string]$phase) {
    $p = Get-Process -Id $originalPid -ErrorAction SilentlyContinue
    Assert-True ($null -ne $p -and $p.Path -eq $originalPath) "Original server same PID after $phase"
    Assert-True (Test-Path -LiteralPath $originalTip) "Original TSF profile survives $phase"
    Assert-True (Test-Path -LiteralPath $originalMarker -PathType Leaf) "Original user directory survives $phase"
    Assert-True ((Get-FileHash -LiteralPath $originalMarker).Hash -eq $originalMarkerHash) "Original user data marker unchanged after $phase"
  }
  $before = Snapshot-Original
  $before | Set-Content (Join-Path $log 'original-before.json')
  # Install the actual beta package without any experimental flag.
  try { Invoke-Checked $installer @('/S') 420 } catch { Write-InstallFailure; throw }
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/ready') 60
  Assert-True (Test-Path -LiteralPath $uninstallKey) 'Cree uninstall entry'
  Invoke-Checked $installer @('/S') 30 2
  Assert-True (Test-Path -LiteralPath $uninstallKey) 'Duplicate install rejected without removing existing entry'
  foreach ($name in @('CreeIMEServer.exe','CreeIMEDeployer.exe','CreeIMESettings.exe','CreeBrand-v005.ico','CreeIMESetup.exe','rime.dll','uninstall.exe','data\wanxiang.schema.yaml','data\custom_phrase.dict.yaml','data\lua','data\dicts')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $dir $name)) "Installed $name"
  }
  foreach ($pair in @(@('System32','Registry64'),@('SysWOW64','Registry32'))) {
    $dll = Join-Path $env:WINDIR ($pair[0]+'\creeime.dll')
    Assert-True (Test-Path -LiteralPath $dll -PathType Leaf) "Installed $dll"
    $value = Reg-Value "Software\Classes\CLSID\$clsid\InprocServer32" '' ([Microsoft.Win32.RegistryView]$pair[1])
    Assert-True ($null -ne $value -and [IO.Path]::GetFileName([string]$value) -ieq 'creeime.dll') "COM registration $($pair[1])"
  }
  $tip = "HKLM:\SOFTWARE\Microsoft\CTF\TIP\$clsid\LanguageProfile\0x00000804\$profile"
  Assert-True (Test-Path -LiteralPath $tip) 'Simplified Chinese TSF language profile'
  $profileValues = Get-ItemProperty -LiteralPath $tip
  Write-Host ($profileValues | Out-String)
  Assert-True (@($profileValues.PSObject.Properties | Where-Object { $_.Value -is [string] -and $_.Value -like '*CreeBrand-v005.ico*' }).Count -gt 0) 'TSF registration references distinct brand icon'
  $desktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
  Assert-True (Test-Path -LiteralPath (Join-Path $desktop 'Cree IME.lnk')) 'Fixed desktop settings shortcut'
  foreach ($name in @('build\wanxiang.schema.yaml','build\weasel.yaml')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $data $name) -PathType Leaf) "Deployed $name"
  }
  Assert-True ((Snapshot-Original) -ceq $before) 'Original Weasel registry and DLL snapshot unchanged after install'
  Assert-OriginalAlive 'Cree installation and deployment'
  # Self-test runs installed Rust configuration access without displaying a window.
  Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--self-test') 30
  $server = Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
  Start-Sleep -Seconds 8
  Assert-True (!$server.HasExited) 'Cree service remains running for 8 seconds'
  Assert-OriginalAlive 'Cree service startup'
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/quit') 30
  Assert-True ($server.WaitForExit(30000)) 'Cree service stops via own IPC'
  Assert-OriginalAlive 'Cree IPC shutdown'
  $marker = Join-Path $data 'ci-user-data-preservation.txt'
  Set-Content -LiteralPath $marker -Value 'preserve user data'
  # NSIS documents _?= (WITHOUT a leading slash), last, with an unquoted path.
  # Use raw ProcessStartInfo.Arguments so spaces in Program Files are preserved.
  $unCopy = Join-Path $env:RUNNER_TEMP 'cree-uninstall-smoke.exe'
  Copy-Item -LiteralPath (Join-Path $dir 'uninstall.exe') -Destination $unCopy
  function Invoke-Uninstaller([string]$target,[int]$expected) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $unCopy
    $psi.Arguments = "/S _?=$target"
    $psi.UseShellExecute = $false
    Write-Host "Uninstaller raw arguments: $($psi.Arguments)"
    $p = [System.Diagnostics.Process]::Start($psi)
    try {
      if (!$p.WaitForExit(120000)) { $p.Kill($true); throw 'Uninstaller timeout' }
      if ($p.ExitCode -ne $expected) { throw "Actual uninstaller exit code $($p.ExitCode), expected $expected" }
      Write-Host "PASS: actual uninstaller exit code $expected"
    } finally { $p.Dispose() }
  }
  try {
    $wrong = Join-Path $env:RUNNER_TEMP 'cree-invalid-uninstall-location'
    New-Item -ItemType Directory -Force $wrong | Out-Null
    $sentinel = Join-Path $wrong 'do-not-delete.txt'
    Set-Content -LiteralPath $sentinel -Value 'unrelated directory'
    Invoke-Uninstaller $wrong 20
    Assert-True (Test-Path -LiteralPath $sentinel) 'Invalid uninstall path was rejected without deleting its contents'
    Assert-True (Test-Path -LiteralPath $uninstallKey) 'Invalid uninstall path did not remove product entry'
    Invoke-Uninstaller $dir 0
  } finally {
    foreach ($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)) {
      Write-Host "Post-uninstall $v COM path: $(Reg-Value "Software\Classes\CLSID\$clsid\InprocServer32" '' $v)"
    }
    Write-Host "Post-uninstall entry exists: $(Test-Path -LiteralPath $uninstallKey)"
    foreach ($name in @('System32','SysWOW64')) {
      Write-Host "Post-uninstall $name creeime.dll exists: $(Test-Path -LiteralPath (Join-Path $env:WINDIR ($name+'\creeime.dll')))"
    }
  }
  Assert-True (!(Test-Path -LiteralPath $uninstallKey)) 'Uninstall entry removed'
  Assert-True (!(Test-Path -LiteralPath (Join-Path $desktop 'Cree IME.lnk'))) 'Desktop shortcut removed'
  Assert-True (!(Test-Path -LiteralPath (Join-Path $dir 'CreeIMESetup.exe'))) 'Installed setup executable removed'
  Assert-True (!(Test-Path -LiteralPath (Join-Path $dir 'CreeIMESettings.exe'))) 'Settings executable removed'
  foreach ($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)) {
    Assert-True ($null -eq (Reg-Value "Software\Classes\CLSID\$clsid\InprocServer32" '' $v)) "COM registration removed $v"
  }
  Assert-True (!(Test-Path -LiteralPath $tip)) 'Cree TSF profile removed'
  Assert-True (!(Test-Path -LiteralPath (Join-Path $env:WINDIR 'System32\creeime.dll'))) '64-bit Cree DLL removed'
  Assert-True (!(Test-Path -LiteralPath (Join-Path $env:WINDIR 'SysWOW64\creeime.dll'))) '32-bit Cree DLL removed'
  Assert-True (Test-Path -LiteralPath $marker) 'User data preserved on uninstall'
  Assert-True ((Snapshot-Original) -ceq $before) 'Original Weasel registry and DLL snapshot unchanged after uninstall'
  Assert-OriginalAlive 'Cree uninstall'
  Write-Host 'Coexistence smoke test passed with installed upstream Weasel. Interactive typing is not tested.'
} finally {
  Snapshot-Original | Set-Content (Join-Path $log 'original-final.json')
  foreach ($p in @($data,(Join-Path $env:TEMP 'rime'),(Join-Path $env:LOCALAPPDATA 'Temp'))) {
    if (Test-Path -LiteralPath $p) {
      Get-ChildItem -LiteralPath $p -File -Filter '*.log' -ErrorAction SilentlyContinue | Select-Object -First 15 | Copy-Item -Destination $log -ErrorAction SilentlyContinue
    }
  }
  Stop-Transcript
}
