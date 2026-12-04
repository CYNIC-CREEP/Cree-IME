"""Generate ONLY the brand icon from the original Cree glass tile.
Never modify the Chinese/English state icons. Build output, reproducible on Windows.
"""
from pathlib import Path
from PIL import Image,ImageFont,ImageDraw
import os, shutil
ROOT=Path(__file__).resolve().parents[1]
source=ROOT/'presets/icons/cree_cn.ico'
with Image.open(source) as ico:
    base=ico.ico.getimage((256,256)).convert('RGBA')
# Remove the Chinese glyph by interpolating the clean glass background
# from the pixels just outside its horizontal extent, preserving the rim.
for y in range(43,214):
    left=base.getpixel((55,y))
    right=base.getpixel((201,y))
    for x in range(56,201):
        f=(x-55)/146
        base.putpixel((x,y),tuple(round(a+(b-a)*f) for a,b in zip(left,right)))
fonts=[Path(os.environ.get('WINDIR','C:/Windows'))/'Fonts/seguisb.ttf',Path(os.environ.get('WINDIR','C:/Windows'))/'Fonts/segoeuib.ttf',Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')]
fontpath=next((str(p) for p in fonts if p.is_file()),None)
if not fontpath: raise RuntimeError('No supported brand rendering font')
# Text is slightly smaller than the old glyph; no abbreviation.
font=ImageFont.truetype(fontpath,82)
draw=ImageDraw.Draw(base)
while draw.textbbox((0,0),'Cree',font=font)[2]>187:
    font=ImageFont.truetype(fontpath,font.size-1)
b=draw.textbbox((0,0),'Cree',font=font)
draw.text(((256-b[2]-b[0])/2,(256-b[3]-b[1])/2),'Cree',font=font,fill=(14,54,87,255))
target=ROOT/'weasel/resource/weasel.ico'
base.save(target,sizes=[(16,16),(20,20),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
for dst in [ROOT/'weasel/WeaselSetup/WeaselSetup.ico',ROOT/'settings/src-tauri/icons/icon.ico']:
    dst.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(target,dst)
print('Generated Cree brand ICO; zh.ico and en.ico unchanged.')
