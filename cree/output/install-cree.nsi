Unicode true
!include "CreeWizard.nsh"
!include "WinMessages.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
!include "StrFunc.nsh"
${UnStrStr}
${StrStr}
Name "Cree IME V0.44.4"
OutFile "archives\Cree-IME-V0.44.4-Setup.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "0.44.4.0"
VIAddVersionKey "ProductVersion" "0.44.4.0"
VIAddVersionKey "ProductName" "Cree IME"
VIAddVersionKey "LegalCopyright" "Cree IME contributors, GPL-3.0"
VIAddVersionKey "FileVersion" "0.44.4.0"
VIAddVersionKey "FileDescription" "Cree IME V0.44.4 installer"
Icon "cree-installer.ico"
UninstallIcon "cree-installer.ico"
LoadLanguageFile "${NSISDIR}\Contrib\Language files\SimpChinese.nlf"
ReserveFile /plugin CreeWizard.dll
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
Var UpgradeFrom
Var UpgradeGuard
Var SaveDraftHandle
Var InPlace
Var BackupRoot
Var InstallStage
Var ChildResult
Var StageDir
Var PreviousDir
Var LogDir
Var FinishMessage
Var InstallParent
Var PathMode
ManifestDPIAware true
ShowInstDetails nevershow
ShowUninstDetails nevershow

Function RecordInstallStage
  ; Only write after extraction creates the fixed application directory.
  Push $0
  Push $1
  StrCpy $LogDir "$INSTDIR"
  IfFileExists "$LogDir\CreeIMESetup.exe" stage_log_open
  StrCpy $LogDir "$PreviousDir"
  StrCmp $LogDir "" stage_log_done
  IfFileExists "$LogDir\CreeIMESetup.exe" 0 stage_log_done
stage_log_open:
  ClearErrors
  FileOpen $0 "$LogDir\cree-install-stage.log" a
  IfErrors stage_log_done
  FileSeek $0 0 END
  FileWrite $0 "$InstallStage | result=$ChildResult$\r$\n"
  FileClose $0
stage_log_done:
  Pop $1
  Pop $0
  ClearErrors
FunctionEnd

Function ReleaseUpgradeGuard
  StrCmp $UpgradeGuard "" guard_done
  StrCmp $UpgradeGuard "0" guard_done
  System::Call 'kernel32::CloseHandle(p $UpgradeGuard)'
  StrCpy $UpgradeGuard "0"
guard_done:
FunctionEnd

Function ReleaseFrontGate
  StrCmp $SaveDraftHandle "" drafts_released
  StrCmp $SaveDraftHandle "0" drafts_released
  System::Call 'kernel32::CloseHandle(p $SaveDraftHandle)'
  StrCpy $SaveDraftHandle "0"
drafts_released:
  StrCmp $GateHandle "" released
  StrCmp $GateHandle "0" released
  System::Call 'kernel32::CloseHandle(p $GateHandle)'
  StrCpy $GateHandle "0"
released:
FunctionEnd

Function PrepareCreeUpgrade
  nsExec::Exec /TIMEOUT=70000 '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\cree-prepare-upgrade.ps1" -Target "$INSTDIR"'
  Pop $R0
FunctionEnd

; A failed swap can leave the old install intact. Re-enable its own server
; after releasing the guard. Never start a replacement or unverified path.
Function RestorePrevious
  Call ReleaseUpgradeGuard
  Call ReleaseFrontGate
  StrCmp $OldStopped "1" 0 no_restore
  StrCmp $UpgradeFrom "V0.44.3" restore_checked
  StrCmp $UpgradeFrom "V0.44.2" restore_checked
  StrCmp $UpgradeFrom "V0.44.1" restore_checked
  StrCmp $UpgradeFrom "V0.44.1 Beta 2" restore_checked
  StrCmp $UpgradeFrom "V0.44.1 Beta 1" restore_checked
  StrCmp $UpgradeFrom "V0.44.0" restore_checked
  StrCmp $UpgradeFrom "V0.44" restore_checked
  StrCmp $UpgradeFrom "V0.43" restore_checked
  StrCmp $UpgradeFrom "V0.42" 0 no_restore
restore_checked:
  SetRegView 64
  ReadRegStr $R1 HKLM "${UNINSTALLKEY}" "InstallLocation"
  StrCmp $R1 "$INSTDIR" 0 no_restore
  IfFileExists "$INSTDIR\CreeIMEServer.exe" 0 no_restore
  StrCpy $PathMode "Installed"
  Call ValidateProgramPath
  StrCmp $ChildResult "0" 0 no_restore
  Exec '"$INSTDIR\CreeIMEServer.exe" /ensure'
no_restore:
FunctionEnd

; This runs only on a blocked second shutdown, after a complete staged
; payload and before any rename. Check all ancestors and only remove our
; manifest-owned data and the fixed files we just extracted.
Function DropPreparedStage
  StrCmp $InPlace "1" 0 keep_stage
  StrCmp $StageDir "" keep_stage
  StrCmp $StageDir $INSTDIR keep_stage
  StrCpy $0 $StageDir 13 -13
  StrCmp $0 ".cree-staging" 0 keep_stage
  Push $INSTDIR
  StrCpy $INSTDIR $StageDir
  StrCpy $PathMode "Clean"
  Call ValidateProgramPath
  Pop $INSTDIR
  StrCmp $ChildResult "0" 0 keep_stage
  Delete "$StageDir\cree-upgrade-baseline\custom_phrase.dict.yaml"
  RMDir "$StageDir\cree-upgrade-baseline"
  Delete "$StageDir\LICENSE.txt"
  Delete "$StageDir\LICENSE-librime.txt"
  Delete "$StageDir\README.txt"
  Delete "$StageDir\cree.dll"
  Delete "$StageDir\creex64.dll"
  Delete "$StageDir\cree.ime"
  Delete "$StageDir\creex64.ime"
  Delete "$StageDir\CreeIMESetup.exe"
  Delete "$StageDir\CreeIMEServer.exe"
  Delete "$StageDir\CreeIMEDeployer.exe"
  Delete "$StageDir\CreeIMESettings.exe"
  Delete "$StageDir\CreeBrand-v005.ico"
  Delete "$StageDir\rime.dll"
  Delete "$StageDir\WinSparkle.dll"
  Delete "$StageDir\start_service.bat"
  Delete "$StageDir\stop_service.bat"
  Delete "$StageDir\uninstall.exe"
  RMDir "$StageDir"
keep_stage:
FunctionEnd

