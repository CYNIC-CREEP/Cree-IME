"""Optional offline asset checks: pip install pyyaml pillow."""
from pathlib import Path
import yaml,hashlib,json
from PIL import Image
root=Path(__file__).resolve().parents[1]
class UniqueLoader(yaml.SafeLoader): pass
def construct_mapping(loader,node,deep=False):
    result={}
    for key,value in node.value:
        k=loader.construct_object(key,deep=deep)
        if k in result: raise ValueError(f'duplicate YAML key: {k}')
        result[k]=loader.construct_object(value,deep=deep)
    return result
UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG,construct_mapping)
for p in sorted((root/'presets').glob('*.yaml')):
    obj=yaml.load(p.read_text(encoding='utf-8'),Loader=UniqueLoader)
    assert list(obj)==['patch']; print(p.name,'valid YAML',len(obj['patch']))
for p in sorted((root/'presets/icons').glob('*.ico')):
    im=Image.open(p); sizes=im.ico.sizes(); assert len(sizes)==8
    for s in sizes: im.ico.getimage(s).load()
    print(p.name,'8 decoded sizes',hashlib.sha256(p.read_bytes()).hexdigest())
