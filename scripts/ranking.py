"""Build disjoint English core/extension and a scoped Chinese priority patch.
All weights are upstream weights or explicit Cree ranks, never invented corpus counts.
"""
import json, re, unicodedata
from collections import defaultdict

def rows(path):
    for line in path.read_text(encoding='utf-8-sig').splitlines():
        if '\t' in line and not line.startswith('#'):
            yield line.split('\t')

def plain(s):
    return ''.join(c for c in unicodedata.normalize('NFD', s.lower().replace('ü','v').translate(str.maketrans('ǖǘǚǜ','vvvv'))) if not unicodedata.combining(c)).replace('ü','v')

def write_dict(path,name,records):
    with path.open('w',encoding='utf-8',newline='\n') as f:
        f.write(f'---\nname: {name}\nversion: "0.20"\nsort: by_weight\n...\n')
        for r in records: f.write('\t'.join(map(str,r))+'\n')

def lua_string(x):
    return json.dumps(x,ensure_ascii=False)

def lua_table(mapping):
    return 'return {\n'+''.join('  ['+lua_string(k)+']={'+','.join(lua_string(v) for v in vals)+'},\n' for k,vals in sorted(mapping.items()))+'}\n'

def compact_table(mapping):
    """Keep the full ordered phrase lists in fixed buckets, not a permanent
    nested table per spelling. Decode only an actual match. No user cache."""
    buckets=[[] for _ in range(1009)]
    for key,words in sorted(mapping.items()):
        if not re.fullmatch('[a-z]+',key) or not words or any(
                not w or any(c in w for c in '\n\r\t:') for w in words):
            raise ValueError(f'Invalid packed list for {key}')
        index=0
        for byte in key.encode('ascii'):
            index=(index*31+byte)%len(buckets)
        buckets[index].append(key+':'+'\t'.join(words))
    assert max(map(len,buckets))<82
    header='local groups={\n'+''.join(lua_string('\n'+'\n'.join(b)+'\n')+',\n' for b in buckets)
    return header+r''' }
local function decode(row)
  local out={}
  for w in row:gmatch("[^\t]+") do out[#out+1]=w end
  return out
end
local function lookup(_,code)
  if type(code)~="string" or not code:match("^[a-z]+$") then return end
  local h=0
  for i=1,#code do h=(h*31+code:byte(i))%#groups end
  local s=groups[h+1]
  local _,pos=s:find("\n"..code..":",1,true)
  if pos then return decode(s:sub(pos+1,s:find("\n",pos+1,true)-1)) end
end
local function all()
  local i,p=1,1
  return function()
    while groups[i] do
      local _,stop,k,v=groups[i]:find("([a-z]+):([^\n]+)\n",p)
      if stop then p=stop+1;return k,decode(v) end
      i,p=i+1,1
    end
  end
end
return setmetatable({},{__index=lookup,__pairs=all})
'''

def priority_readings(data, cn):
    """Require a verified whole-word reading for each curated pinyin key."""
    wanted={w for ws in cn.values() for w in ws if len(w)>1}
    found={}
    for f in (data/'dicts').glob('*.dict.yaml'):
        if f.name in ('en.dict.yaml','zi.dict.yaml'): continue
        for r in rows(f):
            if len(r)<3 or r[0] not in wanted: continue
            word,code=r[:2]
            key=plain(code).replace(' ','')
            if len(code.split())==len(word) and word in cn.get(key,()):
                found.setdefault((key,word),code)
    for key,words in cn.items():
        for word in words:
            if len(word)>1 and (key,word) not in found:
                raise ValueError(f'No upstream reading for Chinese priority {key}: {word}')
    return found

