"""Render the original brand tile with transparent source edges, no extra framing."""
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'weasel/output'
def build():
    with Image.open(ROOT/'weasel/resource/weasel.ico') as ico:
        icon=ico.ico.getimage((256,256)).convert('RGBA')
    for name,size,scale in [('cree-header.bmp',(150,57),40),('cree-finish.bmp',(164,314),80)]:
        canvas=Image.new('RGB',size,'#F4F6FA')
        tile=icon.resize((scale,scale),Image.Resampling.LANCZOS)
        pos=(size[0]-scale-10,(size[1]-scale)//2) if size[0]==150 else ((size[0]-scale)//2,(size[1]-scale)//2)
        canvas.paste(tile,pos,tile)
        canvas.save(OUT/name,format='BMP')
        with Image.open(OUT/name) as saved:
            assert saved.size==size and saved.mode=='RGB'
    print('Generated clean Cree installer resources.')
if __name__=='__main__':build()
