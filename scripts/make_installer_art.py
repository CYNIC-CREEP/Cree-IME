"""Render installer-only high-resolution glass artwork; do not upscale an ICO."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import os
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'weasel/output'
def font_path():
    fonts=[Path(os.environ.get('WINDIR','C:/Windows'))/'Fonts/seguisb.ttf',
           Path(os.environ.get('WINDIR','C:/Windows'))/'Fonts/segoeuib.ttf',
           Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')]
    return str(next(p for p in fonts if p.is_file()))
def tile(n):
    # Draw at native high resolution; preserve the blue glass brand, not its low-res pixels.
    mask=Image.new('L',(n,n))
    ImageDraw.Draw(mask).rounded_rectangle((2,2,n-3,n-3),radius=n//4,fill=255)
    glass=Image.new('RGBA',(n,n))
    d=ImageDraw.Draw(glass)
    for y in range(n):
        t=y/max(1,n-1)
        c=tuple(round(a+(b-a)*t) for a,b in zip((218,239,251),(112,180,231)))
        d.line((0,y,n,y),fill=(*c,255))
    glass.putalpha(mask)
    d=ImageDraw.Draw(glass)
    inset=max(2,n//65)
    d.rounded_rectangle((inset,inset,n-1-inset,n-1-inset),radius=n//4,outline=(203,230,246,255),width=inset)
    f=ImageFont.truetype(font_path(),n//3)
    while d.textbbox((0,0),'Cree',font=f)[2]>n*.76:
        f=ImageFont.truetype(font_path(),f.size-1)
    b=d.textbbox((0,0),'Cree',font=f)
    d.text(((n-b[2]-b[0])/2,(n-b[3]-b[1])/2),'Cree',font=f,fill=(14,54,87,255))
    return glass
def build():
    # 4x logical MUI artwork; same aspect ratio for MUI's fit scaling.
    for name,logical,scale,top in [('cree-header.bmp',(150,57),36,10),('cree-finish.bmp',(164,314),66,53)]:
        size=tuple(i*4 for i in logical)
        canvas=Image.new('RGB',size,'#FFFFFF')
        icon=tile(scale*4)
        x=(logical[0]-scale-12) if logical[0]==150 else ((logical[0]-scale)//2)
        canvas.paste(icon,(x*4,top*4),icon)
        canvas.save(OUT/name,format='BMP')
        with Image.open(OUT/name) as saved:
            assert saved.size==size and saved.mode=='RGB'
            assert saved.getpixel((0,0))==(255,255,255)
    print('Generated 4x installer-only Cree artwork.')
if __name__=='__main__':build()
