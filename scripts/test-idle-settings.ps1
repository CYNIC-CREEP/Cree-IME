# This process test needs no installation, registry edits or running IME.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$base=if($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted'){$env:RUNNER_TEMP}else{[IO.Path]::GetTempPath()}
$base=(Resolve-Path -LiteralPath $base).ProviderPath.TrimEnd('\')
$root=Join-Path $base ('Cree idle test '+[guid]::NewGuid().ToString('N'))
$fixture=Join-Path $root 'CreeIMESettings.exe'
$lockPath=Join-Path $root 'cree-model-transfer.lock'
$namesPath=Join-Path $root 'cree-names.lock'
New-Item -ItemType Directory -Path $root | Out-Null
if([IO.Path]::GetDirectoryName((Resolve-Path -LiteralPath $root).ProviderPath) -ne $base){throw 'Invalid fixture root'}
$code=[IO.File]::ReadAllText((Join-Path $repo 'scripts\idle-settings.cs'))
# NSIS extracts its native System.dll next to this script. Use
# absolute .NET assembly locations, independent of the working directory.
$assemblies=@([Diagnostics.Process].Assembly.Location,[System.Management.ManagementObjectSearcher].Assembly.Location)
Add-Type -TypeDefinition $code -ReferencedAssemblies $assemblies
Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $repo 'tests\idle_settings_fixture.cs'))) -OutputAssembly $fixture -OutputType WindowsApplication -ReferencedAssemblies ([Diagnostics.Process].Assembly.Location)
$session=[Diagnostics.Process]::GetCurrentProcess().SessionId
$watch=[CreeIdleSettings]::new($root,$session,$root)
$other=[CreeIdleSettings]::new($repo,$session,$root)
$foreign=[CreeIdleSettings]::new($root,($session+1),$root)
$command=[CreeIdleSettings]::new($root,$session,$root)
$app=Start-Process -FilePath $fixture -PassThru -WindowStyle Hidden
$cli=Start-Process -FilePath $fixture -ArgumentList '--helper' -PassThru -WindowStyle Hidden
$examples=@{}
$watchers=@{}
try{
    # The no-argument launch must be identical to the real GUI. Vary only
    # the test child's environment, never the installed application's state.
    foreach($mode in 'hooks','editor','same-thread','unknown-pump'){
        $start=[Diagnostics.ProcessStartInfo]::new($fixture)
        $start.UseShellExecute=$false
        $start.WindowStyle='Hidden'
        $start.EnvironmentVariables['CREE_IDLE_FIXTURE']=$mode
        $examples[$mode]=[Diagnostics.Process]::Start($start)
        $watchers[$mode]=[CreeIdleSettings]::new($root,$session,$root)
    }
    if($watch.Observe($app)){throw 'Startup must be left alone'}
    Start-Sleep -Milliseconds 10500
    if($app.HasExited -or $cli.HasExited -or $app.MainWindowHandle -ne [IntPtr]::Zero){throw 'Invalid fixture'}
    foreach($mode in $examples.Keys){
        $sample=$examples[$mode]
        if($sample.HasExited -or $sample.MainWindowHandle -ne [IntPtr]::Zero){throw "Invalid helper simulation: $mode"}
    }
    $hooks=$examples['hooks']
    $gate=[IO.File]::Open($lockPath,'CreateNew','ReadWrite','None')
    try {
        for($i=0;$i -lt 4;$i++){
            if($watch.Observe($app) -or $other.Observe($app) -or $foreign.Observe($app) -or $command.Observe($cli)){
                throw 'Busy, other path/session or CLI was asked to exit'
            }
            if($watchers['hooks'].Observe($hooks)){throw 'Active transfer with hidden helpers was interrupted'}
            Start-Sleep -Milliseconds 800
        }
    }finally{$gate.Dispose()}
    $gate=[IO.File]::Open($namesPath,'CreateNew','ReadWrite','None')
    try{
        for($i=0;$i -lt 4;$i++){
            if($watchers['hooks'].Observe($hooks)){throw 'Active name operation was interrupted'}
            Start-Sleep -Milliseconds 800
        }
    }finally{$gate.Dispose()}
    $asked=$false
    $hooksAsked=$false
    for($i=0;$i -lt 10;$i++){
        if($other.Observe($app) -or $foreign.Observe($app) -or $command.Observe($cli)){throw 'Wrong target'}
        foreach($mode in 'editor','same-thread','unknown-pump'){
            if($examples[$mode].HasExited -or $watchers[$mode].Observe($examples[$mode])){
                throw "Unexpected close or invalid helper simulation: $mode"
            }
        }
        if(!$asked -and $watch.Observe($app)){$asked=$true}
        if(!$hooksAsked -and $watchers['hooks'].Observe($hooks)){$hooksAsked=$true}
        if($i -ge 4 -and $asked -and $hooksAsked){break}
        Start-Sleep -Milliseconds 650
    }
    if(!$asked -or !$app.WaitForExit(4000) -or $app.ExitCode -ne 0 -or $cli.HasExited){throw 'Windowless test process did not exit cleanly'}
    if(!$hooksAsked -or !$hooks.WaitForExit(4000) -or $hooks.ExitCode -ne 0){throw 'GUI with hidden GDI+/IME helpers did not exit cleanly'}
    Write-Host 'PASS: no main window, GUI naturally exited, CLI and active lock protected'
    Write-Host 'PASS: only the idle GDI+/IME pair with its original message loop exited. Hidden editor, wrong thread and unknown pump protected'
}finally{
    # Only test-owned fixtures have a self-expiring timeout. Never kill.
    foreach($p in @($app,$cli)+@($examples.Values)){
        if(!$p.HasExited){[void]$p.WaitForExit(67000)}
        $p.Dispose()
    }
    foreach($path in $fixture,$lockPath,$namesPath){
        if((Test-Path -LiteralPath $path) -and [IO.Path]::GetDirectoryName($path) -eq $root){Remove-Item -LiteralPath $path -Force}
    }
    if(!(Get-ChildItem -LiteralPath $root -Force)){[IO.Directory]::Delete($root,$false)}
}
& (Join-Path $PSScriptRoot 'test-upgrade-retry.ps1')
