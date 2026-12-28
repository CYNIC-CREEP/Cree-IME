# PowerShell 5.1. Exercise the actual installer wait loop with only the
# processes started here. The registry check and production entrypoint
# are never invoked, and no installed process is enumerated or signalled.
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess){throw 'Native Windows PowerShell required'}
$repo=Split-Path -Parent $PSScriptRoot
$base=if($env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted'){$env:RUNNER_TEMP}else{[IO.Path]::GetTempPath()}
$base=(Resolve-Path -LiteralPath $base).ProviderPath.TrimEnd('\')
$Target=Join-Path $base ('Cree upgrade test '+[guid]::NewGuid().ToString('N'))
$profileDir=$Target
$desktop=[Diagnostics.Process]::GetCurrentProcess().SessionId
$SettingsOnly=$false
$source=Join-Path $PSScriptRoot 'prepare-upgrade.ps1'
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$null,[ref]$errors)
if($errors){throw 'Invalid release helper'}
foreach($fn in $ast.EndBlock.Statements){
    if($fn -is [Management.Automation.Language.FunctionDefinitionAst] -and
       $fn.Name -in 'Test-CreeMarker','Test-CreeTransferBusy','Get-CreeRunning','Wait-CreeUpgrade'){
        . ([scriptblock]::Create($fn.Extent.Text))
    }
}
$owned=@{CreeIMESettings=@();CreeIMEServer=@()}
function Get-CreeCandidates([string]$Image){
    foreach($item in $owned[$Image]){
        if(!$item.HasExited){
            try{[Diagnostics.Process]::GetProcessById($item.Id)}
            catch [ArgumentException]{if(!$item.HasExited){throw}}
        }
    }
}
New-Item -ItemType Directory -Path $Target | Out-Null
if([IO.Path]::GetDirectoryName((Resolve-Path -LiteralPath $Target).ProviderPath) -ne $base){throw 'Invalid fixture root'}
$exe=Join-Path $Target 'CreeIMESettings.exe'
$serverExe=Join-Path $Target 'CreeIMEServer.exe'
$lockPath=Join-Path $Target 'cree-model-transfer.lock'
[IO.File]::WriteAllText((Join-Path $Target 'only-fixture'),'1')
$marker=$null
$gate=$null
try {
    $fixture=Join-Path $repo 'tests\upgrade_retry_fixture.cs'
    Add-Type -TypeDefinition ([IO.File]::ReadAllText($fixture)) -OutputAssembly $exe -OutputType WindowsApplication -ReferencedAssemblies ([Diagnostics.Process].Assembly.Location)
    Copy-Item -LiteralPath $exe -Destination $serverExe
    $app=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru
    $owned.CreeIMESettings+=@($app)
    $server=Start-Process -FilePath $serverExe -ArgumentList 'server' -WindowStyle Hidden -PassThru
    $owned.CreeIMEServer+=@($server)
    for($i=0;$i -lt 40 -and !$app.HasExited;$i++){
        $app.Refresh()
        if($app.MainWindowHandle -ne [IntPtr]::Zero){break}
        Start-Sleep -Milliseconds 100
    }
    if($app.HasExited -or $app.MainWindowHandle -eq [IntPtr]::Zero){throw 'No synthetic settings window'}
    $SettingsOnly=$true
    if((Wait-CreeUpgrade) -ne 11){throw 'Uninstall must leave the visible window alone'}
    $SettingsOnly=$false
    $marker=[Threading.Mutex]::new($false,('CreeIMESettingsDraft-'+$app.Id))
    if((Wait-CreeUpgrade) -ne 16 -or $app.HasExited -or $server.HasExited){throw 'Draft not respected'}
    $marker.Dispose()
    $marker=$null
    if(Test-Path -LiteralPath (Join-Path $Target "$($app.Id).requests")){throw 'Unexpected close request'}
    $gate=[IO.File]::Open($lockPath,'CreateNew','ReadWrite','None')
    if(!(Test-CreeTransferBusy)){throw 'Active model lock ignored'}
    $gate.Dispose()
    $gate=$null
    if(Test-CreeTransferBusy){throw 'Unlocked marker treated as a live transfer'}
    $late=Start-Process -FilePath $exe -ArgumentList 'delayed' -WindowStyle Hidden -PassThru
    $owned.CreeIMESettings+=@($late)
    $result=Wait-CreeUpgrade
    if($result -ne 0){throw "Wait loop returned $result"}
    foreach($item in $app,$late){
        $path=Join-Path $Target "$($item.Id).requests"
        if(!$item.HasExited -or $item.ExitCode -ne 0 -or [IO.File]::ReadAllText($path) -ne '11'){throw 'No retry after refused WM_CLOSE'}
    }
    if(!$server.HasExited -or $server.ExitCode -ne 0 -or !(Test-Path -LiteralPath (Join-Path $Target 'failed-once'))){throw 'Startup /quit retry failed'}
    Write-Host 'PASS: visible and delayed windows, refused close, scoped draft, model lock, failed service quit and retry'
}finally{
    if($marker){$marker.Dispose()}
    if($gate){$gate.Dispose()}
    $files=@('only-fixture','CreeIMESettings.exe','CreeIMEServer.exe','failed-once','quit','cree-model-transfer.lock')
    foreach($item in $owned.CreeIMESettings+$owned.CreeIMEServer){
        $files+=@("$($item.Id).requests")
        if(!$item.HasExited){[void]$item.WaitForExit(22000)}
        $item.Dispose()
    }
    foreach($name in $files){
        $path=Join-Path $Target $name
        if((Test-Path -LiteralPath $path) -and [IO.Path]::GetDirectoryName($path) -eq $Target){Remove-Item -LiteralPath $path -Force}
    }
    if(!(Get-ChildItem -LiteralPath $Target -Force)){[IO.Directory]::Delete($Target,$false)}
}
