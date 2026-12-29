# Disposable runner only. Verify real startup and two different residual message loops.
# Old settings can leave invisible OS helpers after the last editor closes.
param([ValidateSet('startup','idle','hooks')][string]$Scenario='idle')
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable Windows runner required'}
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'ci-service.ps1')
$dir=Join-Path $env:ProgramFiles 'Cree IME'
$data=Join-Path $env:APPDATA 'CreeIME'
$key='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME'
if((Test-Path -LiteralPath $dir) -or (Test-Path -LiteralPath $data) -or (Test-Path -LiteralPath $key)){throw 'Clean runner required'}
function Install-CreeFixture([string]$path,[string]$version) {
    $process=Start-Process -FilePath (Join-Path $root $path) -ArgumentList '/S' -WindowStyle Hidden -PassThru
    if(!$process.WaitForExit(420000) -or $process.ExitCode -ne 0){
        $log=Join-Path $dir 'cree-install-stage.log'
        if(Test-Path -LiteralPath $log){Get-Content -LiteralPath $log -Tail 18}
        throw "Installation failed for $version"
    }
    $entry=Get-ItemProperty -LiteralPath $key
    if($entry.DisplayVersion -ne $version -or $entry.InstallLocation -ne $dir){throw 'Unexpected installed release'}
}
function Assert-CreeFixtureReady {
    $ready=Start-CreeFixtureCommand -File $server -Mode '/ready'
    if(!$ready.WaitForExit(60000) -or $ready.ExitCode -ne 0){throw 'Installed service did not accept a real Rime session'}
    $running=@(Get-Process -Name CreeIMEServer -ErrorAction SilentlyContinue)
    if($running.Count -ne 1 -or $running[0].Path -ne $server){throw 'Expected exactly one installed service'}
    # Retain the original kernel handle, even if its PID is reused after exit.
    if($running[0].Handle -eq [IntPtr]::Zero){throw 'Failed to retain the service handle'}
    return $running[0]
}
Install-CreeFixture 'previous/Cree-IME-V0.44.1-Beta.1-Setup.exe' 'V0.44.1 Beta 1'
$exe=Join-Path $dir 'CreeIMESettings.exe'
$server=Join-Path $dir 'CreeIMEServer.exe'
$custom=Join-Path $data 'cree.custom.yaml'
$before=(Get-FileHash -LiteralPath $custom).Hash
$oldServer=Assert-CreeFixtureReady
if($Scenario -eq 'startup'){
    # Reset only the initial fixture process, then give both real new
    # processes to the installer without waiting for a window or IPC.
    $quit=Start-CreeFixtureCommand -File $server -Mode '/quit'
    if(!$quit.WaitForExit(10000) -or $quit.ExitCode -ne 0 -or !$oldServer.WaitForExit(30000)){
        throw 'Could not prepare a genuine service startup'
    }
    $oldServer=Start-CreeFixtureCommand -File $server -Mode '/ensure'
    # This fixture needs a real visible GUI on the disposable desktop.
    $oldSettings=Start-Process -FilePath $exe -WindowStyle Normal -PassThru
    if($oldServer.HasExited -or $oldSettings.HasExited){throw 'Old processes not running at update launch'}
}else{
    # Keep the authentic binary and make a deliberate nonstandard old program tree.
    # The startup and interactive upgrade jobs use the unmodified executable.
    if((Resolve-Path -LiteralPath $dir).ProviderPath -ne $dir -or ((Get-Item -LiteralPath $dir).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected program directory'}
    Move-Item -LiteralPath $exe -Destination (Join-Path $dir 'original-settings.exe')
    $source=Join-Path $root 'tests\idle_settings_fixture.cs'
    Add-Type -TypeDefinition ([IO.File]::ReadAllText($source)) -OutputAssembly $exe -OutputType WindowsApplication -ReferencedAssemblies ([Diagnostics.Process].Assembly.Location)
    $psi=[Diagnostics.ProcessStartInfo]::new($exe)
    $psi.UseShellExecute=$false
    $psi.WindowStyle='Hidden'
    if($Scenario -eq 'hooks'){$psi.EnvironmentVariables['CREE_IDLE_FIXTURE']='hooks'}
    $oldSettings=[Diagnostics.Process]::Start($psi)
    Start-Sleep -Milliseconds 1000
    if($oldSettings.HasExited -or $oldSettings.MainWindowHandle -ne [IntPtr]::Zero){throw 'Did not reproduce windowless settings'}
}
$started=$oldServer.StartTime
Install-CreeFixture 'update/Cree-IME-V0.44.1-Beta.2-Setup.exe' 'V0.44.1 Beta 2'
if(!$oldSettings.HasExited -or $oldSettings.ExitCode -ne 0){throw 'Previous settings did not exit normally'}
if(!$oldServer.HasExited -or $oldServer.ExitCode -ne 0){throw 'Previous service did not exit normally'}
if((Get-FileHash -LiteralPath $custom).Hash -ne $before){throw 'User configuration changed'}
if((Get-Content -LiteralPath (Join-Path $dir 'cree-install-stage.log')) -notcontains 'complete | result=0'){throw 'No completion record'}
$newServer=Assert-CreeFixtureReady
# Verify the new server also tolerates the raw command line produced by
# legacy launchers. Completing the query must not replace the running process.
$withSpace=[Diagnostics.ProcessStartInfo]::new($server,'/ready ')
$withSpace.UseShellExecute=$false
$withSpace.CreateNoWindow=$true
$extra=[Diagnostics.Process]::Start($withSpace)
if(!$extra.WaitForExit(60000) -or $extra.ExitCode -ne 0 -or $newServer.HasExited){
    throw 'A padded readiness query must not cause a restart'
}
$extra.Dispose()
Write-Host 'PASS: a trailing space in /ready leaves the same service running'
if($newServer.Id -eq $oldServer.Id -and $newServer.StartTime -le $started){throw 'Old service survived swap'}
if(Get-Process -Name CreeIMESettings -ErrorAction SilentlyContinue){throw 'Residual settings after update'}
Write-Host "PASS: V0.44.1 Beta 1 $Scenario settings and service exited, V0.44.1 Beta 2 verified the profile and a real session"

# Check V0.44.1 Beta 2's gate at the GUI entry point. Installer CLI commands still
# have to work while the installer is holding the mutex.
$created=$false
$gate=[Threading.Mutex]::new($false,'CreeIMEUpgradeInProgress',[ref]$created)
try{
    if(!$created){throw 'Installer failed to release the upgrade mutex'}
    $blocked=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru
    if(!$blocked.WaitForExit(15000) -or $blocked.ExitCode -ne 0){throw 'GUI startup was not deferred during upgrade'}
    $report=Join-Path $env:RUNNER_TEMP ('CreeUpgradeCheck-'+[guid]::NewGuid().ToString('N')+'.txt')
    $check=Start-Process -FilePath $exe -ArgumentList ('--diagnostic-report "' + $report + '"') -WindowStyle Hidden -PassThru
    if(!$check.WaitForExit(90000) -or $check.ExitCode -ne 0 -or !(Test-Path -LiteralPath $report -PathType Leaf) -or (Get-Item -LiteralPath $report).Length -eq 0){
        throw 'Maintenance mode must be available during upgrade'
    }
}finally{$gate.Dispose()}
if($newServer.HasExited){throw 'Upgrade guard interrupted the new service'}
Write-Host 'PASS: upgrade defers settings relaunch without blocking installer CLI'
