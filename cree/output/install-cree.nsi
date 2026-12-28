Unicode true
!include "MUI2.nsh"
!include "WinMessages.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
!include "StrFunc.nsh"
${UnStrStr}
${StrStr}
Name "Cree IME V0.42 Beta"
OutFile "archives\Cree-IME-V0.42-Setup.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "0.0.42.0"
VIAddVersionKey "ProductName" "Cree IME"
VIAddVersionKey "FileVersion" "0.0.42.0"
VIAddVersionKey "FileDescription" "Cree IME V0.42 Beta installer"
!define MUI_ICON "cree-installer.ico"
!define MUI_UNICON "cree-installer.ico"
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
Var UpgradeFrom
Var UpgradeGuard
Var InPlace
Var BackupRoot
Var InstallStage
Var ChildResult
Var StageDir
Var PreviousDir
Var LogDir
Var WelcomeMessage
Var FinishMessage
Var ProgressHandle
Var LayoutPage
Var LayoutTitle
Var LayoutText
Var LayoutFont
Var LayoutLogo
Var LayoutLogoBitmap
Var LayoutCompactDelta
Var InstallParent
Var PathMode
ManifestDPIAware true
!define MUI_ABORTWARNING
BrandingText "Cree IME"
!define MUI_BGCOLOR "FFFFFF"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "cree-header.bmp"
!define MUI_HEADERIMAGE_BITMAP_STRETCH AspectFitHeight
!define MUI_TEXTCOLOR "243447"
!define MUI_WELCOMEFINISHPAGE_BITMAP "cree-finish.bmp"
SetFont "Microsoft YaHei UI" 9
!define MUI_WELCOMEPAGE_TITLE_3LINES
!define MUI_WELCOMEPAGE_TITLE "Cree IME"
!define MUI_WELCOMEPAGE_TEXT "$WelcomeMessage"
!define MUI_FINISHPAGE_TITLE_3LINES
!define MUI_FINISHPAGE_TITLE "Cree IME 已就绪"
!define MUI_FINISHPAGE_TEXT "$FinishMessage"
!define MUI_INSTFILESPAGE_PROGRESSBAR smooth
ShowInstDetails hide
!define MUI_PAGE_CUSTOMFUNCTION_SHOW LayoutWelcome
!define MUI_PAGE_CUSTOMFUNCTION_DESTROYED RestoreBrandPage
!insertmacro MUI_PAGE_WELCOME
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipLicenseOnUpgrade
!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipDirectoryOnUpgrade
!define MUI_PAGE_CUSTOMFUNCTION_SHOW ShowDirectory
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE ValidateChosenDirectory
!insertmacro MUI_PAGE_DIRECTORY
!define MUI_PAGE_CUSTOMFUNCTION_SHOW ShowProgress
!insertmacro MUI_PAGE_INSTFILES
!define MUI_PAGE_CUSTOMFUNCTION_SHOW LayoutFinish
!define MUI_PAGE_CUSTOMFUNCTION_DESTROYED RestoreBrandPage
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function LayoutWelcome
  StrCpy $LayoutPage $mui.WelcomePage
  StrCpy $LayoutTitle $mui.WelcomePage.Title
  StrCpy $LayoutText $mui.WelcomePage.Text
  Call LayoutBrandPage
  Call DrawBrandLogo
  Call CompactBrandPage
FunctionEnd

Function LayoutFinish
  StrCpy $LayoutPage $mui.FinishPage
  StrCpy $LayoutTitle $mui.FinishPage.Title
  StrCpy $LayoutText $mui.FinishPage.Text
  Call LayoutBrandPage
  Call DrawBrandLogo
  Call CompactBrandPage
FunctionEnd

