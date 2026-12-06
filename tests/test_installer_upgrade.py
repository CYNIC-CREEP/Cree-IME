"""Static contracts for the actual installer; Windows execution remains mandatory."""
from pathlib import Path
import re
import unittest
N=(Path(__file__).resolve().parents[1]/"weasel/output/install-cree.nsi").read_text(encoding="utf-8-sig")
class Installer(unittest.TestCase):
 def test_payload_before_swap(self):
    s=N.split("install_new:\n",1)[1].split("program_ready:\n",1)[0]
    self.assertLess(s.index('WriteUninstaller "$StageDir\\uninstall.exe"'),s.index('Rename "$INSTDIR" "$PreviousDir"'))
    self.assertLess(s.index('Rename "$INSTDIR" "$PreviousDir"'),s.index('Rename "$StageDir" "$INSTDIR"'))
    self.assertIn('StrCmp $InPlace "1" 0 extract_payload',s)
    self.assertIn('StrCmp $InPlace "1" 0 program_ready',s)
    self.assertIn('SetOutPath "$TEMP"',s)
    self.assertIn('Rename "$PreviousDir" "$INSTDIR"',s)
 def test_every_file_checked(self):
    s=N.split("extract_payload:\n",1)[1].split("program_ready:\n",1)[0]
    files=re.findall(r'(?m)^  File .+$',s)
    self.assertGreaterEqual(len(files),15)
    for line in files:
      self.assertIn(line+"\n  IfErrors failed",s)
 def test_user_data_and_rollback(self):
    self.assertNotIn('RMDir /r "$APPDATA',N)
    self.assertNotIn('RMDir /r "$PreviousDir"',N)
    self.assertIn('CopyFiles /SILENT "$PLUGINSDIR\\cree-old-data\\custom_phrase.dict.yaml" "$StageDir\\cree-upgrade-baseline"',N)
    self.assertIn('StrCpy $R0 "activate-staged-program-directory; old-directory-restored"',N)
    self.assertIn('StrCpy $R0 "activate-staged-program-directory; restore-failed"',N)
 def test_custom_path_guards(self):
    self.assertIn('!insertmacro MUI_PAGE_DIRECTORY',N)
    self.assertIn('Function SkipDirectoryOnUpgrade',N)
    self.assertIn('StrCpy $INSTDIR $R1',N)
    self.assertIn('GetTempFileName $StageDir "$InstallParent"',N)
    self.assertIn('GetTempFileName $PreviousDir "$InstallParent"',N)
    self.assertIn('Call un.ValidateProgramPath',N)
    self.assertNotIn('RMDir /r /REBOOTOK "$INSTDIR"',N)
 def test_silent_path_guard(self):
    for name in ('ValidateProgramPath','un.ValidateProgramPath'):
      guard=N.split('Function '+name+'\n',1)[1].split('FunctionEnd',1)[0]
      self.assertIn('SetOutPath "$PLUGINSDIR"',guard)
      self.assertIn('nsExec::Exec /TIMEOUT=300000',guard)
      self.assertIn('Pop $0',guard)
      self.assertNotIn('ExecWait',guard)
      self.assertIn('path-validator-execution-failed',guard)
      self.assertIn('cree-path-report.txt',guard)
    self.assertIn('SetErrorLevel 21',N)
    self.assertEqual(N.count(r'$WINDIR\Sysnative\WindowsPowerShell\v1.0\powershell.exe'),2)
    self.assertEqual(N.count('OK: $PathMode; host=x64; PS=5.1'),2)
    guard=(Path(__file__).resolve().parents[1]/'scripts/validate-install-path.ps1').read_text(encoding='utf-8-sig')
    self.assertIn("$env:PSModulePath=[IO.Path]::Combine($PSHOME,'Modules')",guard)
    self.assertIn('[IO.Directory]::GetAccessControl($path,$sections)',guard)
    self.assertIn('[IO.File]::GetAccessControl($path,$sections)',guard)
    self.assertNotIn('Get-Acl -',guard)
    self.assertIn('GetAccessRules($true,$true',guard)
    probe=(Path(__file__).resolve().parents[1]/'scripts/ci-path-guard.ps1').read_text(encoding='utf-8-sig')
    self.assertTrue(probe.rstrip().endswith('exit 0'))
    self.assertIn('if($LASTEXITCODE -ne $want){throw',probe)
    self.assertIn('if($p.ExitCode -ne $expected){throw',probe)
 def test_native_gate(self):
    self.assertLess(N.index('program_ready:'),N.index('CreeIMESetup.exe" /upgrade'))
    self.assertLess(N.index('CreeIMESetup.exe" /upgrade'),N.index('CreeIMESetup.exe" /check-upgrade'))
    self.assertLess(N.index('CreeIMESetup.exe" /check-upgrade'),N.index('--merge-templates'))
    self.assertLess(N.index('--merge-templates'),N.index('CreeIMEDeployer.exe" /deploy'))
    self.assertLess(N.index('CreeIMEDeployer.exe" /deploy'),N.index('CreeIMEServer.exe" /ready'))
 def test_ui_contract(self):
    self.assertIn('ManifestDPIAware true',N)
    self.assertIn('!insertmacro MUI_PAGE_WELCOME',N)
    self.assertIn('!insertmacro MUI_PAGE_FINISH',N)
    self.assertNotIn('SetCtlColors',N)
    self.assertNotIn('Page custom ShowCreeFinish',N)
    self.assertIn('!define MUI_BGCOLOR "FFFFFF"',N)
    self.assertIn('StrCmp $R0 "V0.21" upgrade_check',N)
    self.assertIn('StrCmp $R0 "V0.20" upgrade_check',N)
    self.assertIn('StrCmp $R0 "V0.19" upgrade_check',N)
    self.assertIn('StrCmp $R0 "V0.18" upgrade_check',N)
    self.assertIn('StrCmp $R0 "V0.17" upgrade_check',N)
    self.assertIn('StrCmp $UpgradeFrom "V0.21" inplace_eligible',N)
    self.assertIn('StrCmp $UpgradeFrom "V0.20" inplace_eligible',N)
    self.assertIn('StrCmp $UpgradeFrom "V0.19" inplace_eligible',N)
    self.assertIn('StrCmp $UpgradeFrom "V0.18" inplace_eligible',N)
    self.assertIn('StrCmp $UpgradeFrom "V0.17" inplace_eligible',N)
    self.assertIn('SendMessage $0 0x040A 1 35',N)
    self.assertIn('SendMessage $0 0x040A 0 0',N)
    self.assertLess(N.index('program_ready:'),N.index('Call BeginIndeterminate',N.index('program_ready:')))
    self.assertLess(N.index('/ready'),N.index('StrCpy $InstallStage "complete"'))
    self.assertNotIn('PBM_SETPOS',N)
    self.assertIn("Function LayoutBrandPage",N)
    self.assertIn("Function DrawBrandLogo",N)
    self.assertIn("i r8,i r8,p $LayoutPage",N)
    self.assertIn("MUI_HEADERIMAGE_BITMAP_STRETCH AspectFitHeight",N)
    self.assertIn("user32::MoveWindow(p r2",N)
    self.assertNotIn("wanxiang-lts-zh-hans.gram",N)
if __name__=="__main__":
 unittest.main(verbosity=2)
