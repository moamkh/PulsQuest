"""Bake the Pulse Quest atlas. Python 3.11+, numpy and scipy. See SOURCES.md."""
import hashlib, json, struct, zipfile, re
from collections import defaultdict
from pathlib import Path
import numpy as np

root = Path(__file__).resolve().parents[2]
dest = root / 'assets/anatomy'
src = root / '.tools/atlas'
meshes,vertices,indices,anchors = [],[],[],{}
def insert(name,group,region,p,n,c,t,side='',fma='',kind=''):
    p = np.ascontiguousarray(p,dtype='f')
    n = np.array(n,dtype='f')
    t = np.asarray(t).reshape(-1,3)
    assert t.min()>=0 and t.max()<len(p) and np.isfinite(p).all()
    assert np.isfinite(n).all() and abs(p).max()<3.27
    # Little endian, local units = 0.1mm, colors in linear light.
    v=np.zeros((len(p),16),'u1')
    v[:,:6]=np.rint(p*10000).astype('<i2').view('u1').reshape(-1,6)
    v[:,8:11]=np.rint(n.clip(-1,1)*127).astype('i1').view('u1')
    v[:,12:15]=c[:,:3]
    v[:,15]=255
    entry=dict(name=name,group=group,region=region,side=side,kind=kind,fma=fma,
               first=sum(a.size for a in indices),count=t.size,
               bounds=np.round(np.r_[p.min(0),p.max(0)].astype(float),5).tolist())
    meshes.append(entry)
    indices.append((t.astype(np.uint32)+sum(len(a) for a in vertices)).astype('<u4'))
    vertices.append(v)
    anchors[name.lower()]=p
def region(x,p):
    name=x['name'].lower()
    side=x['side']
    a,b,c=(p.max(0)+p.min(0))/2
    if b>1.51 or x.get('tissue') in ['eye','tooth']:return 'head'
    if b>1.433:return 'neck'
    if side in ['left','right']:
        if abs(a)>.157 and b>.60 or re.search(r'humerus|biceps brachii|deltoid|triceps brachii|brachialis|clavicle|scapula|thumb|finger|carpal|ulna|wrist|forearm|radial',name):return side+' arm'
        if b<.854 or 'gluteus' in name or 'femur' in name:return side+' leg'
    if re.search(r'cervical|hyoid|scalene|sternocleidomastoid',name):return 'neck'
    if re.search(r'vertebra|disc|sacrum|coccyx|rib|sternum|lumbar|thoracic|atlas|axis',name):return 'bones'
    if 'pelvi' in name or 'hip bone' in name:return 'joints'
    return 'abdomen' if b<1.19 else 'chest'
def figure():
    data=(src/'ecorche.glb').read_bytes()
    length=struct.unpack_from('<I',data,12)[0]
    j=json.loads(data[20:20+length])
    def read(i):
        a=j['accessors'][i]
        v=j['bufferViews'][a['bufferView']]
        code={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2'}[a['componentType']]
        size=np.dtype(code).itemsize
        cols={'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
        start=28+length+v.get('byteOffset',0)+a.get('byteOffset',0)
        return np.ndarray((a['count'],cols),code,data,start,(v.get('byteStride',cols*size),size))
    for item in j['nodes']:
        if 'mesh' not in item:continue
        x=item['extras']
        q=j['meshes'][item['mesh']]['primitives'][0]
        p,n,c=[read(q['attributes'][k]) for k in ('POSITION','NORMAL','COLOR_0')]
        p=p.astype(float)/10000
        kind=x.get('tissue','muscle')
        group={'skeleton':'bones','superficial muscles':'surface','deep muscles':'deep'}[x['layer']]
        insert(x['name'],group,region(x,p),p,n/127.,c,read(q['indices']),x['side'],x.get('fma',''),kind)
def write():
    assert len(meshes)>630
    v=np.vstack(vertices)
    t=np.vstack(indices)
    assert t.max()<len(v)
    (dest/'atlas.json').write_text(json.dumps(meshes,indent=1),encoding='utf8')
    (dest/'vertices.bin').write_bytes(v.tobytes())
    (dest/'indices.bin').write_bytes(t.tobytes())
    print(len(meshes),'structures,',len(v),'vertices,',len(t),'triangles')
    for g in ('bones','surface','deep','organs','skin'):
        items=[m for m in meshes if m['group']==g]
        print(g,len(items),sum(m['count']//3 for m in items))