; Native MUI2 controls retain their own common white background.
; Relative coordinates use the actual dialog client size at its current DPI.
Function LayoutBrandPage
  Push $0
  Push $1
  Push $2
  Push $3
  Push $4
  Push $5
  Push $6
  Push $7
  Push $8
  Push $9
  StrCpy $0 $LayoutPage
  StrCpy $1 $LayoutTitle
  StrCpy $2 $LayoutText
  StrCmp $0 0 layout_done
  StrCmp $1 0 layout_done
  StrCmp $2 0 layout_done
  System::Call '*(i 0,i 0,i 0,i 0)p.r3'
  StrCmp $3 0 layout_done
  System::Call 'user32::GetClientRect(p r0,p r3)i.r4'
  StrCmp $4 0 layout_free
  System::Call '*$3(i .r4,i .r5,i .r6,i .r7)'
  ${If} $6 > 0
  ${AndIf} $7 > 0
    StrCmp $LayoutFont "" 0 layout_font_ready
    CreateFont $LayoutFont "Microsoft YaHei UI" 16 700
layout_font_ready:
    SendMessage $1 ${WM_SETFONT} $LayoutFont 1
    IntOp $4 $6 * 37
    IntOp $4 $4 / 100
    IntOp $5 $7 * 17
    IntOp $5 $5 / 100
    IntOp $8 $6 * 55
    IntOp $8 $8 / 100
    IntOp $9 $7 * 11
    IntOp $9 $9 / 100
    System::Call 'user32::MoveWindow(p r1,i r4,i r5,i r8,i r9,i 1)i'
    IntOp $5 $7 * 30
    IntOp $5 $5 / 100
    IntOp $8 $6 * 55
    IntOp $8 $8 / 100
    IntOp $9 $7 * 49
    IntOp $9 $9 / 100
    System::Call 'user32::MoveWindow(p r2,i r4,i r5,i r8,i r9,i 1)i'
  ${EndIf}
layout_free:
  System::Free $3
layout_done:
  Pop $9
  Pop $8
  Pop $7
  Pop $6
  Pop $5
  Pop $4
  Pop $3
  Pop $2
  Pop $1
  Pop $0
FunctionEnd


; Only the welcome/finish pages shrink. License, directory and progress retain
; their original dimensions. Restore on page destruction, including Back.
!macro CreeShiftFooter ID
  GetDlgItem $0 $HWNDPARENT ${ID}
  StrCmp $0 0 +6
  System::Call 'user32::GetWindowRect(p r0,p r1)i.r2'
  System::Call 'user32::MapWindowPoints(p 0,p $HWNDPARENT,p r1,i 2)i'
  System::Call '*$1(i .r3,i .r4,i .r5,i .r6)'
  IntOp $4 $4 + $7
  System::Call 'user32::SetWindowPos(p r0,p 0,i r3,i r4,i 0,i 0,i 0x15)i'
!macroend

Function ShiftBrandFooter
  !insertmacro CreeShiftFooter 1
  !insertmacro CreeShiftFooter 2
  !insertmacro CreeShiftFooter 3
  !insertmacro CreeShiftFooter 1035
  !insertmacro CreeShiftFooter 1045
  !insertmacro CreeShiftFooter 1028
  !insertmacro CreeShiftFooter 1256
FunctionEnd

Function CompactBrandPage
  StrCmp $LayoutCompactDelta "" 0 compact_done
  Push $0
  Push $1
  Push $2
  Push $3
  Push $4
  Push $5
  Push $6
  Push $7
  System::Call '*(i 0,i 0,i 0,i 0)p.r1'
  StrCmp $1 0 compact_pop
  System::Call 'user32::GetClientRect(p $LayoutPage,p r1)i.r2'
  StrCmp $2 0 compact_free
  System::Call '*$1(i .r3,i .r4,i .r5,i .r6)'
  IntOp $7 $6 / 5
  IntOp $6 $6 - $7
  System::Call 'user32::SetWindowPos(p $LayoutPage,p 0,i 0,i 0,i r5,i r6,i 0x16)i.r2'
  StrCmp $2 0 compact_free
  StrCpy $LayoutCompactDelta $7
  IntOp $7 0 - $7
  Call ShiftBrandFooter
  System::Call 'user32::GetWindowRect(p $HWNDPARENT,p r1)i.r2'
  StrCmp $2 0 compact_free
  System::Call '*$1(i .r3,i .r4,i .r5,i .r6)'
  IntOp $5 $5 - $3
  IntOp $6 $6 - $4
  IntOp $6 $6 + $7
  System::Call 'user32::SetWindowPos(p $HWNDPARENT,p 0,i 0,i 0,i r5,i r6,i 0x16)i'
