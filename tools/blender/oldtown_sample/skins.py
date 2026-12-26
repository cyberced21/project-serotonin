from PIL import Image,ImageFilter,ImageEnhance
import glob
for who,sk in(('greta','middleage_caucasian_female'),('rosa','middleage_caucasian_female')):
    p=[x for x in glob.glob(f'mh/data/skins/{sk}/*') if x.lower().endswith(('.png','.jpg'))]
    p=[x for x in p if 'norm' not in x.lower() and 'spec' not in x.lower()][0]; im=Image.open(p).convert('RGB'); print(p,im.size); im=im.resize((2048,2048))
    warm=Image.new('RGB',im.size,(205,140,105) if who=='greta' else (228,165,132))
    im=Image.blend(im,warm,.22)
    for lk,b in(('A',0),('B',5),('C',14)):
        j=im.filter(ImageFilter.GaussianBlur(b)) if b else im
        if lk!='A': j=ImageEnhance.Color(j).enhance(1.12 if lk=='B' else 1.25)
        j.save(f'work/skin_{who}_{lk}.jpg',quality=92)
