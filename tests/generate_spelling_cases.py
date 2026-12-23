"""Reproducible public dictionary corpus. No data from the current profile."""
from pathlib import Path
import re
import sys

def generate(index):
    items=re.findall(r'^\["([a-z]{5,14})"\]="([^:"]+):(\d+)",$',index,re.M)
    items.sort(key=lambda row:(-int(row[2]),row[0]))
    adjacent={}
    for row in ('qwertyuiop','asdfghjkl','zxcvbnm'):
        for i,ch in enumerate(row):
            adjacent[ch]=row[i+1 if i+1<len(row) else i-1]
    for i,(s,word,_) in enumerate(items[:500]):
        j=1+i%(len(s)-2)
        a,b,c=s[:j],s[j],s[j+1:]
        yield 'exact',s,word
        for key,typo in [('extra',a+adjacent[b]+b+c),('missing',a+c),('repeated',a+b+b+c),
                         ('adjacent',a+adjacent[b]+c),('transposed',a+c[0]+b+c[1:])]:
            if typo!=s:
                yield key,typo,word

if __name__=='__main__':
    cases=list(generate(Path('weasel/output/cree-data/lua/cree/spell_index.lua').read_text(encoding='utf8')))
    assert len(cases)==2995
    Path(sys.argv[1]).write_text(''.join('\t'.join(row)+'\n' for row in cases),encoding='utf8',newline='\n')