compact_free:
  System::Free $1
compact_pop:
  Pop $7
  Pop $6
  Pop $5
  Pop $4
  Pop $3
  Pop $2
  Pop $1
  Pop $0
compact_done:
FunctionEnd

Function RestoreBrandPage
  Call FreeBrandLogo
  StrCmp $LayoutCompactDelta "" restore_done
  Push $0
  Push $1
  Push $2
  Push $3
  Push $4
  Push $5
  Push $6
  Push $7
  System::Call '*(i 0,i 0,i 0,i 0)p.r1'
  StrCmp $1 0 restore_pop
  StrCpy $7 $LayoutCompactDelta
  System::Call 'user32::GetWindowRect(p $HWNDPARENT,p r1)i.r2'
  StrCmp $2 0 restore_free
  System::Call '*$1(i .r3,i .r4,i .r5,i .r6)'
  IntOp $5 $5 - $3
  IntOp $6 $6 - $4
  IntOp $6 $6 + $7
  System::Call 'user32::SetWindowPos(p $HWNDPARENT,p 0,i 0,i 0,i r5,i r6,i 0x16)i'
  Call ShiftBrandFooter
restore_free:
  System::Free $1
restore_pop:
  StrCpy $LayoutCompactDelta ""
  Pop $7
  Pop $6
  Pop $5
  Pop $4
  Pop $3
  Pop $2
  Pop $1
  Pop $0
restore_done:
FunctionEnd

Function FreeBrandLogo
  StrCmp $LayoutLogo "" +3
  System::Call 'user32::DestroyWindow(p $LayoutLogo)i'
  StrCpy $LayoutLogo ""
  StrCmp $LayoutLogoBitmap "" +3
  System::Call 'gdi32::DeleteObject(p $LayoutLogoBitmap)i'
  StrCpy $LayoutLogoBitmap ""
FunctionEnd

; Separate square icon from the wizard bitmap and dialog height.
Function DrawBrandLogo
  Call FreeBrandLogo
  Push $0
  Push $1
  Push $2
  Push $3
  Push $4
  Push $5
  Push $6
  Push $7
  Push $8
  Push $9
  InitPluginsDir
  File "/oname=$PLUGINSDIR\cree-wizard-logo.bmp" "cree-wizard-logo.bmp"
  System::Call '*(i 0,i 0,i 0,i 0)p.r1'
  StrCmp $1 0 logo_pop
  System::Call 'user32::GetClientRect(p $LayoutPage,p r1)i.r2'
  StrCmp $2 0 logo_free
  System::Call '*$1(i .r3,i .r4,i .r5,i .r6)'
  IntOp $8 $5 * 14
  IntOp $8 $8 / 100
  IntOp $4 $5 * 17
  IntOp $4 $4 / 100
  IntOp $7 $8 / 2
  IntOp $4 $4 - $7
  IntOp $5 $6 * 17
  IntOp $5 $5 / 100
  System::Call 'user32::LoadImageW(p 0,w "$PLUGINSDIR\cree-wizard-logo.bmp",i 0,i r8,i r8,i 0x2010)p.r9'
  StrCmp $9 0 logo_free
  StrCpy $LayoutLogoBitmap $9
  System::Call 'user32::CreateWindowExW(i 0,w "STATIC",w "",i 0x5000000E,i r4,i r5,i r8,i r8,p $LayoutPage,p 4901,p 0,p 0)p.r0'
  StrCmp $0 0 logo_failed
  StrCpy $LayoutLogo $0
  SendMessage $LayoutLogo 0x0172 0 $LayoutLogoBitmap
  Goto logo_free
logo_failed:
  Call FreeBrandLogo
logo_free:
  System::Free $1
logo_pop:
  Pop $9
  Pop $8
  Pop $7
  Pop $6
  Pop $5
  Pop $4
  Pop $3
  Pop $2
  Pop $1
  Pop $0
FunctionEnd

Function ShowProgress
  Push $0
  FindWindow $0 "#32770" "" $HWNDPARENT
  GetDlgItem $ProgressHandle $0 1004
  Pop $0
  StrCmp $UpgradeFrom "" installing
  !insertmacro MUI_HEADER_TEXT "正在更新 Cree IME" "保留用户设置、词库与学习记录"
  Return
