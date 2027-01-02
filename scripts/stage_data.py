"""Create a disposable *build* payload; never read or write a user Rime directory."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json, shutil, hashlib
from copy import deepcopy
from professional import build as build_professional
from ranking import build as build_ranking
from places import build as build_places
from sequence_overlay import install_sequence_overlay
from pinyin_correction import build_profiles, install_aliases
from names import install as install_names
from sync_version import release_labels
from ruamel.yaml import YAML
from ruamel.yaml.scalarstring import DoubleQuotedScalarString

ROOT = Path(__file__).resolve().parents[1]
VERSION = release_labels(json.loads((ROOT / 'settings/package.json').read_text(encoding='utf-8'))['version'])[0]
BASE = ROOT / 'wanxiang'
PRESETS = ROOT / 'presets'
OUT = ROOT / 'cree' / 'output' / 'cree-data'
Y = YAML(typ='rt')
Y.preserve_quotes = True
Y.allow_duplicate_keys = False
Y.width = 4096

def install_english_format(data):
    # The upstream switch only covers spaces *between* commits. The English
    # formatter also reconstructs sentences and appends fallback suffixes.
    # Gate both insertions in the staged copy, never strip candidate text.
    source=(data/'lua/wanxiang/super_english.lua').read_text(encoding='utf-8')
    changes=[
        ('if env.schema_id == "wanxiang_english" then\n            final_text = restore_sentence_spacing_text(',
         'if env.schema_id == "wanxiang_english" and env.english_spacing_mode ~= "off" then\n            final_text = restore_sentence_spacing_text('),
        ('if has_spacing or last_len > 3 then',
         'if env.english_spacing_mode ~= "off" and (has_spacing or last_len > 3) then')
    ]
    for old,new in changes:
        if source.count(old)!=1:
            raise ValueError('Unexpected upstream English formatter')
        source=source.replace(old,new)
    (data/'lua/cree/english_format.lua').write_text(source,encoding='utf-8',newline='\n')

def read(path):
    with path.open(encoding='utf-8-sig') as f:
        return Y.load(f)

def write(path, obj):
    with path.open('w', encoding='utf-8', newline='\n') as f:
        Y.dump(obj, f)

def overlay(obj, patch):
    for path, value in patch.items():
        parts = path.split('/')
        node = obj
        for part in parts[:-1]:
            if node.get(part) is None:
                node[part] = {}
            node = node[part]
        key = parts[-1]
        if path == 'style/layout':
            # retain unrelated upstream layout defaults; all specified Cree values win
            node[key].update(deepcopy(value))
        else:
            node[key] = deepcopy(value)

def records(path):
    return [line.split('\t') for line in path.read_text(encoding='utf-8-sig').splitlines() if line.strip() and not line.startswith('#') and '\t' in line]

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def stage():
    assert (BASE/'version.txt').read_text().strip() == '18.2.1', 'Wrong Base version'
    assert not OUT.is_symlink(), 'Refuse symlink output'
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix='cree-stage-', dir=OUT.parent) as temp:
        data = Path(temp)/'data'; data.mkdir()
        for f in BASE.glob('*.yaml'):
            shutil.copy2(f, data/f.name)
        shutil.copy2(BASE/'version.txt',data/'version.txt')
        for folder in ('dicts','lua','opencc'):
            shutil.copytree(BASE/folder,data/folder)
        shutil.copytree(PRESETS/'icons',data/'icons')
        shutil.copytree(OUT.parent/'data'/'preview',data/'preview')
        shutil.copy2(ROOT/'wanxiang-source'/'LICENSE',data/'LICENSE-wanxiang.txt')
        # Preserve the vendor source and install only the product configuration.
        (data/'weasel.yaml').rename(data/'cree.yaml')
        # merge into actual shared default files rather than relying on custom.yaml being copied into user dir
        for name,target in [('default','default.yaml'),('cree','cree.yaml'),('wanxiang','wanxiang.schema.yaml')]:
            dest=data/target; obj=read(dest); patch=read(PRESETS/(name+'.custom.yaml'))['patch']
            overlay(obj,patch)
            if name=='cree':
                for theme in obj.get('preset_color_schemes',{}).values():
                    if theme.get('name')=='淡白/weasel': theme['name']='淡白/Cree'
            write(dest,obj)
            if name=='cree':
                source=dest.read_text(encoding='utf-8').replace('# Weasel settings','# Cree IME settings',1)
                dest.write_text(source,encoding='utf-8',newline='\n')
        # The English schema is already a dependency of wanxiang; do not change the default schema list.
        english=data/'wanxiang_english.schema.yaml'
        obj=read(english)
        obj['schema']['icon']='icons/cree_en.ico'
        obj['schema']['ascii_icon']='icons/cree_en.ico'
        obj['translator']['enable_completion']=True
        obj['wanxiang_english']['english_spacing']=DoubleQuotedScalarString('off')
        obj['cree_rank']={'high_frequency':True,'common_only':False}
        filters=obj['engine']['filters']
        english_filter=filters.index('lua_filter@*wanxiang.super_english*F')
        filters[english_filter]='lua_filter@*cree.english_boundary'
        filters.insert(english_filter,'lua_filter@*cree.rank')
        write(english,obj)
        ranking=build_ranking(data,PRESETS)
        install_english_format(data)
        eng_dict=data/'wanxiang_english.dict.yaml'
        obj=read(eng_dict);obj['import_tables']=['cree_english_core','cree_english_extension'];write(eng_dict,obj)
        zh=data/'wanxiang.schema.yaml'
        build_profiles(data,read,write)
        obj=read(zh);filters=obj['engine']['filters']
        obj['speller']['algebra']={'__patch':['cree_pinyin_algebra:/basic']}
        obj['wanxiang_english']['english_spacing']=DoubleQuotedScalarString('off')
        obj['cree_rank']={'chinese':True}
        obj['cree_extras']={'emoji':True,'kaomoji':True,'count':2}
        obj['engine']['translators'].append('lua_translator@*cree.extras')
        # Preserve vendor assets and release auxiliary Memory writers when idle.
        for source, key in [('auto_phrase','auto_phrase'), ('super_lookup','lookup')]:
            prior='lua_filter@*wanxiang.' + source
            if filters.count(prior)!=1:
                raise ValueError(f'Unexpected learning hook: {source}')
            filters[filters.index(prior)]='lua_filter@*cree.learning_v442*'+key
        # A new module name avoids stale user overrides of the previous rank.lua.
        # Keep the earlier module for custom configurations; do not edit user files.
        shutil.copy2(data/'lua/cree/rank.lua',data/'lua/cree/rank_v020.lua')
        obj['cree_rank']['revision']='v020'
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.rank_v020')
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.abbreviation_v023')
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.adaptive_v024')
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.latin_names_v025')
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.punctuation_v022')
        # Explicit user ordering still runs after spelling suggestions.
        filters.insert(filters.index('lua_filter@*wanxiang.super_sequence*F'),'lua_filter@*cree.spelling')
        name_stats=install_names(data, ROOT/'datasets'/'names', obj)
        # Keep upstream Lua assets byte-identical; use a separate paired P/F module.
        install_sequence_overlay(data,obj)
        # Explicit display rules run after manual upstream sequencing, before deduplication.
        obj['cree_candidate_rules']=['mor\tmor\thide']
        filters.insert(filters.index('uniquifier'),'lua_filter@*cree.candidate_rules')
        # Keep the typed spelling ahead of the existing ordered suggestions.
        filters.insert(filters.index('uniquifier'),'lua_filter@*cree.literal_case')
        install_aliases(obj)
        write(zh,obj)
        count=build_professional(data,PRESETS/'professional.tsv')
        main=data/'wanxiang.dict.yaml'
        obj=read(main)
        places=build_places(data,ROOT/'datasets',obj['import_tables'])
        obj['import_tables'].extend(['cree_professional','cree_places','cree_personal','cree_imported'])
        write(main,obj)
        # User directory shadows this empty shared table. Always rebuild the primary
        # dictionary on changes; no stale optional pack when the last word is deleted.
        (data/'cree_personal.dict.yaml').write_text('---\nname: cree_personal\nversion: "1"\nsort: by_weight\n...\n',encoding='utf-8')
        (data/'cree_imported.dict.yaml').write_text('---\nname: cree_imported\nversion: "1"\nsort: by_weight\n...\n',encoding='utf-8')
        # Preserve upstream reverse lookup and the first two grave-key candidates.
        symbols=data/'wanxiang_symbols.yaml'
        obj=read(symbols)
        candidates=obj['symbol_table']['half_shape']['`']
        assert list(candidates)==['`','```'], 'Unexpected upstream grave mapping'
        candidates.append('·')
        write(symbols,obj)
        dest=data/'custom_phrase.dict.yaml'; existing=records(dest)
        phrases=json.loads((PRESETS/'phrases.json').read_text(encoding='utf-8'))
        additions=records(PRESETS/'custom_phrase.append.txt')
        assert len(phrases)==len(additions) and len(phrases)>=180
        assert additions==[[x['rime_text'],x['code'],str(x['weight'])] for x in phrases]
        keys={(x[0],x[1]) for x in existing}; new=[]
        for row in additions:
            if tuple(row[:2]) not in keys:
                new.append(row); keys.add(tuple(row[:2]))
        with dest.open('a',encoding='utf-8',newline='\n') as f:
            f.write(f'\n\n# Cree IME {VERSION} bundled phrases\n')
            for row in new: f.write('\t'.join(row)+'\n')
        # verify all 107 exact records; fail closed before replacing prior stage
        actual=records(dest)
        assert all(row in actual for row in additions)
        assert all(row in actual for row in existing)
        assert read(data/'default.yaml')['menu']['page_size']==6
        assert len(list(data.rglob('*.dict.yaml')))==25
        manifest={'product':VERSION,'base':'18.2.1','phrase_count':len(additions),'added':len(new),'professional_added':count,'places':places,'names':name_stats,'ranking':ranking,'files':{f.relative_to(data).as_posix():digest(f) for f in sorted(data.rglob('*')) if f.is_file()}}
        (data/'cree-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
        if OUT.exists():
            # only replace our own previous stage, never an arbitrary folder
            assert (OUT/'cree-manifest.json').is_file(), 'Refuse to replace unmarked folder'
            shutil.rmtree(OUT)
        data.rename(OUT)
    print(f'Staged {len(manifest["files"])} files; {len(new)} added phrases; {OUT}')

if __name__=='__main__': stage()
