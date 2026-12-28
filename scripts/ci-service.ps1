# Windows PowerShell 5.1 can add a trailing space to Start-Process arguments.
# Legacy servers compare their raw WinMain command line byte for byte.
function Start-CreeFixtureCommand {
    param([Parameter(Mandatory=$true)][string]$File,
          [Parameter(Mandatory=$true)][ValidateSet('/ready','/ensure','/quit')][string]$Mode)
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$File
    $info.WorkingDirectory=[IO.Path]::GetDirectoryName($File)
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
    $info.Arguments=$Mode
    [Diagnostics.Process]::Start($info)
}
