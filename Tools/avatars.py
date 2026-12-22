"""Render the four handset portraits and fictional contact and social avatars."""
from PIL import Image, ImageDraw
from pathlib import Path
from math import pi, sin, cos

out = Path(__file__).resolve().parents[1]/'Artwork'
scale = 8
def points(items):
    return [(round(x*scale),round(y*scale)) for x,y in items]
def blob(c,x,y,w,h):
    d.ellipse(points([(x-w,y-h),(x+w,y+h)]),fill=c)
def path(c,first,*segments):
    p = [first]
    for seg in segments:
        if len(seg)==2:
            p.append(seg)
        else:
            x,y=p[-1]; a,b,X,Y=seg
            for k in range(1,25):
                s=k/24
                p.append((x*(1-s)**2+2*a*s*(1-s)+X*s*s,y*(1-s)**2+2*b*s*(1-s)+Y*s*s))
    d.polygon(points(p),fill=c)
def line(c,w,*p):
    d.line(points(p),fill=c,width=round(w*scale),joint='curve')

palettes = [
    ('#9EADD0','#CBCFE7','#263D68','#F0AF7C','#BA6748','#281B29','#4B2C30'),
    ('#D77AA7','#FFBCA0','#87316A','#965130','#6A342B','#180F22','#34213A'),
    ('#41ADAF','#9EE4D2','#215092','#C57955','#8B4336','#271F36','#211D2D'),
    ('#FBA674','#FFE3A9','#204457','#F6BD93','#C67055','#421E32','#B4423D')]
media = out.parent/'Media'
avatars = [out/f'portrait{n}.jpg' for n in range(4)]
avatars += [media/(name+'.jpg') for name in
            'vince nina benny tracy ken ruby archie mia lee jo tom sol otis rae'.split()]
avatars += [media/f'sm_a{n}.jpg' for n in range(1,13) if n != 5]
themes = [('265C93','72B6E9','FA7163','39305E'), ('D98439','FFE279','315882','672639'),
          ('137570','86E4B7','E84D68','1E444F'), ('843D9A','DE96F5','173150','8B2756'),
          ('AE3C53','FFA486','6743AA','281A4D'), ('3675CC','97E4FF','0E706F','673B3A'),
          ('7F4B95','F0A3CC','312A6D','484062')]
for index, filename in enumerate(avatars):
    i = index % 4
    bg,light,shirt,skin,shadow,ink,hair = palettes[i]
    if index >= 4:
        bg,light,shirt,hair = ['#'+code for code in themes[(index-4)%len(themes)]]
        skin,shadow,ink = palettes[(i+index//4)%4][3:6]
    im=Image.new('RGB',(128*scale,128*scale),bg); d=ImageDraw.Draw(im)
    blob(light,68,99,65,75)
    if i in (1,3):
        blob(hair,62,62,41,54)
        if i==1:
            for k in range(16): blob(ink,61+31*cos(k*pi/8),54+33*sin(k*pi/8),15,16)
        else: blob(hair,46,28,22,22)
    blob(shirt,63,134,54,31)
    path(shadow,(49,82),(82,85),(83,108),(70,129,48,110))
    path(skin,(51,97),(74,102),(74,109),(68,120,51,108))
    path('#F6FAF9',(47,100),(51,109,66,116),(60,128),(38,108))
    path('#CED5EA',(83,102),(84,112,66,116),(74,128),(94,109))
    blob(ink,61,57,37,43)
    blob(shadow,30,72,9,11); blob(skin,33,70,9,11); blob(shadow,32,72,5,6)
    blob(shadow,97,68,7,10)
    path(shadow,(34,47),(45,20,92,34),(103,71,94,88),(83,107,66,109),(49,109,37,90))
    path(skin,(41,43),(72,18,94,39),(102,69,94,85),(85,101,71,103),(51,102,44,86))
    if i in (0,2):
        path(ink,(35,67),(43,74,46,83),(58,91,67,84),(72,82,81,84),(96,91,99,72),(97,93,88,101),(78,113,65,110),(39,106,35,79))
        path(hair,(39,82),(55,98,72,96),(87,99,96,86),(87,109,69,108),(48,104,39,82))
    for x,y in [(56,65),(86,62)]:
        blob('#FFFFF5',x,y,8,8); blob(ink,x+2,y,5.5,7.2); blob('#FFFFFF',x+0.3,y-3,1.7,1.9)
        path(ink,(x-10,y-10),(x-6,y-20,x+9,y-13),(x+8,y-9),(x-1,y-13,x-10,y-8))
    if i==2:
        line('#FFB23F',2.4,(40,60),(98,55))
        for x,y in [(56,64),(86,62)]:
            blob('#FBC65D',x,y,13.4,11.4); blob('#221934',x,y,11.9,9.8)
            line('#605589',3,(x-8,y+3),(x,y-6))
    path(shadow,(73,66),(73,74,79,76),(81,80,70,79),(74,78,73,66))
    path(ink,(60,86),(71,89,83,84),(77,98,65,94),(61,92,60,86))
    path('white',(62,87),(74,90,81,86),(75,95,64,91))
    if i in (0,1,3): blob('#FAE298',29,82,3.1,3.1); blob('#FFFAD6',28,81,1.2,1.2)
    path(hair,(34,67),(11,11,74,17),(109,19,98,49),(83,45,81,32),(73,49,41,55),(40,70),(34,67))
    if i==0:
        path('#17203A',(25,60),(16,18,52,12),(85,4,100,35),(56,35,25,60))
        path('#273555',(29,48),(30,20,51,17),(61,11,75,15),(55,26,58,36))
        path('#111933',(33,51),(24,48,11,63),(6,70,17,68),(31,65,33,60))
        path('#3F5777',(32,51),(64,31,99,34),(100,40),(61,40,33,59))
        line('#FFD888',2,(62,43),(79,38)); blob('#FFE190',66,42,1.5,1.5)
    elif i==1:
        for x,y in [(38,39),(52,30),(68,26),(83,28),(96,33)]: blob(hair,x,y,11,11)
    elif i==3:
        path('#D56245',(26,54),(26,24,77,22),(63,41,26,54))
    if index >= 4:
        if index//4 % 2: im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if index//4 in (2, 3, 6):
            d = ImageDraw.Draw(im)
            for x,y in [(18,31),(107,21),(112,96)]:
                path('white',(x-5,y),(x-1,y-1),(x,y-6),(x+1,y-1),(x+5,y),(x+1,y+1),(x,y+6),(x-1,y+1))
    im.resize((384,384),Image.Resampling.LANCZOS).save(filename,quality=95,subsampling=0)
