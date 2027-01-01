"""Build-time regressions for public dictionaries. No installed profile required."""
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from professional import build
from ranking import priority_readings, rows


class DictionaryReadings(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.data = Path(tmp.name)
        folder = self.data / 'dicts'
        folder.mkdir()
        (folder / 'zi.dict.yaml').write_text(
            '调\ttiáo\t9061\n调\tdiào\t13289\n试\tshì\t1079\n'
            '式\tshì\t2721\n知\tzhī\t2215\n识\tshí\t978\n'
            '匙\tshi\t667\n蒸\tzhēng\t100\n馏\tliú\t100\n'
            '远\tyuǎn\t100\n程\tchéng\t100\n', encoding='utf8')
        self.upstream = folder / 'jichu.dict.yaml'
        self.upstream.write_text(
            '调试\ttiáo shì\t8827\n调式\tdiào shì\t4139\n'
            '知识\tzhī shi\t2134\n', encoding='utf8')
        self.source = self.data / 'terms.tsv'

    def test_full_word_requires_correct_reading(self):
        priority = dict(line.split(maxsplit=1)
                        for line in (ROOT / 'presets/chinese_common.txt')
                        .read_text(encoding='utf8').splitlines() if line.strip())
        self.assertIn('调试', priority['tiaoshi'].split())
        with self.assertRaisesRegex(ValueError, 'diaoshi.*调试'):
            priority_readings(self.data, {'diaoshi': ['调试']})
        selected = priority_readings(self.data, {'tiaoshi': ['调试'], 'diaoshi': ['调式']})
        self.assertEqual(selected[('tiaoshi', '调试')], 'tiáo shì')
        self.assertEqual(selected[('diaoshi', '调式')], 'diào shì')

    def test_missing_word_is_not_discarded_silently(self):
        with self.assertRaisesRegex(ValueError, 'yuancheng.*远程'):
            priority_readings(self.data, {'yuancheng': ['远程']})

    def test_valid_polyphone_and_neutral_tone(self):
        old = self.upstream.read_bytes()
        self.source.write_text('调试\ttiáo shì\n知识蒸馏\tzhī shi zhēng liú\n'
                               '远程调试\tyuǎn chéng tiáo shì\n', encoding='utf8')
        self.assertEqual(build(self.data, self.source), 2)
        self.assertEqual(list(rows(self.data / 'cree_professional.dict.yaml')), [
            ['知识蒸馏', 'zhī shi zhēng liú', '100'],
            ['远程调试', 'yuǎn chéng tiáo shì', '100']])
        self.assertEqual(self.upstream.read_bytes(), old)

    def test_secondary_reading_weights_are_bounded(self):
        self.source.write_text('远程调试\tyuǎn chéng tiáo shì\t40\n', encoding='utf8')
        self.assertEqual(build(self.data, self.source), 1)
        self.assertEqual(next(rows(self.data / 'cree_professional.dict.yaml'))[2], '40')
        for weight in ('0', '-1', '101', '', '1.3'):
            with self.subTest(weight=weight):
                self.source.write_text(f'远程调试\tyuǎn chéng tiáo shì\t{weight}\n', encoding='utf8')
                with self.assertRaisesRegex(ValueError, 'Invalid initial weight'):
                    build(self.data, self.source)

    def test_syllables_present_but_on_wrong_characters(self):
        for wrong in ['chéng yuǎn tiáo shì', 'yuǎn chéng tiáo shí', 'shi chéng tiáo shì']:
            with self.subTest(code=wrong):
                self.source.write_text('远程调试\t' + wrong + '\n', encoding='utf8')
                with self.assertRaisesRegex(ValueError, 'Invalid reading for 远程调试'):
                    build(self.data, self.source)
                self.assertFalse((self.data / 'cree_professional.dict.yaml').exists())


if __name__ == '__main__':
    unittest.main()
