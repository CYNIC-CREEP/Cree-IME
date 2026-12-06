"""Source-level regression contracts, not a replacement for Windows runtime tests."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
def read(p):return (ROOT/p).read_text(encoding="utf-8-sig")
class Contracts(unittest.TestCase):
 def test_settings_navigation(self):
    home=read("settings/src/pages/Home.vue")
    about=read("settings/src/pages/About.vue")
    lex=read("settings/src/pages/Lexicon.vue")
    self.assertNotIn("system_input_status",home)
    self.assertEqual(home.split('class="tiles"')[1].count("<button"),4)
    self.assertIn("system_input_status",about)
    self.assertNotIn("刷新系统状态",about)
    self.assertNotIn("Windows 登录偏好",about)
    self.assertNotIn("学习词频管理",lex)
    self.assertNotIn("action:'dictionary'",about+lex)
    self.assertNotIn("action:'sync'",about+lex)
    self.assertIn('class="transfer-controls"',lex)
    self.assertEqual(lex.count('class="primary maintenance-action"'),2)
    self.assertIn('@click="backupVocab">备份',lex)
 def test_dpi_anchor(self):
    panel=read("weasel/WeaselUI/WeaselPanel.cpp")
    self.assertNotIn("m_inputPos.bottom = y",panel)
    self.assertIn("m_anchorMonitor = monitor",panel)
    self.assertIn("if (m_refreshing || m_painting) return",panel)
    self.assertGreaterEqual(panel.count("m_anchorMonitor ? m_anchorMonitor"),2)
    self.assertIn("SUCCEEDED(GetDpiForMonitor",panel)
 def test_native_unicode_and_ensure(self):
    import xml.etree.ElementTree as ET
    manifest=ET.fromstring(read("weasel/resource/cree-utf8.manifest"))
    self.assertEqual(manifest.find(".//{http://schemas.microsoft.com/SMI/2019/WindowsSettings}activeCodePage").text,"UTF-8")
    for project in ("WeaselServer","WeaselDeployer"):
        xml=ET.fromstring(read(f"weasel/{project}/{project}.vcxproj"))
        ns={"m":"http://schemas.microsoft.com/developer/msbuild/2003"}
        groups=xml.findall(".//m:Manifest",ns)
        self.assertGreaterEqual(len(groups),4)
        for group in groups:
            self.assertIn("cree-utf8.manifest",group.find("m:AdditionalManifestFiles",ns).text)
    w=read(".github/workflows/cree-windows.yml")
    self.assertLess(w.index("run: ./scripts/ci-rime-unicode.ps1\n"),w.index("Compile Boost and native input method"))
    self.assertIn("ci-rime-unicode.ps1 -VerifyBuilt",w)
    s=read("scripts/ci-upgrade-smoke.ps1")
    self.assertIn("$original.HasExited",s)
    self.assertIn("$actual[0].StartTime -ne $startedBefore",s)
    self.assertIn("$ensure.Dispose()",s)
    self.assertIn("Assert-SameServer 'after readiness'",s)
    self.assertIn("OpenMutexW(SYNCHRONIZE,FALSE,instance.c_str())",read("weasel/WeaselServer/WeaselServer.cpp"))
 def test_upgrade_gates(self):
    w=read(".github/workflows/cree-windows.yml")
    s=read("scripts/ci-upgrade-smoke.ps1")
    self.assertIn("needs: [install, upgrade, coexistence, installer-ui]",w)
    self.assertIn("scenario: [fresh, upgrade]",w)
    self.assertIn("run: 47592665811",w)
    self.assertIn("run: 47621052349",w)
    self.assertIn("run-id: 47621052349",w)
    self.assertIn("--ci-model-test",s)
    self.assertIn("--learn-mor",s)
    self.assertIn("--mor-upgrade",s)
    self.assertIn("Assert-ProtectedModel",s)
    self.assertIn("--diagnose-ranking",s)
    self.assertIn("deployed_revision=v020",s)
    self.assertEqual(s.count("Stop-Transcript"),1)
    self.assertIn("throw 'stage tests failed'",w)
if __name__=="__main__":unittest.main(verbosity=2)
