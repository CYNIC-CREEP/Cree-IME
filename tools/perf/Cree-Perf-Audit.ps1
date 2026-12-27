#requires -Version 5.1
[CmdletBinding()]
param(
  [ValidateRange(1,300)][int]$Interval=5,
  [ValidateRange(1,259200)][int]$Seconds=90000,
  [ValidateRange(0,2147483647)][int]$HostPid=0,
  [ValidateSet('unmarked','normal','lag','after')][string]$Phase='unmarked',
  [switch]$NoPrompt,
  [switch]$GPU,
  [string]$OutputDirectory=$PSScriptRoot
)
$ErrorActionPreference='Stop'
if (![Environment]::Is64BitProcess) {throw '请用 64 位 PowerShell 运行此工具。'}
if (!('CreeSample' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'CreeSample.cs') }
$folder=Join-Path $OutputDirectory ('Cree-Perf-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$PID)
New-Item -ItemType Directory -Path $folder | Out-Null
$rows=Join-Path $folder 'resources.csv'
$marks=Join-Path $folder 'marks.csv'
$timing=Join-Path $folder 'phases.csv'
$clock=[Diagnostics.Stopwatch]::StartNew()
$names='revision connections connections_peak workers workers_peak sessions sessions_peak created removed closed eof_reclaimed transport_errors maintenance reconnect pending pending_peak merged abandoned rejected commits frames publish_failed draw_begin draw_end draw_text targets target_lost shown hidden owner_mismatch no_reply callbacks targets_released software default_renderer reserved accepted engine_destroyed engine_missing spare_engines spare_switches'.Split(' ')
$labels='none echo key_ipc position_ipc queue_first edit_apply extent inline_write panel_refresh paint engine_key respond edit_request lock_wait lock_hold server_write client_write client_read server_ui parse queue_latest ensure tsf_key publish commit_write tray context layout build_reply server_read_including_idle key_to_commit key_to_frame'.Split(' ')
$limits=100,250,500,1000,2000,4000,8000,12000,16000,24000,33000,50000,75000,100000,150000,200000,500000
$last=@{}
$version='unknown'
$installed=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME' -ErrorAction SilentlyContinue
if ($installed.DisplayVersion -match '^V[0-9.]+$') {$version=$installed.DisplayVersion}
$meta=[ordered]@{version=$version;windows=[Environment]::OSVersion.Version.ToString();interval_s=$Interval;gpu_requested=[bool]$GPU;clock_hz=[Diagnostics.Stopwatch]::Frequency;bins_us=$limits}
foreach($arch in 'x64','x86') {
  $module=if($arch -eq 'x64'){'creex64.dll'}else{'cree.dll'}
  $system=if($arch -eq 'x64'){'System32'}else{'SysWOW64'}
  $meta[$arch]='unknown'
  try {
    $a=[CreeSample]::Hash((Join-Path $installed.InstallLocation $module))
    $b=[CreeSample]::Hash((Join-Path $env:windir "$system\creeime.dll"))
    if($a -and $b){$meta[$arch]=if($a -eq $b){'matching-disk'}else{'disk-mismatch'}}
  } catch {}
}
$meta | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $folder 'environment.json')
function Write-CreeMark {
  [pscustomobject]@{utc=[DateTime]::UtcNow.ToString('o');elapsed_ms=$clock.ElapsedMilliseconds;phase=$Phase} |
    Export-Csv -Encoding UTF8 -NoTypeInformation -Append -LiteralPath $marks
  Write-Host ("{0}  {1}" -f (Get-Date -Format 'HH:mm:ss'),$Phase)
}
function Get-CreeBound($bins,$n,$percent) {
  $sum=0L
  for($j=0;$j -lt $limits.Count;$j++){
    $sum+=$bins[$j]
    if($sum*100 -ge $n*$percent){return $limits[$j]}
  }
  return '>500000'
}
function Write-CreePhases($id,$stamp,$now,$prior,$values) {
  if(!$prior -or !$prior.values -or !$values){return}
  $out=for($i=1;$i -lt $labels.Count;$i++){
    $offset=64+20*$i
    $bins=[long[]]::new(18)
    $n=0L
    $valid=$true
    for($j=0;$j -lt 18;$j++){
      $k=$offset+$j
      $bins[$j]=$values[$k]-$prior.values[$k]
      if($bins[$j] -lt 0){$valid=$false}
      $n+=$bins[$j]
    }
    if(!$valid -or !$n){continue}
    [pscustomobject]@{utc=$stamp;pid=$id;phase=$Phase;previous_phase=$prior.phase;elapsed_ms=$now;window_ms=$now-$prior.at
      stage=$labels[$i];n=$n;p50_upper_us=(Get-CreeBound $bins $n 50);p95_upper_us=(Get-CreeBound $bins $n 95)
      p99_upper_us=(Get-CreeBound $bins $n 99);process_max_us=$values[$offset+18]
      gt50ms=($bins[12]+$bins[13]+$bins[14]+$bins[15]+$bins[16]+$bins[17])
      gt100ms=($bins[14]+$bins[15]+$bins[16]+$bins[17]);gt200ms=($bins[16]+$bins[17]);bins=($bins -join '|')}
  }
  if($out){$out | Export-Csv -Encoding UTF8 -NoTypeInformation -Append -LiteralPath $timing}
}
function Write-CreeProcess($process,$role,$id,$graphics) {
  $stamp=[DateTime]::UtcNow.ToString('o')
  $now=$clock.ElapsedMilliseconds
  $snapshot=$null
  $prior=$null
  $row=[ordered]@{utc=$stamp;elapsed_ms=$now;phase=$Phase;role=$role;pid=$id;instance_utc=$null;arch='unknown';pe='unknown'
    uptime_s=$null;cpu_delta_ms=$null;delta_ms=$null;private_bytes=$null;working_set=$null;handles=$null;threads=$null;gdi=$null;user=$null
    gpu_dedicated_bytes=$null;gpu_shared_bytes=$null;native='unavailable';sample='unavailable'}
  foreach($name in $names){$row[$name]=$null}
  foreach($name in 'slow_engine_measured','slow_engine_wall_us','slow_engine_cpu_us','slow_engine_unknown'){$row[$name]=$null}
  if($process){
    try {
      $row.instance_utc=$process.StartTime.ToUniversalTime().ToString('o')
      $key="$id/$($row.instance_utc)"
      $prior=$last[$key]
      $cpu=$process.TotalProcessorTime.TotalMilliseconds
      if($prior){$row.cpu_delta_ms=[Math]::Round($cpu-$prior.cpu,3);$row.delta_ms=$now-$prior.at}
      $row.uptime_s=[long]([DateTime]::Now-$process.StartTime).TotalSeconds
      $row.private_bytes=$process.PrivateMemorySize64
      $row.working_set=$process.WorkingSet64
      $row.handles=$process.HandleCount
      $row.threads=$process.Threads.Count
      $row.arch=[CreeSample]::Arch($id)
      $row.gdi=[CreeSample]::Gui($id,0)
      $row.user=[CreeSample]::Gui($id,1)
      $row.sample='ok'
      $checked=$prior.checked
      if($role -eq 'host'){
        if(!$prior -or $now-$checked -ge 60000 -or $prior.phase -ne $Phase) {
          $row.pe=[CreeSample]::Identity($process)
          $checked=$now
        } else {$row.pe=$prior.pe}
      }
      if($graphics){
        $match=@($graphics | Where-Object {$_.Name -like "pid_${id}_*"})
        if($match.Count){
          $row.gpu_dedicated_bytes=($match | Measure-Object -Property DedicatedUsage -Sum).Sum
          $row.gpu_shared_bytes=($match | Measure-Object -Property SharedUsage -Sum).Sum
        }
      }
      $snapshot=$null
      try {
        $snapshot=[CreeSample]::Counters($id)
        $row.native='ok'
        for($i=0;$i -lt $names.Count;$i++){$row[$names[$i]]=$snapshot[$i]}
        if($snapshot[0] -ge 40 -and $role -eq 'CreeIMEServer'){
          $row.slow_engine_measured=$snapshot[48];$row.slow_engine_wall_us=$snapshot[49]
          $row.slow_engine_cpu_us=$snapshot[50];$row.slow_engine_unknown=$snapshot[51]
        }
      } catch { $row.native=$_.Exception.GetBaseException().GetType().Name }
      if($last.Count -gt 128){$last.Clear()}
      $last[$key]=@{cpu=$cpu;at=$now;values=$snapshot;phase=$Phase;pe=$row.pe;checked=$checked}
    } catch { $row.sample='unknown' }
    finally { $process.Dispose() }
    if($row.native -eq 'ok'){Write-CreePhases $id $stamp $now $prior $snapshot}
  }
  [pscustomobject]$row | Export-Csv -Encoding UTF8 -NoTypeInformation -Append -LiteralPath $rows
}
Write-Host "报告目录 $folder"
Write-Host '在本窗口按 1 标记正常，按 2 标记卡顿，按 3 标记手动重启后，按 Q 结束。不会重启服务或上传数据。'
Write-CreeMark
$next=0L
$nextGpu=0L
$session=[Diagnostics.Process]::GetCurrentProcess().SessionId
while($clock.Elapsed.TotalSeconds -lt $Seconds){
  if(!$NoPrompt -and ![Console]::IsInputRedirected -and [Console]::KeyAvailable){
    $key=[string][Console]::ReadKey($true).KeyChar
    if($key -eq 'q'){break}
    if($key -in '1','2','3'){
      $Phase=@('normal','lag','after')[[int]::Parse($key)-1]
      Write-CreeMark
      $next=0L
    }
  }
  if($clock.ElapsedMilliseconds -lt $next){Start-Sleep -Milliseconds 250;continue}
  $next=$clock.ElapsedMilliseconds+1000*$Interval
  $graphics=$null
  if($GPU -and $clock.ElapsedMilliseconds -ge $nextGpu){
    $nextGpu=$clock.ElapsedMilliseconds+60000
    try {$graphics=Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -OperationTimeoutSec 3} catch {}
  }
  $observed=if($HostPid){$HostPid}else{[CreeSample]::Foreground()}
  foreach($kind in 'CreeIMEServer','CreeIMESettings'){
    $instances=@(Get-Process -Name $kind -ErrorAction SilentlyContinue | Where-Object {$_.SessionId -eq $session})
    if(!$instances.Count -and $kind -eq 'CreeIMEServer'){Write-CreeProcess $null $kind $null $null}
    foreach($p in $instances){Write-CreeProcess $p $kind $p.Id $graphics}
  }
  if($observed -and $observed -ne $PID){
    $target=Get-Process -Id $observed -ErrorAction SilentlyContinue
    if($target -and $target.SessionId -eq $session -and $target.ProcessName -notin 'CreeIMEServer','CreeIMESettings'){
      Write-CreeProcess $target 'host' $observed $graphics
    }
  }
}
Write-Host "采集结束。报告保存在 $folder"
