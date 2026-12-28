"""Actual pinned dictionary/algebra fixture validation, not engine accuracy."""
from pathlib import Path
import sys, tempfile, shutil, unittest
from ruamel.yaml import YAML
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
from pinyin_correction import build_profiles, MARKER, BASIC, ENHANCED, UV_RULES, install_aliases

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
        strict = result['basic_strict']['__append']
        self.assertEqual(strict[:len(base)],base)
        self.assertEqual(len(strict)-len(base),len(BASIC))
        self.assertEqual(basic,strict+list(UV_RULES))
        self.assertEqual(result['enhanced_strict']['__append'],strict+enhanced[len(basic):])
        for rule in UV_RULES:
            self.assertTrue(rule.startswith('fuzz/^'),rule)
            self.assertIn(rule,enhanced)
            self.assertNotIn(rule,strict)
            self.assertNotIn(rule,result['enhanced_strict']['__append'])
        self.assertIn('fuzz/^([nl])u$/$1v/',basic)
        self.assertIn('fuzz/^([nl])v$/$1u/',basic)
        self.assertEqual(len(enhanced)-len(basic),len(ENHANCED))
        self.assertIn('fuzz/^tian$/tain/',basic)
        self.assertNotIn('fuzz/^hao$/hap/',basic)
        self.assertIn('fuzz/^hao$/hap/',enhanced)
        self.assertIn('fuzz/^chang$/chsng/',enhanced)
        self.assertEqual((data/'wanxiang_algebra.yaml').read_bytes(),original)
        self.assertEqual((data/'dicts/zi.dict.yaml').read_bytes(),words)
        self.assertEqual(read(data/'cree_pinyin_algebra.yaml'),result)
 def test_uv_only_expands_syllables(self):
    import re
    def variants(word):
        out=set()
        for rule in UV_RULES:
            _,pattern,replace,_=rule.split('/')
            if re.fullmatch(pattern,word):
                for i in (1,2):
                    replace=replace.replace('$'+str(i),r'\g<'+str(i)+'>')
                out.add(re.sub(pattern,replace,word))
        return out
    for original,alias in (('lu','lv'),('lv','lu'),('nv','nu'),('nu','nv'),
                           ('xue','xve'),('shui','shvi'),('kuai','kvai'),
                           ('guang','gvang'),('you','yov'),('wu','wv')):
        self.assertIn(alias,variants(original))
    for untouched in ('user','volume','/bq','URL','U4E00','V2','nihao'):
        self.assertFalse(variants(untouched))

 def test_translator_does_not_replace_slash_support(self):
    y=YAML(typ='safe')
    schema=y.load((ROOT/'wanxiang/wanxiang.schema.yaml').read_text(encoding='utf8'))
    original = list(schema['engine']['translators'])
    install_aliases(schema)
    updated = schema['engine']['translators']
    self.assertEqual(updated[0], 'lua_translator@*cree.quick_expression')
    self.assertEqual(updated[1:],original)
    self.assertIn('lua_translator@*wanxiang.super_symbols',updated)
    self.assertIn('lua_filter@*cree.uv_priority',schema['engine']['filters'])

if __name__=='__main__':unittest.main(verbosity=2)
