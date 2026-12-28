Unicode true
RequestExecutionLevel user
ManifestDPIAware true
!addplugindir /x86-unicode "..\wizard\bin"
Name "Cree IME preview"
OutFile "archives\CreeWizardProbe.exe"
InstallDir "$PROGRAMFILES64\Cree IME"
Icon "cree-installer.ico"
Function .onInit
  SetSilent silent
  CreeWizard::Open /NOUNLOAD "fresh" "" "$INSTDIR"
  Pop $0
  StrCmp $0 "" cancelled
  Return
cancelled:
  SetErrorLevel 1
  Quit
FunctionEnd
Section
  CreeWizard::Stage /NOUNLOAD "25" "正在解压程序文件"
  Sleep 1250
  CreeWizard::Stage /NOUNLOAD "65" "正在应用输入方案"
  Sleep 1200
  CreeWizard::Stage /NOUNLOAD "90" "正在检查输入服务"
  Sleep 1100
  CreeWizard::Finish /NOUNLOAD "ok" "界面预览完成。未安装输入法，也没有更改系统设置。"
  SetErrorLevel 0
SectionEnd
