# GitHub-hosted Windows runner only. Never install or register input methods.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows') { throw 'Only for the Windows CI runner' }
$root = Split-Path -Parent $PSScriptRoot
$weasel = Join-Path $root 'weasel'
$diag = Join-Path $root 'ci-diagnostics'
New-Item -ItemType Directory -Force $diag | Out-Null
Start-Transcript -Path (Join-Path $diag 'prepare.log')
try {
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.ATLMFC -property installationPath
  if (!$vs) { throw 'MSVC x86/x64 and ATL/MFC unavailable' }
  Write-Host "Visual Studio: $vs"
  Get-Command msbuild.exe -ErrorAction Stop | Out-Host
  Get-Command 7z.exe -ErrorAction Stop | Out-Host
  Copy-Item (Join-Path $weasel 'env.vs2022.bat') (Join-Path $weasel 'env.bat')
  $downloads = Join-Path $env:RUNNER_TEMP 'cree-deps'
  New-Item -ItemType Directory -Force $downloads | Out-Null
  function Get-Archive([string]$Url,[string]$Name,[string]$Destination) {
    $file = Join-Path $downloads $Name
    Invoke-WebRequest -Uri $Url -OutFile $file
    $hash = Get-FileHash -LiteralPath $file -Algorithm SHA256
    "$($hash.Hash)  $Name" | Add-Content (Join-Path $diag 'download-sha256.txt')
    New-Item -ItemType Directory -Force $Destination | Out-Null
    & 7z.exe x $file "-o$Destination" -y
    if ($LASTEXITCODE -ne 0) { throw "Archive extraction failed: $Name" }
  }
  $boostParent = Split-Path -Parent $env:BOOST_ROOT
  Get-Archive 'https://archives.boost.io/release/1.84.0/source/boost_1_84_0.7z' 'boost_1_84_0.7z' $boostParent
  if (!(Test-Path (Join-Path $env:BOOST_ROOT 'boost/version.hpp'))) { throw 'Boost extraction failed' }
  $base = 'https://github.com/rime/librime/releases/download/1.13.1'
  foreach ($arch in @('x86','x64')) {
    $target = Join-Path $downloads $arch
    foreach ($prefix in @('rime','rime-deps')) {
      $name = "$prefix-1c23358-Windows-msvc-$arch.7z"
      Get-Archive "$base/$name" $name $target
    }
    $libDir = if ($arch -eq 'x86') { 'lib' } else { 'lib64' }
    $outDir = if ($arch -eq 'x86') { 'output/Win32' } else { 'output' }
    foreach ($f in @('dist/include/rime_api.h','dist/lib/rime.lib','dist/lib/rime.dll')) {
      if (!(Test-Path (Join-Path $target $f))) { throw "Missing SDK file: $arch/$f" }
    }
    Copy-Item "$target/dist/include/rime_*.h" "$weasel/include/"
    Copy-Item "$target/dist/lib/rime.lib" "$weasel/$libDir/"
    Copy-Item "$target/dist/lib/rime.dll" "$weasel/$outDir/"
    if (Test-Path "$target/dist/lib/rime.pdb") { Copy-Item "$target/dist/lib/rime.pdb" "$weasel/$outDir/" }
  }
  Write-Host 'SDK archives downloaded from fixed upstream release; hashes recorded, not independently authenticated. Plugin runtime compatibility remains untested.'
} finally { Stop-Transcript }
