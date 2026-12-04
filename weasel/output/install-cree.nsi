Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"
!include "winVer.nsh"
Name "Cree IME V0.03 installation candidate"
OutFile "archives\Cree-IME-V0.03-VM-test.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
VIProductVersion "0.0.3.0"
VIAddVersionKey "ProductName" "Cree IME"
VIAddVersionKey "FileVersion" "0.0.3.0"
VIAddVersionKey "FileDescription" "Cree IME isolated installation candidate"
!define MUI_ICON "..\resource\weasel.ico"
!define PRODUCTKEY "Software\CreeIME\InputMethod"
!define UNINSTALLKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CreeIME"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"
!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  ; Explicit VM-only gate until coexistence, runtime and rollback are tested.
  ${GetParameters} $R0
  ClearErrors
  ${GetOptions} $R0 "/CREE-TEST" $R1
  IfErrors blocked
  ${IfNot} ${IsNativeAMD64}
    Goto blocked
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    Goto blocked
  ${EndIf}
  StrCpy $INSTDIR "$PROGRAMFILES64\Cree IME"
  SetRegView 32
  ReadRegStr $R0 HKLM "${PRODUCTKEY}" "WeaselRoot"
  StrCmp $R0 "" 0 blocked
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 blocked
  SetRegView 64
  ReadRegStr $R0 HKLM "${UNINSTALLKEY}" "UninstallString"
  StrCmp $R0 "" 0 blocked
  IfFileExists "$INSTDIR" blocked
  IfSilent allowed
  MessageBox MB_OKCANCEL|MB_ICONEXCLAMATION "Experimental build. Use only in a disposable Windows VM." IDOK allowed
blocked:
  SetErrorLevel 2
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Blocked: this candidate requires a clean Cree IME installation, Windows x64 and /CREE-TEST."
  Abort
allowed:
FunctionEnd

Section "Cree IME"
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
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayName" "Cree IME V0.03 VM test"
  WriteRegStr HKLM "${UNINSTALLKEY}" "DisplayVersion" "V0.03"
  WriteRegStr HKLM "${UNINSTALLKEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALLKEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALLKEY}" "NoRepair" 1
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /s' $R0
  IfErrors failed
  StrCmp $R0 "0" 0 failed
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
  CreateShortCut "$SMPROGRAMS\Cree IME\Settings.lnk" "$INSTDIR\CreeIMEDeployer.exe"
  CreateShortCut "$SMPROGRAMS\Cree IME\Deploy.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/deploy"
  CreateShortCut "$SMPROGRAMS\Cree IME\Dictionary.lnk" "$INSTDIR\CreeIMEDeployer.exe" "/dict"
  CreateShortCut "$SMPROGRAMS\Cree IME\Uninstall.lnk" "$INSTDIR\uninstall.exe"
  IfSilent done
  Exec '"$INSTDIR\CreeIMEServer.exe"'
  Goto done
failed:
  SetErrorLevel 1
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Registration or deployment failed. Use the Cree IME uninstall entry to clean up this candidate."
  Abort
done:
SectionEnd

Section "Uninstall"
  ; Refuse to recursively delete outside the fixed application directory.
  StrCmp $INSTDIR "$PROGRAMFILES64\Cree IME" 0 unfailed
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMEServer.exe" /quit' $R0
  IfErrors unfailed
  ClearErrors
  ExecWait '"$INSTDIR\CreeIMESetup.exe" /u' $R0
  IfErrors unfailed
  StrCmp $R0 "0" 0 unfailed
  SetRegView 64
  DeleteRegValue HKLM "${RUNKEY}" "CreeIMEServer"
  DeleteRegKey HKLM "${UNINSTALLKEY}"
  SetRegView 32
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetRegView 64
  DeleteRegKey HKLM "${PRODUCTKEY}"
  SetShellVarContext all
  RMDir /r "$SMPROGRAMS\Cree IME"
  SetOutPath "$TEMP"
  RMDir /r /REBOOTOK "$INSTDIR"
  ; Preserve %APPDATA%\CreeIME and HKCU preferences.
  Goto undetected
unfailed:
  SetErrorLevel 1
  IfSilent +2
  MessageBox MB_OK|MB_ICONSTOP "Unregistration failed. Application files retained for recovery."
  Abort
undetected:
SectionEnd
