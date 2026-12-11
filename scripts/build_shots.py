#!/usr/bin/env python3
"""Prepara as fotos reais do carrossel (limpas) e o mapeamento do corpo que o site desenha por cima.
Uso:
  python3 scripts/build_shots.py detect PASTA_DAS_FOTOS 9203 ...   (precisa de mediapipe e do modelo pose_landmarker_heavy.task)
  python3 scripts/build_shots.py render PASTA_DAS_FOTOS site 9203 9188 9199 9185
As posições das articulações ficam em scripts/shots-poses.json (as da 9203 e da 9176 foram ajustadas à mão).
O mapeamento sai em scripts/shots-overlay.json (coordenadas da foto de 1200x900).
As fotos originais não vão para o repositório; a saída sai sem metadados (sem EXIF nem localização).
"""
import json, sys, glob, os
from PIL import Image, ImageOps, ImageDraw, ImageFilter, ImageEnhance

CFG = {
 '9203': dict(det=(1050,450,1650,1050), out=(780,380,1740,1100)),
 '9188': dict(det=(850,350,1500,1350), out=(560,300,1800,1230)),
 '9199': dict(det=(980,420,1480,1020), out=(760,420,1560,1020)),
 '9185': dict(det=(950,550,1450,1200), out=(780,590,1620,1220)),
 '9178': dict(det=(380,480,880,980), out=(200,420,1000,1020)),
 '9182': dict(det=(1370,450,1870,950), out=(1216,430,2016,1030)),
 '9176': dict(det=(790,500,1290,1000), out=(670,480,1390,1020)),
}
SRC = '.'
POSES = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'shots-poses.json')
GEO = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'shots-overlay.json')
def load(n): return ImageOps.exif_transpose(Image.open(glob.glob(os.path.join(SRC, '*IMG_'+n+'.*'))[0])).convert('RGB')
def detect(im, box):
    import numpy as np, mediapipe as mp
    from mediapipe.tasks import python as mpt
    from mediapipe.tasks.python import vision
    x0,y0,x1,y1 = box; c = im.crop(box)
    opts = vision.PoseLandmarkerOptions(base_options=mpt.BaseOptions(model_asset_path='/tmp/models/pose_landmarker_heavy.task'),
        num_poses=1, min_pose_detection_confidence=0.2, min_pose_presence_confidence=0.2)
    det = vision.PoseLandmarker.create_from_options(opts)
    r = det.detect(mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(np.asarray(c)))); det.close()
    if not r.pose_landmarks: return None
    return [[x0+l.x*c.width, y0+l.y*c.height, l.visibility] for l in r.pose_landmarks[0]]

J = {'nose':0,'ls':11,'rs':12,'le':13,'re':14,'lw':15,'rw':16,'lh':23,'rh':24,'lk':25,'rk':26,'la':27,'ra':28}
BONES = [('ls','rs'),('ls','le'),('le','lw'),('rs','re'),('re','rw'),('ls','lh'),('rs','rh'),('lh','rh'),
         ('lh','lk'),('lk','la'),('rh','rk'),('rk','ra'),('neck','nose')]
YEL = (255,214,10)
OW, OH = 1200, 900

def geometry(n, p):
    """Mapeamento em coordenadas da foto de saída (1200x900): caixa do corpo, ossos e articulações."""
    X0,Y0,X1,Y1 = CFG[n]['out']; S = OW/(X1-X0)
    P = {k: ((p[v][0]-X0)*S, (p[v][1]-Y0)*S) for k,v in J.items()}
    P['neck'] = ((P['ls'][0]+P['rs'][0])/2, (P['ls'][1]+P['rs'][1])/2)
    xs=[q[0] for q in P.values()]; ys=[q[1] for q in P.values()]; pad=0.12*(max(ys)-min(ys))
    box = [min(xs)-pad*1.4, min(ys)-pad*1.8, max(xs)+pad*1.4, max(ys)+pad*0.6]
    r = lambda v: round(v, 1)
    return dict(box=[r(v) for v in box],
                bones=[[r(P[a][0]), r(P[a][1]), r(P[b][0]), r(P[b][1])] for a,b in BONES],
                joints=[[r(x), r(y)] for x,y in P.values()])

def render(n, out_path):
    """Foto limpa: só o recorte, o tamanho e um leve ajuste de cor. O mapeamento é desenhado pelo site por cima."""
    c = CFG[n]; im = load(n)
    for b in c.get('blur', []):
        reg = im.crop(b).filter(ImageFilter.GaussianBlur(28))
        m = Image.new('L', reg.size, 0); ImageDraw.Draw(m).ellipse([0,0,reg.width,reg.height], fill=255)
        im.paste(reg, b[:2], m.filter(ImageFilter.GaussianBlur(12)))
    im = im.crop(c['out']).resize((OW,OH), Image.LANCZOS)
    im = ImageEnhance.Color(ImageEnhance.Contrast(im).enhance(1.06)).enhance(1.08)
    im.save(out_path, 'JPEG', quality=80, optimize=True, progressive=True)

if __name__ == '__main__':
    cmd, SRC = sys.argv[1], sys.argv[2]
    poses = json.load(open(POSES)) if os.path.exists(POSES) else {}
    if cmd == 'detect':
        for n in sys.argv[3:]:
            p = detect(load(n), CFG[n]['det']); print(n, 'ok' if p else 'NONE')
            if p: poses[n] = [[round(x,1), round(y,1)] for x,y,_ in p]
        json.dump(poses, open(POSES,'w'))
    else:
        outdir = sys.argv[3]
        geo = json.load(open(GEO)) if os.path.exists(GEO) else {}
        for n in sys.argv[4:]:
            render(n, os.path.join(outdir, f'shot-{n}.jpg')); geo[n] = geometry(n, poses[n]); print('ok', n)
        json.dump(geo, open(GEO,'w'), separators=(',',':'))
