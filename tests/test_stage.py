"""Static integration tests; not a Windows runtime test."""
import sys, unittest, json, hashlib, re
from pathlib import Path
R=Path(__file__).resolve().parents[1]; sys.path.insert(0,str(R/'scripts'))
from stage_data import read, records, digest, OUT, BASE, PRESETS
def unpack_phrases(path):
  rows={}
  for line in path.read_text(encoding="utf-8").splitlines()[1:1010]:
    for row in json.loads(line.rstrip(",")).splitlines():
      if not row:continue
      code,words=row.split(":",1)
      if code in rows:raise ValueError("duplicate code")
      rows[code]=words.split("\t")
  return rows
class Stage(unittest.TestCase):
 def test_release_version_sources(self):
  from sync_version import sync,release_labels
  release=sync()
  manifest=json.loads((OUT/'cree-manifest.json').read_text(encoding='utf8'))
  self.assertEqual(release,'0.44.4')
  display,stem,pe=release_labels(release)
  self.assertEqual((display,stem,pe),('V0.44.4','V0.44.4','0.44.4.0'))
  self.assertEqual(release_labels('0.44.0'),('V0.44.0','V0.44.0','0.44.0.0'))
  self.assertEqual(release_labels('1.0.0-rc.2')[0],'V1.0.0 RC 2')
  for invalid in ('0.44.1-beta.0','0.44.1-beta','1.0.0-rc.65536'):
   with self.assertRaises(ValueError):release_labels(invalid)
  self.assertEqual(manifest['product'],display)
  workflow=(R/'.github/workflows/cree-windows.yml').read_text(encoding='utf8')
  self.assertIn('refs/heads/v'+release+"'",workflow)
  self.assertIn('name: Cree IME '+display+'\n',workflow)
  self.assertIn('delivery/Cree-IME-'+stem+'-Setup.exe',workflow)

 def test_manifest(self):
  manifest=json.loads((OUT/'cree-manifest.json').read_text(encoding='utf-8-sig')); actual={f.relative_to(OUT).as_posix():digest(f) for f in OUT.rglob('*') if f.is_file() and f.name!='cree-manifest.json'}
  self.assertEqual(actual,manifest['files']); self.assertEqual(manifest['phrase_count'],len(records(PRESETS/'custom_phrase.append.txt')))
 def test_runtime_assets(self):
  for folder in ('dicts','lua','opencc'):
   for f in (BASE/folder).rglob('*'):
    if f.is_file(): self.assertEqual(digest(f),digest(OUT/f.relative_to(BASE)),str(f))
  self.assertEqual(len(list(OUT.rglob('*.dict.yaml'))),25)
  self.assertEqual(len(list(OUT.rglob('*.schema.yaml'))),10)
 def test_ranking_layers(self):
  from collections import Counter
  original=Counter(tuple(x) for x in records(BASE/'dicts/en.dict.yaml'))
  core=Counter(tuple(x) for x in records(OUT/'cree_english_core.dict.yaml'))
  ext=Counter(tuple(x) for x in records(OUT/'cree_english_extension.dict.yaml'))
  self.assertEqual(original,core+ext)
  self.assertFalse(set(core)&set(ext))
  self.assertGreater(len(core),8000)
  self.assertGreater(len(ext),10000)
  self.assertEqual(read(OUT/'wanxiang_english.dict.yaml')['import_tables'],['cree_english_core','cree_english_extension'])
  self.assertIn('cree_imported',read(OUT/'wanxiang.dict.yaml')['import_tables'])
  zh=read(OUT/'wanxiang.schema.yaml')
  filters=zh['engine']['filters']
  self.assertIn('lua_filter@*cree.rank_v020',filters)
  self.assertIn('lua_filter@*cree.punctuation_v022',filters)
  self.assertLess(filters.index('lua_filter@*cree.abbreviation_v023'),filters.index('lua_filter@*cree.adaptive_v024'))
  self.assertLess(filters.index('lua_filter@*cree.adaptive_v024'),filters.index('lua_filter@*cree.latin_names_v025'))
  self.assertLess(filters.index('lua_filter@*cree.latin_names_v025'),filters.index('lua_filter@*cree.sequence_v020*F'))
  self.assertNotIn('lua_filter@*cree.latin_names_v025',read(OUT/'wanxiang_english.schema.yaml')['engine']['filters'])
  self.assertFalse(read(OUT/'cree.yaml')['cree_remember_app_language'])
  self.assertNotIn('lua_filter@*cree.adaptive_v024',read(OUT/'wanxiang_english.schema.yaml')['engine']['filters'])
  self.assertNotIn('lua_filter@*cree.abbreviation_v023',read(OUT/'wanxiang_english.schema.yaml')['engine']['filters'])
  self.assertLess(filters.index('lua_filter@*cree.punctuation_v022'),filters.index('lua_filter@*cree.sequence_v020*F'))
  self.assertLess(filters.index('lua_filter@*cree.rank_v020'),filters.index('lua_filter@*cree.sequence_v020*F'))
  self.assertNotIn('lua_filter@*wanxiang.super_sequence*F',filters)
  self.assertEqual(filters.count('lua_filter@*cree.sequence_v020*F'),1)
  processors=zh['engine']['processors']
  self.assertEqual(processors.count('lua_processor@*cree.sequence_v020*P'),1)
  self.assertNotIn('lua_processor@*wanxiang.super_sequence*P',processors)
  self.assertEqual(zh['cree_rank']['revision'],'v020')
  self.assertEqual(zh['cree_candidate_rules'],['mor\tmor\thide'])
  self.assertEqual(zh['speller']['algebra'],{'__patch':['cree_pinyin_algebra:/basic']})
  self.assertEqual((OUT/'wanxiang_algebra.yaml').read_bytes(),(BASE/'wanxiang_algebra.yaml').read_bytes())
  profiles=read(OUT/'cree_pinyin_algebra.yaml')
  self.assertIn('fuzz/^tian$/tain/',profiles['basic']['__append'])
  self.assertIn('fuzz/^hao$/hap/',profiles['enhanced']['__append'])
  self.assertNotIn('fuzz/^hao$/hap/',profiles['basic']['__append'])
  self.assertLess(filters.index('lua_filter@*cree.sequence_v020*F'),filters.index('lua_filter@*cree.candidate_rules'))
  self.assertLess(filters.index('lua_filter@*cree.candidate_rules'),filters.index('uniquifier'))
  self.assertEqual((OUT/'lua/cree/candidate_rules.lua').read_bytes(),(PRESETS/'lua/candidate_rules.lua').read_bytes())
  self.assertNotIn('lua_filter@*cree.candidate_rules',read(OUT/'wanxiang_english.schema.yaml')['engine']['filters'])
  self.assertEqual((OUT/'lua/cree/rank_v020.lua').read_bytes(),(OUT/'lua/cree/rank.lua').read_bytes())
  from sequence_overlay import SOURCE, TARGET, PROBE
  original=(BASE/SOURCE).read_bytes()
  self.assertEqual((OUT/SOURCE).read_bytes(),original)
  generated=(OUT/TARGET).read_bytes()
  nl=b'\r\n' if b'\r\n' in original else b'\n'
  insertion=nl+PROBE.replace(b'\n',nl)
  self.assertEqual(generated.count(insertion),1)
  self.assertEqual(generated.replace(insertion,b'',1),original)
  for schema in ('wanxiang.schema.yaml','wanxiang_english.schema.yaml'):
   self.assertEqual(read(OUT/schema)['wanxiang_english']['english_spacing'],'off')
  self.assertTrue((OUT/'lua/cree/english_format.lua').is_file())
  eng=read(OUT/'wanxiang_english.schema.yaml')['engine']
  self.assertIn('lua_filter@*cree.rank',eng['filters'])
  self.assertEqual(eng['filters'].count('lua_filter@*cree.english_boundary'),1)
  self.assertIn('lua_processor@*wanxiang.super_english*P',eng['processors'])
  self.assertIn('lua_translator@*wanxiang.super_english*T',eng['translators'])
  self.assertLess(eng['filters'].index('lua_filter@*cree.rank'),eng['filters'].index('lua_filter@*cree.english_boundary'))
  self.assertIn('lua_translator@*cree.extras',read(OUT/'wanxiang.schema.yaml')['engine']['translators'])
  self.assertIn('["t"]={"他","她","它"',(OUT/'lua/cree/chinese_priority.lua').read_text(encoding='utf-8'))
  prefix=unpack_phrases(OUT/'lua/cree/english_prefix.lua')
  self.assertEqual(prefix['det'][:3],['detail','detect','determine'])
  self.assertGreater(len(prefix),20000)
  common=(OUT/'lua/cree/english_common.lua').read_text(encoding='utf-8')
  self.assertIn('["more"]=true',common)
  self.assertNotIn('["mor"]=true',common)
  self.assertIn('["kaixin"]={"😊","(＾▽＾)"}',(OUT/'lua/cree/pinyin_extras.lua').read_text(encoding='utf-8'))
  self.assertIn('["jiajianchengchu"]={"+","−","×","÷"',(OUT/'lua/cree/pinyin_extras.lua').read_text(encoding='utf-8'))
  m=json.loads((OUT/'cree-ranking.json').read_text(encoding='utf-8'))
  self.assertGreaterEqual(m['chinese_codes'],100)
  self.assertGreaterEqual(m['abbreviation_codes'],300)
  self.assertGreaterEqual(m['abbreviation_words'],700)
  self.assertGreaterEqual(m['mixed_codes'],100)
  self.assertGreaterEqual(m['mixed_words'],100)
  abbreviation=unpack_phrases(OUT/'lua/cree/chinese_abbreviations.lua')
  self.assertEqual(len(abbreviation),m['abbreviation_codes'])
  self.assertEqual(len(unpack_phrases(OUT/'lua/cree/chinese_mixed_v024.lua')),m['mixed_codes'])
  for key,word in [('nh','你好'),('wm','我们'),('srf','输入法')]:
   self.assertEqual(abbreviation[key][0],word)
  self.assertGreaterEqual(m['extras_codes'],200)
  self.assertEqual(read(OUT/'wanxiang.schema.yaml')['cree_extras'],{'emoji':True,'kaomoji':True,'count':2})
  self.assertGreaterEqual(m['chinese_patch_rows'],180)
  print('Actual ranking data:',m)
 def test_literal_case_before_deduplication(self):
  hook='lua_filter@*cree.literal_case'
  filters=read(OUT/'wanxiang.schema.yaml')['engine']['filters']
  self.assertEqual(filters.count(hook),1)
  self.assertEqual(filters[-3:],['lua_filter@*cree.candidate_rules',hook,'uniquifier'])
  self.assertNotIn(hook,read(OUT/'wanxiang_english.schema.yaml')['engine']['filters'])
  self.assertEqual((OUT/'lua/cree/literal_case.lua').read_bytes(),(PRESETS/'lua/literal_case.lua').read_bytes())
 def test_v0442_word_learning_hooks(self):
  filters=read(OUT/'wanxiang.schema.yaml')['engine']['filters']
  for original,wrapped in [('auto_phrase','auto_phrase'),('super_lookup','lookup')]:
   self.assertNotIn('lua_filter@*wanxiang.'+original,filters)
   self.assertEqual(filters.count('lua_filter@*cree.learning_v442*'+wrapped),1)
   rel='lua/wanxiang/'+original+'.lua'
   self.assertEqual((OUT/rel).read_bytes(),(BASE/rel).read_bytes())
  self.assertEqual((OUT/'lua/cree/learning_v442.lua').read_bytes(),(PRESETS/'lua/learning_v442.lua').read_bytes())
  self.assertIn('cree_recent_focus',(R/'cree/RimeWithCree/RimeWithCree.cpp').read_text(encoding='utf8'))
  self.assertIn('--undo-learning',(R/'scripts/ci-mode-probe.ps1').read_text(encoding='utf-8-sig'))
 def test_professional(self):
  obj=json.loads((OUT/'cree-professional.json').read_text(encoding='utf-8'))
  self.assertGreaterEqual(obj['curated'],230)
  self.assertGreater(obj['added'],0)
  self.assertEqual(obj['curated'],obj['added']+obj['skipped'])
  self.assertIn('cree_professional',read(OUT/'wanxiang.dict.yaml')['import_tables'])
  self.assertIn('cree_personal',read(OUT/'wanxiang.dict.yaml')['import_tables'])
  self.assertEqual(len(records(OUT/'cree_professional.dict.yaml')),obj['added'])
 def test_places(self):
  import collections
  names=read(OUT/'wanxiang.dict.yaml')['import_tables']
  self.assertEqual(names.count('cree_places'),1)
  self.assertEqual(names[-2:],['cree_personal','cree_imported'])
  rows=records(OUT/'cree_places.dict.yaml')
  added={w:(p,int(v)) for w,p,v in rows}
  self.assertEqual(len(added),len(rows))
  report=json.loads((OUT/'cree-manifest.json').read_text(encoding='utf8'))['places']
  self.assertEqual(len(rows),report['added'])
  self.assertGreater(report['protected'],0)
  common={'起点站':'七甸站','还东西':'海东西','打个饭':'大鸽饭'}
  with (BASE/'dicts/jichu.dict.yaml').open(encoding='utf8') as upstream:
   for line in upstream:
    word=line.partition('\t')[0]
    if word in common:
     self.assertLess(added[common.pop(word)][1],int(line.split('\t')[2]))
     if not common:break
  self.assertFalse(common)
  self.assertEqual(sum(report['categories'].values()),len(rows))
  for group in ('mall','tea','hotpot','western','铁路','地铁','机场','景区','高校'):
   self.assertGreater(report['categories'][group],0,group)
  self.assertGreater(len(rows),20000)
  for word,reading in [('吾悦','wú yuè'),('吾悦广场','wú yuè guǎng chǎng'),
      ('什刹海站','shí chà hǎi zhàn'),('六安站','lù ān zhàn'),
      ('高崎机场','gāo qí jī chǎng'),('珠江新城地铁站','zhū jiāng xīn chéng dì tiě zhàn')]:
   self.assertEqual(added[word][0],reading)
  self.assertFalse(any('站站' in word for word in added))
  alphabet=collections.defaultdict(set)
  for ch,code,*rest in records(BASE/'dicts/zi.dict.yaml'): alphabet[ch].add(code)
  for word,(spelling,weight) in added.items():
   parts=spelling.split()
   self.assertEqual(len(word),len(parts))
   self.assertTrue(all(p in alphabet[c] for c,p in zip(word,parts)),word)
   self.assertGreater(weight,0)
  for name in read(BASE/'wanxiang.dict.yaml')['import_tables']:
   with (BASE/(name+'.dict.yaml')).open(encoding='utf-8-sig') as source:
    for line in source:
     if line.split('\t',1)[0] in added:self.fail('duplicate '+line[:32])
 def test_phrases(self):
  rows=records(OUT/'custom_phrase.dict.yaml'); old=records(BASE/'custom_phrase.dict.yaml'); new=records(PRESETS/'custom_phrase.append.txt')
  self.assertEqual(len(new),219); self.assertEqual(len(rows),len(old)+len(new))
  self.assertEqual(rows,old+new); self.assertEqual(len({tuple(x[:2]) for x in rows}),len(rows))
  self.assertEqual(new,[[x['rime_text'],x['code'],str(x['weight'])] for x in json.loads((PRESETS/'phrases.json').read_text(encoding='utf-8-sig'))])
 def test_all_presets(self):
  for name,dest in [('default','default.yaml'),('cree','cree.yaml'),('wanxiang','wanxiang.schema.yaml')]:
   obj=read(OUT/dest)
   for key,val in read(PRESETS/(name+'.custom.yaml'))['patch'].items():
    node=obj
    for part in key.split('/'): node=node[part]
    if key=='style/layout':
     for k,v in val.items(): self.assertEqual(node[k],v,k)
    else: self.assertEqual(node,val,key)
  self.assertEqual(len(read(OUT/'cree.yaml')['app_options']),17)
  for app in ('wechat.exe','weixin.exe','notepad.exe'):
   self.assertFalse(read(OUT/'cree.yaml')['app_options'][app]['inline_preedit'])
  self.assertFalse(read(OUT/'cree.yaml')['cree_english_completion'])
  self.assertIn('wanxiang_english',read(OUT/'wanxiang.schema.yaml')['schema']['dependencies'])
  self.assertTrue(read(OUT/'wanxiang_english.schema.yaml')['translator']['enable_completion'])
  self.assertEqual(read(OUT/'wanxiang_english.schema.yaml')['schema']['icon'],'icons/cree_en.ico')
  self.assertIn('CreeIME.RoundedTrayMenu',(R/'cree/CreeServer/CreeTrayIcon.cpp').read_text(encoding='utf-8-sig'))
  d=read(OUT/'default.yaml'); self.assertEqual(d['menu']['page_size'],6); self.assertIn('Control+grave',d['switcher']['hotkeys']); self.assertEqual(d['schema_list'][0]['schema'],'wanxiang')
  self.assertIn('Control+Shift+3',(OUT/'wanxiang.schema.yaml').read_text(encoding='utf-8-sig'))
 def test_grave_symbol(self):
  original=read(BASE/'wanxiang_symbols.yaml')
  staged=read(OUT/'wanxiang_symbols.yaml')
  self.assertEqual(staged['symbol_table']['half_shape']['`'],['`','```','·'])
  original['symbol_table']['half_shape']['`'].append('·')
  self.assertEqual(original,staged)
  self.assertEqual(read(OUT/'wanxiang.schema.yaml')['recognizer']['patterns']['wanxiang_reverse'],read(BASE/'wanxiang.schema.yaml')['recognizer']['patterns']['wanxiang_reverse'])
 def test_dependencies(self):
  for f in OUT.glob('*.schema.yaml'):
   obj=read(f)
   for dep in obj['schema'].get('dependencies',[]): self.assertTrue((OUT/(dep+'.schema.yaml')).is_file(),dep)
  for f in OUT.glob('*.dict.yaml'):
   # parse header only (dictionary body is not YAML)
   import io
   from ruamel.yaml import YAML
   h=f.read_text(encoding='utf-8-sig').split('\n...')[0]+'\n...\n'
   obj=YAML(typ='safe').load(io.StringIO(h))
   for tab in obj.get('import_tables',[]): self.assertTrue((OUT/(tab+'.dict.yaml')).is_file(),tab)
 def test_icons_and_native_changes(self):
  for dst,src in [('zh.ico','cree_cn.ico'),('en.ico','cree_en.ico')]: self.assertEqual(digest(R/'cree/resource'/dst),digest(PRESETS/'icons'/src))
  from PIL import Image
  brand=R/'cree/resource/cree.ico'
  self.assertNotEqual(digest(brand),digest(PRESETS/'icons/cree_cn.ico'))
  self.assertNotEqual(digest(brand),digest(PRESETS/'icons/cree_en.ico'))
  with Image.open(brand) as image:
   self.assertIn((16,16),image.ico.sizes()); self.assertIn((256,256),image.ico.sizes())
  self.assertEqual(digest(brand),digest(R/'settings/src-tauri/icons/icon.ico'))
  for name in ['cree_cn.ico','cree_en.ico']: self.assertEqual(digest(OUT/'icons'/name),digest(PRESETS/'icons'/name))
  s=(R/'cree/CreeTSF/LanguageBar.cpp').read_text(encoding='utf-8-sig'); self.assertIn('if (*phIcon == NULL)',s); self.assertIn('ascii_mode ? IDI_EN : IDI_ZH',s)
  self.assertIn('return L"Cree IME"',(R/'cree/include/CreeUtility.h').read_text(encoding='utf-8-sig'))
 def test_installer_guard(self):
  n=(R/'cree/output/install.nsi').read_text(encoding='utf-8-sig'); self.assertIn('File /r "cree-data\\*.*"',n); self.assertLess(n.index('/CREE-TEST'),n.index('call_uninstaller:')); self.assertIn('IfSilent cree_block',n); self.assertIn('SetRegView 64',n)
  b=(R/'cree/build.bat').read_text(encoding='utf-8-sig'); self.assertNotIn('output\\creeserver.exe /q',b.lower()); self.assertIn('stage_data.py',b)
  self.assertNotIn('win_sparkle_init()', (R/'cree/CreeServer/CreeServerApp.cpp').read_text(encoding='utf-8-sig'))
  self.assertNotIn('win_sparkle_check_update_with_ui()', (R/'cree/CreeServer/CreeServerApp.h').read_text(encoding='utf-8-sig'))
 def test_cree_identity(self):
  root=R/'cree'
  a=(root/'CreeTSF/Globals.cpp').read_text(encoding='utf-8-sig').lower()
  b=(root/'CreeSetup/imesetup.cpp').read_text(encoding='utf-8-sig').lower()
  for x in ('e2390ac5','a9f405e1'):
   self.assertIn(x,a); self.assertIn(x,b)
  for x in ('a3f4cded','3d02cab6'):
   self.assertNotIn(x,a); self.assertNotIn(x,b)
  self.assertIn(r'\\creeime.dll',b)
  self.assertIn(r'Software\\CreeIME\\InputMethod',(root/'include/CreeConstants.h').read_text(encoding='utf-8-sig'))
  self.assertIn('CreeIMENamedPipe',(root/'include/CreeIPC.h').read_text(encoding='utf-8-sig'))
  n=(root/'output/install-cree.nsi').read_text(encoding='utf-8-sig')
  self.assertNotIn('/CREE-TEST',n)
  self.assertIn('Cree-IME-V0.44.4-Setup.exe',n)
  self.assertIn('File "CreeIMESettings.exe"',n)
  self.assertIn('IfFileExists "$INSTDIR" existing',n)
  self.assertIn('Function un.onInit',n)
  self.assertIn('SetErrorLevel 20',n)
  self.assertIn('/check-upgrade',n); self.assertIn('/ready',n); self.assertIn('/ensure',n)
  for stage,code in [('native-register-or-replace',32),('native-registration-check',33),('template-migration',34),('deploy',35),('deployed-files',36),('service-launch',37),('service-ready',38)]:
   self.assertIn('StrCmp $InstallStage "'+stage+'" 0 +2\n  StrCpy $R6 '+str(code),n)
  self.assertLess(n.index('/check-upgrade'),n.index('--merge-templates'))
  self.assertLess(n.index('--merge-templates'),n.index('CreeIMEDeployer.exe" /deploy'))
  self.assertLess(n.index('CreeIMEDeployer.exe" /deploy'),n.index('CreeIMEServer.exe" /ready'))
  self.assertLess(n.index('StrCpy $InPlace "1"'),n.index('legacy_upgrade:'))
  self.assertLess(n.index('WriteUninstaller "$StageDir\\uninstall.exe"'),n.index('Rename "$INSTDIR" "$PreviousDir"'))
  self.assertLess(n.index('Rename "$INSTDIR" "$PreviousDir"'),n.index('Rename "$StageDir" "$INSTDIR"'))
  self.assertLess(n.index('Rename "$StageDir" "$INSTDIR"'),n.index('/upgrade\' $R0'))
  self.assertIn('Rename "$PreviousDir" "$INSTDIR"',n)
  self.assertNotIn('RMDir /r "$PreviousDir"',n)
  self.assertIn('StrCpy $R0 "extract:shared-data"',n)
  from PIL import Image
  for filename,size in [('cree-header.bmp',(228,228)),('cree-finish.bmp',(656,1256))]:
   with Image.open(root/'output'/filename) as im:
    self.assertEqual(im.size,size); self.assertEqual(im.mode,'RGB')
    if filename=='cree-header.bmp':
     from PIL import ImageChops
     bounds=ImageChops.difference(im,Image.new('RGB',im.size,'white')).getbbox()
     self.assertIsNotNone(bounds)
     l,top,r,bottom=bounds
     self.assertGreaterEqual(min(l,top,im.width-r,im.height-bottom),32)
     self.assertLessEqual(abs((r-l)-(bottom-top)),1)
  with Image.open(root/'output'/'cree-wizard-logo.bmp') as im:
   self.assertEqual(im.size,(512,512))
   self.assertEqual(im.mode,'RGB')
   for corner in [(0,0),(0,511),(511,0),(511,511),(15,15)]:
    self.assertEqual(im.getpixel(corner),(255,255,255))
  with Image.open(root/'output'/'cree-installer.ico') as im:
   self.assertTrue({(16,16),(32,32),(48,48),(256,256)}.issubset(im.ico.sizes()))
  self.assertIn('File /r "cree-data\\*.*"',n)
  self.assertNotIn(r'Software\Rime',n)
  self.assertNotIn(r'RMDir /r "$APPDATA',n)
if __name__=='__main__': unittest.main(verbosity=2)
