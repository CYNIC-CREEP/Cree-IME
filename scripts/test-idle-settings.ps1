# This process test needs no installation, registry edits or running IME.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$base=if($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted'){$env:RUNNER_TEMP}else{[IO.Path]::GetTempPath()}
$base=(Resolve-Path -LiteralPath $base).ProviderPath.TrimEnd('\')
$root=Join-Path $base ('Cree idle test '+[guid]::NewGuid().ToString('N'))
$fixture=Join-Path $root 'CreeIMESettings.exe'
$lockPath=Join-Path $root 'cree-model-transfer.lock'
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
try{
    if($watch.Observe($app)){throw 'Startup must be left alone'}
    Start-Sleep -Milliseconds 10500
    if($app.HasExited -or $cli.HasExited -or $app.MainWindowHandle -ne [IntPtr]::Zero){throw 'Invalid fixture'}
    $gate=[IO.File]::Open($lockPath,'CreateNew','ReadWrite','None')
    try {
        for($i=0;$i -lt 4;$i++){
            if($watch.Observe($app) -or $other.Observe($app) -or $foreign.Observe($app) -or $command.Observe($cli)){
                throw 'Busy, other path/session or CLI was asked to exit'
            }
            Start-Sleep -Milliseconds 800
        }
    }finally{$gate.Dispose()}
    $asked=$false
    for($i=0;$i -lt 10;$i++){
        if($other.Observe($app) -or $foreign.Observe($app) -or $command.Observe($cli)){throw 'Wrong target'}
        if($watch.Observe($app)){$asked=$true;break}
        Start-Sleep -Milliseconds 650
    }
    if(!$asked -or !$app.WaitForExit(4000) -or $app.ExitCode -ne 0 -or $cli.HasExited){throw 'Windowless test process did not exit cleanly'}
    Write-Host 'PASS: no main window, GUI naturally exited, CLI and active lock protected'
}finally{
    # Only test-owned fixtures have a self-expiring timeout. Never kill.
    foreach($p in $app,$cli){
        if(!$p.HasExited){[void]$p.WaitForExit(67000)}
        $p.Dispose()
    }
    foreach($path in $fixture,$lockPath){
        if((Test-Path -LiteralPath $path) -and [IO.Path]::GetDirectoryName($path) -eq $root){Remove-Item -LiteralPath $path -Force}
    }
    if(!(Get-ChildItem -LiteralPath $root -Force)){[IO.Directory]::Delete($root,$false)}
}
& (Join-Path $PSScriptRoot 'test-upgrade-retry.ps1')