installing:
  !insertmacro MUI_HEADER_TEXT "正在安装 Cree IME" "安装原生输入组件并部署输入方案"
FunctionEnd

Function BeginIndeterminate
  IfSilent marquee_done
  StrCmp $ProgressHandle "0" marquee_done
  StrCmp $ProgressHandle "" marquee_done
  Push $0
  Push $1
  StrCpy $0 $ProgressHandle
  System::Call 'user32::GetWindowLongW(p r0, i -16)i.r1'
  IntOp $1 $1 | 0x08
  System::Call 'user32::SetWindowLongW(p r0, i -16, i r1)i'
  SendMessage $0 0x040A 1 35
  Pop $1
  Pop $0
marquee_done:
FunctionEnd

Function EndIndeterminate
  IfSilent marquee_stop_done
  StrCmp $ProgressHandle "0" marquee_stop_done
  StrCmp $ProgressHandle "" marquee_stop_done
  Push $0
  Push $1
  StrCpy $0 $ProgressHandle
  SendMessage $0 0x040A 0 0
  System::Call 'user32::GetWindowLongW(p r0, i -16)i.r1'
  IntOp $1 $1 & 0xFFFFFFF7
  System::Call 'user32::SetWindowLongW(p r0, i -16, i r1)i'
  Pop $1
  Pop $0
marquee_stop_done:
FunctionEnd

; Header reflects actual stage transitions, never manufactured percentages.
!macro CreeStage TITLE TEXT
  ${IfNot} ${Silent}
    !insertmacro MUI_HEADER_TEXT "${TITLE}" "${TEXT}"
  ${EndIf}
!macroend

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

Function SkipLicenseOnUpgrade
  StrCmp $UpgradeFrom "" show_license
  Abort
show_license:
FunctionEnd

Function SkipDirectoryOnUpgrade
  StrCmp $UpgradeFrom "" directory_show
  Abort
directory_show:
FunctionEnd

Function ShowDirectory
  !insertmacro MUI_HEADER_TEXT "选择安装目录" "请选择受保护的本地程序文件夹中的新目录"
FunctionEnd

Function ValidateChosenDirectory
  StrCpy $PathMode "Fresh"
  Call ValidateProgramPath
  StrCmp $ChildResult "0" chosen_ok
  MessageBox MB_OK|MB_ICONSTOP "请选择本地固定 NTFS 磁盘上受保护程序文件夹内的新目录。不能使用系统目录、用户目录、现有文件夹或链接目录。"
  Abort
chosen_ok:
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
  ; Beta: ordinary double-click installation, with the same isolation checks.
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
  SetErrorLevel 21
  Quit
existing:
  SetErrorLevel 2
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "检测到不支持升级的版本或安装残留。请正常卸载旧版，必要时重启。"
  Abort
allowed:
  ; Never merge two distinct files silently. Fail before stopping the old service.
  IfFileExists "$APPDATA\CreeIME\weasel.custom.yaml" 0 +2
  IfFileExists "$APPDATA\CreeIME\cree.custom.yaml" profile_conflict
  IfFileExists "$APPDATA\CreeIME\cree-template-history.json" 0 +2
  IfFileExists "$APPDATA\CreeIME\cree-template-index.json" profile_conflict
  Goto profile_ready
profile_conflict:
  SetErrorLevel 22
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Cree IME 用户目录中同时存在新旧配置或模板索引。两份文件均已保留，请先核对并合并后再运行安装程序。"
  Abort
profile_ready:
  StrCmp $UpgradeFrom "" fresh_copy
  StrCpy $WelcomeMessage "从 $UpgradeFrom 更新至 V0.42 Beta。$\r$\n$\r$\n将备份并保留词库、学习记录及个性化设置。更新时会自动关闭设置窗口，请先保存编辑内容。"
  StrCpy $FinishMessage "更新完成，输入服务已通过就绪检查。$\r$\n$\r$\nWin + Space 切换输入法。若旧应用仍加载旧组件，请重新打开该应用。"
  Return
