"""Build the branded NSIS header and finish-page bitmaps from Cree's icon."""
from pathlib import Path
from PIL import Image, ImageDraw
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'weasel/output'
def build():
    with Image.open(ROOT/'weasel/resource/weasel.ico') as ico:
        icon=ico.ico.getimage((256,256)).convert('RGBA')
    for name,size,scale in [('cree-header.bmp',(150,57),42),('cree-finish.bmp',(164,314),96)]:
        canvas=Image.new('RGB',size,'#F4F6FA')
        draw=ImageDraw.Draw(canvas)
        w,h=size
        if w==150:
            draw.rounded_rectangle((83,4,144,52),radius=13,fill='#E0EDF9')
            pos=(93,7)
        else:
            draw.rounded_rectangle((9,9,w-10,h-10),radius=23,fill='#D8E8F7')
            draw.rounded_rectangle((23,79,w-24,235),radius=24,fill='#ECF4FC')
            pos=((w-scale)//2,(h-scale)//2)
        tile=icon.resize((scale,scale),Image.Resampling.LANCZOS)
        canvas.paste(tile,pos,tile)
        canvas.save(OUT/name,format='BMP')
        with Image.open(OUT/name) as saved:
            assert saved.size==size and saved.mode=='RGB'
    print('Generated branded 150x57 and 164x314 NSIS bitmaps.')
if __name__=='__main__':build()
