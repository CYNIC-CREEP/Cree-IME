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
    mask=Image.new('L',(n*4,n*4))
    ImageDraw.Draw(mask).rounded_rectangle((8,8,n*4-9,n*4-9),radius=n,fill=255)
    mask=mask.resize((n,n),Image.Resampling.LANCZOS)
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
    # Apply the rounded alpha mask LAST, after border and lettering.
    glass.putalpha(mask)
    return glass
def build():
    # Header preserves its aspect ratio. Wizard has a separate square icon.
    ico=tile(512)
    ico.save(OUT/'cree-installer.ico',format='ICO',sizes=[(i,i) for i in (16,24,32,40,48,64,80,96,128,256)])
    # Wizard logo uses a white-matted square bitmap (no icon alpha/mask
    # compatibility artifacts on the white MUI2 page).
    wizard=Image.new('RGB',(512,512),'white')
    wizard.paste(ico,(0,0),ico)
    wizard.save(OUT/'cree-wizard-logo.bmp',format='BMP')
    for name,logical,scale,top in [('cree-header.bmp',(57,57),36,10),('cree-finish.bmp',(164,314),0,0)]:
        size=tuple(i*4 for i in logical)
        canvas=Image.new('RGB',size,'#FFFFFF')
        if scale:
            icon=tile(scale*8).resize((scale*4,scale*4),Image.Resampling.LANCZOS)
            # AspectFitHeight scales by control height; a square source is
            # narrower than the real MUI2 header control at supported DPI.
            # Keep equal horizontal margins to prevent right-edge clipping.
            x=(logical[0]-scale)//2
            canvas.paste(icon,(x*4,top*4),icon)
        canvas.save(OUT/name,format='BMP')
        with Image.open(OUT/name) as saved:
            assert saved.size==size and saved.mode=='RGB'
            assert saved.getpixel((0,0))==(255,255,255)
    print('Generated 4x installer-only Cree artwork.')
if __name__=='__main__':build()
