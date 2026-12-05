Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
!include "StrFunc.nsh"
${UnStrStr}
${StrStr}
Name "Cree IME V0.16 Beta"
OutFile "archives\Cree-IME-V0.16-Setup.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "0.0.16.0"
VIAddVersionKey "ProductName" "Cree IME"
VIAddVersionKey "FileVersion" "0.0.16.0"
VIAddVersionKey "FileDescription" "Cree IME V0.16 Beta installer"
!define MUI_ICON "..\resource\weasel.ico"
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
Var UpgradeFrom
Var UpgradeGuard
Var InPlace
Var BackupRoot
Var InstallStage
Var ChildResult
!define MUI_ABORTWARNING
BrandingText "Cree IME"
!define MUI_BGCOLOR "F4F6FA"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "cree-header.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP "cree-finish.bmp"
!define MUI_TEXTCOLOR "253548"
!define MUI_FINISHPAGE_TITLE "Cree IME 已就绪"
!define MUI_FINISHPAGE_TEXT "输入法已完成安装、配置部署及服务就绪检查。$\r$\n可使用 Win + Space 选择 Cree IME。$\r$\n如旧应用仍加载旧组件，请重新打开该应用。"
ShowInstDetails hide
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipLicenseOnUpgrade
!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"
!define MUI_PAGE_CUSTOMFUNCTION_SHOW ShowProgress
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function ShowProgress
  StrCmp $UpgradeFrom "" installing
  !insertmacro MUI_HEADER_TEXT "正在更新 Cree IME" "保留用户设置、词库与学习记录"
  Return
installing:
  !insertmacro MUI_HEADER_TEXT "正在安装 Cree IME" "安装原生输入组件并部署输入方案"
FunctionEnd

Function RecordInstallStage
  ; Only write after extraction creates the fixed application directory.
  Push $0
  Push $1
  IfFileExists "$INSTDIR\CreeIMESetup.exe" 0 stage_log_done
  ClearErrors
  FileOpen $0 "$INSTDIR\cree-install-stage.log" a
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

Function SkipLicenseOnUpgrade
  StrCmp $UpgradeFrom "" show_license
  Abort
show_license:
FunctionEnd

Function .onInit
  ; Beta: ordinary double-click installation, with the same isolation checks.
  ${IfNot} ${IsNativeAMD64}
    Goto incompatible
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    Goto incompatible
  ${EndIf}
  StrCpy $INSTDIR "$PROGRAMFILES64\Cree IME"
  StrCpy $UpgradeFrom ""
  StrCpy $InPlace "0"
  StrCpy $UpgradeGuard "0"
  StrCpy $BackupRoot ""
  StrCpy $InstallStage "init"
  StrCpy $ChildResult "not-run"
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "DisplayVersion"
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
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 existing
  SetRegView 64
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R0 "" 0 existing
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 existing
  IfFileExists "$INSTDIR" existing
  ; Fresh installs still require the standard license page (except /S).
  Goto allowed
incompatible:
  SetErrorLevel 2
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "此版本仅支持 Windows 10/11 x64。"
  Abort
upgrade_check:
  StrCpy $UpgradeFrom $R0
  ReadRegStr $R1 HKLM "${UNINSTALLKEY}" "InstallLocation"
  StrCmp $R1 "$INSTDIR" 0 existing
  IfFileExists "$INSTDIR\uninstall.exe" 0 existing
  IfFileExists "$INSTDIR\CreeIMESetup.exe" 0 existing
  SetRegView 32
  ReadRegStr $R1 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R1 "$INSTDIR" 0 existing
  ReadRegStr $R1 HKCU "${PRODUCTKEY}" "RimeUserDir"
  StrCmp $R1 "" upgrade_confirm
  StrCmp $R1 "$APPDATA\CreeIME" upgrade_confirm existing
upgrade_confirm:
  Goto allowed
existing:
  SetErrorLevel 2
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "检测到不支持升级的版本或安装残留。请正常卸载旧版，必要时重启。"
  Abort
allowed:
FunctionEnd

