"""Lay out real XCTAttachment screen captures, without substituting any app UI."""
from pathlib import Path
import json, sys
from PIL import Image, ImageDraw, ImageOps

root = Path(__file__).resolve().parents[1]
shots = {}
def add(run):
    folder = root/'.build'/(run+'-shots')
    for case in json.loads((folder/'manifest.json').read_bytes()):
        for item in case['attachments']:
            name = item['suggestedHumanReadableName'].split('_0_')[0]
            file = folder/item['exportedFileName']
            if file.suffix=='.png' and 'Screenshot' not in name:
                if name in ('gallery', 'camera', 'recents'):
                    shots.setdefault(name,file)
                else:
                    shots[name]=file

def board(filename, names, columns, side, gap, margin, compact=False):
    height = round(side*(667/375 if compact else 852/393))
    rows = (len(names)+columns-1)//columns
    w = 2*margin + columns*side + (columns-1)*gap
    h = 2*margin + rows*height + (rows-1)*gap
    result=Image.new('RGB',(w,h),'#0f101e')
    draw=ImageDraw.Draw(result)
    for y in range(h):
        k = y/h
        draw.line((0,y,w,y),fill=(int(26-15*k),int(20+7*k),int(48-13*k)))
    for idx,name in enumerate(names):
        with Image.open(shots[name]) as capture:
            if abs(capture.height/capture.width-height/side)>0.03: raise ValueError((name,capture.size))
            screen=ImageOps.contain(capture.convert('RGB'),(side,height),Image.Resampling.LANCZOS)
        mask=Image.new('L',(screen.width*4,screen.height*4),0)
        ImageDraw.Draw(mask).rounded_rectangle((0,0,mask.width-1,mask.height-1),radius=round(side*(0.15 if compact else 0.48)),fill=255)
        x=margin+(idx%columns)*(side+gap)+(side-screen.width)//2
        y=margin+(idx//columns)*(height+gap)+(height-screen.height)//2
        result.paste(screen,(x,y),mask.resize(screen.size, Image.Resampling.LANCZOS))
    result.save(filename,optimize=True)
    print(filename.name, result.size, names)

if __name__=='__main__':
    for run in sys.argv[2:]: add(run)
    print('Available:',*shots)
    if sys.argv[1]=='deliver':
        if 'journey' in shots:
            shots['rides']=shots['journey']
        board(root/'.build/iFruit-preview.png',['desktop','alerts','lock'],3,600,25,44)
        board(root/'.build/iFruit-apps.png',
              ['messages','garage','rides','contacts','camera','bank','fitness','gallery',
               'snap','news','weather','scanner','settings','listings','papers','recents'],4,421,22,38)
    else:
        order = ['desktop','lock','alerts','recents','contact','message','article','socialDetail','camera','gallery',
                 'photo','composer','posted','contacts','call','callHistory','listings','owned','bank','messages','garage',
                 'rides','wallet','snap','scanner','news','weather','fitness','sample','settings','papers','tones','english',
                 'early','scanResult','delivery','journey']
        ordered = [name for name in order if name in shots]
        board(root/'.build'/(sys.argv[1]+'.png'),ordered,6,211,8,10,sys.argv[1].startswith('SE'))