Function ValidateProgramPath
  Push $0
  Push $1
  Push $2
  ClearErrors
  ${StrStr} $1 $INSTDIR '$\"'
  StrCmp $1 "" 0 invalid_path
  InitPluginsDir
  ClearErrors
  SetOutPath "$PLUGINSDIR"
  IfErrors guard_launch_failed
  SetOverwrite on
  File /oname=cree-path-check.ps1 "..\..\scripts\validate-install-path.ps1"
  IfErrors guard_launch_failed
  IfFileExists "$PLUGINSDIR\cree-path-check.ps1" 0 guard_launch_failed
  Delete "$PLUGINSDIR\cree-path-report.txt"
  ClearErrors
  nsExec::Exec /TIMEOUT=300000 '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\cree-path-check.ps1" -Target "$INSTDIR" -Mode "$PathMode" -Report "$PLUGINSDIR\cree-path-report.txt"'
  Pop $0
  StrCmp $0 "error" guard_launch_failed
  StrCmp $0 "timeout" guard_launch_failed
  IfFileExists "$PLUGINSDIR\cree-path-report.txt" 0 guard_launch_failed
  ClearErrors
  FileOpen $1 "$PLUGINSDIR\cree-path-report.txt" r
  IfErrors guard_launch_failed
  FileRead $1 $2
  FileClose $1
  DetailPrint "Path validation: $2"
  StrCmp $0 "0" 0 +3
  StrCmp $2 "OK: $PathMode; host=x64; PS=5.1" valid_path
  Goto guard_launch_failed
  StrCmp $0 "1" 0 guard_launch_failed
invalid_path:
  StrCpy $ChildResult "invalid-install-location"
  Goto path_result
guard_launch_failed:
  StrCpy $ChildResult "path-validator-execution-failed"
  DetailPrint "Could not execute or extract the installation path validator"
  Goto path_result
valid_path:
  StrCpy $ChildResult "0"
path_result:
  SetOutPath "$TEMP"
  Pop $2
  Pop $1
  Pop $0
  ClearErrors
FunctionEnd

Function un.ValidateProgramPath
  Push $0
  Push $1
  Push $2
  ClearErrors
  ${UnStrStr} $1 $INSTDIR '$\"'
  StrCmp $1 "" 0 invalid_path
  InitPluginsDir
  ClearErrors
  SetOutPath "$PLUGINSDIR"
  IfErrors guard_launch_failed
  SetOverwrite on
  File /oname=cree-path-check.ps1 "..\..\scripts\validate-install-path.ps1"
  IfErrors guard_launch_failed
  IfFileExists "$PLUGINSDIR\cree-path-check.ps1" 0 guard_launch_failed
  Delete "$PLUGINSDIR\cree-path-report.txt"
  ClearErrors
  nsExec::Exec /TIMEOUT=300000 '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\cree-path-check.ps1" -Target "$INSTDIR" -Mode "$PathMode" -Report "$PLUGINSDIR\cree-path-report.txt"'
  Pop $0
  StrCmp $0 "error" guard_launch_failed
  StrCmp $0 "timeout" guard_launch_failed
  IfFileExists "$PLUGINSDIR\cree-path-report.txt" 0 guard_launch_failed
  ClearErrors
  FileOpen $1 "$PLUGINSDIR\cree-path-report.txt" r
  IfErrors guard_launch_failed
  FileRead $1 $2
  FileClose $1
  DetailPrint "Path validation: $2"
  StrCmp $0 "0" 0 +3
  StrCmp $2 "OK: $PathMode; host=x64; PS=5.1" valid_path
  Goto guard_launch_failed
  StrCmp $0 "1" 0 guard_launch_failed
invalid_path:
  StrCpy $ChildResult "invalid-install-location"
  Goto path_result
guard_launch_failed:
  StrCpy $ChildResult "path-validator-execution-failed"
  DetailPrint "Could not execute or extract the installation path validator"
  Goto path_result
valid_path:
  StrCpy $ChildResult "0"
path_result:
  SetOutPath "$TEMP"
  Pop $2
  Pop $1
  Pop $0
  ClearErrors
FunctionEnd

Function .onInit
  !insertmacro FrontEnd
  ; Ordinary double-click installation, with the same isolation checks.
  ${IfNot} ${IsNativeAMD64}
    Goto incompatible
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    Goto incompatible
  ${EndIf}
  ; InstallDir supplies the default; first-install directory selection may override it.
  StrCpy $UpgradeFrom ""
  StrCpy $InPlace "0"
  StrCpy $UpgradeGuard "0"
  StrCpy $BackupRoot ""
  StrCpy $InstallStage "init"
  StrCpy $ChildResult "not-run"
  StrCpy $StageDir ""
  StrCpy $PreviousDir ""
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "DisplayVersion"
  StrCmp $R0 "V0.33" upgrade_check
  StrCmp $R0 "V0.34" upgrade_check
  StrCmp $R0 "V0.44.3" upgrade_check
  StrCmp $R0 "V0.44.2" upgrade_check
  StrCmp $R0 "V0.44.1" upgrade_check
  StrCmp $R0 "V0.44.1 Beta 2" upgrade_check
  StrCmp $R0 "V0.44.1 Beta 1" upgrade_check
  StrCmp $R0 "V0.44.0" upgrade_check
  StrCmp $R0 "V0.44" upgrade_check
  StrCmp $R0 "V0.43" upgrade_check
  StrCmp $R0 "V0.42" upgrade_check
  StrCmp $R0 "V0.41" upgrade_check
  StrCmp $R0 "V0.40" upgrade_check
  StrCmp $R0 "V0.39" upgrade_check
  StrCmp $R0 "V0.38" upgrade_check
  StrCmp $R0 "V0.37" upgrade_check
  StrCmp $R0 "V0.36" upgrade_check
  StrCmp $R0 "V0.35" upgrade_check
  StrCmp $R0 "V0.32" upgrade_check
  StrCmp $R0 "V0.31" upgrade_check
  StrCmp $R0 "V0.30" upgrade_check
  StrCmp $R0 "V0.29" upgrade_check
  StrCmp $R0 "V0.28" upgrade_check
  StrCmp $R0 "V0.27" upgrade_check
  StrCmp $R0 "V0.26" upgrade_check
  StrCmp $R0 "V0.25" upgrade_check
  StrCmp $R0 "V0.24" upgrade_check
  StrCmp $R0 "V0.23" upgrade_check
  StrCmp $R0 "V0.22" upgrade_check
  StrCmp $R0 "V0.21" upgrade_check
  StrCmp $R0 "V0.20" upgrade_check
  StrCmp $R0 "V0.19" upgrade_check
  StrCmp $R0 "V0.18" upgrade_check
  StrCmp $R0 "V0.17" upgrade_check
  StrCmp $R0 "V0.16" upgrade_check
  StrCmp $R0 "V0.15" upgrade_check
  StrCmp $R0 "V0.14" upgrade_check
  StrCmp $R0 "V0.13" upgrade_check
  StrCmp $R0 "V0.12" upgrade_check
  StrCmp $R0 "V0.11" upgrade_check
  StrCmp $R0 "V0.10" upgrade_check
  StrCmp $R0 "V0.09" upgrade_check
  StrCmp $R0 "V0.08" upgrade_check
  StrCmp $R0 "V0.07" upgrade_check
  StrCmp $R0 "V0.06" upgrade_check
  StrCmp $R0 "V0.05" upgrade_check
  StrCmp $R0 "V0.04" upgrade_check
  StrCmp $R0 "V0.03" upgrade_check
  SetRegView 32
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "CreeRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 existing
  SetRegView 64
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "CreeRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 existing
  IfFileExists "$INSTDIR" existing
  ; The native front end requires consent on a fresh interactive install.
  Goto allowed