def build(data,presets):
    raw=list(rows(data/'dicts/en.dict.yaml'))
    canonical={}
    for r in raw:
        if len(r)>=3 and r[2].isdigit() and re.fullmatch('[a-z]+',r[0].lower()) and r[0].lower()==r[1].lower():
            key=r[0].lower()
            canonical[key]=max(canonical.get(key,0),int(r[2]))
    curated=set((presets/'english_common.txt').read_text(encoding='utf-8').split()) & canonical.keys()
    ranked=sorted(canonical,key=lambda w:(-canonical[w],w))
    core=set(ranked[:8000])|curated
    first=[];rest=[]
    for r in raw:
        (first if r[0].lower() in core and r[0].lower()==r[1].lower() else rest).append(r)
    assert len(first)+len(rest)==len(raw)
    write_dict(data/'cree_english_core.dict.yaml','cree_english_core',first)
    write_dict(data/'cree_english_extension.dict.yaml','cree_english_extension',rest)
    # Keep the upstream en file byte-identical; only the active English index changes.
    prefix=defaultdict(list)
    for w in sorted(core,key=lambda w:(w not in curated,-canonical[w],w)):
        for n in range(1,len(w)+1):
            p=w[:n]
            if len(prefix[p])<8: prefix[p].append(w)
    for p,preferred in {'hel':['hello','help','helpful','held','helmet'],'hell':['hello','hell','hellos'],'det':['detail','detect','determine','details','detailed','detection'],'impor':['import','important','importance','importing','imported']}.items():
        prefix[p]=list(dict.fromkeys([w for w in preferred if w in core and w.startswith(p)]+prefix[p]))[:8]
    cn={}
    patch=[]
    zi=defaultdict(list)
    for r in rows(data/'dicts/zi.dict.yaml'):
        if len(r)>=3 and r[2].isdigit() and len(r[0])==1: zi[r[0]].append((r[1],int(r[2])))
    for file in ['chinese_initials.txt','chinese_common.txt']:
        for l in (presets/file).read_text(encoding='utf-8').splitlines():
            if not l.strip(): continue
            key,*words=l.split()
            accepted=[]
            for rank,word in enumerate(words):
                if len(word)==1:
                    match=[(c,w) for c,w in zi[word] if (plain(c).startswith(key) if len(key)==1 else plain(c)==key)]
                    if not match: continue
                    code=max(match,key=lambda x:x[1])[0]
                    patch.append((word,code,1000-rank))
                accepted.append(word)
            if key in cn:
                raise ValueError(f'Duplicate Chinese priority key in {file}: {key}')
            if accepted: cn[key]=accepted
    # Full-word patches are validated against existing tonal entries; no new guessed readings.
    found=priority_readings(data,cn)
    for k,ws in cn.items():
        if len(k)>1:
            for rank,w in enumerate(ws):
                if len(w)>1: patch.append((w,found[(k,w)],1000-rank))
    # Common transpositions already supported by upstream algebra.
    # Only rank a genuine candidate with a verified reading; never fabricate a typo word.
    aliases={'nihoa':'nihao','shagnxin':'shangxin','zhegnque':'zhengque'}
    for alias,correct in aliases.items():
        if correct in cn and alias not in cn:
            cn[alias]=[w for w in cn[correct] if len(w)>1 and (correct,w) in found]
    # Generate exact initials from verified full-word readings; no guessed codes.
    full_codes=set(cn)
    syllables={plain(code) for entries in zi.values() for code,_ in entries if re.fullmatch('[a-z]+',plain(code))}
    full_codes.update(syllables)
    # Use only genuine high-frequency entries from the pinned basic dictionary,
    # retaining upstream weights as data, not inventing corpus frequencies.
    corpus=defaultdict(dict)
    mixed_corpus=defaultdict(dict)
    mixed_full=set(full_codes)
    # Keep one frequent, verified reading per full code for the correction
    # search. The original dictionaries and the translators remain intact.
    correction={}
    # Keep complete readings of 确认 phrases separately. Many (including
    # 待确认) are below the general index threshold. Do not make ren/reng
    # interchangeable for arbitrary words or extend the one-edit search.
    confirm={}
    single={}
    for char, entries in zi.items():
        for reading,weight in entries:
            key=plain(reading)
            if key in syllables and weight>=20000 and weight>single.get(key,(0,''))[0]:
                single[key]=(weight,char)
    def mixed_keys(spelling):
        n=len(spelling)
        if not 2<=n<=5:return set()
        variants=set()
        for j,s in enumerate(spelling):
            variants.add(''.join(p if k==j else p[0] for k,p in enumerate(spelling)))
            variants.add(''.join(p[0] if k==j else p for k,p in enumerate(spelling)))
        return {v for v in variants if 3<=len(v)<=20 and v!=''.join(spelling) and v!=''.join(s[0] for s in spelling)}
    for row in rows(data/'dicts/jichu.dict.yaml'):
        if len(row)<3 or not row[2].isdigit() or not re.fullmatch('[\u3400-\u9fff]{2,5}',row[0]): continue
        spelling=plain(row[1]).split()
        if len(spelling)!=len(row[0]) or not all(s in syllables for s in spelling): continue
        full=''.join(spelling)
        if len(full)<=5: full_codes.add(full)
        mixed_full.add(full)
        weight=int(row[2])
        if '确认' in row[0] and weight>0:
            pos=row[0].index('确认')
            if spelling[pos:pos+2]==['que','ren']:
                typo=''.join(spelling[:pos+2])+'g'+''.join(spelling[pos+2:])
                if typo not in confirm or weight>confirm[typo][0]:
                    confirm[typo]=(weight,row[0])
        if weight>=1500 and 4<=len(full)<=20:
            best=correction.get(full)
            if best is None or weight>best[0]:
                correction[full]=(weight,row[0])
        if weight<30000: continue
        key=''.join(s[0] for s in spelling)
        corpus[key][row[0]]=max(weight,corpus[key].get(row[0],0))
        for mixed in mixed_keys(spelling):
            mixed_corpus[mixed][row[0]]=max(weight,mixed_corpus[mixed].get(row[0],0))
    abbr=defaultdict(list)
    def initials(code):
        syllables=plain(code).split()
        if 2<=len(syllables)<=5 and all(re.fullmatch('[a-z]+',s) for s in syllables):
            return ''.join(s[0] for s in syllables)
        return ''
    available=defaultdict(set)
    for (full,word),reading in found.items():
        key=initials(reading)
        if key and key not in full_codes:
            available[key].add(word)
    for line in (presets/'chinese_abbreviations.txt').read_text(encoding='utf-8').splitlines():
        if not line.strip(): continue
        key,*words=line.split()
        for word in words:
            if word in available[key] and word not in abbr[key]:
                abbr[key].append(word)
    for (full,word),reading in found.items():
        key=initials(reading)
        if key and word in available[key] and word not in abbr[key]:
            abbr[key].append(word)
    for key,entries in corpus.items():
        if key in full_codes: continue
        for word,weight in sorted(entries.items(),key=lambda item:(-item[1],item[0]))[:8]:
            if word not in abbr[key]: abbr[key].append(word)
    abbr={k:v[:8] for k,v in abbr.items() if v}
    mixed=defaultdict(list)
    for (_,word),reading in found.items():
        spelling=plain(reading).split()
        if not all(s in syllables for s in spelling):continue
        for key in sorted(mixed_keys(spelling)):
            if key not in mixed_full and word not in mixed[key]:mixed[key].append(word)
    for key,entries in sorted(mixed_corpus.items()):
        if key in mixed_full:continue
        for word,_ in sorted(entries.items(),key=lambda item:(-item[1],item[0]))[:8]:
            if word not in mixed[key]:mixed[key].append(word)
    mixed={k:v[:8] for k,v in mixed.items() if v}
    patch=list(dict.fromkeys(patch))
    write_dict(data/'cree_priority.dict.yaml','cree_priority',patch)
    extras={}
    for line in (presets/'pinyin_extras.tsv').read_text(encoding='utf-8').splitlines():
        key,*values=line.split('\t')
        key=key.replace(' ','')
        assert re.fullmatch('[a-z]+',key) and key not in extras, key
        assert 1<=len(values)<=2 and values[0], key
        extras[key]=[v for v in values if v][:2]
    assert len(extras)>=200
    for k,v in {'jia':['+'],'jiajia':['+'],'jiahao':['+'],'jian':['−','-'],'jianhao':['−','-'],'jianqu':['−','-'],'cheng':['×'],'chengyi':['×'],'chenghao':['×'],'chu':['÷'],'chuyi':['÷'],'chuhao':['÷'],'jiajianchengchu':['+','−','×','÷','+ − × ÷']}.items(): extras[k]=v
    lua=data/'lua'/'cree';lua.mkdir(exist_ok=True)
    # Split the lookup into bounded buckets. Keeping tens of thousands
    # of Lua string keys alive makes each full GC walk the entire lexicon.
    buckets=[[] for _ in range(4093)]
    # One 26-bit mask per (two preceding, one following) letter triple.
    # Zero is the boundary. This is a lossless negative filter for edits.
    masks=[0]*(27**3)
    for key,(weight,word) in sorted(correction.items()):
        spelling=[0,0]+[ord(c)-96 for c in key]+[0]
        for i in range(2,len(spelling)-1):
            slot=(spelling[i-2]*27+spelling[i-1])*27+spelling[i+1]
            masks[slot] |= 1 << (spelling[i]-1)
        h=0
        for byte in key.encode('ascii'):
            h=(31*h+byte)%len(buckets)
        buckets[h].append(f'{key}:{word}:{weight}')
    assert max(map(len,buckets))<48
    with (lua/'spell_index.lua').open('w',encoding='utf-8',newline='\n') as stream:
        mask_bytes=b''.join(m.to_bytes(4,'little') for m in masks)
        stream.write('local masks="'+''.join(f'\\{b:03d}' for b in mask_bytes)+'"\n')
        stream.write('local buckets={\n')
        for group in buckets:
            stream.write(lua_string('\n'+'\n'.join(group)+'\n')+',\n')
        stream.write(r''' }
local function lookup(_,key)
  if #key<4 or #key>20 then return nil end
  local h=0
  for i=1,#key do h=(31*h+key:byte(i))%4093 end
  local block=buckets[h+1]
  local _,stop=block:find("\n"..key..":",1,true)
  if stop then return block:sub(stop+1,block:find("\n",stop+1,true)-1) end
end
local function entries()
  local b,p=1,1
  return function()
    while buckets[b] do
      local _,stop,k,v=buckets[b]:find("([a-z]+):([^\n]+)\n",p)
      if stop then p=stop+1;return k,v end
      b,p=b+1,1
    end
  end
end
local function mask(s,i,skip)
  local a=i>2 and s:byte(i-2)-96 or 0
  local b=i>1 and s:byte(i-1)-96 or 0
  local c=i+skip<=#s and s:byte(i+skip)-96 or 0
  return (string.unpack("<I4",masks,1+4*((a*27+b)*27+c)))
end
return {mask=mask,words=setmetatable({},{__index=lookup,__pairs=entries}),syllables={
''')
        for key in sorted(syllables):
            char=single.get(key,(0,''))[1]
            stream.write(f'["{key}"]="{char}",\n')
        stream.write('},confirm={\n')
        if confirm.get('quereng', (0,''))[1]!='确认':
            raise ValueError('Missing verified que ren reading')
        for key,(_,word) in sorted(confirm.items()):
            # 却仍 is a legitimate alternative. For longer competing
            # readings like 我却仍, retain the native first choice.
            prefer = key=='quereng' or key not in mixed_full
            stream.write(f'["{key}"]={{{lua_string(word)},{str(prefer).lower()}}},\n')
        stream.write('}}\n')
    (lua/'english_prefix.lua').write_text(compact_table(prefix),encoding='utf-8')
    # Exact common words are protected in mixed Chinese mode; retain all rare
    # entries in the extension, but do not treat every rare Latin token as a word.
    (lua/'english_common.lua').write_text('return {\n' + ''.join('  ['+lua_string(w)+']=true,\n' for w in sorted(curated)) + '}\n',encoding='utf-8')
    (lua/'chinese_priority.lua').write_text(lua_table(cn),encoding='utf-8')
    (lua/'chinese_abbreviations.lua').write_text(compact_table(abbr),encoding='utf-8')
    (lua/'chinese_mixed_v024.lua').write_text(compact_table(mixed),encoding='utf-8')
    (lua/'pinyin_extras.lua').write_text(lua_table(extras),encoding='utf-8')
    for f in (presets/'lua').glob('*.lua'):
        (lua/f.name).write_bytes(f.read_bytes())
    summary={'english_core_rows':len(first),'english_extension_rows':len(rest),'english_core_words':len(core),'chinese_codes':len(cn),'chinese_patch_rows':len(patch),'abbreviation_codes':len(abbr),'abbreviation_words':sum(map(len,abbr.values())),'mixed_codes':len(mixed),'mixed_words':sum(map(len,mixed.values())),'extras_codes':len(extras)}
    summary['correction_codes']=len(correction)
    summary['confirm_codes']=len(confirm)
    (data/'cree-ranking.json').write_text(json.dumps(summary,ensure_ascii=False),encoding='utf-8')
    assert cn['t'][:3]==['他','她','它']
    assert prefix['det'][:3]==['detail','detect','determine']
    return summary
