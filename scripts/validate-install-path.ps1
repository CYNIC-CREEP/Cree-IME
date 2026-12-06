# The installer extracts this guard into its private plugin directory.
param([Parameter(Mandatory=$true)][string]$Target,
      [Parameter(Mandatory=$true)][ValidateSet('Fresh','Installed','Clean')][string]$Mode,
      [string]$Report)
$ErrorActionPreference='Stop'
# Report is only supplied by NSIS in its private plugin directory.
function Write-Result([string]$message){
    if($Report){[IO.File]::WriteAllText($Report,$message,[Text.Encoding]::ASCII)}
}
# NSIS is an x86 executable. It invokes the native x64 Windows PowerShell
# through Sysnative. Do not inherit PS7 or user-controlled module search paths.
try {
    if($PSVersionTable.PSEdition -ne 'Desktop'){throw 'Windows PowerShell Desktop required'}
    if(![Environment]::Is64BitProcess -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1){throw '64-bit Windows PowerShell 5.1 required'}
    $env:PSModulePath=[IO.Path]::Combine($PSHOME,'Modules')
    $PSModuleAutoLoadingPreference='None'
    foreach($name in @('Microsoft.PowerShell.Management','Microsoft.PowerShell.Utility')){
        $module=[IO.Path]::Combine($env:PSModulePath,$name,$name+'.psd1')
        Import-Module -Name $module -ErrorAction Stop
    }
}catch{
    $message='Validator environment failure: '+$_.Exception.Message
    try{Write-Result $message}catch{}
    [Console]::Error.WriteLine($message)
    exit 2
}
function Write-Success { Write-Result ('OK: '+$Mode+'; host=x64; PS=5.1') }
try {
    if($Target.Length -gt 180 -or $Target -notmatch '^[A-Za-z]:\\[^\\].+' -or
       $Target.Substring(2) -match '[:*?"<>|\x00-\x1f]' -or $Target.EndsWith('\')){throw 'Invalid local program path'}
    $full=[IO.Path]::GetFullPath($Target)
    if(!$full.Equals($Target,[StringComparison]::OrdinalIgnoreCase)){throw 'Noncanonical path'}
    $volume=[IO.Path]::GetPathRoot($full)
    $drive=[IO.DriveInfo]::new($volume)
    if(!$drive.IsReady -or $drive.DriveType -ne [IO.DriveType]::Fixed -or $drive.DriveFormat -ne 'NTFS'){throw 'A fixed NTFS drive is required'}
    $parts=$full.Substring($volume.Length).Split('\')
    if($parts.Count -lt 2){throw 'Choose a dedicated subdirectory in an existing protected program folder'}
    foreach($part in $parts){
        if(!$part -or $part -match '[. ]$' -or $part -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)' -or $part.Contains('~')){throw 'Unsafe path component'}
    }
    foreach($f in @($env:WINDIR,$env:USERPROFILE,$env:PUBLIC,$env:APPDATA,$env:LOCALAPPDATA,$env:ProgramData)){
        if($f -and ($full.Equals($f,[StringComparison]::OrdinalIgnoreCase) -or
            $full.StartsWith($f.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase))){throw 'System or user-data directory is not allowed'}
    }
    foreach($f in @($env:ProgramFiles,$env:ProgramW6432,[Environment]::GetEnvironmentVariable('ProgramFiles(x86)'))){
        if($f -and $full.Equals($f,[StringComparison]::OrdinalIgnoreCase)){throw 'Cannot install over Program Files itself'}
    }
    $trusted=@('S-1-5-18','S-1-5-32-544','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    function Assert-SafeItem([string]$path,[bool]$root=$false,[bool]$directory=$true){
        $item=Get-Item -LiteralPath $path -Force
        if($item.PSIsContainer -ne $directory -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Unsafe filesystem object: $path"}
        # Framework ACL APIs do not require the PowerShell Security module.
        $sections=[Security.AccessControl.AccessControlSections]::Access -bor [Security.AccessControl.AccessControlSections]::Owner
        if($directory){$acl=[IO.Directory]::GetAccessControl($path,$sections)}
        else{$acl=[IO.File]::GetAccessControl($path,$sections)}
        if(!$acl){throw "Cannot read filesystem permissions: $path"}
        if($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin $trusted){throw "Untrusted owner: $path"}
        $danger=[int64][Security.AccessControl.FileSystemRights]::Write -bor
                [int64][Security.AccessControl.FileSystemRights]::Delete -bor
                [int64][Security.AccessControl.FileSystemRights]::DeleteSubdirectoriesAndFiles -bor
                [int64][Security.AccessControl.FileSystemRights]::ChangePermissions -bor
                [int64][Security.AccessControl.FileSystemRights]::TakeOwnership -bor 0x50000000
        # A drive root may allow creation of unrelated children, but not their deletion or ACL changes.
        if($root){$danger=$danger -band (-bnot 0x00000006)}
        foreach($ace in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])){
            if($ace.AccessControlType -ne 'Allow' -or $ace.IdentityReference.Value -in $trusted -or
               ($ace.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly)){continue}
            if(([int64]$ace.FileSystemRights -band $danger) -ne 0){throw "Untrusted write permission: $path"}
        }
    }
    Assert-SafeItem $volume $true
    $parent=$volume
    for($i=0;$i -lt $parts.Count-1;$i++){
        $parent=Join-Path $parent $parts[$i]
        Assert-SafeItem $parent
    }
    if($Mode -eq 'Fresh'){
        if(Test-Path -LiteralPath $full){throw 'Choose a new, unused program directory'}
        Write-Success
        exit 0
    }
    Assert-SafeItem $full
    # Enumerate without following reparse points; validate files as well as directories.
    $pending=[Collections.Generic.Stack[string]]::new()
    $pending.Push($full)
    $seen=0
    while($pending.Count){
        $current=$pending.Pop()
        foreach($item in Get-ChildItem -LiteralPath $current -Force){
            $seen++
            if($seen -gt 50000){throw 'Program tree exceeds validation limit'}
            Assert-SafeItem $item.FullName $false ([bool]$item.PSIsContainer)
            if($item.PSIsContainer){$pending.Push($item.FullName)}
        }
    }
    foreach($name in @('CreeIMESetup.exe','CreeIMEServer.exe','uninstall.exe')){
        if(!(Test-Path -LiteralPath (Join-Path $full $name) -PathType Leaf)){throw "Missing program identity file: $name"}
    }
    if($Mode -ne 'Clean'){Write-Success;exit 0}
    # Only delete manifest-owned unchanged shared assets. Unknown/modified files stay.
    $data=Join-Path $full 'data'
    $manifest=Join-Path $data 'cree-manifest.json'
    $m=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8|ConvertFrom-Json
    if(!$m.files -or !$m.product){throw 'Missing owned-file manifest'}
    $dirs=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $files=[Collections.Generic.List[string]]::new()
    foreach($entry in $m.files.PSObject.Properties){
        $relative=$entry.Name
        if($relative -notmatch '^[^\\/]+(?:/[^\\/]+)*$' -or $relative -match '(^|/)\.\.?(/|$)' -or $relative -match '[:*?"<>|\x00-\x1f]' -or $entry.Value -notmatch '^[0-9a-f]{64}$'){throw 'Unsafe manifest entry'}
        $path=[IO.Path]::GetFullPath((Join-Path $data $relative.Replace('/','\')))
        if(!$path.StartsWith($data+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Manifest path escaped program data'}
        if(Test-Path -LiteralPath $path -PathType Leaf){
            if((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ieq $entry.Value){$files.Add($path)}
        }
        $dir=[IO.Path]::GetDirectoryName($path)
        while($dir.StartsWith($data+'\',[StringComparison]::OrdinalIgnoreCase)){[void]$dirs.Add($dir);$dir=[IO.Path]::GetDirectoryName($dir)}
    }
    foreach($path in $files){Remove-Item -LiteralPath $path -Force}
    Remove-Item -LiteralPath $manifest -Force
    foreach($dir in @($dirs|Sort-Object Length -Descending)+@($data)){
        if((Test-Path -LiteralPath $dir -PathType Container) -and !(Get-ChildItem -LiteralPath $dir -Force|Select-Object -First 1)){
            [IO.Directory]::Delete($dir,$false)
        }
    }
    Write-Success
    exit 0
}catch{
    $message=$_.Exception.Message
    Write-Output $message
    try{Write-Result $message}catch{exit 2}
    exit 1
}