incompatible:
  SetErrorLevel 2
  !insertmacro CreeFailure "此版本仅支持 Windows 10/11 x64。"
  Quit
upgrade_check:
  StrCpy $UpgradeFrom $R0
  ReadRegStr $R1 HKLM "${UNINSTALLKEY}" "InstallLocation"
  StrCmp $R1 "" existing
  StrCpy $INSTDIR $R1
  IfFileExists "$INSTDIR\uninstall.exe" 0 existing
  IfFileExists "$INSTDIR\CreeIMESetup.exe" 0 existing
  SetRegView 32
  ReadRegStr $R1 HKLM "${PRODUCTKEY}" "CreeRoot"
  ReadRegStr $R2 HKLM "${PRODUCTKEY}" "WeaselRoot"
  ${If} $R2 != ""
    StrCmp $R2 "$INSTDIR" 0 existing
    ${If} $R1 == ""
      StrCpy $R1 $R2
    ${EndIf}
  ${EndIf}
  StrCmp $R1 "$INSTDIR" 0 existing
  SetRegView 64
  ReadRegStr $R1 HKLM "${PRODUCTKEY}" "CreeRoot"
  ReadRegStr $R2 HKLM "${PRODUCTKEY}" "WeaselRoot"
  ${If} $R2 != ""
    StrCmp $R2 "$INSTDIR" 0 existing
    ${If} $R1 == ""
      StrCpy $R1 $R2
    ${EndIf}
  ${EndIf}
  StrCmp $R1 "" upgrade_user_dir
  StrCmp $R1 "$INSTDIR" 0 existing
upgrade_user_dir:
  SetRegView 32
  ReadRegStr $R1 HKCU "${PRODUCTKEY}" "RimeUserDir"
  StrCmp $R1 "" upgrade_confirm
  StrCmp $R1 "$APPDATA\CreeIME" upgrade_confirm existing
upgrade_confirm:
  StrCpy $PathMode "Installed"
  Call ValidateProgramPath
  StrCmp $ChildResult "0" allowed
  StrCmp $ChildResult "path-validator-execution-failed" 0 existing
  !insertmacro CreeFailure "旧版路径校验未能启动。请检查 PowerShell 后重试。"
  SetErrorLevel 21
  Quit
existing:
  SetErrorLevel 2
  !insertmacro CreeFailure "检测到不支持升级的版本或安装残留。请正常卸载旧版，必要时重启。"
  Quit
allowed:
  ; Never merge two distinct files silently. Fail before stopping the old service.
  IfFileExists "$APPDATA\CreeIME\weasel.custom.yaml" 0 +2
  IfFileExists "$APPDATA\CreeIME\cree.custom.yaml" profile_conflict
  IfFileExists "$APPDATA\CreeIME\cree-template-history.json" 0 +2
  IfFileExists "$APPDATA\CreeIME\cree-template-index.json" profile_conflict
  Goto profile_ready
profile_conflict:
  SetErrorLevel 22
  !insertmacro CreeFailure "Cree IME 用户目录中同时存在新旧配置或模板索引。两份文件均已保留，请先核对并合并后再运行安装程序。"
  Quit
profile_ready:
  StrCpy $FinishMessage "输入服务已就绪。"
  StrCmp $Interactive "1" 0 start_ready
  StrCmp $UpgradeFrom "" fresh_copy
  CreeWizard::Open /NOUNLOAD "update" "$UpgradeFrom" "$INSTDIR"
  Pop $R1
  StrCmp $R1 "" start_cancel
  ; The registered location is authoritative on upgrade.
  Goto start_ready
fresh_copy:
  CreeWizard::Open /NOUNLOAD "fresh" "" "$INSTDIR"
verify_chosen:
  Pop $R1
  StrCmp $R1 "" start_cancel
  StrCpy $INSTDIR "$R1"
  StrCpy $PathMode "Fresh"
  Call ValidateProgramPath
  StrCmp $ChildResult "0" start_ready
  StrCmp $ChildResult "path-validator-execution-failed" launch_failed
  CreeWizard::ChooseAgain /NOUNLOAD "请选择受保护的程序文件夹下的新目录。"
  Goto verify_chosen
launch_failed:
  !insertmacro CreeFailure "安装路径检查无法启动。请确认 Windows PowerShell 可用。"
  SetErrorLevel 21
  Quit
start_cancel:
  SetErrorLevel 1
  Quit
start_ready:
FunctionEnd

Section "Cree IME"
  StrCmp $UpgradeFrom "" check_fresh_path
  ; Re-check the registered path immediately before any update operation.
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "InstallLocation"
  StrCmp $R0 $INSTDIR location_owned
  !insertmacro CreeFailure "安装位置已变化，请重新运行安装程序。"
  SetErrorLevel 20
  Quit
location_owned:
  StrCpy $PathMode "Installed"
  Goto validate_before_install
check_fresh_path:
  StrCpy $PathMode "Fresh"
validate_before_install:
  Call ValidateProgramPath
  StrCmp $ChildResult "0" path_validated
  !insertmacro CreeFailure "安装位置未通过校验。请检查路径和访问权限后重试。"
  StrCmp $ChildResult "path-validator-execution-failed" 0 +3
  SetErrorLevel 21
  Quit
  SetErrorLevel 20
  Quit
path_validated:
  ${GetParent} "$INSTDIR" $InstallParent
  StrCmp $UpgradeFrom "" install_new
  StrCpy $InstallStage "upgrade-stop-and-backup"
  !insertmacro CreeStage 8 "正在保存设置并关闭旧版"
  StrCpy $OldStopped "0"
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "CreeIMEUpgradeInProgress") p.r9 ?e'
  Pop $R8
  StrCpy $GateHandle $9
  StrCmp $GateHandle "0" guard_busy
  StrCmp $R8 "183" guard_busy
  ; Request an autosave only during a verified upgrade, not uninstall.
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "CreeIMEUpgradeSaveDraft") p.r9 ?e'
  Pop $R8
  StrCpy $SaveDraftHandle $9
  StrCmp $SaveDraftHandle "0" guard_busy
  StrCmp $R8 "183" guard_busy
  StrCpy $GuardTries 40
  DetailPrint "检查旧版本及运行状态"
