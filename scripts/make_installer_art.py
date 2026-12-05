"""Create a consistent white header and restrained brand art for native MUI2."""
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'weasel/output'
def build():
    with Image.open(ROOT/'weasel/resource/weasel.ico') as ico:
        icon=ico.ico.getimage((256,256)).convert('RGBA')
    for name,size,scale in [('cree-header.bmp',(150,57),36),('cree-finish.bmp',(164,314),76)]:
        canvas=Image.new('RGB',size,'#FFFFFF')
        tile=icon.resize((scale,scale),Image.Resampling.LANCZOS)
        pos=(size[0]-scale-12,(size[1]-scale)//2) if size[0]==150 else ((size[0]-scale)//2,88)
        canvas.paste(tile,pos,tile)
        canvas.save(OUT/name,format='BMP')
        with Image.open(OUT/name) as saved:
            assert saved.size==size and saved.mode=='RGB'
            assert saved.getpixel((0,0))==(255,255,255)
    print('Generated consistent white Cree installer resources.')
if __name__=='__main__':build()
