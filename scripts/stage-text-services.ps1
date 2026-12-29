# Only package an already tested client when its source trees still match.
# The installer, server and UI are always built from the current commit.
param([Parameter(Mandatory=$true)][string]$Package,
      [Parameter(Mandatory=$true)][string]$Destination,
      [Parameter(Mandatory=$true)][string]$Scratch)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$previous=Join-Path $Package 'Cree-IME-V0.44.1-Beta.1-Setup.exe'
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $previous).Hash -ne '269E98AAB4E6BCF233AA8B19BD0E1ABD9485B3805A5794D50BDF0306D6D7E8B9'){
    throw 'Unexpected V0.44.1 Beta 1 archive'
}
# CYNIC-CREEP/Cree-IME run 52444064369, 5f6e859. A client change requires
# a new client build and a fresh upgrade/compatibility verification.
$trees=@{
    'CreeTSF'='95ab3e6ab33c4ba5a8000bbfddb8c05cd4aeb66b'
    'CreeIME'='12e882b00a904498d01d660f0f9abee496821530'
    'CreeIPC'='67824e44a144d3ed60432385cb1693174e3315ad'
    'CreeUI'='6460028d107a5313f7ff1aaa2905e5d7ee79012d'
    'include'='21d765def5efc1f6ef0a1108f72706081f5beb76'
    'cree.props.template'='b4c9fffef6ca85ad27209adb3c390645803b1907'
}
foreach($key in $trees.Keys){
    $tree=git -C $root rev-parse "HEAD:cree/$key"
    if($LASTEXITCODE -or $tree -ne $trees[$key]){throw "Source drift: $key"}
}
$files=@{
    'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
    'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
    'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
    'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
}
$expanded=Join-Path $Scratch ('client-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $expanded | Out-Null
& (Join-Path $root 'cree/output/7z.exe') x $previous "-o$expanded" -aos | Out-Null
if($LASTEXITCODE){throw 'Pinned installer extraction failed'}
$src=Join-Path $expanded '$_11_'
function Assert-ClientHashes([string]$folder){
    foreach($file in $files.Keys){
        if((Get-FileHash -LiteralPath (Join-Path $folder $file) -Algorithm SHA256).Hash -ne $files[$file]){
            throw "Client SHA256 mismatch: $file"
        }
    }
}
Assert-ClientHashes $src
foreach($file in $files.Keys){
    Copy-Item -LiteralPath (Join-Path $src $file) -Destination (Join-Path $Destination $file) -Force
}
Assert-ClientHashes $Destination
Write-Host 'PASS: verified source and SHA256 of the four unchanged V0.44.1 Beta 1 client components'
