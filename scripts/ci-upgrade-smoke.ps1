param([ValidateSet('V0.20','V0.21','V0.22','V0.23','V0.24','V0.25','V0.26','V0.27','V0.28','V0.29','V0.30','V0.31','V0.32','V0.33','V0.34','V0.35','V0.36','V0.37','V0.38','V0.39','V0.40','V0.41','V0.42','V0.43','V0.44','V0.44.0','V0.44.1 Beta 1','V0.44.1 Beta 2','V0.44.1','V0.44.2','V0.44.3')][string]$Baseline='V0.44.3')
$ErrorActionPreference='Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {throw 'Disposable hosted runner required'}
$root=Split-Path -Parent $PSScriptRoot
$dir=Join-Path $env:ProgramFiles 'Cree IME'
$data=Join-Path $env:APPDATA 'CreeIME'
$key='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
$log=Join-Path $root 'upgrade-diagnostics'
New-Item -ItemType Directory -Force $log | Out-Null
Start-Transcript -Path (Join-Path $log 'upgrade.log')
function Run([string]$exe,[int]$want=0){
  $p=Start-Process -FilePath $exe -ArgumentList '/S' -PassThru
  if(!$p.WaitForExit(420000)){$p.Kill($true);throw "Installer timeout: $exe"}
  if($p.ExitCode -ne $want){
    $stage=Join-Path $dir 'cree-install-stage.log'
    if(Test-Path -LiteralPath $stage){Get-Content -LiteralPath $stage | Out-Host}
    Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue | Select-Object Id,Path | Out-Host
    throw "$exe exit $($p.ExitCode), expected $want"}
}
try {
$baselineFile=$Baseline.Replace(' Beta ','-Beta.')
$previousInstaller=Join-Path $root "upgrade-old/Cree-IME-$baselineFile-Setup.exe"
if($Baseline -eq 'V0.44.2' -and (Get-FileHash -LiteralPath $previousInstaller).Hash -ne 'E2204894FC749841C5BDB29420352EABFEDA4A4D5B8E892FD56E06A6500AD458'){throw 'Unexpected V0.44.2 installer'}
if($Baseline -eq 'V0.44.3' -and (Get-FileHash -LiteralPath $previousInstaller).Hash -ne '582A9CE3DF55AD17D63FDF27FCCDE743780132B874658C4B4FDA46AD1797EE5B'){throw 'Unexpected V0.44.3 installer'}
Run $previousInstaller
if((Get-ItemProperty $key).DisplayVersion -ne $Baseline){throw 'Wrong old version'}

# Verify the actual baseline model before upgrading; never install a dummy grammar.
$oldSettings=Join-Path $dir 'CreeIMESettings.exe'
$quit=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -ArgumentList '/quit' -PassThru
if(!$quit.WaitForExit(30000) -or $quit.ExitCode -ne 0){throw 'Old server stop failed'}
$deadline=(Get-Date).AddSeconds(30)
while(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue){
 if((Get-Date) -ge $deadline){throw 'Old server did not exit'}
 Start-Sleep -Milliseconds 200
}
$modelTest=Start-Process -FilePath $oldSettings -ArgumentList '--ci-model-test' -PassThru
if(!$modelTest.WaitForExit(1500000) -or $modelTest.ExitCode -ne 0){
 $detail=Join-Path $env:RUNNER_TEMP 'cree-model-test-error.txt'
 if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail|Out-Host}
 throw "Real $Baseline model download/pause/resume/install failed"
}
$model=Join-Path $data 'wanxiang-lts-zh-hans.gram'
$receipt=Join-Path $data 'cree-grammar-verified.json'
$spec=Get-Content -LiteralPath $receipt -Raw|ConvertFrom-Json
if($spec.id -le 0 -or $spec.sha256 -notmatch '^[0-9a-f]{64}$'){throw 'Missing official model identity'}
if((Get-Item -LiteralPath $model).Length -ne $spec.size -or (Get-FileHash -LiteralPath $model -Algorithm SHA256).Hash -ine $spec.sha256){throw "$Baseline model hash or length mismatch"}
# Representative partial-file fixture; this is not an active transfer.
$part=Join-Path $data 'wanxiang-lts.gram.part'
$partialReceipt=Join-Path $data 'cree-grammar-partial.json'
$reader=[IO.File]::OpenRead($model)
try{
 $buffer=New-Object byte[] (1024*1024)
 $offset=0
 while($offset -lt $buffer.Length){
  $n=$reader.Read($buffer,$offset,$buffer.Length-$offset)
  if($n -le 0){throw 'Partial fixture read failed'}
  $offset+=$n
 }
 [IO.File]::WriteAllBytes($part,$buffer)
}finally{$reader.Dispose()}
Copy-Item -LiteralPath $receipt -Destination $partialReceipt
$modelConfig=Join-Path $data 'wanxiang.custom.yaml'
$protected=@($model,$receipt,$part,$partialReceipt,$modelConfig)
$protectedHashes=@{}
foreach($f in $protected){$protectedHashes[$f]=(Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash}
function Assert-ProtectedModel {
 foreach($f in $protected){
   if(!(Test-Path -LiteralPath $f -PathType Leaf) -or (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $protectedHashes[$f]){throw "Protected grammar data changed: $f"}
 }
}
Write-Host 'Verified old official model and partial preservation fixture'

$marker=Join-Path $data 'upgrade-test-marker.txt'
Set-Content -LiteralPath $marker 'preserve original user data'
$legacy=$Baseline -notin @('V0.37','V0.38','V0.39','V0.40','V0.41','V0.42','V0.43','V0.44','V0.44.0','V0.44.1 Beta 1','V0.44.1 Beta 2','V0.44.1','V0.44.2','V0.44.3')
$custom=Join-Path $data $(if($legacy){'weasel.custom.yaml'}else{'cree.custom.yaml'})
Set-Content -LiteralPath $custom -Encoding utf8 -Value @'
patch:
  "style/horizontal": false
  "cree_english_completion": true
  "app_options/cree-upgrade-test.exe/ascii_mode": true
'@
$customHash=(Get-FileHash -LiteralPath $custom).Hash
$clsid='{E2390AC5-899F-4F8C-9D15-B3F780B6A127}'
$profile='{A9F405E1-6325-4B2D-87AF-BA2981D4E730}'
$tip="HKLM:\SOFTWARE\Microsoft\CTF\TIP\$clsid\LanguageProfile\0x00000804\$profile"
if(!(Test-Path -LiteralPath $tip)){throw 'Old TSF profile missing'}
function ProfileSnapshot {
 $key=Get-Item -LiteralPath $tip
 $values=[ordered]@{}
 foreach($name in ($key.GetValueNames()|Sort-Object)){$values[$name]=$key.GetValue($name)}
 $values|ConvertTo-Json -Compress -Depth 5
}
function ComSnapshot {
 $out=@()
 foreach($v in @('Registry32','Registry64')){
  $h=[Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,[Microsoft.Win32.RegistryView]$v)
  $k=$h.OpenSubKey("Software\Classes\CLSID\$clsid\InprocServer32")
  if(!$k){throw "Missing COM registration $v"}
  try{$out+="$v|$($k.GetValue(''))|$($k.GetValue('ThreadingModel'))"}finally{$k.Dispose();$h.Dispose()}
 }
 $out -join ';'
}
$oldProfile=ProfileSnapshot
$oldCom=ComSnapshot
$sharesClient=$Baseline -in @('V0.44.1 Beta 1','V0.44.1 Beta 2','V0.44.1','V0.44.2','V0.44.3')
$dllPairs=@(@('System32','creex64.dll'),@('SysWOW64','cree.dll'))
$originalImages=@{}
if($sharesClient){
  # File ID distinguishes keeping a loaded image from replacing it with
  # an identical copy. Query both native architectures from a 64-bit host.
  if(![Environment]::Is64BitProcess){throw '64-bit upgrade probe required'}
  Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class CreeImageIdentity {
 [StructLayout(LayoutKind.Sequential)]
 struct FileInfo {
   public uint attrs,createdLow,createdHigh,accessLow,accessHigh,writeLow,writeHigh,
               volume,sizeHigh,sizeLow,links,indexHigh,indexLow;
 }
 [DllImport("kernel32.dll",SetLastError=true)]
 static extern bool GetFileInformationByHandle(SafeFileHandle file,out FileInfo info);
 public static string Read(string path){
   using(var f=File.Open(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite | FileShare.Delete)){
     FileInfo info;
     if(!GetFileInformationByHandle(f.SafeFileHandle,out info))
       throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
     return String.Format("{0:X8}:{1:X8}{2:X8}",info.volume,info.indexHigh,info.indexLow);
   }
 }
}
'@
  foreach($pair in $dllPairs){
    $nativeDll=Join-Path $env:WINDIR ($pair[0]+'\creeime.dll')
    $originalImages[$pair[0]]=@{
      Id=[CreeImageIdentity]::Read($nativeDll)
      Digest=(Get-FileHash -LiteralPath $nativeDll -Algorithm SHA256).Hash
    }
  }
}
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
$defaultCustom=Join-Path $data 'default.custom.yaml'
@'
patch:
  "ascii_composer/switch_key/Shift_L": commit_text
'@ | Set-Content -LiteralPath $defaultCustom -Encoding utf8
$defaultHash=(Get-FileHash -LiteralPath $defaultCustom).Hash
$imported=Join-Path $data 'cree_imported.dict.yaml'
@'
---
name: cree_imported
version: "1"
sort: by_weight
...
默认	mò rèn	735
'@ | Set-Content -LiteralPath $imported -Encoding utf8
$importedHash=(Get-FileHash -LiteralPath $imported).Hash
$startupKey='HKCU:\Software\CreeIME\SystemInput'
New-Item -Path $startupKey -Force | Out-Null
New-ItemProperty -LiteralPath $startupKey -Name AutoStart -PropertyType DWord -Value 0 -Force | Out-Null
$oldProgramSentinel=Join-Path $dir 'ci-manually-placed-file.txt'
Set-Content -LiteralPath $oldProgramSentinel 'preserve extra program-directory files'
$phrase=Join-Path $data 'custom_phrase.dict.yaml'
Copy-Item (Join-Path $dir 'data/custom_phrase.dict.yaml') $phrase -Force
$lines=Get-Content -LiteralPath $phrase -Encoding utf8
$lines=$lines | Where-Object { $_ -notmatch '\tzzbiggamma\t' }
$lines=$lines | ForEach-Object { if($_ -match '\tzzrustlet\t'){"My custom Rust template`tzzrustlet`t100"}else{$_} }
Set-Content -LiteralPath $phrase -Value $lines -Encoding utf8
$deployer=Start-Process -FilePath (Join-Path $dir 'CreeIMEDeployer.exe') -ArgumentList '/deploy' -PassThru
if(!$deployer.WaitForExit(300000) -or $deployer.ExitCode -ne 0){throw 'Old baseline configuration deploy failed'}
$ensureOld=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -ArgumentList '/ensure' -PassThru
$readyOld=Start-Process -FilePath (Join-Path $dir 'CreeIMEServer.exe') -ArgumentList '/ready' -PassThru
if(!$readyOld.WaitForExit(60000) -or $readyOld.ExitCode -ne 0){throw 'Old baseline service not ready'}
$bench=Join-Path $root 'benchmark/cree-native-regression.exe'
Write-Host "$Baseline synthetic IPC baseline"
& $bench --benchmark
if($LASTEXITCODE -ne 0){throw 'Old IPC benchmark failed'}
& $bench --stress | Tee-Object -FilePath (Join-Path $log "perf-$Baseline.txt")
if($LASTEXITCODE -ne 0){throw 'Old IPC stress failed'}
& $bench --quality | Tee-Object -FilePath (Join-Path $log "quality-$Baseline.txt")
if($LASTEXITCODE -ne 0){throw 'Old candidate quality probe failed'}
if($Baseline -eq 'V0.20'){
  & $bench --learn-mor
  if($LASTEXITCODE -ne 0){throw 'Old profile candidate training failed'}
}else{
  # V0.21 intentionally hides mor; verify the existing correction rather than
  # weakening it to manufacture a selectable candidate in the test.
  & $bench --mor-upgrade
  if($LASTEXITCODE -ne 0){throw 'V0.21 baseline correction failed'}
}
# Expose any real installed-tree policy rejection before invoking NSIS.
& "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'validate-install-path.ps1') -Target $dir -Mode Installed
if($LASTEXITCODE -ne 0){throw 'Installed-directory safety validation rejected real V0.20 tree; see preceding reason'}
# A conflicting name must not stop the existing service or overwrite either file.
$clash=Join-Path $data $(if($legacy){'cree.custom.yaml'}else{'weasel.custom.yaml'})
[IO.File]::WriteAllText($clash,'# conflict fixture')
$beforeClash=(Get-Process -Name CreeIMEServer).Id
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.44.4-Setup.exe') 22
if((Get-Process -Name CreeIMEServer).Id -ne $beforeClash -or (Get-FileHash $custom).Hash -ne $customHash -or [IO.File]::ReadAllText($clash) -ne '# conflict fixture'){throw 'Conflict disturbed running installation'}
Remove-Item -LiteralPath $clash
# Start the settings UI immediately before upgrade; no manual window close.
$openSettings=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -PassThru
if($openSettings.HasExited){throw 'Settings startup fixture missing'}
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.44.4-Setup.exe')
if(!$openSettings.HasExited){throw 'Original settings app remained open'}
Write-Host 'PASS: upgrading during settings startup without a forced exit'
if((Get-ItemProperty $key).DisplayVersion -ne 'V0.44.4'){throw 'Upgrade version mismatch'}
Assert-ProtectedModel
Write-Host 'PASS: actual installed model, official receipt, contextual config and partial fixture preserved through upgrade'
$stageLog=Join-Path $dir 'cree-install-stage.log'
$stageText=Get-Content -LiteralPath $stageLog
$stageText | Out-Host
if($stageText -notcontains 'swap-program-directory | result=0'){throw 'Staged program directory activation not verified'}
$previous=@($stageText | Where-Object {$_ -like 'previous-program-backup | result=*'})
if($previous.Count -ne 1){throw 'Previous program backup path not recorded'}
$previousPath=$previous[0].Substring('previous-program-backup | result='.Length)
if(!(Test-Path -LiteralPath (Join-Path $previousPath 'ci-manually-placed-file.txt'))){throw 'Previous program copy lost extra file'}
if((Get-Content -LiteralPath (Join-Path $previousPath 'ci-manually-placed-file.txt') -Raw).Trim() -ne 'preserve extra program-directory files'){throw 'Previous program copy changed extra file'}
if((Get-Content -LiteralPath $marker -Raw).Trim() -ne 'preserve original user data'){throw 'User data not preserved'}
if(Test-Path -LiteralPath (Join-Path $data 'weasel.custom.yaml')){throw 'Legacy profile config still present'}
if(Test-Path -LiteralPath (Join-Path $data 'build\weasel.yaml')){throw 'Obsolete generated frontend cache still present'}
$custom=Join-Path $data 'cree.custom.yaml'
if(!(Test-Path -LiteralPath (Join-Path $data 'build\cree.yaml'))){throw 'Cree frontend was not compiled'}
if(!(Test-Path -LiteralPath (Join-Path $data 'cree-template-index.json'))){throw 'Missing template preservation index'}
foreach($v in @([Microsoft.Win32.RegistryView]::Registry32,[Microsoft.Win32.RegistryView]::Registry64)){
 $base=[Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine',$v)
 $product=$base.OpenSubKey('SOFTWARE\CreeIME\InputMethod')
 try{
  if($product.GetValue('CreeRoot') -ne $dir -or $null -ne $product.GetValue('WeaselRoot')){throw "Wrong upgraded native root in $v"}
 }finally{$product.Dispose();$base.Dispose()}
}
if((Get-FileHash -LiteralPath $custom).Hash -ne $customHash){throw 'User configuration changed during upgrade'}
if((Get-FileHash -LiteralPath $personal).Hash -ne $personalHash){throw 'Personal dictionary changed during upgrade'}
if((Get-FileHash -LiteralPath $defaultCustom).Hash -ne $defaultHash){throw 'Shift configuration changed during upgrade'}
if((Get-FileHash -LiteralPath $imported).Hash -ne $importedHash){throw 'Imported dictionary or weight changed during upgrade'}
if((Get-ItemProperty -LiteralPath $startupKey).AutoStart -ne 0){throw 'User startup preference changed during upgrade'}
$rows=Get-Content -LiteralPath $phrase -Raw -Encoding utf8
if($rows -match '\tzzbiggamma\t'){throw 'Deleted old template resurrected'}
if($rows -notmatch 'My custom Rust template\tzzrustlet\t100'){throw 'User template changed'}
if($rows -notmatch '\tzzhookleft\t'){throw 'Existing V0.16 template lost'}
if($rows -notmatch '\tzzhookarrow\t'){throw 'Existing V0.15 template lost'}
if((ProfileSnapshot) -cne $oldProfile){throw 'TSF profile registration changed during in-place upgrade'}
if((ComSnapshot) -cne $oldCom){throw 'COM registration changed during in-place upgrade'}
$sameImages=0
foreach($pair in $dllPairs){
 $nativeDll=Join-Path $env:WINDIR ($pair[0]+'\creeime.dll')
 $installedHash=(Get-FileHash -LiteralPath $nativeDll -Algorithm SHA256).Hash
 if($installedHash -ne (Get-FileHash -LiteralPath (Join-Path $dir $pair[1])).Hash){throw "Native DLL hash mismatch: $nativeDll"}
 if($sharesClient){
   $originalImage=$originalImages[$pair[0]]
   if($originalImage.Digest -eq $installedHash){
     if([CreeImageIdentity]::Read($nativeDll) -ne $originalImage.Id){throw "Unchanged native DLL was replaced: $nativeDll"}
     $sameImages++
   }else{
     $signature=Get-AuthenticodeSignature -LiteralPath $nativeDll
     if($signature.Status -ne 'Valid' -or !$signature.TimeStamperCertificate){throw "Unexpected new image in UI-only update: $nativeDll"}
   }
 }
}
if($sharesClient -and $sameImages -eq 1){throw 'Expected the same signing policy for both architectures'}
if($sameImages -eq 2){Write-Host "PASS: x86 and x64 TSF file IDs and hashes retained across upgrade from $Baseline"}
# Map a real native DLL into this test process without executing any DLL
# initialization. Never unload modules from any other application.
# DONT_RESOLVE_DLL_REFERENCES = 1; do not call any exports of this fixture.
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CreeStaleFixture {
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
 public static extern IntPtr LoadLibraryExW(string name, IntPtr file, uint flags);
 [DllImport("kernel32.dll", SetLastError=true)]
 public static extern bool FreeLibrary(IntPtr module);
}
'@
$fixtureDir=Join-Path $env:RUNNER_TEMP ('cree-stale-fixture-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureDir | Out-Null
$fixture=Join-Path $fixtureDir 'creeime.dll'
$fixtureProcess=[IO.Path]::GetFileName((Get-Process -Id $PID).Path)
function Read-CreeFixtureAudit([string]$label){
  $auditReport=Join-Path $log "native-audit-$label.json"
  $audit=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -ArgumentList @('--native-audit',('"{0}"' -f $auditReport)) -WindowStyle Hidden -PassThru
  if(!$audit.WaitForExit(60000)){throw 'Native component audit timeout'}
  if($label -eq 'stale-fixture' -and $audit.ExitCode -ne 3){throw "Expected pending reload status 3, got $($audit.ExitCode)"}
  if($audit.ExitCode -notin 0,3,4){throw "Unexpected audit status $($audit.ExitCode)"}
  $report=Get-Content -LiteralPath $auditReport -Raw | ConvertFrom-Json
  if(!$report.disk_ok){throw 'Expected matching disk images'}
  return $report
}
function Read-CreeMappedImage([string]$source,[string]$label){
  Copy-Item -LiteralPath $source -Destination $fixture
  $loaded=[CreeStaleFixture]::LoadLibraryExW($fixture,[IntPtr]::Zero,1)
  if($loaded -eq [IntPtr]::Zero){throw 'Unable to map native component fixture'}
  try{
    return Read-CreeFixtureAudit $label
  }finally{
    if(![CreeStaleFixture]::FreeLibrary($loaded)){throw 'Unable to release native component fixture'}
    Remove-Item -LiteralPath $fixture -Force
  }
}
try{
  $oldDll=Join-Path $previousPath $(if($legacy){'weaselx64.dll'}else{'creex64.dll'})
  if($sameImages -eq 2){
    $same=Read-CreeMappedImage $oldDll 'matching-fixture'
    if($same.matching_modules -lt 1 -or @($same.stale_apps) -contains $fixtureProcess){throw 'Reused loaded module was flagged stale'}
    Write-Host "PASS: actual $Baseline image recognized as current"
    # With an unchanged TSF binary, the prior package is a negative control.
    # Keep the positive stale-image check using the verified V0.44.0 DLL.
    $archive=Join-Path $root 'audit-old/Cree-IME-V0.44.0-Setup.exe'
    if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne '33CC671DAAF7FBBA47E47ED93F9A4F82E09F5CA1FF8B4BDA753AAB7EAE2B760A'){throw 'Wrong stale-control package'}
    & (Join-Path $root 'cree/output/7z.exe') e $archive "-o$fixtureDir" -aos '$_11_\creex64.dll' | Out-Host
    if($LASTEXITCODE){throw 'Stale-control extraction failed'}
    $oldDll=Join-Path $fixtureDir 'creex64.dll'
    if((Get-FileHash -LiteralPath $oldDll -Algorithm SHA256).Hash -ne '7fcf7066533ff4e552ad6fc2679e36a9323c8c9ee6b6990229635f7fb33d2b02'){throw 'Wrong stale-control DLL'}
  }
  $report=Read-CreeMappedImage $oldDll 'stale-fixture'
  if(@($report.stale_apps) -notcontains $fixtureProcess){throw 'Disk/current vs loaded/old fixture not distinguished'}
  Write-Host 'PASS: new disk DLL and stale loaded module distinguished'
  if($sameImages -eq 2){
    if(!$report.compatible_only){throw 'Expected a known compatible, but still explicitly stale, V0.44.0 mapping'}
    $released=Read-CreeFixtureAudit 'released-fixture'
    if(@($released.stale_apps) -contains $fixtureProcess){throw 'Released old module still marked stale'}
    Write-Host 'PASS: pending host cleared after the test released its old mapping'
  }
}finally{
  foreach($name in 'creeime.dll','creex64.dll'){
    $item=Join-Path $fixtureDir $name
    if(Test-Path -LiteralPath $item -PathType Leaf){Remove-Item -LiteralPath $item -Force}
  }
  [IO.Directory]::Delete($fixtureDir,$false)
}
$backupRoot=Join-Path $env:LOCALAPPDATA 'CreeIME-backups'
$backups=@(Get-ChildItem -LiteralPath $backupRoot -Recurse -File -Filter 'upgrade-test-marker.txt')
if($backups.Count -lt 1){throw 'Backup marker missing'}
foreach($name in @('CreeBrand-v005.ico','CreeIMESettings.exe','CreeIMEServer.exe')){if(!(Test-Path (Join-Path $dir $name))){throw "Missing $name"}}
$desktop=[Environment]::GetFolderPath('CommonDesktopDirectory')
if(!(Test-Path (Join-Path $desktop 'Cree IME.lnk'))){throw 'Desktop shortcut missing'}
$check=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -ArgumentList '--ci-verify-upgrade' -PassThru
if(!$check.WaitForExit(30000) -or $check.ExitCode -ne 0){throw 'Upgraded deployed settings or grave key mapping mismatch'}
$serverExe=Join-Path $dir 'CreeIMEServer.exe'
function Get-LiveCreeServers {
  foreach($process in @(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue)){
    if($process.HasExited){$process.Dispose();continue}
    $process
  }
}
$newServer=@(Get-LiveCreeServers)
if($newServer.Count -ne 1){throw "Installer returned $($newServer.Count) live servers"}
# Pin a handle and start time: same PID alone cannot prove no restart.
$original=$newServer[0]
$pidBefore=$original.Id
$startedBefore=$original.StartTime
function Assert-SameServer([string]$phase){
  $actual=@(Get-LiveCreeServers)
  try{
    $details=($actual|ForEach-Object{"PID=$($_.Id) Start=$($_.StartTime.ToString('o')) Path=$($_.Path)"}) -join '; '
    Write-Host "Server identity ($phase): original=$pidBefore; live=$($actual.Count); $details"
    if($original.HasExited -or $actual.Count -ne 1 -or $actual[0].Id -ne $pidBefore -or $actual[0].StartTime -ne $startedBefore -or $actual[0].Path -ine $serverExe){
      throw "Ensure restarted running server or left multiple live servers ($phase)"
    }
  }finally{foreach($process in $actual){$process.Dispose()}}
}
try{
  Assert-SameServer 'before ensure'
  foreach($i in 1..3){
    $ensure=Start-Process -FilePath $serverExe -ArgumentList '/ensure' -PassThru
    try{
      if(!$ensure.WaitForExit(15000) -or $ensure.ExitCode -ne 0){throw 'Idempotent ensure failed'}
      Write-Host "Ensure helper PID=$($ensure.Id), exit=$($ensure.ExitCode)"
    }finally{$ensure.Dispose()}
    # An exited helper may still be enumerated while its process handle exists.
    # Discard only definitively exited processes, never a live replacement.
    Assert-SameServer "after ensure $i"
  }
  $ready=Start-Process -FilePath $serverExe -ArgumentList '/ready' -PassThru
  try{
    if(!$ready.WaitForExit(60000) -or $ready.ExitCode -ne 0){throw 'Post-upgrade readiness probe failed'}
  }finally{$ready.Dispose()}
  Assert-SameServer 'after readiness'
}finally{$original.Dispose()}
$activation=Start-Process -FilePath (Join-Path $dir 'CreeIMESetup.exe') -ArgumentList '/ci-activate-profile' -PassThru
if(!$activation.WaitForExit(30000) -or $activation.ExitCode -ne 0){throw 'TSF activation API failed in isolated process'}
Write-Host 'PASS: registration unchanged, both DLL hashes, idempotent service startup, actual IPC readiness and TSF activation API'
Write-Host 'V0.44.4 synthetic IPC comparison'
& $bench --abbreviation-quality
if($LASTEXITCODE -ne 0){throw 'New abbreviation quality gate failed'}
& $bench --mixed-quality
if($LASTEXITCODE -ne 0){throw 'New mixed/long sentence quality gate failed'}
& $bench --benchmark
if($LASTEXITCODE -ne 0){throw 'New IPC benchmark failed'}
& $bench --stress | Tee-Object -FilePath (Join-Path $log 'perf-V0.44.4.txt')
if($LASTEXITCODE -ne 0){throw 'New IPC stress failed'}
& $bench --quality | Tee-Object -FilePath (Join-Path $log 'quality-V0.44.4.txt')
if($LASTEXITCODE -ne 0){throw 'New candidate quality probe failed'}
& $bench --mor-upgrade
if($LASTEXITCODE -ne 0){throw 'Upgraded profile mor probe failed'}
Assert-ProtectedModel
$redeploy=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -ArgumentList '--ci-redeploy-model' -PassThru
if(!$redeploy.WaitForExit(300000) -or $redeploy.ExitCode -ne 0){
 $detail=Join-Path $env:RUNNER_TEMP 'cree-model-redeploy-error.txt'
 if(Test-Path -LiteralPath $detail){Get-Content -LiteralPath $detail|Out-Host}
 throw 'Model-enabled full/fast/no-op redeploy failed'
}
Write-Host 'PASS: model-enabled full deployment, unchanged no-op, actual changed fast deployment, no-op, fast restore and final no-op'
Assert-ProtectedModel
$ensureAfterDeploy=Start-Process -FilePath $serverExe -ArgumentList '/ensure' -PassThru
if(!$ensureAfterDeploy.WaitForExit(30000) -or $ensureAfterDeploy.ExitCode -ne 0){throw 'Ensure after model redeploy failed'}
$readyAfterDeploy=Start-Process -FilePath $serverExe -ArgumentList '/ready' -PassThru
if(!$readyAfterDeploy.WaitForExit(60000) -or $readyAfterDeploy.ExitCode -ne 0){throw 'Service not ready after model redeploy'}
& $bench --mor-upgrade
if($LASTEXITCODE -ne 0){throw 'Model-enabled redeployed profile mor probe failed'}
& $bench --abbreviation-quality
if($LASTEXITCODE -ne 0){throw 'Model-enabled redeployed profile abbreviation quality failed'}
& $bench --mixed-quality
if($LASTEXITCODE -ne 0){throw 'Model-enabled mixed/long sentence quality gate failed'}
$diagPath=Join-Path $log 'ranking-deployed.txt'
$diagnostic=Start-Process -FilePath (Join-Path $dir 'CreeIMESettings.exe') -ArgumentList @('--diagnose-ranking', ('"{0}"' -f $diagPath)) -PassThru
if(!$diagnostic.WaitForExit(30000) -or $diagnostic.ExitCode -ne 0){throw 'Read-only ranking diagnostic failed'}
$diag=Get-Content -LiteralPath $diagPath -Raw -Encoding utf8
if($diag -notmatch '(?m)^deployed_revision=v020\r?$' -or $diag -notmatch 'lua_filter@\*cree\.rank_v020' -or $diag -notmatch 'lua_filter@\*cree\.candidate_rules' -or $diag -notmatch 'lua_filter@\*cree\.punctuation_v022' -or $diag -notmatch 'lua_filter@\*cree\.abbreviation_v023' -or $diag -notmatch 'lua_filter@\*cree\.adaptive_v024' -or $diag -notmatch 'lua_filter@\*cree\.latin_names_v025'){throw 'V0.44.4 rank module not deployed'}
Assert-ProtectedModel
Run (Join-Path $root 'upgrade-new/Cree-IME-V0.44.4-Setup.exe') 2
Write-Host "PASS: $Baseline to V0.44.4 upgrade, data and backup marker preserved, duplicate install refused"

} finally {
  $stage=Join-Path $dir 'cree-install-stage.log'
  if(Test-Path -LiteralPath $stage){Copy-Item -LiteralPath $stage -Destination $log}
  Get-ChildItem -LiteralPath $env:ProgramFiles -Directory -Filter '*.cree-previous' | ForEach-Object {
    $stage=Join-Path $_.FullName 'cree-install-stage.log'
    if(Test-Path -LiteralPath $stage){Copy-Item -LiteralPath $stage -Destination (Join-Path $log ($_.Name+'.log'))}
  }
  # Include actual engine logs if any later runtime gate fails.
  $rimeLog=Join-Path $env:TEMP 'rime.cree-ime'
  if(Test-Path -LiteralPath $rimeLog){Get-ChildItem -LiteralPath $rimeLog -File|Select-Object -First 30|Copy-Item -Destination $log -ErrorAction SilentlyContinue}
  Stop-Transcript
}
