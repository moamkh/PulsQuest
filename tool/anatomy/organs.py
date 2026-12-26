"""Build internal organs from the BodyParts3D 4.0 elementary mesh archive."""
from bake import *
from functools import lru_cache
groups=defaultdict(list)
for table in ('partof','isa'):
    for l in (src/(table+'_element_parts.txt')).read_text().splitlines()[1:]:
        fma,name,item=l.split('\t')
        groups[table,name].append(item)
archive=zipfile.ZipFile(src/'isa_BP3D_4.0_obj_99.zip')
names={Path(k).stem:k for k in archive.namelist() if k.endswith('.obj')}
@lru_cache(None)
def part(fid):
    obj=archive.read(names[fid]).decode('utf8')
    label=re.search('English name : (.*)',obj).group(1)
    pts=np.fromstring(' '.join(re.findall('^v (.*)',obj,re.M)),sep=' ').reshape(-1,3)
    raw=' '.join(re.findall('^f (.*)',obj,re.M))
    tri=np.fromstring(re.sub(r'/[^ ]+','',raw),dtype='i',sep=' ').reshape(-1,3)-1
    return label,pts,tri
def files(name):
    return [fid for fid in (groups['partof',name] or groups['isa',name]) if fid in names]
if __name__=='__main__':
    figure()
    for k in ['right femur','left clavicle','right clavicle','left patella','frontal bone','sacrum','mandible','left calcaneus','left humerus','brain','heart','right lung','liver','left kidney','skin','large intestine','small intestine']:
        parts=[part(f) for f in files(k)]
        if not parts:print('missing',k);continue
        p=np.vstack([a for l,a,t in parts])
        print(k,len(p),p.min(0).round(),p.max(0).round(),len(parts),' '.join([l for l,a,t in sorted(parts,key=lambda x:-len(x[1]))[:6]]))
