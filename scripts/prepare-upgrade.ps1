# Installer only. Invoke after path validation and acquisition of the deployment
# guard. The sole executable launched here is the verified installed server.
param([Parameter(Mandatory=$true)][string]$Target,[switch]$SettingsOnly)
$ErrorActionPreference='Stop'

function Get-CreeCandidates([string]$Image) {
    [Diagnostics.Process]::GetProcessesByName($Image)
}

function Get-CreeRunning([string]$Image) {
    $expected=[IO.Path]::Combine($Target,$Image+'.exe')
    foreach($process in @(Get-CreeCandidates $Image)){
        $matched=$false
        try {
            if($process.SessionId -ne $desktop -or $process.HasExited){continue}
            $imagePath=$process.MainModule.FileName
            if(!$imagePath){throw 'Cannot verify process image'}
            $matched=[string]::Equals($imagePath,$expected,[StringComparison]::OrdinalIgnoreCase)
            if($matched){$process}
        } catch {
            if(!$process.HasExited){throw}
        } finally {
            if(!$matched){$process.Dispose()}
        }
    }
}

function Test-CreeMarker([string]$Name) {
    try{
        $handle=[Threading.Mutex]::OpenExisting($Name,[Security.AccessControl.MutexRights]::Synchronize)
        $handle.Dispose()
        return $true
    } catch [Threading.WaitHandleCannotBeOpenedException] {
        return $false
    } catch [UnauthorizedAccessException] {
        return $true
    }
}