Section "Cree IME"
  StrCmp $UpgradeFrom "" install_new
  StrCpy $InstallStage "upgrade-stop-and-backup"
  DetailPrint "检查旧版本及运行状态"
  ; Do not force-close a GUI that may be saving user configuration.
  nsExec::ExecToStack '"$SYSDIR\tasklist.exe" /FI "IMAGENAME eq CreeIMESettings.exe" /FO CSV /NH'
  Pop $R0
  Pop $R1
  StrCmp $R0 "0" 0 upgrade_failed
  ${StrStr} $R2 $R1 "CreeIMESettings.exe"
  StrCmp $R2 "" 0 upgrade_failed
  ; Guard also recognized by V0.15 TSF clients during file replacement.
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "CreeIMEDeployerExclusiveMutex") p.r9 ?e'
  Pop $R8
  ; System plug-in r9 maps to NSIS $9, not $R9.
  StrCpy $UpgradeGuard $9
  StrCmp $9 "0" upgrade_failed
  StrCmp $R8 "183" guard_busy
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEServer.exe" /quit' $R0
  IfErrors upgrade_failed
  StrCmp $R0 "0" 0 upgrade_failed
  StrCpy $R7 50
wait_old_service:
  nsExec::ExecToStack /TIMEOUT=3000 '"$SYSDIR\tasklist.exe" /FI "IMAGENAME eq CreeIMEServer.exe" /FO CSV /NH'
  Pop $R0
  Pop $R1
  StrCmp $R0 "0" 0 upgrade_failed
  ${StrStr} $R2 $R1 "CreeIMEServer.exe"
  StrCmp $R2 "" old_service_stopped
  IntOp $R7 $R7 - 1
  StrCmp $R7 0 upgrade_failed
  Sleep 200
  Goto wait_old_service
old_service_stopped:
  IfFileExists "$APPDATA\CreeIME\*.*" 0 backup_done
  CreateDirectory "$LOCALAPPDATA\CreeIME-backups"
  GetTempFileName $R3 "$LOCALAPPDATA\CreeIME-backups"
  StrCmp $R3 "" upgrade_failed
  Delete "$R3"
  CreateDirectory "$R3"
  nsExec::ExecToStack '"$SYSDIR\robocopy.exe" "$APPDATA\CreeIME" "$R3" /E /XJ /R:1 /W:1 /COPY:DAT /NFL /NDL /NJH /NJS'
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
  StrCmp $UpgradeFrom "V0.15" 0 legacy_upgrade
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
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  IfSilent +2
  MessageBox MB_OK|MB_ICONINFORMATION "输入法正在部署，请结束当前操作后重试。"
  Abort
upgrade_failed:
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "升级未完成。请关闭相关程序，必要时重启后重试。用户数据保留；若旧版已卸载，可重新安装旧版。"
  Abort
install_new:
  StrCpy $InstallStage "extract"
  DetailPrint "更新程序文件"
  SetOutPath "$INSTDIR"
  SetOverwrite on
  ClearErrors
  File /oname=LICENSE.txt "..\LICENSE.txt"
  File /oname=LICENSE-librime.txt "..\librime\LICENSE"
  File /oname=README.txt "..\README.md"
  File "weasel.dll"
  File "weaselx64.dll"
  File "weasel.ime"
  File "weaselx64.ime"
  File /oname=CreeIMESetup.exe "WeaselSetup.exe"
  File /oname=CreeIMEServer.exe "WeaselServer.exe"
  File /oname=CreeIMEDeployer.exe "WeaselDeployer.exe"
  File "CreeIMESettings.exe"
  File /oname=CreeBrand-v005.ico "..\resource\weasel.ico"
  File "rime.dll"
  File "WinSparkle.dll"
  File "start_service.bat"
  File "stop_service.bat"
  SetOutPath "$INSTDIR\data"
  File /r "cree-data\*.*"
  IfErrors failed
  SetOutPath "$INSTDIR"
  ; Write a recoverable uninstall entry before registering native components.
  SetRegView 64
  ClearErrors
  WriteUninstaller "$INSTDIR\uninstall.exe"
  IfErrors failed
  ; Existing ARP version stays old until readiness passes, permitting repair retry.
  StrCmp $InPlace "1" arp_common
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.16 Beta"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.16"
arp_common:
  WriteRegStr HKLM "${UNINSTALLKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALLKEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoRepair" 1
  IfErrors failed
  StrCpy $InstallStage "native-register-or-replace"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
  DetailPrint "验证并更新原生输入组件"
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
  StrCpy $InstallStage "template-migration"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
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
  IfFileExists "$APPDATA\CreeIME\build\weasel.yaml" +2
  Goto failed
  SetRegView 64
  WriteRegStr HKLM "${RUNKEY}" "CreeIMEServer" '"$INSTDIR\CreeIMEServer.exe" /ensure'
  SetShellVarContext all
  CreateDirectory "$SMPROGRAMS\Cree IME"
  CreateShortCut "$SMPROGRAMS\Cree IME\Cree IME.lnk" "$INSTDIR\CreeIMEServer.exe" "/ensure"
  CreateShortCut "$SMPROGRAMS\Cree IME\Settings.lnk" "$INSTDIR\CreeIMESettings.exe"
  CreateShortCut "$DESKTOP\Cree IME.lnk" "$INSTDIR\CreeIMESettings.exe" "" "$INSTDIR\CreeBrand-v005.ico"
  CreateShortCut "$SMPROGRAMS\Cree IME\Classic Settings.lnk" "$INSTDIR\CreeIMEDeployer.exe"
  CreateShortCut "$SMPROGRAMS\Cree IME\Deploy.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/deploy"
  CreateShortCut "$SMPROGRAMS\Cree IME\Dictionary.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/dict"
  CreateShortCut "$SMPROGRAMS\Cree IME\Uninstall.lnk" "$INSTDIR\uninstall.exe"
  StrCpy $InstallStage "service-launch"
  StrCpy $ChildResult "start"
  Call RecordInstallStage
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
  SetRegView 64
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.16 Beta"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.16"
  StrCmp $InPlace "1" 0 done
  Delete "$INSTDIR\cree-upgrade-baseline\custom_phrase.dict.yaml"
  RMDir "$INSTDIR\cree-upgrade-baseline"
  Goto done
