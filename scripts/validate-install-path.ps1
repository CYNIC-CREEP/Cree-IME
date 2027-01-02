# The installer extracts this guard into its private plugin directory.
param([Parameter(Mandatory=$true)][string]$Target,
      [Parameter(Mandatory=$true)][ValidateSet('Fresh','Installed','Clean','Retire')][string]$Mode,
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
    $inventory=[Collections.Generic.List[string]]::new()
    $folders=[Collections.Generic.List[string]]::new()
    $seen=0
    while($pending.Count){
        $current=$pending.Pop()
        foreach($item in Get-ChildItem -LiteralPath $current -Force){
            $seen++
            if($seen -gt 50000){throw 'Program tree exceeds validation limit'}
            Assert-SafeItem $item.FullName $false ([bool]$item.PSIsContainer)
            if($item.PSIsContainer){$pending.Push($item.FullName);$folders.Add($item.FullName)}
            else{$inventory.Add($item.FullName)}
        }
    }
    foreach($name in @('CreeIMESetup.exe','CreeIMEServer.exe','uninstall.exe')){
        if(!(Test-Path -LiteralPath (Join-Path $full $name) -PathType Leaf)){throw "Missing program identity file: $name"}
    }
    if($Mode -eq 'Retire'){
        # Exact prior releases: 51348957189, 51498261021, 51881045824, 51895733669, 52036372936, 52099315111, 52345253233, 52359545485, 52424273368, 52435630279, 52444064369, 52450412028, 52468959798.
        # Never enumerate siblings. A custom build, extra file, or failed check
        # keeps the complete previous program directory for manual recovery.
        if([IO.Path]::GetFileName($full) -notmatch '^ns[a-z0-9]+\.tmp\.cree-previous$'){throw 'Not an upgrade staging directory'}
        $active=[Microsoft.Win32.Registry]::GetValue('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME','InstallLocation','')
        if(!$active -or [IO.Path]::GetDirectoryName($active) -ne $parent -or $active -eq $full){throw 'Unrelated staging parent'}
        if(!(Test-Path -LiteralPath (Join-Path $active 'creex64.dll') -PathType Leaf)){throw 'Missing new program'}
        $expected=@{
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='72bf55fa25596115e3d3b900a06284faee3c9631534768fcbdfa4e1c87f6c6ac'
            'CreeIMEServer.exe'='9dd4d8e719b6404b2ebc6c0338761f860b40d02ad47c8a55354096ac9a7278d8'
            'CreeIMESettings.exe'='2e514c799844c037035e9e4c0b1959ac574fc2d1e1d2d9ba80065ddc7058317c'
            'CreeIMESetup.exe'='ff3500c5e4c91ebc102b87dd90499dc86dd1454a16b4dcb902f341d13c89fb26'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='b8aa88d9c7231e9e56efdc9df61088106e97438a50bbb57b4bdc87128f810f11'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'weasel.dll'='b021b8552ded1bd1fa22abadbb9a03455b8e7815b1543924ca2e6a5639fd8432'
            'weasel.ime'='86e8014a8965b092ea75ff83708a34c0cb7f89ce453624290fd01eb9390ce90d'
            'weaselx64.dll'='74767be0a448493c155ed3cfa67b811535eae13e3fc4f4679db4206991535c7d'
            'weaselx64.ime'='87d22b4802aa59235d5cb99c9b75acebdbe83824f8af429bfced6df73bcb7507'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='4b9a7b87b28225852592adb7991219485be4f6ace366ae896ccbd0bf1385a98e'
        }
        $v037=@{
            'cree.dll'='a0121726e54baf922e195864658f72754360224246255f832e985f25bcb0c6dd'
            'cree.ime'='4c8e8aae59e71e582b150d17ee4ef67920acb61ab3eb635629ef0f76e31784c8'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='e60854e78be6899fba4ffaf3b15cd22a2cbe18885705d326e7f9f36b37fe889b'
            'CreeIMEServer.exe'='61dcea90d27065efa8305eb4b4e1c429f38221989e48f954f09781706750092a'
            'CreeIMESettings.exe'='d571d6ff63dd69d7f6f43f33b47085a8d87d26b10fd51705ff44a886ead3228e'
            'CreeIMESetup.exe'='90b8cfbd5bb4882385474c6fe07e044de8483700422766c53f0bedc45e57e272'
            'creex64.dll'='e2afc1462927c40a7899b9766396f16e0fb8b5ba766541a6039d00f4b06745c7'
            'creex64.ime'='efd5407cb248bc8129c9b5060da91ffdb7477c5aa277ef77394f059a7ae88438'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='f0fd9dcc4d953aab5e42141588bed477cd5fdcc83d07c1e02a953117bbfe6fee'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='ebf4a020fbec5d83f5ddadad133629fa38634dd670efe500938a2b65147b76ff'
        }
        $v038=@{
            'cree.dll'='684244bda606fce69f78d3744dabdaa9f76944b2efab9f415ab49f4f02b03fa8'
            'cree.ime'='06bcc3b8cada1a8c23a5962448c7182604bdfdbe1e9a2723e4a3231a867fb4f8'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='d755bd1e86f4b99284e6ddd0d18a5daeb2169edc27671ca2ffeb93106d454b5d'
            'CreeIMEServer.exe'='b542b8f10da9c029c5efbedc63baef39062beb7c606128373a37b13cb7170792'
            'CreeIMESettings.exe'='eab0233513bc7f57ab47e47d8d9c4223b79b92b2576826fa8696f529432d3eca'
            'CreeIMESetup.exe'='6f6c83359176196cecf26fb3793a5b7e4bfc5ddf170224a28e041a021fc83dd9'
            'creex64.dll'='7e940582a08d1f58f68b2b814162d31942c6789cc35b31436b4556d778f791f1'
            'creex64.ime'='58cbc0b8ec12b488679c27491414a6b6ec9a8e53ea3b834196b20330833698a0'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='e6c0813721ff500e35db008106b6ea285973a304ca9b94fb96dd65256b6ef631'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='1a8881a589b9a38f005a5bcbbe8f73600b28a797381383c69773715c08430c8f'
        }
        $v039=@{
            'cree.dll'='26626b791c4f9ec09af5d3794acebc4edce5d479f2655ada5a32d77aa2583b77'
            'cree.ime'='afd4c35ab547b706c77f8fa95d2261005a5df60e20b8cc89de11d32d5a7939e7'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='f7e4a5c313bbb41666b7f1926e4063a7696cad1b5209a598731c13eab2bb1cf7'
            'CreeIMEServer.exe'='feac65874e39a9c632065bccb7899c4d09966f75a5c10d675aa2f4937ac57480'
            'CreeIMESettings.exe'='0548b3b8abd2fa75191fc43e38985864137e0018f64ff0fe3ee9f0a0599a59f5'
            'CreeIMESetup.exe'='da702e247e1aa0209bb77f68d9990a245e17444770e0f2567fb876004b4d5c90'
            'creex64.dll'='f6069ab77f5f7ed357194638cd0370165ecb5b5263bd0bfbdced78a36a8e7718'
            'creex64.ime'='0f1dba90cb1322a9527d2fe400182e4b2c3fb358af302562861a5e20c8cfc983'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='89ce8b083d5310b99030be8767a99336899ad79971850cc6be21bd25b451bd60'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='34c7b28e98c062dacc6c4643e8324b58edf5c43d0e46518ba5f215cd2e566b5c'
        }
        $v040=@{
            'cree.dll'='2cbf5b52abe2e9a4e555b5e67351ff5dc5b1f37dcb85d6ae73f569b4d437f089'
            'cree.ime'='714df64041e0a1513979f4f2bd07d105848bc87465ff2f165b3a5a410cb3882c'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='cbeaacc7dc7ffed7b38a1be6d832f950f29982c262b21fa56bc8624f036f5c06'
            'CreeIMEServer.exe'='7dbb98d5b26d96eb15cc71f549da3bf3a43456debd959d8756c10921512d14d1'
            'CreeIMESettings.exe'='38a7f9cb1ad4a229fa00c8a4386af44b01346836923d24539ee5eda9f486d15b'
            'CreeIMESetup.exe'='4507de69d219a1e69d12e6b59b94f4da2ff9302c7558c281ec362f69595213e5'
            'creex64.dll'='82b28a0ffc54e8192ab30539f7522a89466b72c6dbf52cc997aa77e06170b7a2'
            'creex64.ime'='a52b3158402aaf28ddd0e954aae18f3777c52ee8812090c40251d8b96bdf2817'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='4150d26d2b246ab8e1685a35e6ad45299ef995cccfd33f94150c0bacc1bb531a'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='6d32963dff1ec2f8df453bf97bc75ed0d266cc7b9cfa12ca9128cc0bd9ad57ba'
        }
        $v041=@{
            'cree.dll'='a27878ec978e76b22aa9e69886adca32d7d5747a9318c890ecbf97c82d621657'
            'cree.ime'='291c0300f29032847d736a29a408ddff2e39499fe8108df15163d094d134b31c'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='4aeea880d9d3d30172aa6003c6a8dc7974cfd1c74164ea5eba6c5c1448dbe03c'
            'CreeIMEServer.exe'='97f12e3df6a5aed3c458540096b50a54ac312f60ecbaa169fa63aae08a9f6bfe'
            'CreeIMESettings.exe'='561e3cbf59fb70d9c7f65d0019a7f72881c790f1671833e583c27b18b7ab29f2'
            'CreeIMESetup.exe'='63084bbd66ee730dd11256de0f08e22e8f12dc9da3a79a28c063ad7f8363ffab'
            'creex64.dll'='eeeeb0b47ce142399988b8f092a54be19cd13c05709ef38766adb396085e4543'
            'creex64.ime'='ed671553a96111270d9f6cab1c9624650783ac9a115519077e5c97dd48066e52'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='8b0d0c2f3de8b55a106be405014336e577bc81db8954690bb9a8c5e7970a76ea'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='6048f7d94c52d9a3f73c5a8e0a4fdf18f2655df5b1561b38df74e936b4fe5683'
        }
        $v042=@{
            'cree.dll'='37ed72fd4f897941ae80200754abe7628f1d1420c5cf6fc338169d842974baa0'
            'cree.ime'='4252fbc0e1a21a2c30212b296a63167c86b60be6a1f18117b0bd3c1e8ff6af95'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='add110f4f07cba4a6d0416689664e1b718d67cdb8936817c5dc7b9490a03653d'
            'CreeIMEServer.exe'='e61ba10c310cc00631115c7b2b7e6b396a936058d7854376fd22b51ba5c553d9'
            'CreeIMESettings.exe'='dd1e0d7ae1fc5accd9e4f34f0795dd4e35f05fa7112921c4218afa583d29e62e'
            'CreeIMESetup.exe'='dc885c8ca9fd5f0fde20c455185683358b98a7efa98ee78c4e53b6cbe800607b'
            'creex64.dll'='b1055bc74fcdd766418e2eb82bd7dd79f84fc7409d73a37a587ca617ffd2d246'
            'creex64.ime'='22fdf65233f1b348a595a3ec2a0cf84febb0a5df18a7f9bdc7533f16ac6533c2'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='5dd98b3483149f0cd5d75297d57016e635d086c5ee788762caeda4f3b3037716'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='bff271a414e3c0fb99112e05f3d584b2d0fad2aee37b0355d1bbdd4d0fe8a424'
        }
        $v043=@{
            'cree.dll'='0e9f727d3b904c2e8405f45a806bed3092eda1f0e4f114433b3692a44b1da7ca'
            'cree.ime'='d77392791259d108259adcfc34e6d6066323c3a7add7fb85a4796289a13e3919'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='2851f66a84ee8b153d287d2355b5e540e28e1a5a659e8f16f6701b6314b4a053'
            'CreeIMEServer.exe'='df0fcd2ab07db624b303aed62761295a66df8b70a0e574c9cfc0b570450b68c5'
            'CreeIMESettings.exe'='f01bd41e44a2054d5f58effd379dfbfa6cc2169271f7c90cb11d7bba597a8913'
            'CreeIMESetup.exe'='1297629f4d166c287676f311d44b369c231a978cca1b46c182628166f37365d9'
            'creex64.dll'='467313320a64a20ed18528ef6249390c980acdd916290dd6837f735ebaa9c9c9'
            'creex64.ime'='34e818a1eaab6df53508d20b5e4ebebc6d39f220e133935188726fcbdea335c9'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='687d31647c1bb3807404227ddd43e8febeef51f1088fb1b7223410b588652972'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='7b9287908eff3cac6114cc23a46e05eaea11eb007823b02bc099495e9145b648'
        }
        $v044=@{
            'cree.dll'='9d4f88d9a125337de68eac3ed459997d4ff0f9e9946553c4a821795468e58c30'
            'cree.ime'='6155faecd7ea944ae2b38bb25ec233ce0646c9241d0c984f09b5990d899690fd'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='dd7784bfe63269ac34bc363798d155bf9b856790135f77ba4e8ad939837f35a2'
            'CreeIMEServer.exe'='a9ab9561333ddefe6fb4bc250df911aee1165e07b996cd96871353889d60b041'
            'CreeIMESettings.exe'='053ad19199ba9ed806cbd3ea5628960c8c81e3724646252830fc439b2d52c9de'
            'CreeIMESetup.exe'='0153961f07a7430023086fab2955c273b8a3be19f418cc9dbf8e03013c3c1c50'
            'creex64.dll'='51453a4a81974420bf00625ef199e0adced2b4a3c5ae8f5ae229390581874228'
            'creex64.ime'='8930bca515b44ba9fa44ea8cdfe7514c0b9f903060008434e77fda9d7dcff661'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='77dc62f3d741031393a8f33e5d5c680402b77b99843ffbd24c0d4f262c6e7b7c'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='9ec49db00a7c30f5c43cc3b01dec9bc8ad210558526b6e748506940fb51716d4'
        }
        $v0440=@{
            'cree.dll'='210c5c74f39c6f01bdfb9016a93c84d5cf64e28de4494a57be197886f757f8fa'
            'cree.ime'='0876c0cd78df4dd7bca9ff9fe901a2f0d12ab90960fe5ef13d928278b574e4a3'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='0f3466b1e670a3d7acec06c0c53a0a6e877d8bb12ff9f1567a89ca0137d2452d'
            'CreeIMEServer.exe'='28ff6e77025ab794bc56776b6e039ef01f0ec398bfea672475f29118a2482b45'
            'CreeIMESettings.exe'='52df5fae6fe0fd417a922ac8d811fd3ad4405633cc83039a202eaa1f8d8539b2'
            'CreeIMESetup.exe'='8011b90f7355d1932831a43a85e05281399d45943adf366c57e4343d9208e374'
            'creex64.dll'='7fcf7066533ff4e552ad6fc2679e36a9323c8c9ee6b6990229635f7fb33d2b02'
            'creex64.ime'='4ec442728b58f6e3bdb7bffb8c2419b1e9654a275a95bff55b2b64ba496f9291'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='0c4aedd9a31c763dc60f1b5eb23f9d3dffee5feeee9115a5ab927d7bdf36fe3b'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='03416aeadad7ea012c0a9814fff47b2343f9ad7ae9f6e8b233851b372e0ccb51'
        }
        $v0441b1=@{
            'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
            'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='9fc3f54586542c8d42e0f35b76fb261de0c87e4ef6ae194dd7c7906beff4a285'
            'CreeIMEServer.exe'='70cb726660f726199a37e5159d364523195005c1d7ba8c723a8a2692bf2012d9'
            'CreeIMESettings.exe'='286c87131c99fffc53a385a4e18eb649061020d2cadb801c02e0f3a6f748cd9c'
            'CreeIMESetup.exe'='e49293fb2c6a4e270710e2626b4012623ca38651a1dd0909f2d5d8d122e2bdb5'
            'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
            'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='5c4081f67500488bf72aa1584eded799ce0d11c9e1d56e5674e42933de1a2773'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='c53a25e234ae6e4d48218db6bb721283ef4e3b93f6d8a5a1e3c682787dad43cb'
        }
        $v0441b2=@{
            'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
            'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='7cdc85d6247f65f5f88f54b01a3a199d372f78bc016b76faef7d999276ad5580'
            'CreeIMEServer.exe'='03f10657b611fb78f59edf9291b410d38596686830552d63471395dfd291d3dc'
            'CreeIMESettings.exe'='f2b83b3dcf5fed1bd9b53d7f6c66015a0eb16ae3aedac8185b8008ffec8b9e64'
            'CreeIMESetup.exe'='a52f0fff57288df73c81f09172c1a57f79cc4d635891d88bd2118d65a684e760'
            'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
            'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='b92b8eb245915025f7fb53c5577c82cf462b35bd8c23deb5a929413683947ce5'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='40d56828ff53c8311f17af4fdc5200b7915952fb4d2dc2be64cf079e34251cb5'
        }
        $v0441=@{
            'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
            'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='24302afa0a81b19f8f2d486d1f81b9d2c55bb13a333def09cf941f36e212d3a5'
            'CreeIMEServer.exe'='d48723754d82592f9814d453873349e64cac9e07e32b3fe9839e15115e3239c9'
            'CreeIMESettings.exe'='255598295c6be64da3f62a127de00734bb385d9da68986067b8325b4825df506'
            'CreeIMESetup.exe'='d86f696868295efc49e79a252b50e3f4c82e0007eb64398bf30d3305f87478f9'
            'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
            'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='c7f39b8301ed62609f07244d6f7b08d5fe11636ecd28b192a07b262abbbceb62'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='a2bc3ad25f1ff0968976aba73410999a30dbd72550c9c2f4752d9bf14e108f52'
        }
        $v0442=@{
            'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
            'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='781c28fcc6ac7d5426af6b1d589abdd450115b305072841288823a037ea39299'
            'CreeIMEServer.exe'='650d9cfe8da9e02b22999d9e1505e1879193c2d7bb6e1f324179276482c3f5f8'
            'CreeIMESettings.exe'='05a1fb8e39b1b520f2cd26105939750b6fb6981c507ec33259646d6ba6f3c927'
            'CreeIMESetup.exe'='d1864a292e5304646ea0cbb1b8eabed07a193c96ed07431cac22c00afb20fb3c'
            'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
            'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='bae5ac9063d992a02ba8d614236bc8d35abd27b4c298443ebf40b0c2bba5e28a'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='e5759375844e3fce8878d1622ab7c87d533a90d41b31922b24000a0a531091f1'
        }
        $v0443=@{
            'cree.dll'='8cc419dd7fa30942cc040582560172333801795e48927342b5a23d193307372e'
            'cree.ime'='382f8906bfbc670409d84e383f6b23c4b9259b9199824ce372a500ffcc9d27a5'
            'CreeBrand-v005.ico'='a6b81dee7bf905fa56e4b8958ae679e9a88eae8c9f962c06bfb163f46a95d018'
            'CreeIMEDeployer.exe'='f2c4ffb6ada3e41af71fe19e94a040c7a4280bb6ba9f7beecb679eb4b4c3c3f2'
            'CreeIMEServer.exe'='d74a060b5c68048ea2a0c8975e92230da36c7ba6d3f5c9a9ebca6699b45329f9'
            'CreeIMESettings.exe'='40f671d43512b3dfcf086cc9a037b5872553d585bfa2481c2d1a6e0ccab325a8'
            'CreeIMESetup.exe'='6a5de6fe62c1c86d29fb9638432e60cad1dea8a2a786f2e7f8388b9a42131f45'
            'creex64.dll'='9b6497c8bbc1e5986f3ff200054cd94a60665372123afbacc4782de0a1dcd7ed'
            'creex64.ime'='86020d02d3118d7686b2d198df99937207e4c1239a2e3411874729f536d880e7'
            'LICENSE-librime.txt'='44c39955377bb15d825f8142de500ed832309178ce34624c5d1a1f00761bb1ee'
            'LICENSE.txt'='0b383d5a63da644f628d99c33976ea6487ed89aaa59f0b3257992deac1171e6b'
            'README.txt'='9f7eece8c6afa2e0b7ee01684a2c417085a843460c9d04aaeec9f50d47b8fd14'
            'rime.dll'='61f5793a3dffd532b06cd9aef4db0314c4abcbf75d007e4b4da813bd910c7e62'
            'start_service.bat'='9346d5ef6f3d8ef69995924397b63dc46ff068b357069249cbe632407d4f7736'
            'stop_service.bat'='3643790de46ec28ed17d3683b8b7e9a82f8ab6521f43907a467e83a903e755e8'
            'WinSparkle.dll'='f3c86101e041db5476c4d491ab1175bfac22a26ce41046551b283ad74df27718'
            'data\cree-manifest.json'='198470d024147f2830d905e7ad7f7fc5b75167b3be757c8edc13cbcaa5fe87d1'
        }
        $data=Join-Path $full 'data'
        $manifest=Join-Path $data 'cree-manifest.json'
        $sha=[Security.Cryptography.SHA256]::Create()
        function Get-ReleaseHash([string]$path){
            $stream=[IO.File]::OpenRead($path)
            try{return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','')}
            finally{$stream.Dispose()}
        }
        $release='V0.36'
        $manifestDigest=Get-ReleaseHash $manifest
        if($manifestDigest -eq $v037['data\cree-manifest.json']){$expected=$v037;$release='V0.37'}
        if($manifestDigest -eq $v038['data\cree-manifest.json']){$expected=$v038;$release='V0.38'}
        if($manifestDigest -eq $v039['data\cree-manifest.json']){$expected=$v039;$release='V0.39'}
        if($manifestDigest -eq $v040['data\cree-manifest.json']){$expected=$v040;$release='V0.40'}
        if($manifestDigest -eq $v041['data\cree-manifest.json']){$expected=$v041;$release='V0.41'}
        if($manifestDigest -eq $v042['data\cree-manifest.json']){$expected=$v042;$release='V0.42'}
        if($manifestDigest -eq $v043['data\cree-manifest.json']){$expected=$v043;$release='V0.43'}
        if($manifestDigest -eq $v044['data\cree-manifest.json']){$expected=$v044;$release='V0.44'}
        if($manifestDigest -eq $v0440['data\cree-manifest.json']){$expected=$v0440;$release='V0.44.0'}
        if($manifestDigest -eq $v0441b1['data\cree-manifest.json']){$expected=$v0441b1;$release='V0.44.1 Beta 1'}
        if($manifestDigest -eq $v0441b2['data\cree-manifest.json']){$expected=$v0441b2;$release='V0.44.1 Beta 2'}
        if($manifestDigest -eq $v0441['data\cree-manifest.json']){$expected=$v0441;$release='V0.44.1'}
        if($manifestDigest -eq $v0442['data\cree-manifest.json']){$expected=$v0442;$release='V0.44.2'}
        if($manifestDigest -eq $v0443['data\cree-manifest.json']){$expected=$v0443;$release='V0.44.3'}
        if($manifestDigest -ne $expected['data\cree-manifest.json']){throw 'Changed release manifest'}
        $m=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8|ConvertFrom-Json
        if($m.product -ne $release){throw 'Unverified previous build'}
        foreach($entry in $m.files.PSObject.Properties){$expected['data\'+$entry.Name.Replace('/','\')]=$entry.Value}
        # Before swapping directories, NSIS copies this exact file into the
        # old tree to allow a retry. A changed baseline must still be preserved.
        $baseline='cree-upgrade-baseline\custom_phrase.dict.yaml'
        $expected[$baseline]=$expected['data\custom_phrase.dict.yaml']
        if(!$expected[$baseline]){throw 'Missing original phrase hash'}
        if($inventory.Count -ne ($expected.Count+2)){throw 'Nonstandard previous program files'}
        foreach($file in $inventory){
            $rel=$file.Substring($full.Length+1)
            if($rel -in @('uninstall.exe','cree-install-stage.log')){continue}
            if(!$expected.ContainsKey($rel) -or (Get-ReleaseHash $file) -ne $expected[$rel]){throw 'Unrecognized or modified file'}
        }
        $sha.Dispose()
        foreach($dir in $folders){
            if($dir -eq (Join-Path $full 'cree-upgrade-baseline')){continue}
            if(!$dir.StartsWith($data+'\',[StringComparison]::OrdinalIgnoreCase) -and $dir -ne $data){throw 'Additional previous directory'}
            if(!($inventory | Where-Object {$_.StartsWith($dir+'\',[StringComparison]::OrdinalIgnoreCase)} | Select-Object -First 1)){throw 'Additional empty directory'}
        }
        # All preconditions, including the access checks above, have passed.
        # No recursive removal. Unexpected late arrivals remain in place.
        foreach($file in $inventory){[IO.File]::Delete($file)}
        foreach($dir in ($folders|Sort-Object Length -Descending)){[IO.Directory]::Delete($dir,$false)}
        [IO.Directory]::Delete($full,$false)
        Write-Success
        exit 0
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