function Test-CreeTransferBusy {
    if(Test-CreeMarker 'CreeIMEDeployerMutex'){return $true}
    foreach($name in 'cree-model-transfer.lock','cree-names.lock'){
        $path=[IO.Path]::Combine($profileDir,$name)
        if(![IO.File]::Exists($path)){continue}
        try{
            if([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint){return $true}
            # Open only existing files. A stale, unlocked marker is harmless.
            $file=[IO.File]::Open($path,'Open','Read','None')
            $file.Dispose()
        }catch [IO.FileNotFoundException]{
            continue
        }catch{
            return $true
        }
    }
    return $false
}

function Wait-CreeUpgrade {
    # CloseMainWindow posts WM_CLOSE, it does not mean the window accepted
    # the request. Retry refused closes, also when startup replaces an HWND.
    $requested=@{}
    $idleChecks=@{}
    $idleHelper='pending'
    $nextProbe=1000
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $lastQuit=-2000
    $quit=$null
    $quiet=0
    $blocked=13
    try {
        while($timer.ElapsedMilliseconds -lt 50000){
            $settings=@()
            $servers=@()
            try {
                $settings=@(Get-CreeRunning 'CreeIMESettings')
                if(!$SettingsOnly){$servers=@(Get-CreeRunning 'CreeIMEServer')}
                if($quit -and $quit.WaitForExit(0)){
                    # Even a successful /quit may precede pipe readiness.
                    # Re-check the original service and any late relaunch.
                    $quit.Dispose()
                    $quit=$null
                }
                if($SettingsOnly){
                    foreach($app in $settings){
                        if(!$app.HasExited -and $app.MainWindowHandle -ne [IntPtr]::Zero){return 11}
                    }
                }
                if(Test-CreeTransferBusy){
                    $blocked=11
                    $quiet=0
                    # The next idle check must start its observation period
                    # after this transfer or deployment has finished.
                    $idleChecks.Clear()
                }elseif($settings.Count){
                    $quiet=0
                    $blocked=14
                    $probe=$timer.ElapsedMilliseconds -ge $nextProbe
                    if($probe){$nextProbe=$timer.ElapsedMilliseconds+800}
                    foreach($app in $settings){
                        try {
                            $app.Refresh()
                            if($app.HasExited){continue}
                            $draft=Test-CreeMarker ('CreeIMESettingsDraft-'+$app.Id)
                            if($draft){
                                # Only the matching GUI can serialize its unfinished work.
                                # Never close an older editor that can't acknowledge autosave.
                                if($SettingsOnly -or !(Test-CreeMarker 'CreeIMEUpgradeSaveDraft') -or
                                   !(Test-CreeMarker ('CreeIMESettingsAutoDraft-'+$app.Id))){return 16}
                                $blocked=17
                            }
                            $window=$app.MainWindowHandle
                            $key="$($app.Id)/$($app.StartTime.Ticks)"
                            if($window -ne [IntPtr]::Zero){
                                if(!$draft){$blocked=11}
                                $idleChecks.Remove($key)
                                if($SettingsOnly){return 11}
                                $windowKey="$key/$window"
                                $now=$timer.ElapsedMilliseconds
                                if(!$requested.ContainsKey($windowKey) -or $now-$requested[$windowKey] -ge 1500){
                                    $requested[$windowKey]=$now
                                    [void]$app.CloseMainWindow()
                                }
                            }elseif(!$draft -and $probe -and $idleHelper -ne 'unavailable'){
                                if($idleHelper -eq 'pending'){
                                    try{
                                        Import-Module ([IO.Path]::Combine($env:PSModulePath,'Microsoft.PowerShell.Utility','Microsoft.PowerShell.Utility.psd1'))
                                        $code=[IO.File]::ReadAllText([IO.Path]::Combine($PSScriptRoot,'idle-settings.cs'))
                                        # The NSIS directory can also contain a native System.dll.
                                        $assemblies=@([Diagnostics.Process].Assembly.Location,[System.Management.ManagementObjectSearcher].Assembly.Location)
                                        Add-Type -TypeDefinition $code -ReferencedAssemblies $assemblies
                                        $idleHelper='ready'
                                    }catch{$idleHelper='unavailable';continue}
                                }
                                if(!$idleChecks.ContainsKey($key)){
                                    $idleChecks[$key]=[CreeIdleSettings]::new($Target,$desktop,$profileDir)
                                }
                                [void]$idleChecks[$key].Observe($app)
                            }
                        }catch{
                            if(!$app.HasExited){throw}
                        }
                    }
                    if($blocked -eq 14 -and $idleHelper -eq 'unavailable'){$blocked=15}
                }elseif($servers.Count -or $quit){
                    $blocked=12
                    $quiet=0
                    # Never stack /quit clients while an earlier one waits.
                    if(!$quit -and $timer.ElapsedMilliseconds-$lastQuit -ge 1200){
                        $lastQuit=$timer.ElapsedMilliseconds
                        $psi=[Diagnostics.ProcessStartInfo]::new()
                        $psi.FileName=[IO.Path]::Combine($Target,'CreeIMEServer.exe')
                        $psi.WorkingDirectory=$Target
                        $psi.Arguments='/quit'
                        $psi.UseShellExecute=$false
                        $psi.CreateNoWindow=$true
                        $quit=[Diagnostics.Process]::Start($psi)
                    }
                }else{
                    $quiet++
                    if($quiet -ge 4){return 0}
                }
            }finally{
                foreach($process in $settings+$servers){$process.Dispose()}
            }
            [Threading.Thread]::Sleep(150)
        }
        return $blocked
    } finally {
        if($quit){$quit.Dispose()}
    }
}

try {
    $env:PSModulePath=[IO.Path]::Combine($PSHOME,'Modules')
    $PSModuleAutoLoadingPreference='None'
    Import-Module ([IO.Path]::Combine($env:PSModulePath,'Microsoft.PowerShell.Management','Microsoft.PowerShell.Management.psd1'))
    if(![Environment]::Is64BitProcess -or $PSVersionTable.PSEdition -ne 'Desktop'){throw 'Native Windows PowerShell required'}
    $installed=[Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME','InstallLocation','')
    if(!$installed -or $installed -ne $Target -or [IO.Path]::GetFullPath($Target) -ne $Target){throw 'Registration changed'}
    $desktop=[Diagnostics.Process]::GetCurrentProcess().SessionId
    $profileDir=[IO.Path]::Combine($env:APPDATA,'CreeIME')
    $result=Wait-CreeUpgrade
    exit $result
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 13
}