acquire_deployer:
  ; Guard also recognized by V0.15 TSF clients during file replacement.
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "CreeIMEDeployerExclusiveMutex") p.r9 ?e'
  Pop $R8
  ; System plug-in r9 maps to NSIS $9, not $R9.
  StrCpy $UpgradeGuard $9
  StrCmp $9 "0" upgrade_failed
  StrCmp $R8 "183" 0 deployer_acquired
  Call ReleaseUpgradeGuard
  IntOp $GuardTries $GuardTries - 1
  StrCmp $GuardTries "0" guard_busy
  Sleep 250
  Goto acquire_deployer
deployer_acquired:
  ; The service can exist before it starts listening. Wait for exactly this
  ; installation's settings and server in the current session, never kill them.
  StrCpy $InstallStage "upgrade-close-apps"
  DetailPrint "正在等待设置窗口及输入服务退出"
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File /oname=cree-prepare-upgrade.ps1 "..\..\scripts\prepare-upgrade.ps1"
  File /oname=idle-settings.cs "..\..\scripts\idle-settings.cs"
prepare_running:
  Call PrepareCreeUpgrade
  StrCmp $R0 "0" old_service_stopped
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCmp $Interactive "1" 0 upgrade_cancel
  StrCpy $R1 "无法确认旧程序状态。请关闭 Cree IME 后重试。"
  StrCmp $R0 "11" 0 +2
  StrCpy $R1 "设置窗口仍在使用。请保存编辑内容，等待下载或部署结束，关闭设置后重试。"
  StrCmp $R0 "15" 0 +2
  StrCpy $R1 "无法加载后台退出检查。请先保存工作，注销并重新登录 Windows 后直接更新。"
  StrCmp $R0 "14" 0 +2
  StrCpy $R1 "设置窗口已关闭，但后台进程尚未退出。请等待任务结束后重试。若仍未退出，请保存工作，注销并重新登录 Windows 后再更新。"
  StrCmp $R0 "12" 0 +2
  StrCpy $R1 "输入服务尚未退出。请等待它完成启动或当前任务，然后重试。"
  StrCmp $R0 "16" 0 +2
  StrCpy $R1 "旧版无法自动保存这份草稿。请在设置中保存或取消编辑，再点重试。"
  StrCmp $R0 "17" 0 +2
  StrCpy $R1 "草稿尚未保存，旧版设置已保留。请查看设置中的提示后重试。"
  CreeWizard::Retry /NOUNLOAD "$R1"
  Pop $R2
  StrCmp $R2 "retry" prepare_running
upgrade_cancel:
  Call RestorePrevious
  SetErrorLevel 4
  Quit
old_service_stopped:
  StrCpy $OldStopped "1"
  !insertmacro CreeStage 15 "正在备份词库、姓名和个人设置"
  StrCpy $InstallStage "upgrade-stop-and-backup"
  SetOutPath "$TEMP"
  IfFileExists "$APPDATA\CreeIME\*.*" 0 backup_done
  CreateDirectory "$LOCALAPPDATA\CreeIME-backups"
  GetTempFileName $R3 "$LOCALAPPDATA\CreeIME-backups"
  StrCmp $R3 "" upgrade_failed
  Delete "$R3"
  CreateDirectory "$R3"
  nsExec::ExecToStack '"$SYSDIR\robocopy.exe" "$APPDATA\CreeIME" "$R3" /E /XJ /R:1 /W:1 /COPY:DAT /NFL /NDL /NJH /NJS /XD "$APPDATA\CreeIME\build"'
  Pop $R0
  Pop $R1
  StrCmp $R0 "error" upgrade_failed
  StrCmp $R0 "timeout" upgrade_failed
  ${If} $R0 >= 8
    Goto upgrade_failed
  ${EndIf}
  StrCpy $BackupRoot $R3
  DetailPrint "用户备份：$R3"
backup_done:
  InitPluginsDir
  StrCpy $InstallStage "upgrade-template-baseline"
  DetailPrint "备份原始内置模板"
  ClearErrors
  CreateDirectory "$PLUGINSDIR\cree-old-data"
  CopyFiles /SILENT "$INSTDIR\data\custom_phrase.dict.yaml" "$PLUGINSDIR\cree-old-data"
  IfErrors upgrade_failed
  StrCmp $UpgradeFrom "V0.33" inplace_eligible
  StrCmp $UpgradeFrom "V0.34" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.3" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.2" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.1" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.1 Beta 2" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.1 Beta 1" inplace_eligible
  StrCmp $UpgradeFrom "V0.44.0" inplace_eligible
  StrCmp $UpgradeFrom "V0.44" inplace_eligible
  StrCmp $UpgradeFrom "V0.43" inplace_eligible
  StrCmp $UpgradeFrom "V0.42" inplace_eligible
  StrCmp $UpgradeFrom "V0.41" inplace_eligible
  StrCmp $UpgradeFrom "V0.40" inplace_eligible
  StrCmp $UpgradeFrom "V0.39" inplace_eligible
  StrCmp $UpgradeFrom "V0.38" inplace_eligible
  StrCmp $UpgradeFrom "V0.37" inplace_eligible
  StrCmp $UpgradeFrom "V0.36" inplace_eligible
  StrCmp $UpgradeFrom "V0.35" inplace_eligible
  StrCmp $UpgradeFrom "V0.32" inplace_eligible
  StrCmp $UpgradeFrom "V0.31" inplace_eligible
  StrCmp $UpgradeFrom "V0.30" inplace_eligible
  StrCmp $UpgradeFrom "V0.29" inplace_eligible
  StrCmp $UpgradeFrom "V0.28" inplace_eligible
  StrCmp $UpgradeFrom "V0.27" inplace_eligible
  StrCmp $UpgradeFrom "V0.26" inplace_eligible
  StrCmp $UpgradeFrom "V0.25" inplace_eligible
  StrCmp $UpgradeFrom "V0.24" inplace_eligible
  StrCmp $UpgradeFrom "V0.23" inplace_eligible
  StrCmp $UpgradeFrom "V0.22" inplace_eligible
  StrCmp $UpgradeFrom "V0.21" inplace_eligible
  StrCmp $UpgradeFrom "V0.20" inplace_eligible
  StrCmp $UpgradeFrom "V0.19" inplace_eligible
  StrCmp $UpgradeFrom "V0.18" inplace_eligible
  StrCmp $UpgradeFrom "V0.17" inplace_eligible
  StrCmp $UpgradeFrom "V0.16" inplace_eligible
  StrCmp $UpgradeFrom "V0.15" 0 legacy_upgrade
