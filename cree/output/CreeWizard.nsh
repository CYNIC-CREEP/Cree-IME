; The x86 Unicode stub loads this front end only on an interactive launch.
!addplugindir /x86-unicode "..\wizard\bin"
Var Interactive
Var GateHandle
Var GuardTries
Var Rechecked
Var OldStopped
!macro CreeStage STEP TEXT
  ${If} $Interactive == "1"
    CreeWizard::Stage /NOUNLOAD "${STEP}" "${TEXT}"
  ${EndIf}
!macroend
!macro CreeFailure TEXT
  ${If} $Interactive == "1"
    CreeWizard::Finish /NOUNLOAD "error" "${TEXT}"
  ${EndIf}
!macroend
!macro FrontEnd
  StrCpy $Interactive "0"
  IfSilent +2
  StrCpy $Interactive "1"
  SetSilent silent
!macroend
