"""Assemble packed mesh data offline. See assets/anatomy/SOURCES.md."""
from organs import *
from scipy.sparse import coo_matrix

def build_surface(name,area,hexcode,arrays,skin=False):
    v=[];t=[];count=0
    for p,idx in arrays:
        v.append(p); t.append(idx+count);count+=len(p)
    p=np.vstack(v);tri=np.vstack(t)
    a,b,c=tri.T
    normal=np.zeros_like(p)
    fn=np.cross(p[b]-p[a],p[c]-p[a])
    # Area-weighted normals with curvature shading at creases
    for i in [a,b,c]:np.add.at(normal,i,fn)
    normal/=np.maximum(1e-10,np.linalg.norm(normal,axis=1,keepdims=True))
    indices=np.concatenate((a,b,c)); targets=np.concatenate((b,c,a))
    edges=coo_matrix((np.ones(len(indices)),(indices,targets)),shape=(len(p),len(p))).tocsr()
    edges+=edges.T
    mid=(edges@p)/np.maximum(edges.sum(1).A,1)
    d=mid-p
    occlusion=np.maximum(0,np.sum(normal*d,axis=1)/(np.linalg.norm(d,axis=1)+.0007))
    base=(np.array(list(bytes.fromhex(hexcode)))/255.)**2.2
    col=np.rint(base[None,:]*(1-.46*occlusion[:,None])*255).astype('u1')
    if skin:
        # A monochrome suit with shorts, split into interactive regions.
        ctr=p[tri].mean(1)
        x,y,z=ctr.T
        tags=np.select([y>1.5,y>1.432,(abs(x)>.17)&(y>.6),y<.895,y<1.17],
                       ['head','neck','arm','leg','abdomen'],default='chest')
        for label in np.unique(tags):
            for side in (['left','right'] if label in ('arm','leg') else ['']):
                mask=(tags==label)
                if side:mask&=((x>0)==(side=='left'))
                fi=tri[mask]
                if not len(fi):continue
                ids,inv=np.unique(fi.reshape(-1),return_inverse=True)
                r=(side+' '+label).strip()
                insert(r.title(),'skin',r,p[ids],normal[ids],col[ids],inv.reshape(-1,3),side,kind='skin')
        return
    insert(name,'organs',area,p,normal,col,tri,kind='organ')

def bp(name,area,color,ids=None,skin=False):
    arrays=[]
    for k in ids or files(name.lower()):
        _,verts,faces=part(k)
        # Source BodyParts3D axes are X left, Y posterior and Z superior, in mm.
        p=verts[:,[0,2,1]]*[1,1,-1]+[0,78,-79.5]
        if skin:
            # Smooth the pelvis into a plain training-suit shape.
            x,y,z=p.T
            blend=np.clip((100-abs(y-825))*.02,0,1)*np.clip((90-abs(x))*.02,0,1)
            p[:,2]=np.where(z>0,z+(55-z)*blend,z)
        arrays.append((p/1000,faces))
    assert arrays,name
    build_surface(name,area,color,arrays,skin)
def lung_lobes():
    # Read only MVert / MLoop / MPoly blocks of the five lobe meshes from
    # the pinned Blender 3.05 file. No archive scripts are ever imported.
    z=zipfile.ZipFile(src/'Z-Anatomy.zip')
    data=z.read('Z-Anatomy/Startup.blend')
    assert data[:12]==b'BLENDER-v305'
    i=12; count=0;active=False
    while i+24<=len(data):
        code,n,_,typ,c=struct.unpack_from('<4siQii',data,i)
        if code[:2]==b'ME':
            name=data[i+66:i+130].split(b'\0')[0].decode('utf8',errors='ignore')
            active=bool(re.fullmatch('(Inferior|Middle|Superior) lobe of (left|right) lung',name))
        if active:
            if typ==316:p=np.frombuffer(data,'<f4',4*c,i+24).reshape(-1,4)[:,:3].astype(float)
            if typ==298:loops=np.frombuffer(data,'<i4',2*c,i+24).reshape(-1,2)[:,0]
            if typ==297:
                faces=np.frombuffer(data,'<i4',3*c,i+24).reshape(-1,3)
                tri=np.array([[loops[start],loops[start+j],loops[start+j+1]] for start,size,_ in faces for j in range(1,size-1)])
                # One subdivision pass, with gentle relaxation at polygon joins.
                nverts=len(p);e=np.vstack([tri[:,[0,1]],tri[:,[1,2]],tri[:,[2,0]]])
                pairs,index=np.unique(np.sort(e,axis=1),axis=0,return_inverse=True)
                p=np.vstack([p,p[pairs].mean(1)])
                a,b,c=tri.T;ab,bc,ca=index.reshape(3,-1)+nverts
                tri=np.vstack([np.stack(rows,1) for rows in [(a,ab,ca),(b,bc,ab),(c,ca,bc),(ab,bc,ca)]])
                for j in range(2):
                    adj=np.zeros_like(p);s=np.zeros(len(p))
                    for d in (1,2):
                        np.add.at(adj,tri.ravel(),p[np.roll(tri,d,axis=1).ravel()])
                        np.add.at(s,tri.ravel(),1)
                    p[s>0]=p[s>0]*.43+.57*adj[s>0]/s[s>0,None]
                build_surface(name,'lungs',{'Superior':'e3878c','Middle':'d87a7a','Inferior':'c56870'}[name.split()[0]],[(p,tri)])
                active=False;count+=1
        i+=24+n
    assert count==5
if __name__=='__main__':
    figure()
    lung_lobes()
    bp('Brain','brain','e5aca3',[k for k in files('brain') if not re.search('ventric|capsule|choroid|plexus|fornix',part(k)[0],re.I)])
    bp('Heart','heart','ad3341',['FJ2428','FJ2438','FJ2439'])
    bp('Aorta','heart','d84238')
    for nm in ('Left renal artery','Right renal artery','Left common iliac artery','Right common iliac artery'):
        bp(nm,'kidneys' if 'renal' in nm else 'abdomen','c33832',groups['isa',nm.lower()])
    for nm in ('Superior vena cava','Inferior vena cava','Pulmonary trunk'):
        bp(nm,'heart','547bb1')
    bp('Liver','liver','963e37',[k for k in files('liver') if re.search('Hepatovenous|Caudate lobe',part(k)[0])])
    bp('Trachea','lungs','cfaf98')
    bp('Main bronchi','lungs','e3b6a5',files('bronchus'))
    bp('Esophagus','digestive','cf8075')
    bp('Stomach','digestive','e98679')
    bp('Spleen','abdomen','8c415f')
    bp('Pancreas','digestive','e3a854',['FJ1895'])
    bp('Gallbladder','liver','7e9854')
    bp('Duodenum','digestive','dd8f69')
    bp('Jejunum','digestive','e7a387')
    bp('Ileum','digestive','d99074')
    for nm in ('Ascending colon','Transverse colon','Descending colon','Rectum','Appendix','Cecum'):
        bp(nm,'digestive','c7746e')
    for side in ('Left','Right'):
        bp(side+' kidney','kidneys','ac4845')
        bp(side+' adrenal gland','kidneys','ebb250')
        bp(side+' ureter','kidneys','d5a77b')
    bp('Urinary bladder','abdomen','dda288')
    bp('Skin','skin','7ec4c4',skin=True)
    write()