failed:
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  Call ReleaseUpgradeGuard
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
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "安装失败：$InstallStage ($ChildResult)。用户数据未删除。备份：$BackupRoot"
  SetErrorLevel $R6
  Quit
done:
  StrCpy $InstallStage "complete"
  StrCpy $ChildResult "0"
  Call RecordInstallStage
SectionEnd

Function un.onInit
  ; Validate the caller-supplied path against the fixed product path and ARP.
  ; Do not normalize an unrelated path into an authorized uninstall.
  SetRegView 64
  StrCmp $INSTDIR "$PROGRAMFILES64\Cree IME" 0 wrong_path
  ClearErrors
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "InstallLocation"
  IfErrors wrong_path
  StrCmp $R0 $INSTDIR 0 wrong_path
  IfFileExists "$INSTDIR\CreeIMESetup.exe" 0 wrong_path
  Return
wrong_path:
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Invalid Cree IME uninstall location. No files were removed."
  SetErrorLevel 20
  Quit
FunctionEnd

Section "Uninstall"
  ; Do not force-close a settings window that may be saving a file.
  nsExec::ExecToStack 'tasklist.exe /FI "IMAGENAME eq CreeIMESettings.exe" /FO CSV /NH'
  Pop $R0
  Pop $R1
  ${If} $R0 != 0
    Goto settings_open
  ${EndIf}
  ${UnStrStr} $R2 $R1 "CreeIMESettings.exe"
  StrCmp $R2 "" 0 settings_open
  DetailPrint "Stopping Cree IME service"
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEServer.exe" /quit' $R0
  IfErrors stop_failed
  StrCmp $R0 "0" 0 stop_failed
  DetailPrint "Unregistering Cree IME native components"
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /u' $R0
  IfErrors native_failed
  StrCmp $R0 "0" 0 native_failed
  SetRegView 64
  DeleteRegValue HKLM "${RUNKEY}" "CreeIMEServer"
  SetRegView 32
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetRegView 64
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetShellVarContext all
  Delete "$DESKTOP\Cree IME.lnk"
  RMDir /r "$SMPROGRAMS\Cree IME"
  SetOutPath "$TEMP"
  RMDir /r /REBOOTOK "$INSTDIR"
  ; Preserve %APPDATA%\CreeIME and HKCU preferences.
  SetRegView 64
  ClearErrors
  DeleteRegKey HKLM "${UNINSTALLKEY}"
  IfErrors cleanup_failed
  SetErrorLevel 0
  Goto finished
settings_open:
  StrCpy $R1 24
  IfSilent +2
  MessageBox MB_OK|MB_ICONINFORMATION "请先关闭 Cree IME 设置窗口，再卸载。"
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
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Cree IME uninstall failed (stage $R1)."
  SetErrorLevel $R1
  Quit
finished:
SectionEnd
