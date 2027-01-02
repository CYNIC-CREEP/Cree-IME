$ErrorActionPreference='Stop'
if($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:CREE_DISPOSABLE_TSF_TEST -ne '1'){throw 'Disposable CI account only'}
$exe=Join-Path $env:ProgramFiles 'Cree IME\CreeIMEServer.exe'
function Get-CreeIdentity {
    $servers=@(Get-Process -Name CreeIMEServer)
    if($servers.Count -ne 1 -or $servers[0].Path -ne $exe){throw 'Expected exactly one installed service'}
    return $servers[0].Id
}
$prior=Get-CreeIdentity
$test=Start-Process -FilePath $exe -ArgumentList '/ready' -PassThru -WindowStyle Hidden
if(!$test.WaitForExit(60000) -or $test.ExitCode -ne 0){throw 'Service not ready for an actual session'}
if((Get-CreeIdentity) -ne $prior){throw 'Service changed during verification'}
Write-Host "verified=$prior"
