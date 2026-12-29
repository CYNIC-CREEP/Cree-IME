param([ValidateSet('default','custom')][string]$Location='default')
# Disposable GitHub-hosted runner only. Never run on a user's Windows installation.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') { throw 'Requires a disposable GitHub-hosted Windows runner' }
if (![Environment]::Is64BitProcess) { throw '64-bit PowerShell required' }
$root = Split-Path -Parent $PSScriptRoot
$log = Join-Path $root 'smoke-diagnostics'
New-Item -ItemType Directory -Force $log | Out-Null
$dir = Join-Path $env:ProgramFiles $(if($Location -eq 'custom'){'Cree IME 自定义测试'}else{'Cree IME'})
$data = Join-Path $env:APPDATA 'CreeIME'
$installer = Join-Path $root 'smoke-input/Cree-IME-V0.44.1-Beta.2-Setup.exe'
$clsid = '{E2390AC5-899F-4F8C-9D15-B3F780B6A127}'
$profile = '{A9F405E1-6325-4B2D-87AF-BA2981D4E730}'
$originalClsid = '{A3F4CDED-B1E9-41EE-9CA6-7B4D0DE6CB0A}'
$uninstallKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
function Assert-True([bool]$ok,[string]$message) {
  if (!$ok) { throw $message }
  Write-Host "PASS: $message"
}
function Invoke-Checked([string]$path,[string[]]$arguments,[int]$seconds,[int]$expected=0) {
  # NSIS /D must be last and unquoted, even if the directory contains spaces.
  $psi=[System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName=$path
  $psi.Arguments=$arguments -join ' '
  $psi.UseShellExecute=$false
  $p=[System.Diagnostics.Process]::Start($psi)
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
  foreach($file in @("$env:WINDIR\System32\creeime.dll","$env:WINDIR\SysWOW64\creeime.dll",(Join-Path $data 'build\wanxiang.schema.yaml'),(Join-Path $data 'build\cree.yaml'))){Write-Host "$file exists: $(Test-Path -LiteralPath $file)"}
  Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue | Select-Object Id,Path | Out-Host
  # Capture crash metadata even if deployment failed before normal Rime logs.
  Get-WinEvent -FilterHashtable @{LogName='Application';Id=1000,1001;StartTime=(Get-Date).AddMinutes(-10)} -ErrorAction SilentlyContinue |
    Where-Object {$_.Message -match 'CreeIMEDeployer|CreeIMEServer|rime.dll'} |
    Format-List TimeCreated,Id,ProviderName,Message | Out-String | Set-Content (Join-Path $log 'native-crash-events.txt')
  $rimeLog=Join-Path $env:TEMP 'rime.cree-ime'
  if(Test-Path -LiteralPath $rimeLog){Get-ChildItem -LiteralPath $rimeLog -File | Select-Object -First 20 | Copy-Item -Destination $log -ErrorAction SilentlyContinue}
}
Start-Transcript -Path (Join-Path $log 'smoke.log')
try {
  Assert-True (Test-Path -LiteralPath $installer -PathType Leaf) 'Installer artifact exists'
  Get-FileHash -LiteralPath $installer -Algorithm SHA256 | Out-Host
  Assert-True (!(Test-Path -LiteralPath $dir)) 'Clean Cree installation directory'
  Assert-True (!(Test-Path -LiteralPath $data)) 'Clean Cree user directory'
  $before = Snapshot-Original
  $before | Set-Content (Join-Path $log 'original-before.json')
  # Install the actual package without any experimental flag.
  $installArgs=if($Location -eq 'custom'){@('/S',"/D=$dir")}else{@('/S')}
  try { Invoke-Checked $installer $installArgs 420 } catch { Write-InstallFailure; throw }
  Assert-True ((Get-ItemProperty -LiteralPath $uninstallKey).InstallLocation -eq $dir) 'Actual registered install location'
  Assert-True ((Get-ItemProperty -LiteralPath $uninstallKey).DisplayVersion -eq 'V0.44.1 Beta 2') 'Actual installed version'
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/ready') 60
  Assert-True (@(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue).Count -eq 1) 'Installer leaves exactly one ready service'
  Assert-True (Test-Path -LiteralPath $uninstallKey) 'Cree uninstall entry'
  Invoke-Checked $installer @('/S') 30 2
  Assert-True (Test-Path -LiteralPath $uninstallKey) 'Duplicate install rejected without removing existing entry'
  Assert-True (@(Get-ChildItem -LiteralPath $dir -Filter 'weasel*' -Force).Count -eq 0) 'No legacy program files'
  foreach ($name in @('creex64.dll','cree.dll','creex64.ime','cree.ime','data\cree.yaml','CreeIMEServer.exe','CreeIMEDeployer.exe','CreeIMESettings.exe','CreeBrand-v005.ico','CreeIMESetup.exe','rime.dll','uninstall.exe','data\wanxiang.schema.yaml','data\custom_phrase.dict.yaml','data\lua','data\dicts')) {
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
  foreach ($name in @('build\wanxiang.schema.yaml','build\cree.yaml')) {
    Assert-True (Test-Path -LiteralPath (Join-Path $data $name) -PathType Leaf) "Deployed $name"
  }
  Assert-True ((Snapshot-Original) -ceq $before) 'Original Weasel registry and DLL snapshot unchanged after install'
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--wechat-preedit') 120
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--ipc-off') 120
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--abbreviation-quality') 120
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--mixed-quality') 120
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--isolation') 120
  try {
    Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--ci-diagnostics-and-rules') 90
  } catch {
    $detail=Join-Path $env:RUNNER_TEMP 'cree-management-error.txt'
    if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail | Out-Host}
    throw
  }
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--candidate-edits') 90
  # Check supported Windows default override API and restore the original user preference.
  try {
    Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--ci-system-input') 120
  } catch {
    $detail=Join-Path $env:RUNNER_TEMP 'cree-system-input-error.txt'
    if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail | Out-Host;Copy-Item -LiteralPath $detail -Destination $log}
    throw
  }
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CreeDeployWindow {
  [DllImport("user32.dll",CharSet=CharSet.Unicode)]
  public static extern IntPtr FindWindow(string cls,string title);
}
'@
  # Self-test runs installed Rust configuration access without displaying a window.
  Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--self-test') 30
  try {
    Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--ci-config-test') 900
  } catch {
    $detail=Join-Path $env:RUNNER_TEMP 'cree-config-test-error.txt'
    if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail | Out-Host;Copy-Item -LiteralPath $detail -Destination $log}
    throw
  }
  Assert-True ([CreeDeployWindow]::FindWindow('CreeIME.DeployNotice',$null) -eq [IntPtr]::Zero) 'No separate desktop deployment notice after config changes'
  $server = Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
  Start-Sleep -Seconds 8
  Assert-True (!$server.HasExited) 'Cree service remains running for 8 seconds'
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--app-memory') 120
  & (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') --window-delete | Tee-Object -FilePath (Join-Path $log 'actual-window-delete.txt')
  if($LASTEXITCODE -ne 0){throw 'Actual candidate HWND input/delete stability failed'}
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--ipc') 120
  # Warm up, then sample repeated real service focus/position/notification work.
  # This is a short synthetic resource regression, not a 24h end-to-end test.
  $resourceSamples=@()
  for($batch=0;$batch -lt 4;$batch++){
    Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--resource-soak') 180
    Start-Sleep -Milliseconds 1500
    $server.Refresh()
    $resourceSamples+= [ordered]@{batch=$batch;handles=$server.HandleCount;threads=$server.Threads.Count;private_bytes=$server.PrivateMemorySize64;working_set=$server.WorkingSet64}
  }
  $resourceSamples | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $log 'server-resource-soak.json')
  Assert-True (($resourceSamples[3].handles-$resourceSamples[0].handles) -le 128) 'Post-warmup service handle growth stays bounded in synthetic soak'
  $server.Refresh()
  $beforePerf=[ordered]@{cpu_ms=$server.TotalProcessorTime.TotalMilliseconds;working_set=$server.WorkingSet64;private_bytes=$server.PrivateMemorySize64;handles=$server.HandleCount;threads=$server.Threads.Count}
  & (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') --long-benchmark | Tee-Object -FilePath (Join-Path $log 'long-model-off.txt')
  if($LASTEXITCODE -ne 0){throw 'Long input benchmark failed (model-off)'}
  $server.Refresh()
  $afterPerf=[ordered]@{cpu_ms=$server.TotalProcessorTime.TotalMilliseconds;working_set=$server.WorkingSet64;private_bytes=$server.PrivateMemorySize64;handles=$server.HandleCount;threads=$server.Threads.Count}
  @{before=$beforePerf;after=$afterPerf} | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $log 'resources-model-off.json')
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/quit') 30
  Assert-True ($server.WaitForExit(30000)) 'Cree service stops via own IPC'
  $startupKey='HKCU:\Software\CreeIME\SystemInput'
  New-Item -Path $startupKey -Force | Out-Null
  $startupValue=(Get-ItemProperty -LiteralPath $startupKey -Name AutoStart -ErrorAction SilentlyContinue).AutoStart
  try {
    New-ItemProperty -LiteralPath $startupKey -Name AutoStart -PropertyType DWord -Value 0 -Force | Out-Null
    Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/autostart') 30
    Assert-True (@(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue|Where-Object{!$_.HasExited}).Count -eq 0) 'Disabled login startup does not launch service'
    New-ItemProperty -LiteralPath $startupKey -Name AutoStart -PropertyType DWord -Value 1 -Force | Out-Null
    $startup=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -ArgumentList '/autostart' -PassThru
    try{
      Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/ready') 60
      Assert-True (!$startup.HasExited) 'Enabled login startup silently starts real service'
      Assert-True (@(Get-Process -Name CreeIMESettings -ErrorAction SilentlyContinue|Where-Object{!$_.HasExited}).Count -eq 0) 'Autostart does not launch settings UI'
      Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/quit') 30
      Assert-True ($startup.WaitForExit(30000)) 'Autostart service stops'
    }finally{$startup.Dispose()}
  }finally{
    if($null -eq $startupValue){Remove-ItemProperty -LiteralPath $startupKey -Name AutoStart -ErrorAction SilentlyContinue}
    else{New-ItemProperty -LiteralPath $startupKey -Name AutoStart -PropertyType DWord -Value $startupValue -Force|Out-Null}
  }
  # Verify the separate model on a disposable runner; never redistribute it.
  try {
    Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--ci-model-test') 1500
    $receiptPath=Join-Path $data 'cree-grammar-verified.json'
    $modelPath=Join-Path $data 'wanxiang-lts-zh-hans.gram'
    Assert-True (Test-Path -LiteralPath $receiptPath -PathType Leaf) 'Verified model version receipt exists'
    $receipt=Get-Content -LiteralPath $receiptPath -Raw | ConvertFrom-Json
    Assert-True ($receipt.id -gt 0 -and $receipt.sha256 -match '^[0-9a-f]{64}$') 'Official asset identity and SHA256 recorded'
    Assert-True ((Get-Item -LiteralPath $modelPath).Length -eq $receipt.size) 'Model size independently verified'
    Assert-True ((Get-FileHash -LiteralPath $modelPath -Algorithm SHA256).Hash -ieq $receipt.sha256) 'Model SHA256 independently verified'
    Copy-Item -LiteralPath $receiptPath -Destination $log
    Write-Host "Verified official asset $($receipt.id): $($receipt.size) bytes, SHA256 $($receipt.sha256)"
  } catch {
    $detail=Join-Path $env:RUNNER_TEMP 'cree-model-test-error.txt'
    if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail | Out-Host;Copy-Item -LiteralPath $detail -Destination $log}
    throw
  }
  $server = Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
  Start-Sleep -Seconds 8
  Assert-True (!$server.HasExited) 'Cree service starts with official model'
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--ipc') 120
  $server.Refresh()
  $beforePerf=[ordered]@{cpu_ms=$server.TotalProcessorTime.TotalMilliseconds;working_set=$server.WorkingSet64;private_bytes=$server.PrivateMemorySize64;handles=$server.HandleCount;threads=$server.Threads.Count}
  & (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') --long-benchmark | Tee-Object -FilePath (Join-Path $log 'long-model-on.txt')
  if($LASTEXITCODE -ne 0){throw 'Long input benchmark failed (model-on)'}
  $server.Refresh()
  $afterPerf=[ordered]@{cpu_ms=$server.TotalProcessorTime.TotalMilliseconds;working_set=$server.WorkingSet64;private_bytes=$server.PrivateMemorySize64;handles=$server.HandleCount;threads=$server.Threads.Count}
  @{before=$beforePerf;after=$afterPerf} | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $log 'resources-model-on.json')
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/quit') 30
  Assert-True ($server.WaitForExit(30000)) 'Cree model service stops'
  $gramLogs = @(Get-ChildItem -LiteralPath (Join-Path $env:TEMP 'rime.cree-ime') -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*INFO*' -or $_.Name -like '*.log' })
  Assert-True ($gramLogs.Count -gt 0) 'Grammar diagnostics available'
  $loaded = @($gramLogs | Select-String -Pattern 'found double array image of size')
  $opened = @($gramLogs | Select-String -Pattern 'loading gram db:.*wanxiang-lts-zh-hans\.gram')
  Assert-True ($opened.Count -gt 0) 'Octagram opened the expected official grammar filename'
  Assert-True ($loaded.Count -gt 0) 'Octagram opened and read the grammar trie'
  $gramLogs | Copy-Item -Destination $log -ErrorAction SilentlyContinue
  Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--ci-english-off') 300
  $server = Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -PassThru
  Start-Sleep -Seconds 8
  Assert-True (!$server.HasExited) 'Cree service starts with completion disabled'
  Invoke-Checked (Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe') @('--ipc-off') 120
  # Explicit reset only on this disposable profile, after all previous learning gates.
  $markerPath=Join-Path $data 'ci-reset-keep.txt'
  Set-Content -LiteralPath $markerPath 'preserve'
  $schemaPath=Join-Path $data 'wanxiang.custom.yaml'
  $schemaHash=(Get-FileHash -LiteralPath $schemaPath -Algorithm SHA256).Hash
  $dbs=@('wanxiang.userdb','en.userdb','wanxiang_english.userdb') | Where-Object {Test-Path -LiteralPath (Join-Path $data $_) -PathType Container}
  Assert-True ($dbs.Count -gt 0) 'Real native user learning database exists before reset'
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/reset-learning') 120
  $backups=@(Get-ChildItem -LiteralPath $data -Directory -Filter 'cree-learning-backup-*')
  Assert-True ($backups.Count -eq 1) 'Reset creates a separate learning backup'
  foreach($db in $dbs){Assert-True (Test-Path -LiteralPath (Join-Path $backups[0].FullName $db) -PathType Container) "Original learned database retained: $db"}
  Assert-True ((Get-FileHash -LiteralPath $schemaPath -Algorithm SHA256).Hash -eq $schemaHash) 'Reset preserves schema customization'
  Assert-True ((Get-Content -LiteralPath $markerPath -Raw).Trim() -eq 'preserve') 'Reset preserves unrelated user files'
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/ready') 60
  Assert-True (!$server.HasExited) 'Reset recovers the same service process'
  $health=Join-Path $env:RUNNER_TEMP 'cree-health-report.txt'
  Invoke-Checked (Join-Path $dir 'CreeIMESettings.exe') @('--diagnostic-report',('"{0}"' -f $health)) 60
  $healthText=Get-Content -LiteralPath $health -Raw
  Assert-True ($healthText -match 'manifest_lua/cree/adaptive_v024.lua=true' -and $healthText -match 'tsf_com32=true' -and $healthText -match 'tsf_com64=true') 'Diagnostic verifies installed components'
  Assert-True (!$healthText.Contains($data) -and !$healthText.Contains($dir) -and !$healthText.Contains($env:USERNAME)) 'Diagnostic contains no account name or absolute installation/user paths'
  Copy-Item -LiteralPath $health -Destination $log
  Invoke-Checked (Join-Path $dir 'CreeIMEServer.exe') @('/quit') 30
  Assert-True ($server.WaitForExit(30000)) 'Cree service stops after disabled test'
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
    if($Location -eq 'custom'){
      $ownedSentinel=Join-Path $dir 'unrelated-user-file.txt'
      Set-Content -LiteralPath $ownedSentinel -Value 'preserve unrelated file'
    }
    Invoke-Uninstaller $dir 0
    if($Location -eq 'custom'){
      Assert-True ((Get-Content -LiteralPath $ownedSentinel -Raw).Trim() -eq 'preserve unrelated file') 'Custom-path uninstall preserves unrelated file'
    }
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
  Write-Host 'Installation smoke test passed. Not an interactive typing or real coexistence test.'
} finally {
  Snapshot-Original | Set-Content (Join-Path $log 'original-final.json')
  foreach ($p in @($data,(Join-Path $env:TEMP 'rime'),(Join-Path $env:LOCALAPPDATA 'Temp'))) {
    if (Test-Path -LiteralPath $p) {
      Get-ChildItem -LiteralPath $p -File -Filter '*.log' -ErrorAction SilentlyContinue | Select-Object -First 15 | Copy-Item -Destination $log -ErrorAction SilentlyContinue
    }
  }
  $timing=Join-Path $env:RUNNER_TEMP 'cree-deploy-timing.txt'
  if(Test-Path -LiteralPath $timing){Get-Content -LiteralPath $timing | Out-Host;Copy-Item -LiteralPath $timing -Destination $log}
  Stop-Transcript
}