fresh_copy:
  StrCpy $WelcomeMessage "安装 Cree IME V0.42 Beta。$\r$\n$\r$\n安装原生输入组件并部署输入方案。其他输入法的独立配置不受影响。"
  StrCpy $FinishMessage "安装完成，输入服务已通过就绪检查。$\r$\n$\r$\nWin + Space 切换至 Cree IME，开始输入。"
FunctionEnd

Section "Cree IME"
  StrCmp $UpgradeFrom "" check_fresh_path
  ; Re-check the registered path immediately before any update operation.
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "InstallLocation"
  StrCmp $R0 $INSTDIR +3
  SetErrorLevel 20
  Quit
  StrCpy $PathMode "Installed"
  Goto validate_before_install
check_fresh_path:
  StrCpy $PathMode "Fresh"
validate_before_install:
  Call ValidateProgramPath
  StrCmp $ChildResult "0" path_validated
  StrCmp $ChildResult "path-validator-execution-failed" 0 +3
  SetErrorLevel 21
  Quit
  SetErrorLevel 20
  Quit
path_validated:
  ${GetParent} "$INSTDIR" $InstallParent
  StrCmp $UpgradeFrom "" install_new
  StrCpy $InstallStage "upgrade-stop-and-backup"
  !insertmacro CreeStage "正在更新" "备份用户数据并检查旧版本"
  Call BeginIndeterminate
  DetailPrint "检查旧版本及运行状态"
  ; Guard also recognized by V0.15 TSF clients during file replacement.
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "CreeIMEDeployerExclusiveMutex") p.r9 ?e'
  Pop $R8
  ; System plug-in r9 maps to NSIS $9, not $R9.
  StrCpy $UpgradeGuard $9
  StrCmp $9 "0" upgrade_failed
  StrCmp $R8 "183" guard_busy
  ; The service can exist before it starts listening. Wait for exactly this
  ; installation's settings and server in the current session, never kill them.
  StrCpy $InstallStage "upgrade-close-apps"
  DetailPrint "正在等待设置窗口及输入服务退出"
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File /oname=cree-prepare-upgrade.ps1 "..\..\scripts\prepare-upgrade.ps1"
  File /oname=idle-settings.cs "..\..\scripts\idle-settings.cs"
prepare_running:
  nsExec::Exec /TIMEOUT=45000 '"$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\cree-prepare-upgrade.ps1" -Target "$INSTDIR"'
  Pop $R0
  StrCmp $R0 "0" old_service_stopped
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  IfSilent upgrade_cancel
  StrCpy $R1 "无法确认旧程序状态。请关闭 Cree IME 后重试。"
  StrCmp $R0 "11" 0 +2
  StrCpy $R1 "设置窗口仍在使用。请保存编辑内容，等待下载或部署结束，关闭设置后重试。"
  StrCmp $R0 "15" 0 +2
  StrCpy $R1 "无法加载后台退出检查。请先保存工作，注销并重新登录 Windows 后直接更新。"
  StrCmp $R0 "14" 0 +2
  StrCpy $R1 "设置窗口已关闭，但后台进程尚未退出。请等待任务结束后重试。若仍未退出，请保存工作，注销并重新登录 Windows 后再更新。"
  StrCmp $R0 "12" 0 +2
  StrCpy $R1 "输入服务尚未退出。请等待它完成启动或当前任务，然后重试。"
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "$R1" IDRETRY prepare_running
upgrade_cancel:
  Call EndIndeterminate
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  Abort
old_service_stopped:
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
  Call EndIndeterminate
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  IfSilent +2
  MessageBox MB_OK|MB_ICONINFORMATION "输入法正在部署，请结束当前操作后重试。"
  Abort
upgrade_failed:
  Call EndIndeterminate
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  Call ReleaseUpgradeGuard
  SetErrorLevel 4
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "升级未完成。请关闭相关程序，必要时重启后重试。用户数据保留；若旧版已卸载，可重新安装旧版。"
  Abort
install_new:
  Call EndIndeterminate
  !insertmacro CreeStage "正在安装" "正在解压程序文件"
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
  StrCpy $R7 20
