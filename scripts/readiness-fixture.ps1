param([string]$method)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Hosted only'}
$dir=Join-Path $env:ProgramFiles 'Cree IME'
$exe=Join-Path $dir 'CreeIMEServer.exe'
$settings=Join-Path $dir 'CreeIMESettings.exe'
if((Test-Path "$env:APPDATA\CreeIME") -or (Test-Path $dir)){throw 'fresh environment required'}
function Check-Ready {
 $timer=[Diagnostics.Stopwatch]::StartNew()
 $running=@(Get-Process -Name CreeIMEServer)
 Write-Host ('initial pid={0} service={1}' -f $running[0].Id,$running[0].Path)
 if($method -eq 'shell'){
    $p=Start-Process -FilePath $exe -ArgumentList '/ready' -PassThru -WindowStyle Hidden
 }else{
    $pi=[Diagnostics.ProcessStartInfo]::new($exe,'/ready')
    $pi.UseShellExecute=$false;$pi.WorkingDirectory=$dir;$pi.CreateNoWindow=$true
    $p=[Diagnostics.Process]::Start($pi)
 }
 if(!$p.WaitForExit(5000)){
   Write-Host "Pending wait pid=$($p.Id)"
   foreach($row in @(Get-CimInstance Win32_Process -Filter "Name='CreeIMEServer.exe'")){
     if($row.ExecutablePath -ne $exe){continue}
     Write-Host "pid=$($row.ProcessId) parent=$($row.ParentProcessId) flags=[$($row.CommandLine.Replace($exe,'EXE'))]"
     $c=Get-Process -Id $row.ProcessId -ErrorAction SilentlyContinue
     if($c){Write-Host "main=$($c.MainWindowHandle) threads=$($c.Threads.Count) cpu=$($c.CPU) responding=$($c.Responding)"}
   }
   Get-Content (Join-Path $dir 'cree-install-stage.log') -Tail 8
 }
 if(!$p.WaitForExit(56000)){throw "timeout $method"}
 Write-Host "Ready elapsed=$($timer.ElapsedMilliseconds) exit=$($p.ExitCode) alive=$(!$running[0].HasExited)"
 if($p.ExitCode -ne 0 -or $running[0].HasExited){throw 'Not ready'}
 return $running[0]
}
function Install-PackageForCreeTest($name){
 $pkg=Start-Process -FilePath $name -ArgumentList '/S' -PassThru -WindowStyle Hidden
 if(!$pkg.WaitForExit(360000) -or $pkg.ExitCode -ne 0){throw "Failed $name"}
 Write-Host "installed $name"
}
Install-PackageForCreeTest 'previous/Cree-IME-V0.42-Setup.exe'
$old=Check-Ready
$app=Start-Process -FilePath $settings -PassThru -WindowStyle Normal
Start-Sleep -Seconds 4
Install-PackageForCreeTest 'update/Cree-IME-V0.43-Setup.exe'
if(!$app.HasExited -or !$old.HasExited){throw 'old process remained'}
$new=Check-Ready
Write-Host "PASS: real running upgrade $($old.Id) to $($new.Id)"