inplace_eligible:
  StrCpy $InstallStage "upgrade-registration-precheck"
  ; V0.15 shipped the same GUID/profile and fixed COM paths.
  SetRegView 64
  ReadRegStr $R0 HKLM "Software\Classes\CLSID\{E2390AC5-899F-4F8C-9D15-B3F780B6A127}\InprocServer32" ""
  StrCmp $R0 "$WINDIR\System32\creeime.dll" 0 upgrade_failed
  SetRegView 32
  ReadRegStr $R0 HKLM "Software\Classes\CLSID\{E2390AC5-899F-4F8C-9D15-B3F780B6A127}\InprocServer32" ""
  StrCmp $R0 "$WINDIR\System32\creeime.dll" checked_com32
  StrCmp $R0 "$WINDIR\SysWOW64\creeime.dll" 0 upgrade_failed
checked_com32:
  ${DisableX64FSRedirection}
  IfFileExists "$WINDIR\System32\creeime.dll" +2
  Goto in_place_no64
  ${EnableX64FSRedirection}
  IfFileExists "$WINDIR\SysWOW64\creeime.dll" 0 upgrade_failed
  ; Keep the original template baseline across a failed in-place retry.
  IfFileExists "$INSTDIR\cree-upgrade-baseline\custom_phrase.dict.yaml" baseline_exists
  ClearErrors
  CreateDirectory "$INSTDIR\cree-upgrade-baseline"
  CopyFiles /SILENT "$INSTDIR\data\custom_phrase.dict.yaml" "$INSTDIR\cree-upgrade-baseline"
  IfErrors upgrade_failed
baseline_exists:
  ClearErrors
  CopyFiles /SILENT "$INSTDIR\cree-upgrade-baseline\custom_phrase.dict.yaml" "$PLUGINSDIR\cree-old-data"
  IfErrors upgrade_failed
  StrCpy $InPlace "1"
  DetailPrint "保留 TSF 配置与 COM 注册"
  Goto install_new
in_place_no64:
  ${EnableX64FSRedirection}
  Goto upgrade_failed
legacy_upgrade:
  StrCpy $InstallStage "legacy-uninstall"
  Call ReleaseUpgradeGuard
  ClearErrors
  CopyFiles /SILENT "$INSTDIR\uninstall.exe" "$PLUGINSDIR"
  IfErrors upgrade_failed
  ExecWait '"$PLUGINSDIR\uninstall.exe" /S _?=$INSTDIR' $R0
  IfErrors upgrade_failed
  StrCmp $R0 "0" 0 upgrade_failed
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 upgrade_failed
  IfFileExists "$INSTDIR\*.*" upgrade_failed
  ${DisableX64FSRedirection}
  IfFileExists "$WINDIR\System32\creeime.dll" native_dll_left native_dll_clear
native_dll_left:
  ${EnableX64FSRedirection}
  Goto upgrade_failed
native_dll_clear:
  ${EnableX64FSRedirection}
  IfFileExists "$WINDIR\SysWOW64\creeime.dll" upgrade_failed
  Goto install_new
guard_busy:
  Call ReleaseFrontGate
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  !insertmacro CreeFailure "输入法正在部署，请结束当前操作后重试。"
  Quit
upgrade_failed:
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  Call RestorePrevious
  SetErrorLevel 4
  !insertmacro CreeFailure "升级未完成。请关闭相关程序，必要时重启后重试。用户数据保留；若旧版已卸载，可重新安装旧版。"
  Quit
install_new:
  !insertmacro CreeStage 25 "正在解压程序文件"
  StrCpy $InstallStage "extract"
  DetailPrint "更新程序文件"
  ; Prepare a complete new directory on the same volume BEFORE touching the
  ; installed program directory. Never overwrite old executable/data files.
  StrCpy $StageDir "$INSTDIR"
  StrCmp $InPlace "1" 0 extract_payload
  ClearErrors
  StrCpy $R0 "reserve-staging-path"
  GetTempFileName $StageDir "$InstallParent"
  IfErrors failed
  StrCmp $StageDir "" failed
  ClearErrors
  Delete "$StageDir"
  IfErrors failed
  StrCpy $StageDir "$StageDir.cree-staging"
  IfFileExists "$StageDir" failed
  ClearErrors
  CreateDirectory "$StageDir"
  IfErrors failed
extract_payload:
  StrCpy $R0 "create-program-directory"
  ClearErrors
  SetOutPath "$StageDir"
  IfErrors failed
  SetOverwrite on
  StrCpy $R0 "extract:LICENSE.txt"
  ClearErrors
  File /oname=LICENSE.txt "..\LICENSE.txt"
  IfErrors failed
  StrCpy $R0 "extract:LICENSE"
  ClearErrors
  File /oname=LICENSE-librime.txt "..\librime\LICENSE"
  IfErrors failed
  StrCpy $R0 "extract:README.md"
  ClearErrors
  File /oname=README.txt "..\CREE-README.txt"
  IfErrors failed
  StrCpy $R0 "extract:cree.dll"
  ClearErrors
  File "cree.dll"
  IfErrors failed
  StrCpy $R0 "extract:creex64.dll"
  ClearErrors
  File "creex64.dll"
  IfErrors failed
  StrCpy $R0 "extract:cree.ime"
  ClearErrors
  File "cree.ime"
  IfErrors failed
  StrCpy $R0 "extract:creex64.ime"
  ClearErrors
  File "creex64.ime"
  IfErrors failed
  StrCpy $R0 "extract:CreeSetup.exe"
  ClearErrors
  File /oname=CreeIMESetup.exe "CreeSetup.exe"
  IfErrors failed
  StrCpy $R0 "extract:CreeServer.exe"
  ClearErrors
  File /oname=CreeIMEServer.exe "CreeServer.exe"
  IfErrors failed
  StrCpy $R0 "extract:CreeDeployer.exe"
  ClearErrors
  File /oname=CreeIMEDeployer.exe "CreeDeployer.exe"
  IfErrors failed
  StrCpy $R0 "extract:CreeIMESettings.exe"
  ClearErrors
  File "CreeIMESettings.exe"
  IfErrors failed
  StrCpy $R0 "extract:cree.ico"
  ClearErrors
  File /oname=CreeBrand-v005.ico "..\resource\cree.ico"
  IfErrors failed
  StrCpy $R0 "extract:rime.dll"
  ClearErrors
  File "rime.dll"
  IfErrors failed
  StrCpy $R0 "extract:WinSparkle.dll"
  ClearErrors
  File "WinSparkle.dll"
  IfErrors failed
  StrCpy $R0 "extract:start_service.bat"
  ClearErrors
  File "start_service.bat"
  IfErrors failed
  StrCpy $R0 "extract:stop_service.bat"
  ClearErrors
  File "stop_service.bat"
  IfErrors failed
  StrCpy $R0 "create-data-directory"
  ClearErrors
  SetOutPath "$StageDir\data"
  IfErrors failed
  StrCpy $R0 "extract:shared-data"
  ClearErrors
  File /r "cree-data\*.*"
  IfErrors failed
  StrCpy $R0 "write-uninstaller"
  ClearErrors
  SetOutPath "$StageDir"
  IfErrors failed
  WriteUninstaller "$StageDir\uninstall.exe"
  IfErrors failed
  StrCmp $InPlace "1" 0 program_ready
  ; Carry the original template baseline across a failed in-place retry.
  StrCpy $R0 "stage-original-template-baseline"
  ClearErrors
  CreateDirectory "$StageDir\cree-upgrade-baseline"
  CopyFiles /SILENT "$PLUGINSDIR\cree-old-data\custom_phrase.dict.yaml" "$StageDir\cree-upgrade-baseline"
  IfErrors failed
  IfFileExists "$StageDir\cree-upgrade-baseline\custom_phrase.dict.yaml" +2
  Goto failed
  ; Leave the installer working directory before renaming either directory.
  StrCpy $R0 "leave-staging-directory"
  ClearErrors
  SetOutPath "$TEMP"
  IfErrors failed
  StrCpy $R0 "reserve-previous-path"
  ClearErrors
  GetTempFileName $PreviousDir "$InstallParent"
  IfErrors failed
  StrCmp $PreviousDir "" failed
  ClearErrors
  Delete "$PreviousDir"
  IfErrors failed
  StrCpy $PreviousDir "$PreviousDir.cree-previous"
  IfFileExists "$PreviousDir" failed
  StrCpy $InstallStage "swap-program-directory"
  StrCpy $ChildResult "staged-payload-ready"
  Call RecordInstallStage
  ; A user may reopen a settings window while the new files are extracted.
  StrCpy $Rechecked "0"
  !insertmacro CreeStage 34 "正在确认旧版已完全退出"
