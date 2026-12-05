Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
!include "StrFunc.nsh"
${UnStrStr}
${StrStr}
Name "Cree IME V0.15 Beta"
OutFile "archives\Cree-IME-V0.15-Setup.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "0.0.15.0"
VIAddVersionKey "ProductName" "Cree IME"
VIAddVersionKey "FileVersion" "0.0.15.0"
VIAddVersionKey "FileDescription" "Cree IME V0.15 Beta installer"
!define MUI_ICON "..\resource\weasel.ico"
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
Var UpgradeFrom
!define MUI_ABORTWARNING
BrandingText "Cree IME"
!define MUI_BGCOLOR "F4F6FA"
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipLicenseOnUpgrade
!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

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
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "DisplayVersion"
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
  IfSilent allowed
  MessageBox MB_OKCANCEL|MB_ICONINFORMATION "Cree IME V0.15 测试版，支持 Windows 10/11 x64。可与小狼毫共存。实际打字及 Typora 兼容性尚待验证。建议先备份重要输入法数据。继续安装？" IDOK allowed
  SetErrorLevel 3
  Abort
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
  DetailPrint "检查旧版本及运行状态"
  ; Do not force-close a GUI that may be saving user configuration.
  nsExec::ExecToStack '"$SYSDIR\tasklist.exe" /FI "IMAGENAME eq CreeIMESettings.exe" /FO CSV /NH'
  Pop $R0
  Pop $R1
  StrCmp $R0 "0" 0 upgrade_failed
  ${StrStr} $R2 $R1 "CreeIMESettings.exe"
  StrCmp $R2 "" 0 upgrade_failed
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEServer.exe" /quit' $R0
  IfErrors upgrade_failed
  StrCmp $R0 "0" 0 upgrade_failed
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
  DetailPrint "用户备份：$R3"
backup_done:
  InitPluginsDir
  DetailPrint "备份原始内置模板"
  ClearErrors
  CreateDirectory "$PLUGINSDIR\cree-old-data"
  CopyFiles /SILENT "$INSTDIR\data\custom_phrase.dict.yaml" "$PLUGINSDIR\cree-old-data"
  IfErrors upgrade_failed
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
upgrade_failed:
  IfFileExists "$INSTDIR\CreeIMEServer.exe" 0 +2
  Exec '"$INSTDIR\CreeIMEServer.exe"'
  SetErrorLevel 4
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "升级未完成。请关闭相关程序，必要时重启后重试。用户数据保留；若旧版已卸载，可重新安装旧版。"
  Abort
install_new:
  DetailPrint "更新程序文件"
  SetOutPath "$INSTDIR"
  SetOverwrite on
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
  SetOutPath "$INSTDIR"
  ; Write a recoverable uninstall entry before registering native components.
  SetRegView 64
  WriteUninstaller "$INSTDIR\uninstall.exe"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.15 Beta"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.15"
  WriteRegStr HKLM "${UNINSTALLKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALLKEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoRepair" 1
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /s' $R0
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  DetailPrint "迁移用户配置及内置模板"
  ClearErrors
  StrCmp $UpgradeFrom "" migrate_fresh
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --merge-templates "$PLUGINSDIR\cree-old-data\custom_phrase.dict.yaml"' $R0
  Goto migrate_check
migrate_fresh:
  ExecWait '"$INSTDIR\CreeIMESettings.exe" --merge-templates' $R0
migrate_check:
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  DetailPrint "正在应用输入方案"
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEDeployer.exe" /deploy' $R0
  IfErrors failed
  StrCmp $R0 "0" 0 failed
  IfFileExists "$APPDATA\CreeIME\build\wanxiang.schema.yaml" +2
  Goto failed
  SetRegView 64
  WriteRegStr HKLM "${RUNKEY}" "CreeIMEServer" '"$INSTDIR\CreeIMEServer.exe"'
  SetShellVarContext all
  CreateDirectory "$SMPROGRAMS\Cree IME"
  CreateShortCut "$SMPROGRAMS\Cree IME\Cree IME.lnk" "$INSTDIR\CreeIMEServer.exe"
  CreateShortCut "$SMPROGRAMS\Cree IME\Settings.lnk" "$INSTDIR\CreeIMESettings.exe"
  CreateShortCut "$DESKTOP\Cree IME.lnk" "$INSTDIR\CreeIMESettings.exe" "" "$INSTDIR\CreeBrand-v005.ico"
  CreateShortCut "$SMPROGRAMS\Cree IME\Classic Settings.lnk" "$INSTDIR\CreeIMEDeployer.exe"
  CreateShortCut "$SMPROGRAMS\Cree IME\Deploy.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/deploy"
  CreateShortCut "$SMPROGRAMS\Cree IME\Dictionary.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/dict"
  CreateShortCut "$SMPROGRAMS\Cree IME\Uninstall.lnk" "$INSTDIR\uninstall.exe"
  IfSilent done
  Exec '"$INSTDIR\CreeIMEServer.exe"'
  Goto done
failed:
  SetErrorLevel 1
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "注册或部署失败。请通过系统应用列表中的 Cree IME 卸载项进行清理。"
  Abort
done:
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
