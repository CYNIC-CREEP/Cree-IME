$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'CI only'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(!$vs){throw 'MSVC not found'}
$batch=Join-Path $env:RUNNER_TEMP 'cree-native-regression.cmd'
$exe=Join-Path $env:RUNNER_TEMP 'cree-native-regression.exe'
@"
@echo off
call "$vs\VC\Auxiliary\Build\vcvars64.bat" || exit /b 1
cl /nologo /EHsc /MT /std:c++17 /utf-8 /DUNICODE /D_UNICODE /I"$env:GITHUB_WORKSPACE\weasel\include" /I"$env:BOOST_ROOT" /Fo"$env:RUNNER_TEMP\cree-native-regression.obj" /Fe"$exe" "$env:GITHUB_WORKSPACE\tests\native_regression.cpp" advapi32.lib user32.lib /link /LIBPATH:"$env:BOOST_ROOT\stage\lib" || exit /b 1
"$exe"
"@ | Set-Content -LiteralPath $batch -Encoding ascii
& cmd.exe /d /c $batch
if($LASTEXITCODE -ne 0){throw 'Native regression failed'}
