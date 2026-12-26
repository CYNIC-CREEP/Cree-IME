# Installer only. Run after the protected installed path and deployment guard
# have both been checked. Never terminate a process or launch a user-supplied path.
param([Parameter(Mandatory=$true)][string]$Target,[switch]$SettingsOnly)
$ErrorActionPreference='Stop'
try {
    $env:PSModulePath=[IO.Path]::Combine($PSHOME,'Modules')
    $PSModuleAutoLoadingPreference='None'
    Import-Module ([IO.Path]::Combine($env:PSModulePath,'Microsoft.PowerShell.Management','Microsoft.PowerShell.Management.psd1'))
    if(![Environment]::Is64BitProcess -or $PSVersionTable.PSEdition -ne 'Desktop'){throw 'Native Windows PowerShell required'}
    $installed=[Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME','InstallLocation','')
    if(!$installed -or $installed -ne $Target -or [IO.Path]::GetFullPath($Target) -ne $Target){throw 'Registration changed'}
    $desktop=[Diagnostics.Process]::GetCurrentProcess().SessionId
    function Get-CreeRunning([string]$Image) {
        $expected=[IO.Path]::Combine($Target,$Image+'.exe')
        foreach($process in [Diagnostics.Process]::GetProcessesByName($Image)){
            try {
                if($process.SessionId -ne $desktop -or $process.HasExited){continue}
                $imagePath=$process.MainModule.FileName
                if(!$imagePath){throw 'Cannot verify process image'}
                if([string]::Equals($imagePath,$expected,[StringComparison]::OrdinalIgnoreCase)){$process}
            } catch {
                if(!$process.HasExited){throw}
            }
        }
    }

    # A window may appear well after process creation. Ask each window once
    # through WM_CLOSE. The settings app can refuse a close while saving.
    $requested=@{}
    $idleChecks=@{}
    $idleHelper='pending'
    $nextProbe=1000
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $lastQuit=-2000
    $quiet=0
    while($timer.ElapsedMilliseconds -lt 30000){
        $settings=@(Get-CreeRunning 'CreeIMESettings')
        if($settings.Count){
            $probe=$timer.ElapsedMilliseconds -ge $nextProbe
            if($probe){$nextProbe=$timer.ElapsedMilliseconds+800}
            foreach($app in $settings){
                try {
                    $app.Refresh()
                    $window=$app.MainWindowHandle
                    $key="$($app.Id)/$($app.StartTime.Ticks)"
                    if($window -ne [IntPtr]::Zero){
                        $idleChecks.Remove($key)
                        if($SettingsOnly){exit 11}
                        if(!$requested.ContainsKey($key) -and $app.CloseMainWindow()){$requested[$key]=$true}
                    }elseif($probe -and $idleHelper -ne 'unavailable'){
                        if($idleHelper -eq 'pending'){
                            try{
                                Import-Module ([IO.Path]::Combine($env:PSModulePath,'Microsoft.PowerShell.Utility','Microsoft.PowerShell.Utility.psd1'))
                                $code=[IO.File]::ReadAllText([IO.Path]::Combine($PSScriptRoot,'idle-settings.cs'))
                                # NSIS extracts its native System.dll next to this script. Use
                                # absolute .NET assembly locations, independent of the working directory.
                                $assemblies=@([Diagnostics.Process].Assembly.Location,[System.Management.ManagementObjectSearcher].Assembly.Location)
                                Add-Type -TypeDefinition $code -ReferencedAssemblies $assemblies
                                $idleHelper='ready'
                            }catch{$idleHelper='unavailable';continue}
                        }
                        if(!$idleChecks.ContainsKey($key)){
                            $idleChecks[$key]=[CreeIdleSettings]::new($Target,$desktop,[IO.Path]::Combine($env:APPDATA,'CreeIME'))
                        }
                        [void]$idleChecks[$key].Observe($app)
                    }
                } catch {
                    if(!$app.HasExited){throw}
                }
            }
            $quiet=0
        } elseif(!$SettingsOnly -and @(Get-CreeRunning 'CreeIMEServer').Count){
            $quiet=0
            # A successful /quit can mean the old pipe did not yet exist.
            # Require the actual old instance to leave before taking a snapshot.
            if($timer.ElapsedMilliseconds-$lastQuit -ge 1200){
                $lastQuit=$timer.ElapsedMilliseconds
                $psi=[Diagnostics.ProcessStartInfo]::new()
                $psi.FileName=[IO.Path]::Combine($Target,'CreeIMEServer.exe')
                $psi.WorkingDirectory=$Target
                $psi.Arguments='/quit'
                $psi.UseShellExecute=$false
                $psi.CreateNoWindow=$true
                $quit=[Diagnostics.Process]::Start($psi)
                try {
                    if(!$quit.WaitForExit(5000) -or $quit.ExitCode -ne 0){exit 12}
                }finally{$quit.Dispose()}
            }
        } else {
            $quiet++
            if($quiet -ge 3){exit 0}
        }
        [Threading.Thread]::Sleep(150)
    }
    $left=@(Get-CreeRunning 'CreeIMESettings')
    foreach($app in $left){if($app.MainWindowHandle -ne [IntPtr]::Zero){exit 11}}
    if($left.Count -and $idleHelper -eq 'unavailable'){exit 15}
    if($left.Count){exit 14}
    exit 12
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 13
}
