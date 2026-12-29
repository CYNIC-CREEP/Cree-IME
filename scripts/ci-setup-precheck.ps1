# Compile the real setup translation units with the Windows SDK before Boost linking.
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'CI only'}
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.ATLMFC -property installationPath
if(!$vs){throw 'MSVC/ATL not found'}
$batch=Join-Path $env:RUNNER_TEMP 'cree-setup-precheck.cmd'
@"
@echo off
call "$vs\VC\Auxiliary\Build\vcvars32.bat" || exit /b 1
cl /nologo /Zs /EHsc /std:c++17 /utf-8 /DWIN32 /D_WINDOWS /DSTRICT /DUNICODE /D_UNICODE /I"$env:GITHUB_WORKSPACE\cree\include" "$env:GITHUB_WORKSPACE\tests\input_policy_regression.cpp" || exit /b 1
cl /nologo /Zs /EHsc /std:c++17 /utf-8 /DWIN32 /D_WINDOWS /DSTRICT /DNDEBUG /DUNICODE /D_UNICODE /I"$env:GITHUB_WORKSPACE\cree\include" /I"$env:BOOST_ROOT" "$env:GITHUB_WORKSPACE\cree\CreeSetup\imesetup.cpp" "$env:GITHUB_WORKSPACE\cree\CreeSetup\CreeSetup.cpp" || exit /b 1
cl /nologo /Zs /EHsc /std:c++17 /utf-8 /DWIN32 /D_WINDOWS /DSTRICT /DNDEBUG /DUNICODE /D_UNICODE /D_USRDLL /DCREETSF_EXPORTS /I"$env:GITHUB_WORKSPACE\cree\include" /I"$env:BOOST_ROOT" "$env:GITHUB_WORKSPACE\cree\CreeIPC\PipeChannel.cpp" "$env:GITHUB_WORKSPACE\cree\CreeIPC\CreeClientImpl.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\KeyEventSink.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\CreeTSF.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\CandidateList.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\EditSession.cpp" || exit /b 1
cl /nologo /Zs /EHsc /std:c++17 /utf-8 /DWIN32 /D_WINDOWS /DSTRICT /DNDEBUG /DUNICODE /D_UNICODE /I"$env:GITHUB_WORKSPACE\cree\include" /I"$env:BOOST_ROOT" "$env:GITHUB_WORKSPACE\cree\CreeIPCServer\CreeServerImpl.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\Compartment.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\LanguageBar.cpp" "$env:GITHUB_WORKSPACE\cree\CreeTSF\Composition.cpp" || exit /b 1
cl /nologo /utf-8 /EHsc /std:c++17 /MT /I"$env:GITHUB_WORKSPACE\cree\CreeSetup" "$env:GITHUB_WORKSPACE\tests\dll_comparison.cpp" /Fe:"$env:RUNNER_TEMP\dll_comparison.exe" /Fo"$env:RUNNER_TEMP\dll_comparison.obj" || exit /b 1
"$env:RUNNER_TEMP\dll_comparison.exe" || exit /b 1
exit /b 0
"@ | Set-Content -LiteralPath $batch -Encoding ascii
& cmd.exe /d /c $batch
if($LASTEXITCODE -ne 0){throw 'MSVC setup source precheck failed'}
