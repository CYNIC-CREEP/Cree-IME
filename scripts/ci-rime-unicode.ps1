param([switch]$VerifyBuilt)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows'){throw 'Disposable hosted runner only'}
$root=Split-Path -Parent $PSScriptRoot
$cree=Join-Path $root 'cree'
$diag=Join-Path $root 'ci-diagnostics'
New-Item -ItemType Directory -Force $diag|Out-Null
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(!$vs){throw 'MSVC not found'}
$manifest=Join-Path $cree 'resource/cree-utf8.manifest'
if($VerifyBuilt){
  foreach($item in @('output/CreeServer.exe','output/CreeDeployer.exe','output/Win32/CreeServer.exe','output/Win32/CreeDeployer.exe')){
    $exe=Join-Path $cree $item
    $out=Join-Path $diag (($item -replace '/','-')+'.manifest')
    $batch=Join-Path $env:RUNNER_TEMP 'cree-manifest-check.cmd'
    @"
@echo off
call "$vs\VC\Auxiliary\Build\vcvars64.bat" || exit /b 1
mt.exe -nologo -inputresource:"$exe";#1 -out:"$out" || exit /b 1
"@ | Set-Content -LiteralPath $batch -Encoding ascii
    & cmd.exe /d /c $batch
    if($LASTEXITCODE -ne 0){throw "Cannot extract manifest: $item"}
    [xml]$xml=Get-Content -LiteralPath $out -Raw
    $code=$xml.SelectNodes("//*[local-name()='activeCodePage' and namespace-uri()='http://schemas.microsoft.com/SMI/2019/WindowsSettings']")
    if($code.Count -ne 1 -or $code[0].InnerText -ne 'UTF-8'){throw "UTF-8 manifest missing: $item"}
    Write-Host "PASS embedded manifest: $item"
  }
  exit 0
}
# Compile outside the Unicode folder (avoid cmd.exe source encoding ambiguity).
# Run the actual official DLL with a private Unicode program/user/data tree.
foreach($arch in @('x64','x86')){
  $build=Join-Path $env:RUNNER_TEMP ("cree-rime-probe-"+$arch)
  New-Item -ItemType Directory -Force $build|Out-Null
  $batch=Join-Path $build 'compile.cmd'
  $exe=Join-Path $build 'probe.exe'
  $vc=if($arch -eq 'x64'){'vcvars64.bat'}else{'vcvars32.bat'}
  $lib=if($arch -eq 'x64'){'lib64'}else{'lib'}
  $bin=if($arch -eq 'x64'){'output'}else{'output/Win32'}
  @"
@echo off
call "$vs\VC\Auxiliary\Build\$vc" || exit /b 1
cl /nologo /EHsc /MT /std:c++17 /utf-8 /I"$cree\include" /Fo"$build\probe.obj" /Fe"$exe" "$root\tests\rime_unicode_probe.cpp" /link /LIBPATH:"$cree\$lib" rime.lib /MANIFEST:EMBED /MANIFESTINPUT:"$manifest" || exit /b 1
"@ | Set-Content -LiteralPath $batch -Encoding ascii
  & cmd.exe /d /c $batch
  if($LASTEXITCODE -ne 0){throw "Probe compile failed: $arch"}
  $fixture=Join-Path $build ('Cree '+[char]0x4E2D+[char]0x6587+' '+[char]0x6D4B+[char]0x8BD5)
  if(Test-Path -LiteralPath $fixture){throw 'Unexpected existing fixture'}
  New-Item -ItemType Directory -Path $fixture|Out-Null
  Copy-Item -LiteralPath $exe -Destination $fixture
  Copy-Item -LiteralPath (Join-Path $cree "$bin/rime.dll") -Destination $fixture
  Copy-Item -LiteralPath (Join-Path $cree 'output/cree-data') -Destination (Join-Path $fixture 'data') -Recurse
  try{
    & (Join-Path $fixture 'probe.exe') $fixture
    if($LASTEXITCODE -ne 0){throw "Real Unicode deployment failed: $arch ($LASTEXITCODE)"}
    New-Item -ItemType File -Path (Join-Path $fixture 'isolated-v442.flag') | Out-Null
    foreach($phase in '--exercise','--inspect'){
      & (Join-Path $fixture 'probe.exe') $fixture $phase
      if($LASTEXITCODE -ne 0){throw "Real learning test failed $arch $phase ($LASTEXITCODE)"}
    }
  }finally{
    $logs=Join-Path $fixture 'logs'
    if(Test-Path -LiteralPath $logs){
      $dest=Join-Path $diag ("unicode-"+$arch)
      Copy-Item -LiteralPath $logs -Destination $dest -Recurse
    }
  }
}
exit 0