recheck_before_swap:
  Call PrepareCreeUpgrade
  StrCmp $R0 "0" safe_to_swap
  StrCpy $InstallStage "upgrade-recheck"
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCmp $Interactive "1" 0 cancel_staged
  CreeWizard::Retry /NOUNLOAD "旧版仍在运行或正在保存文件。请先完成编辑，再点重试。"
  Pop $R2
  StrCmp $R2 "retry" recheck_before_swap
cancel_staged:
  Call DropPreparedStage
  Goto upgrade_cancel
safe_to_swap:
  StrCpy $InstallStage "swap-program-directory"
  StrCpy $R7 20
swap_old_retry:
  StrCpy $R0 "rename-old-program-directory"
  ClearErrors
  Rename "$INSTDIR" "$PreviousDir"
  IfErrors 0 swap_new
  StrCmp $Rechecked "1" wait_file_unlock
  StrCpy $Rechecked "1"
  Goto recheck_before_swap
wait_file_unlock:
  IntOp $R7 $R7 - 1
  StrCmp $R7 "0" swap_exhausted
  Sleep 250
  Goto swap_old_retry
swap_exhausted:
  Call DropPreparedStage
  StrCpy $R0 "rename-old-program-directory"
  Goto failed
swap_new:
  StrCpy $R0 "activate-staged-program-directory"
  ClearErrors
  Rename "$StageDir" "$INSTDIR"
  IfErrors swap_rollback
  StrCpy $OldStopped "0"
  StrCpy $StageDir "$INSTDIR"
  StrCpy $ChildResult "0"
  Call RecordInstallStage
  Goto program_ready
swap_rollback:
  ; No native registration or DLL replacement has happened yet.
  ClearErrors
  Rename "$PreviousDir" "$INSTDIR"
  IfErrors swap_rollback_failed
  StrCpy $PreviousDir ""
  Call DropPreparedStage
  StrCpy $R0 "activate-staged-program-directory; old-directory-restored"
  Goto failed
swap_rollback_failed:
  StrCpy $OldStopped "0"
  StrCpy $R0 "activate-staged-program-directory; restore-failed"
  Goto failed
program_ready:
  !insertmacro CreeStage 42 "正在检查并更新输入组件"
  StrCpy $InstallStage "write-install-metadata"
  StrCpy $R0 "write-uninstall-registry"
  ClearErrors
  SetOutPath "$INSTDIR"
  IfErrors failed
  SetRegView 64
  ; Existing ARP version stays old until readiness passes, permitting repair retry.
  StrCmp $InPlace "1" arp_common
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.44.4"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.44.4"
arp_common:
  WriteRegStr HKLM "${UNINSTALLKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALLKEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoRepair" 1
  IfErrors failed
  StrCpy $InstallStage "native-register-or-replace"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  DetailPrint "正在检查并更新输入组件"
  ClearErrors
  StrCpy $R0 "launch-error"
  StrCmp $InPlace "1" 0 register_fresh
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /upgrade' $R0
  Goto register_checked
register_fresh:
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /s' $R0
register_checked:
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCpy $InstallStage "native-registration-check"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  ClearErrors
  StrCpy $R0 "launch-error"
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /check-upgrade' $R0
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  ; /upgrade replaces system DLLs without running the original registry writer.
  ; Preserve the product's existing COM identity in both registry views.
  ClearErrors
  SetRegView 32
  WriteRegStr HKLM "${PRODUCTKEY}" "CreeRoot" "$INSTDIR"
  WriteRegStr HKLM "${PRODUCTKEY}" "ServerExecutable" "CreeIMEServer.exe"
  SetRegView 64
  WriteRegStr HKLM "${PRODUCTKEY}" "CreeRoot" "$INSTDIR"
  WriteRegStr HKLM "${PRODUCTKEY}" "ServerExecutable" "CreeIMEServer.exe"
  IfErrors failed
  StrCpy $InstallStage "template-migration"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  !insertmacro CreeStage 58 "迁移用户配置及内置模板"
  DetailPrint "迁移用户配置及内置模板"
  ClearErrors
  StrCpy $R0 "launch-error"
  StrCmp $UpgradeFrom "" migrate_fresh
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --merge-templates "$PLUGINSDIR\cree-old-data\custom_phrase.dict.yaml"' $R0
  Goto migrate_check