swap_old_retry:
  StrCpy $R0 "rename-old-program-directory"
  ClearErrors
  Rename "$INSTDIR" "$PreviousDir"
  IfErrors 0 swap_new
  IntOp $R7 $R7 - 1
  StrCmp $R7 "0" failed
  Sleep 250
  Goto swap_old_retry
swap_new:
  StrCpy $R0 "activate-staged-program-directory"
  ClearErrors
  Rename "$StageDir" "$INSTDIR"
  IfErrors swap_rollback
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
  StrCpy $R0 "activate-staged-program-directory; old-directory-restored"
  Goto failed
swap_rollback_failed:
  StrCpy $R0 "activate-staged-program-directory; restore-failed"
  Goto failed
program_ready:
  Call BeginIndeterminate
  !insertmacro CreeStage "正在配置" "验证并更新原生输入组件"
  StrCpy $InstallStage "write-install-metadata"
  StrCpy $R0 "write-uninstall-registry"
  ClearErrors
  SetOutPath "$INSTDIR"
  IfErrors failed
  SetRegView 64
  ; Existing ARP version stays old until readiness passes, permitting repair retry.
  StrCmp $InPlace "1" arp_common
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.42 Beta"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.42"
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
  !insertmacro CreeStage "正在配置" "迁移用户配置及内置模板"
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
  !insertmacro CreeStage "正在部署" "正在应用输入方案，请稍候"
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
  !insertmacro CreeStage "正在验证" "启动输入服务并检查就绪状态"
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
  !insertmacro CreeStage "正在验证" "检查原生组件更新状态"
  nsExec::ExecToStack /TIMEOUT=30000 '"$INSTDIR\CreeIMESettings.exe" --native-audit'
  Pop $R0
  Pop $R1
  StrCpy $ChildResult $R0
  Call RecordInstallStage
  StrCmp $R0 "5" failed
  StrCmp $R0 "3" native_pending
  StrCmp $R0 "0" native_checked
  StrCpy $FinishMessage "安装与服务检查已完成。部分进程的组件版本无法确认。请在关于页检查原生组件；若输入异常，保存内容后重启对应应用或 Windows。"
  Goto native_audit_done
native_pending:
  StrCpy $FinishMessage "安装已完成，但发现旧组件或旧 IMM 文件。请在关于页检查具体应用，保存内容后退出并重开；必要时重启 Windows。"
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
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.42 Beta"
  IfErrors failed
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.42"
  IfErrors failed
  StrCmp $InPlace "1" 0 done
  Delete "$INSTDIR\cree-upgrade-baseline\custom_phrase.dict.yaml"
  RMDir "$INSTDIR\cree-upgrade-baseline"
  ; Scope cleanup to this transaction and the verified, pristine prior release.
  StrCmp $UpgradeFrom "V0.41" +6
  StrCmp $UpgradeFrom "V0.40" +5
  StrCmp $UpgradeFrom "V0.39" +4
  StrCmp $UpgradeFrom "V0.38" +3
  StrCmp $UpgradeFrom "V0.37" +2
  StrCmp $UpgradeFrom "V0.36" 0 keep_previous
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
  Call EndIndeterminate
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
  StrCmp $InstallStage "native-component-audit" 0 +2
  StrCpy $R6 39
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "安装未完成。$\r$\n$\r$\n阶段：$InstallStage$\r$\n结果：$ChildResult$\r$\n$\r$\n用户数据未删除。备份：$BackupRoot$\r$\n旧程序：$PreviousDir"
  SetErrorLevel $R6
  Quit
done:
  Call EndIndeterminate
  !insertmacro CreeStage "安装完成" "请查看原生组件更新状态"
  StrCpy $InstallStage "complete"
  StrCpy $ChildResult "0"
  Call RecordInstallStage
SectionEnd

Function un.onInit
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
  Return
wrong_path:
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Invalid Cree IME uninstall location. No files were removed."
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
  ; Delete only installer-owned shared data. A modified or unknown file is preserved.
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
  IfSilent +2
  MessageBox MB_OK|MB_ICONINFORMATION "$R2"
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
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Cree IME uninstall failed (stage $R1)."
  SetErrorLevel $R1
  Quit
finished:
SectionEnd
