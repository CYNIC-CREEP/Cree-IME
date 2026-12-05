param(
  [Parameter(Mandatory=$true)][string[]]$Paths,
  [switch]$RequireTrusted,
  [string]$Report
)
$ErrorActionPreference='Stop'
$rows=@(foreach($path in $Paths){
  $file=Get-Item -LiteralPath $path -ErrorAction Stop
  $sig=Get-AuthenticodeSignature -LiteralPath $file.FullName
  if($RequireTrusted -and ($sig.Status -ne 'Valid' -or !$sig.SignerCertificate -or !$sig.TimeStamperCertificate)){
    throw "Trusted timestamped Authenticode signature required: $path ($($sig.Status))"
  }
  if(!$RequireTrusted -and $sig.Status -notin @('NotSigned','Valid')){
    throw "Unexpected Authenticode state: $path ($($sig.Status))"
  }
  $publisher=$null
  if($sig.SignerCertificate){$publisher=$sig.SignerCertificate.Subject}
  [pscustomobject]@{file=$file.Name;status=[string]$sig.Status;publisher=$publisher;timestamped=[bool]$sig.TimeStamperCertificate;sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash}
})
$json=ConvertTo-Json -InputObject $rows -Depth 4
Write-Host $json
if($Report){$json|Set-Content -LiteralPath $Report -Encoding UTF8}