migrate_fresh:
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --merge-templates' $R0
migrate_check:
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCpy $InstallStage "deploy"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  !insertmacro CreeStage 70 "正在应用输入方案"
  DetailPrint "正在应用输入方案"
  Call ReleaseUpgradeGuard
  ClearErrors
  StrCpy $R0 "launch-error"
  ExecWait '"$INSTDIR\CreeIMEDeployer.exe" /deploy' $R0
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCpy $InstallStage "deployed-files"
  StrCpy $R0 "missing-build-file"
  IfFileExists "$APPDATA\CreeIME\build\wanxiang.schema.yaml" +2
  Goto failed
  IfFileExists "$APPDATA\CreeIME\build\cree.yaml" +2
  Goto failed
  ; These are disposable products of the old frontend. Never touch the YAML
  ; source here. The settings migrator has already moved it without replacing.
  StrCmp $UpgradeFrom "" skip_old_cache
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --retire-frontend-cache' $R0
skip_old_cache:
  SetRegView 64
  WriteRegStr HKLM "${RUNKEY}" "CreeIMEServer" '"$INSTDIR\CreeIMEServer.exe" /autostart'
  SetShellVarContext all
  CreateDirectory "$SMPROGRAMS\Cree IME"
  CreateShortCut "$SMPROGRAMS\Cree IME\Cree IME.lnk" "$INSTDIR\CreeIMEServer.exe" "/ensure"
  CreateShortCut "$SMPROGRAMS\Cree IME\Settings.lnk" "$INSTDIR\CreeIMESettings.exe"
  CreateShortCut "$DESKTOP\Cree IME.lnk" "$INSTDIR\CreeIMESettings.exe" "" "$INSTDIR\CreeBrand-v005.ico"
  Delete "$SMPROGRAMS\Cree IME\Classic Settings.lnk"
  CreateShortCut "$SMPROGRAMS\Cree IME\Deploy.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/deploy"
  Delete "$SMPROGRAMS\Cree IME\Dictionary.lnk"
  CreateShortCut "$SMPROGRAMS\Cree IME\Uninstall.lnk" "$INSTDIR\uninstall.exe"
  StrCpy $InstallStage "service-launch"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  !insertmacro CreeStage 88 "正在启动并检查输入服务"
  DetailPrint "启动输入服务并验证实际会话"
  ClearErrors
  StrCpy $R0 "launch-error"
  Exec '"$INSTDIR\CreeIMEServer.exe" /ensure'
  IfErrors failed
  StrCpy $InstallStage "service-ready"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  nsExec::ExecToStack /TIMEOUT=60000 '"$INSTDIR\CreeIMEServer.exe" /ready'
  Pop $R0
  Pop $R1
  StrCmp $R0 "0" 0 failed
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  DetailPrint "输入服务已就绪"
  ; Never equate service readiness with every host having reloaded its DLL.
  StrCpy $InstallStage "native-component-audit"
  !insertmacro CreeStage 95 "检查原生组件更新状态"
  ; A host can release a prior mapping while the service is starting.
  ; Confirm once after the first pending result, without touching the host.
  StrCpy $R8 "0"
audit_components:
  nsExec::ExecToStack /TIMEOUT=30000 '"$INSTDIR\CreeIMESettings.exe" --native-audit'
  Pop $R0
  Pop $R1
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCmp $R0 "3" 0 audit_final
  StrCmp $R8 "1" audit_final
  StrCpy $R8 "1"
  Sleep 1000
  Goto audit_components
audit_final:
  StrCmp $R0 "5" failed
  StrCmp $R0 "3" native_pending
  StrCmp $R0 "0" native_checked
  StrCpy $FinishMessage "输入服务已就绪，部分应用的组件状态暂时无法确认。"
  Goto native_audit_done
native_pending:
  StrCpy $FinishMessage "输入服务已更新。仍有旧组件，可在首页复查。"
  Goto native_audit_done
native_checked:
  StrCpy $FinishMessage "安装与服务检查已完成，已检查范围内未发现旧组件。Win + Space 切换至 Cree IME。"
native_audit_done:
  SetRegView 32
  DeleteRegValue HKLM "${PRODUCTKEY}" "WeaselRoot"
  SetRegView 64
  DeleteRegValue HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCpy $InstallStage "write-install-metadata"
  StrCpy $R0 "commit-version"
  ClearErrors
  SetRegView 64
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.44.4"
  IfErrors failed
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.44.4"
  IfErrors failed
  StrCmp $InPlace "1" 0 done
  Delete "$INSTDIR\cree-upgrade-baseline\custom_phrase.dict.yaml"
  RMDir "$INSTDIR\cree-upgrade-baseline"
  ; Scope cleanup to this transaction and the verified, pristine prior release.
  StrCmp $UpgradeFrom "V0.44.3" retire_checked
  StrCmp $UpgradeFrom "V0.44.2" retire_checked
  StrCmp $UpgradeFrom "V0.44.1" retire_checked
  StrCmp $UpgradeFrom "V0.44.1 Beta 2" retire_checked
  StrCmp $UpgradeFrom "V0.44.1 Beta 1" retire_checked
  StrCmp $UpgradeFrom "V0.44.0" retire_checked
  StrCmp $UpgradeFrom "V0.44" retire_checked
  StrCmp $UpgradeFrom "V0.43" retire_checked
  StrCmp $UpgradeFrom "V0.42" retire_checked
  StrCmp $UpgradeFrom "V0.41" retire_checked
  StrCmp $UpgradeFrom "V0.40" retire_checked
  StrCmp $UpgradeFrom "V0.39" retire_checked
  StrCmp $UpgradeFrom "V0.38" retire_checked
  StrCmp $UpgradeFrom "V0.37" retire_checked
  StrCmp $UpgradeFrom "V0.36" 0 keep_previous
retire_checked:
  Push $INSTDIR
  StrCpy $INSTDIR $PreviousDir
  StrCpy $PathMode "Retire"
  Call ValidateProgramPath
  Pop $INSTDIR
  StrCmp $ChildResult "0" retired
  StrCpy $InstallStage "previous-program-guard"
  ClearErrors
  FileOpen $R1 "$PLUGINSDIR\cree-path-report.txt" r
  IfErrors guard_reported
  FileRead $R1 $ChildResult
  FileClose $R1
guard_reported:
  Call RecordInstallStage
  Goto keep_previous
retired:
  StrCpy $InstallStage "previous-program-retired"
  Call RecordInstallStage
  Goto done
keep_previous:
  StrCpy $InstallStage "previous-program-backup"
  StrCpy $ChildResult "$PreviousDir"
  Call RecordInstallStage
  Goto done
failed:
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  Push $ChildResult
  Call RestorePrevious
  Pop $ChildResult
  StrCpy $R6 31
  StrCmp $InstallStage "native-register-or-replace" 0 +2
  StrCpy $R6 32
  StrCmp $InstallStage "native-registration-check" 0 +2
  StrCpy $R6 33
  StrCmp $InstallStage "template-migration" 0 +2
  StrCpy $R6 34
  StrCmp $InstallStage "deploy" 0 +2
  StrCpy $R6 35
  StrCmp $InstallStage "deployed-files" 0 +2
  StrCpy $R6 36
  StrCmp $InstallStage "service-launch" 0 +2
  StrCpy $R6 37
  StrCmp $InstallStage "service-ready" 0 +2
  StrCpy $R6 38
  StrCmp $InstallStage "native-component-audit" 0 +2
  StrCpy $R6 39
  !insertmacro CreeFailure "安装未完成。$\r$\n$\r$\n阶段：$InstallStage$\r$\n结果：$ChildResult$\r$\n$\r$\n用户数据未删除。备份：$BackupRoot$\r$\n旧程序：$PreviousDir"
  SetErrorLevel $R6
  Quit
