$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new($false)
$tip='0804:{E2390AC5-899F-4F8C-9D15-B3F780B6A127}{A9F405E1-6325-4B2D-87AF-BA2981D4E730}'
$key='HKCU:\Software\CreeIME\SystemInput'
function CurrentTip { $value=Get-WinDefaultInputMethodOverride; if($value -is [string]){return $value}; return [string]$value.InputMethodTip }
function RestoreTip {
    $current=CurrentTip
    $old=Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
    if($current -ieq $tip){
        $previous=[string]$old.PreviousOverride
        if($previous -ieq $tip){$previous=''}
        $available=@((Get-WinUserLanguageList)|ForEach-Object {$_.InputMethodTips})
        if($previous -and $available -contains $previous){
            Set-WinDefaultInputMethodOverride -InputTip $previous
            if((CurrentTip) -ine $previous){throw 'Previous default input method was not restored.'}
        }else{
            Set-WinDefaultInputMethodOverride
            if((CurrentTip) -eq $tip){throw 'Default input method override was not cleared.'}
        }
    }
    if($old -and $old.PSObject.Properties['PreviousOverride']){
        Remove-ItemProperty -LiteralPath $key -Name PreviousOverride
    }
}
switch($env:CREE_SYSTEM_INPUT_ACTION){
    'enable' {
        $current=CurrentTip
        if($current -ine $tip){
            New-Item -Path $key -Force|Out-Null
            New-ItemProperty -LiteralPath $key -Name PreviousOverride -Value $current -PropertyType String -Force|Out-Null
            Set-WinDefaultInputMethodOverride -InputTip $tip
        }
        if((CurrentTip) -ine $tip){throw 'Cree IME is not the current default override. Check Windows language settings.'}
    }
    'restore' { RestoreTip }
    'uninstall' {
        $old=Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if($old -and $old.PSObject.Properties['PreviousOverride']){RestoreTip}
    }
    'startup_on' {
        New-Item -Path $key -Force|Out-Null
        New-ItemProperty -LiteralPath $key -Name AutoStart -Value 1 -PropertyType DWord -Force|Out-Null
    }
    'startup_off' {
        New-Item -Path $key -Force|Out-Null
        New-ItemProperty -LiteralPath $key -Name AutoStart -Value 0 -PropertyType DWord -Force|Out-Null
    }
    'read' {}
    default { throw 'Unknown system input action.' }
}
$current=CurrentTip
$p=Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
@{default_override=$current;is_default=($current -ieq $tip);autostart=($null -eq $p.AutoStart -or $p.AutoStart -ne 0)}|ConvertTo-Json -Compress
