# Disposable runner only. Install the real prior release and reproduce the
# remaining windowless GUI message loop in that installation.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable Windows runner required'}
$root=Split-Path -Parent $PSScriptRoot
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
Install-CreeFixture 'previous/Cree-IME-V0.38-Setup.exe' 'V0.38'
$exe=Join-Path $dir 'CreeIMESettings.exe'
$custom=Join-Path $data 'cree.custom.yaml'
$before=(Get-FileHash -LiteralPath $custom).Hash
# Keep the authentic binary and make a deliberate nonstandard old program tree.
# The ordinary upgrade tests still exercise the unmodified settings executable.
if((Resolve-Path -LiteralPath $dir).ProviderPath -ne $dir -or ((Get-Item -LiteralPath $dir).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected program directory'}
Move-Item -LiteralPath $exe -Destination (Join-Path $dir 'original-settings.exe')
$source=Join-Path $root 'tests\idle_settings_fixture.cs'
Add-Type -TypeDefinition ([IO.File]::ReadAllText($source)) -OutputAssembly $exe -OutputType WindowsApplication -ReferencedAssemblies ([Diagnostics.Process].Assembly.Location)
$loop=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru
Start-Sleep -Milliseconds 1000
if($loop.HasExited -or $loop.MainWindowHandle -ne [IntPtr]::Zero){throw 'Did not reproduce windowless settings'}
Install-CreeFixture 'update/Cree-IME-V0.39-Setup.exe' 'V0.39'
if(!$loop.HasExited -or $loop.ExitCode -ne 0){throw 'GUI loop did not exit through WM_QUIT'}
if((Get-FileHash -LiteralPath $custom).Hash -ne $before){throw 'User configuration changed'}
if((Get-Content -LiteralPath (Join-Path $dir 'cree-install-stage.log')) -notcontains 'complete | result=0'){throw 'No completion record'}
Write-Host 'PASS: real V0.38 upgrade with a windowless fixture, graceful GUI exit, profile preserved'