done:
  Call ReleaseFrontGate
  StrCpy $InstallStage "complete"
  StrCpy $ChildResult "0"
  Call RecordInstallStage
  ${If} $Interactive == "1"
    CreeWizard::Finish /NOUNLOAD "ok" "$FinishMessage"
  ${EndIf}
  SetErrorLevel 0
SectionEnd

Function un.onInit
  !insertmacro FrontEnd
  ; Validate registered identity and actual directory before launching elevated components.
  SetRegView 64
  ClearErrors
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "InstallLocation"
  IfErrors wrong_path
  StrCmp $R0 $INSTDIR 0 wrong_path
  IfFileExists "$INSTDIR\CreeIMESetup.exe" 0 wrong_path
  SetRegView 32
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "CreeRoot"
  StrCmp $R0 $INSTDIR 0 wrong_path
  StrCpy $PathMode "Installed"
  Call un.ValidateProgramPath
  StrCmp $ChildResult "0" 0 wrong_path
  SetRegView 64
  StrCmp $Interactive "1" 0 confirmed
  CreeWizard::Open /NOUNLOAD "remove" "" "$INSTDIR"
  Pop $R0
  StrCmp $R0 "" 0 confirmed
  SetErrorLevel 1
  Quit
confirmed:
  Return
wrong_path:
  !insertmacro CreeFailure "卸载路径验证失败，未删除任何文件。"
  SetErrorLevel 20
  Quit
FunctionEnd

Section "Uninstall"
  ; Keep visible settings open during uninstall. Use the same scoped check
  ; for a closed window whose message pump remained alive.
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File /oname=cree-prepare-upgrade.ps1 "..\..\scripts\prepare-upgrade.ps1"
  File /oname=idle-settings.cs "..\..\scripts\idle-settings.cs"
  nsExec::Exec /TIMEOUT=45000 '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\cree-prepare-upgrade.ps1" -Target "$INSTDIR" -SettingsOnly'
  Pop $R0
  StrCmp $R0 "0" 0 settings_open
  ; Restore only a default override explicitly managed by Cree for this user.
  ClearErrors
  ReadRegStr $R0 HKCU "Software\CreeIME\SystemInput" "PreviousOverride"
  IfErrors skip_default_restore
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --restore-system-default' $R0
  IfErrors default_restore_failed
  StrCmp $R0 "0" 0 default_restore_failed
skip_default_restore:
  !insertmacro CreeStage 23 "正在停止输入服务"
  DetailPrint "Stopping Cree IME service"
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEServer.exe" /quit' $R0
  IfErrors stop_failed
  StrCmp $R0 "0" 0 stop_failed
  !insertmacro CreeStage 52 "正在移除输入组件"
  DetailPrint "Unregistering Cree IME native components"
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /u' $R0
  IfErrors native_failed
  StrCmp $R0 "0" 0 native_failed
  ; Delete only installer-owned shared data. A modified or unknown file is preserved.
  !insertmacro CreeStage 78 "正在核对并清理程序文件"
  StrCpy $PathMode "Clean"
  Call un.ValidateProgramPath
  StrCmp $ChildResult "0" 0 cleanup_failed
  SetRegView 64
  DeleteRegValue HKLM "${RUNKEY}" "CreeIMEServer"
  SetRegView 32
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetRegView 64
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetShellVarContext all
  Delete "$DESKTOP\Cree IME.lnk"
  Delete "$SMPROGRAMS\Cree IME\Cree IME.lnk"
  Delete "$SMPROGRAMS\Cree IME\Settings.lnk"
  Delete "$SMPROGRAMS\Cree IME\Classic Settings.lnk"
  Delete "$SMPROGRAMS\Cree IME\Deploy.lnk"
  Delete "$SMPROGRAMS\Cree IME\Dictionary.lnk"
  Delete "$SMPROGRAMS\Cree IME\Uninstall.lnk"
  RMDir "$SMPROGRAMS\Cree IME"
  SetOutPath "$TEMP"
  Delete /REBOOTOK "$INSTDIR\LICENSE.txt"
  Delete /REBOOTOK "$INSTDIR\LICENSE-librime.txt"
  Delete /REBOOTOK "$INSTDIR\README.txt"
  Delete /REBOOTOK "$INSTDIR\cree.dll"
  Delete /REBOOTOK "$INSTDIR\creex64.dll"
  Delete /REBOOTOK "$INSTDIR\cree.ime"
  Delete /REBOOTOK "$INSTDIR\creex64.ime"
  Delete /REBOOTOK "$INSTDIR\CreeIMESetup.exe"
  Delete /REBOOTOK "$INSTDIR\CreeIMEServer.exe"
  Delete /REBOOTOK "$INSTDIR\CreeIMEDeployer.exe"
  Delete /REBOOTOK "$INSTDIR\CreeIMESettings.exe"
  Delete /REBOOTOK "$INSTDIR\CreeBrand-v005.ico"
  Delete /REBOOTOK "$INSTDIR\rime.dll"
  Delete /REBOOTOK "$INSTDIR\WinSparkle.dll"
  Delete /REBOOTOK "$INSTDIR\start_service.bat"
  Delete /REBOOTOK "$INSTDIR\stop_service.bat"
  Delete /REBOOTOK "$INSTDIR\cree-install-stage.log"
  Delete /REBOOTOK "$INSTDIR\uninstall.exe"
  RMDir /REBOOTOK "$INSTDIR"
  ; Preserve %APPDATA%\CreeIME and HKCU preferences.
  SetRegView 64
  ClearErrors
  DeleteRegKey HKLM "${UNINSTALLKEY}"
  IfErrors cleanup_failed
  SetErrorLevel 0
  Goto finished
settings_open:
  StrCpy $R1 24
  StrCpy $R2 "请先关闭 Cree IME 设置窗口，再卸载。"
  StrCmp $R0 "11" +2
  StrCpy $R2 "设置后台进程尚未退出或无法验证。请保存工作，等待任务结束后再卸载。"
  !insertmacro CreeFailure "$R2"
  SetErrorLevel $R1
  Quit
default_restore_failed:
  StrCpy $R1 25
  Goto report_failed
stop_failed:
  StrCpy $R1 21
  Goto report_failed
native_failed:
  StrCpy $R1 22
  Goto report_failed
cleanup_failed:
  StrCpy $R1 23
report_failed:
  !insertmacro CreeFailure "卸载未完成，错误代码 $R1。请关闭正在使用输入法的程序，再试一次。"
  SetErrorLevel $R1
  Quit
finished:
  ${If} $Interactive == "1"
    CreeWizard::Finish /NOUNLOAD "ok" "程序已移除，个人词库、姓名和设置已保留。"
  ${EndIf}
SectionEnd
