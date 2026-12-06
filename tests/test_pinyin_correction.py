"""Actual pinned dictionary/algebra fixture validation, not engine accuracy."""
from pathlib import Path
import sys, tempfile, shutil, unittest
from ruamel.yaml import YAML
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
from pinyin_correction import build_profiles, MARKER, BASIC, ENHANCED

class Correction(unittest.TestCase):
 def test_real_pinned_profiles(self):
    with tempfile.TemporaryDirectory() as tmp:
        data=Path(tmp)
        (data/'dicts').mkdir()
        for name in ('wanxiang_algebra.yaml','dicts/zi.dict.yaml'):
            shutil.copy2(ROOT/'wanxiang'/name,data/name)
        original=(data/'wanxiang_algebra.yaml').read_bytes()
        words=(data/'dicts/zi.dict.yaml').read_bytes()
        y=YAML(typ='rt')
        def read(p):return y.load(p.read_text(encoding='utf-8-sig'))
        def write(p,v):
            with p.open('w',encoding='utf-8',newline='\n') as f:y.dump(v,f)
        base=list(read(data/'wanxiang_algebra.yaml')['base']['全拼']['__append'])
        result=build_profiles(data,read,write)
        off=result['off']['__append']
        basic=result['basic']['__append']
        enhanced=result['enhanced']['__append']
        self.assertEqual(off,base[:base.index(MARKER)+1])
        self.assertEqual(basic[:len(base)],base)
        self.assertEqual(enhanced[:len(basic)],basic)
        self.assertEqual(len(basic)-len(base),len(BASIC))
        self.assertEqual(len(enhanced)-len(basic),len(ENHANCED))
        self.assertIn('fuzz/^tian$/tain/',basic)
        self.assertNotIn('fuzz/^hao$/hap/',basic)
        self.assertIn('fuzz/^hao$/hap/',enhanced)
        self.assertIn('fuzz/^chang$/chsng/',enhanced)
        self.assertEqual((data/'wanxiang_algebra.yaml').read_bytes(),original)
        self.assertEqual((data/'dicts/zi.dict.yaml').read_bytes(),words)
        self.assertEqual(read(data/'cree_pinyin_algebra.yaml'),result)
if __name__=='__main__':unittest.main(verbosity=2)
