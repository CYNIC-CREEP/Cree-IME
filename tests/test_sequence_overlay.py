"""Verify the real pinned module, byte preservation and paired hook replacement."""
import sys, tempfile, unittest, shutil
from pathlib import Path
from ruamel.yaml import YAML
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from sequence_overlay import SOURCE, TARGET, NEEDLE, PROBE, install_sequence_overlay

class Overlay(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.data = Path(self.temp.name)
        self.original = (ROOT / 'wanxiang' / SOURCE).read_bytes()
        (self.data / SOURCE).parent.mkdir(parents=True)
        (self.data / SOURCE).write_bytes(self.original)
        self.schema = YAML(typ='rt').load((ROOT / 'wanxiang/wanxiang.schema.yaml').read_text(encoding='utf-8-sig'))
        self.filters = list(self.schema['engine']['filters'])
        self.processors = list(self.schema['engine']['processors'])

    def test_real_overlay(self):
        install_sequence_overlay(self.data, self.schema)
        self.assertEqual((self.data / SOURCE).read_bytes(), self.original)
        generated = (self.data / TARGET).read_bytes()
        nl = b'\r\n' if b'\r\n' in self.original else b'\n'
        inserted = nl + PROBE.replace(b'\n', nl)
        self.assertEqual(generated.count(inserted), 1)
        self.assertEqual(generated.replace(inserted, b'', 1), self.original)
        self.assertEqual(list(self.schema['engine']['processors']), [x.replace('wanxiang.super_sequence*P', 'cree.sequence_v020*P') for x in self.processors])
        self.assertEqual(list(self.schema['engine']['filters']), [x.replace('wanxiang.super_sequence*F', 'cree.sequence_v020*F') for x in self.filters])

    def test_crlf(self):
        self.original = self.original.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        (self.data / SOURCE).write_bytes(self.original)
        self.test_real_overlay()

    def test_changed_upstream_rejected(self):
        (self.data / SOURCE).write_bytes(self.original.replace(NEEDLE, b'-- changed'))
        with self.assertRaises(ValueError):
            install_sequence_overlay(self.data, self.schema)
        self.assertFalse((self.data / TARGET).exists())
        self.assertEqual(list(self.schema['engine']['processors']), self.processors)
        self.assertEqual(list(self.schema['engine']['filters']), self.filters)

    def test_missing_filter_rejected(self):
        self.schema['engine']['filters'].remove('lua_filter@*wanxiang.super_sequence*F')
        with self.assertRaises(ValueError):
            install_sequence_overlay(self.data, self.schema)
        self.assertFalse((self.data / TARGET).exists())
        self.assertEqual(list(self.schema['engine']['processors']), self.processors)
        self.assertEqual((self.data / SOURCE).read_bytes(), self.original)

    def test_existing_overlay_rejected(self):
        (self.data / TARGET).parent.mkdir(parents=True)
        (self.data / TARGET).write_bytes(b'existing')
        with self.assertRaises(ValueError):
            install_sequence_overlay(self.data, self.schema)
        self.assertEqual((self.data / TARGET).read_bytes(), b'existing')
        self.assertEqual(list(self.schema['engine']['processors']), self.processors)

if __name__ == '__main__':
    unittest.main(verbosity=2)
