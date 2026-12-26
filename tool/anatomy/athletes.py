# Pulse Quest · 3-D character artwork. Coordinates in centimetres.
import numpy as np, struct, os, sys
from scipy.interpolate import PchipInterpolator as spline
from scipy.spatial import ConvexHull
from skimage.measure import marching_cubes
from pathlib import Path
out=Path('assets/anatomy')
pi=np.pi
sin,cos,exp,absq,clip=np.sin,np.cos,np.exp,np.abs,np.clip
def sat(x):return clip(x,0,1)
def mix(a,b,h):return a+(b-a)*h
def sm(a,b,x):
 t=sat((x-a)/(b-a))
 return t*t*(3-2*t)
def ga(x,y):return exp(-np.square(x/y))
def color(rgb):return np.array([int(rgb[i:i+2],16) for i in [0,2,4]])/255
def paint(c,k,h):return mix(c,color(k),np.asarray(h)[...,None])
def soft(a,b,r):
 h=sat(.5+(b-a)*.5/r)
 return mix(b,a,h)-r*h*(1-h)
def unit(v):return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-8)
def interp(rows):
 t=np.array(rows)
 return spline(t[:,0],t[:,1:])
def at(line,y):return np.moveaxis(line(clip(y,*line.x[[0,-1]])),-1,0)
def add(v,f,col,region,typ=0):
 v=np.asarray(v).reshape(-1,3)
 if isinstance(col,str):col=color(col)
 c=np.broadcast_to(col,v.shape)
 f=np.asarray(f).reshape(-1,3)
 meshes.append([v,f,c,np.broadcast_to(region,(len(v),)),np.broadcast_to(typ,(len(v),))])
def grid(p,c,r,typ=0,wrap=True):
 m,n=p.shape[:2];ix=np.arange(n*(m-1)).reshape(m-1,n)
 a=ix if wrap else ix[:,:-1]
 b=np.roll(ix,-1,axis=1)[:,:a.shape[1]]
 f=np.concatenate([np.stack([a,b,a+n],-1),np.stack([b,b+n,a+n],-1)])
 if type(c)!=str:c=np.broadcast_to(c,p.shape).reshape(-1,3)
 add(p,f,c,r,typ)
def sphere(ctr,rad,c,r=4,typ=0,n=16,m=12,rot=0,tilt=0):
 a=np.arange(n)[None,:]*2*pi/n
 b=np.linspace(-pi/2+.001,pi/2-.001,m)[:,None]
 x,y,z=rad[0]*sin(a)*cos(b),rad[1]*sin(b)+a*0,rad[2]*cos(a)*cos(b)
 x,y=x*cos(rot)-y*sin(rot),y*cos(rot)+x*sin(rot)
 y,z=y*cos(tilt)-z*sin(tilt),z*cos(tilt)+y*sin(tilt)
 grid(np.stack([x,y,z],-1)+ctr,c,r,typ)
def cord(path,width,c,r=4,typ=0,n=9):
 path=np.array(path);k=unit(np.gradient(path,axis=0))
 v=unit(np.cross(k,[0,0,1] if np.max(absq(k[:,2]))<.97 else [1,0,0]))
 w=np.cross(k,v)
 a=np.arange(n)*2*pi/n
 p=path[:,None,:]+(v[:,None,:]*cos(a)[None,:,None]+w[:,None,:]*sin(a)[None,:,None])*np.broadcast_to(width,len(k))[:,None,None]
 grid(p,c,r,typ)
def body():
 global arms,legs,torso
 # Hip, lumbar curve, floating ribs, chest, trapezius, cervical column
 female=[[75,.6,.7,-.6],[77,8,6,-.6],[80,14.4,11,-1],[84,17.1,12.4,-1.7],[88,17.8,12.7,-1.8],[92,17.3,12,-1.2],[96,16.3,11.3,-.4],[100,15,10.6,.15],[105,13.4,9.6,.3],[110,12.3,9,.3],[114,12.6,9.4,.15],[118,13.6,9.8,-.25],[121,14.3,10.3,-.75],[126,14.8,10.8,-1.05],[130,15.2,10.7,-1.1],[135,15.3,10.1,-.8],[139,16.4,9,-.6],[142,17,7.6,-.4],[144,15.1,6.6,-.3],[146,9.3,5.9,-.3],[149,5.65,5.35,0],[153,5.1,5.25,.4],[157,5.2,5,.65],[160,.1,.1,.6]]
 male=[[75,.5,.5,-.4],[77,8,6,-.4],[80,13.3,10.5,-1],[84,16,11.8,-1.3],[88,16.4,12.3,-1.1],[92,16.1,11.9,-.6],[96,15.4,11.4,-.1],[100,14.9,11.1,.3],[105,14.2,10.9,.45],[110,14.1,10.6,.5],[114,14.7,10.8,.2],[118,15.8,11.35,-.3],[121,16.8,11.8,-.65],[126,17.8,12.3,-1.1],[130,18.3,12.45,-1.25],[135,18.4,11.8,-.8],[139,19.5,10.2,-.5],[142,20,8.65,-.45],[144,17.6,7.75,-.4],[146,12.4,7.1,-.4],[149,7,6.55,0],[153,6.2,6,.45],[157,6,6,.65],[160,.1,.1,.65]]
 torso=interp(mix(np.array(male),np.array(female),fem))
 # each limb has a moving center, transverse radius and depth
 arms=interp([[82,39,.2,.3,-1],[86,38,2.4,2.9,-1],[91,36.1,2.6,2.9,-1.15],[95,34.8,2.95,3.55,-1.35],[101,32.7,3.65,4.35,-1.5],[106,31,3.95,4.75,-1.75],[110,29.3,3.8,4.25,-2.1],[114,27.7,4.3,4.7,-1.65],[120,25.9,4.95,5.65,-.9],[125,24,5.05,5.9,-.75],[130,22.2,5,5.85,-.8],[135,20,6.2,7,-.8],[139,18.8,6.45,7.15,-.65],[142,17.7,5.5,6.6,-.55],[144,17.05,3,4.9,-.55],[145,16.4,.3,1,-.55]])
 legs=interp([[4,13.1,2.6,3,-2.3],[8,13.1,3.4,4,-2.5],[12,13,3.4,3.95,-2.3],[16,12.6,3.35,4,-1.85],[21,12.2,3.85,4.45,-1.55],[26,11.9,4.75,5.3,-1.2],[32,11.7,5.75,6.25,-.95],[36,11.5,5.8,6.15,-.55],[40,11.15,5.4,5.65,.05],[45,10.85,4.95,5.4,.5],[49.5,10.65,5.4,5.75,.65],[53,10.5,5.65,6,.15],[57,10.25,6.3,7,-.15],[61,10.1,6.95,8.15,-.25],[67,9.8,7.8,9.25,-.2],[73,9.4,8.5,10.6,-.2],[79,8.8,8.6,11.45,-.75],[84,8.2,8.8,11.5,-1.1],[88,7.7,8.1,10.5,-.9],[91,7,7,8,-.8],[96,6,2,3,-.4]])
 step=.52
 X=np.arange(-44,44.01,step,dtype='f');Z=np.arange(-20,21,step,dtype='f');Y=np.arange(3,161,step,dtype='f')
 x=absq(X[:,None]);z=Z[None,:]
 field=np.full((len(X),len(Y),len(Z)),10.,'f')
 for i,y in enumerate(Y):
  d=field[:,i]
  if 75<=y<160:
   w,t,l=at(torso,y)
   front=sm(-2,3,z)
   # Athletic upper chest, pec line, thoracic spine and obliques
   bul=(fem*4.85*ga(x-6.5,6.35)*ga(y-126,5.3)+(1-fem)*1.75*ga(x-7.3,7.6)*ga(y-128,6))*front
   bul+=front*(.5*ga(x-3.1,3.35)*ga(y-112,10)-.32*ga(x,1.15)*ga(y-113,13))
   bul+=(1-front)*(-.66*ga(x,1.8)*ga(y-119,18)+.57*ga(x-8,6)*ga(y-131,7))
   t2=t+bul
   d=np.hypot(x*t/w,(z-l)*t/np.maximum(t2,.15))-t
  if 4<=y<96:
   k,w,t,l=leg(y)
   u=x-k
   # patella, quadriceps, gastrocnemius
   l=l+.57*ga(y-49,3)*ga(u,3)+.32*ga(y-63,8)*ga(u-2.2,3)
   l=l-.5*ga(y-35,5)*ga(u+2,3)
   dl=np.hypot(u,(z-l)*w/t)-w
   d=soft(d,dl,3.6)
  if 82<y<145:
   k,w,t,l=arm(y)
   u=x-k
   l=l+.45*ga(y-121,5)*ga(u,4)
   da=np.hypot(u,(z-l)*w/t)-w
   d=soft(d,da,1+sm(126,139,y)*3)
  field[:,i]=d
 v,fa,no,_=marching_cubes(field,level=0,spacing=(step,)*3,allow_degenerate=False)
 v+=np.array([X[0],Y[0],Z[0]])
 for j in range(3):
  a,b,c=fa.T
  e=np.r_[a,b,c,b,c,a];o=np.r_[b,c,a,a,b,c]
  v+=.45*(np.array([np.bincount(e,k[o])/np.bincount(e) for k in v.T]).T-v)
 xx,y,z=v.T;x=absq(xx)
 armzone=(y>80)&(x>np.where(y>125,16.9+fem*-1.7,at(arms,y)[0]-8-fem*1.6))&(y<146)
 reg=np.where(y>145,7,np.where(armzone,np.where(xx>0,1,2),np.where(y<80,np.where(xx>0,5,6),np.where(y<113,0,3))))
 c=np.tile(color(skin),(len(y),1))
 # compression leggings with inset panels and waistband piping
 high=99+fem*3+1.6*sm(4,16,x)
 low=59-2*sm(5,16,x) if fem<.8 else 12+.12*x
 pants=(y<=high)&(y>low)&~armzone
 k,w,t,l=leg(y)
 flank=sm(.47,.98,(x-k)/w)
 col=paint(color(pants1),pants2,flank*.98)
 band=sm(high-7,high-6,y)
 col=paint(col,trim,(ga(y-high+6.6, .48)*.7+ga((x-k)/w-.85-.06*sin(y*.16),.078)*sm(62,78,y)*.78)*(1-band))
 col=paint(col,bandcol,band)
 col=paint(col,trim,.85*ga(y-high+1,.48))
 col=paint(col,trim,.62*ga(y-low-1.4,.68))
 c=np.where(pants[:,None],col,c)
 # fitted sports singlet with contoured seams
 side=sm(4,17,x)
 collar=139.7+5*sm(0,8,x)+sm(3,-7,z)*(4.6-3.1*sm(0,8,x))
 outside=14.1-2.65*fem+sm(129,143,y)*1.25+sm(132,123,y)*2.65
 cut=128-3.2*fem+12*sm(20,12,x)
 top=(y>high)&(y<collar)&((~armzone & (y<124)) | (x<outside+sm(123,113,y)*7) | ((y<cut)&~armzone&(y<135)))
 top&=~(armzone & (y<132))
 tex=paint(color(jersey),panel,sm(.47,.95,side)*.91)
 tex=paint(tex,trim,.8*ga(y-collar+.7,.67))
 tex=paint(tex,trim,.72*ga(x-outside+.65,.6)*sm(121,132,y))
 tex=paint(tex,panel,.86*sm(0,1,114-y+5*side))
 tex=paint(tex,trim,.8*ga(y-114.5-5*side,.56))
 tex=paint(tex,trim,.87*ga(y-high-1.35,.61))
 # insignia on viewer's right
 stripe=(xx>4.25)&(xx<9.3)&(z>5)
 tex=paint(tex,'F6FFFB',stripe*(ga(y-132-(xx-6)*.52,.62)+.82*ga(y-130.4-(xx-6)*.52,.45)))
 # angled back yoke
 tex=paint(tex,trim,.52*ga(y-131-x*.47,.55)*(z<-4))
 softborder=sat(.5+(outside-x)/.91)*sm(122,127,y)*sm(147,144,y)*sm(collar+.45,collar-.45,y)
 c=np.where(top[:,None],tex,c)
 edge=(y>127)&(y<147)&(x>outside-.7)|(y>134)&(absq(y-collar)<.9)
 c=np.where(edge[:,None],mix(np.broadcast_to(color(skin),c.shape),tex,softborder[:,None]),c)
 # fabric detail and ambient occlusion
 tone=1-.17*ga(y-152,3)-.14*ga(y-126,6)*ga(x-16,3)-.12*ga(y-79,6)*ga(x,4)
 tone+=.032*sin(.67*xx+1.3*y)*ga(y-105,5)+.045*sin(.8*xx+.6*y)*(1-sm(60,77,y))*sm(56,60,y)
 c=c*tone[:,None]
 add(v,fa,c,reg,np.where(pants|top,128,0))
def arm(y):
 k,w,t,l=at(arms,y); fac=1.09-.24*fem
 return k-1.62*fem-.2,w*fac,t*fac,l
def leg(y):
 k,w,t,l=at(legs,y)
 return k+(.68*fem-.5)*sm(54,80,y),w*(1.015-.095*fem+.11*fem*sm(42,72,y)),t*(1.013-.08*fem+.09*fem*sm(42,72,y)),l

def head():
 hair='2A191F' if fem else '241C22'
 h2='503338' if fem else '483137'
 face=interp([[149.5,.1,.2,5.6],[150.4,2.95,3.8,4.4],[152,4.7,6.25,2.55],[154,6,8.35,1.1],[156,6.65,8.85,.85],[159,7.2,9.3,.5],[161.5,7.5,9.2,.35],[165,7.45,9,.25],[168,6.55,7.75,.15],[170,5,5.8,.1],[171.8,2,2.6,.02],[172,.15,.25,0]])
 def facepos(y,a):
  w,t,ctr=at(face,y);w*=1+.105*(1-fem)*ga(y-154,5)
  X=w*sin(a);Z=t*cos(a)+ctr
  x=absq(X)
  # brow bone, eye socket, cheek, muzzle, bridge and nostrils
  front=sm(.3,.94,cos(a))
  nose=.92*ga(x,.84)*ga(y-158,2.9)+1.4*ga(x,.96)*ga(y-156.7,.87)+.55*ga(x-1.08,.56)*ga(y-156.42,.51)
  Z+=front*(nose-.62*ga(x-3,1.64)*ga(y-159.7,1.1)+.26*ga(x-3.85,1.66)*ga(y-158,1.33)+.45*ga(x-2.85,1.93)*ga(y-161.33,.68)+.17*ga(y-154.4,1.1)*ga(x,2)+.32*ga(y-151.85,1.04)*ga(x,1.7))
  return X,Z
 a=np.arange(128)[None,:]*2*pi/128;y=np.linspace(149.51,171.99,91)[:,None]
 X,Z=facepos(y,a);x=absq(X)
 c=np.broadcast_to(color(skin),(*X.shape,3))
 cheek=ga(x-4.3,1.96)*ga(y-157.46,1.25)*sm(3,7,Z)
 c=paint(c,'D25860',cheek*(.12+fem*.2))
 c=paint(c,'6E3336',ga(y-160,1)*ga(x-3,1.9)*.35*sm(2,7,Z))
 if fem<.8:
  beard=sm(156.4,153.4,y+1.6*ga(x,3))*sm(1,5,Z)+sm(5,6.5,x)*sm(159,153,y)*sm(1,5,Z)
  c=paint(c,'40282B',sat(beard)*(.68-.68*fem))
 addy=y+0*X
 grid(np.stack([X,addy,Z],-1),c,4)
 for s in [-1,1]:
  sphere([7.26*s,157.9,-.05],[1.01,1.93,1.06],skin)
  sphere([7.84*s,158.05,.34],[.51,1.24,.52],'B36F56')
  sphere([.81*s,156.18,10.86],[.29,.125,.23],'643532',rot=s*.22)
  # convex sclera with irises, liner, brows
  rr=np.linspace(0,1,16)[:,None];ang=np.arange(40)[None,:]*pi/20
  xx=3+rr*cos(ang)*1.44
  yy=159.67+rr*sin(ang)*(.49+.12*fem)+.12*(xx-3)
  def surface(X,Y):
   w=at(face,Y)[0]*(1+.105*(1-fem)*ga(Y-154,5))
   return facepos(Y,np.arcsin(clip(X/w,-1,1)))[1]
  zz=surface(xx,yy)+.14+.27*(1-rr**2)
  iris=np.hypot(xx-2.93,yy-159.72)
  ec=paint(color('F5E9DC'),'58382C',sm(.59,.48,iris))
  ec=paint(ec,'211D23',sm(.39,.27,iris))
  ec=paint(ec,'FCF1D3',ga(xx-2.84,.12)*ga(yy-159.95,.11))
  grid(np.stack([s*xx,yy,zz],-1),ec,4)
  t=np.linspace(0,1,23)
  for brow in [True,False]:
   xx=1.38+3.46*t
   if brow:yy=161.29+.48*sin(t*pi)+.14*fem+.1*t
   else:yy=159.61+(.56+.1*fem)*sin(t*pi)+.27*t
   zz=surface(xx,yy)+(.14 if brow else .2)
   cord(np.stack([xx*s,yy,zz],-1),(.09+.2*(1-t)**.65 if brow else .085+.052*fem*t),hair)
 # lips
 for line in [-1,1]:
  xx=np.linspace(-2.01,2.01,34)
  yy=154.22+.25*(xx/2)**2+line*(.125+.056*fem)*ga(xx,1.55)
  zz=surface(absq(xx),yy)+.1
  cord(np.stack([xx,yy,zz],-1),(.19+.067*fem)*(1-(xx/2.08)**2),'AB5153' if fem>.75 else '97514A')
 # shaped crown and swept hair
 a=np.arange(108)[None,:]*2*pi/108;t=np.linspace(0,1,38)[:,None]
 ymin=154.5+(9.9+1.06*sin(3*a+.66))*sm(-.35,.76,cos(a))
 ymin+=1.55*sm(-.5,.15,cos(a))+.6*sin(a*2)
 base=ymin.clip(151,168)
 yy=base+(171.99-base)*t
 X,Z=facepos(yy,a)
 wind=a+(t**1.5)*(.68 if fem else -1.12)
 sweep=.3+.65*sm(0,.37,t)+.27*(1+sin(28*wind))*.45+.45*ga(yy-167,2.8)
 if fem<.8:sweep+=1.15*sm(.2,.8,cos(a))*ga(yy-167.5,3.7)
 else:sweep+=.82*sm(.1,-.8,cos(a))
 X=X+sweep*sin(a)*(1-t**7)+(-.85 if fem<.8 else .8)*t
 Z=Z+sweep*cos(a)*(1-t**6)-1.2*t*fem
 yy=yy+(1.25+.8*(1-fem))*t+1.2*ga(t-.62,.32)*sm(.1,.8,cos(a))*(1-fem)
 hc=paint(color(hair),h2,.22+.38*(.5+.5*sin(28*wind))+.2*ga(yy-168,1.5))
 grid(np.stack([X,yy,Z],-1),hc,4)
 sphere([0,171.4,-.15],[4,2.16,4.2],hair)
 if fem>.8:
  # high bun, band, swept locks
  sphere([0,169.6,-7.2],[4.4,3.75,4.3],trim,n=32,m=20)
  sphere([0,171.6,-10],[5.3,5.1,5.2],hair,n=32,m=22)
  for j in range(9):
   t=np.linspace(0,1,22);a=t*3.92+j*2*pi/9
   ys=167.5+8.8*t
   rad=5.28*sat(1-((ys-171.6)/5.25)**2)**.5
   cord(np.stack([rad*cos(a),ys,rad*sin(a)-10],-1),.29+.24*sin(t*pi),h2 if j%3==0 else hair)
  for s in [-1,1]:
   cord([[s*6.1,164,5.8],[s*7,162,4.4],[s*7.3,159.6,3.6],[s*7.55,157,3.4],[s*7.3,154.6,3.8]],[.78,.7,.54,.32,.035],hair)
 else:
  for j in range(10):
   t=np.linspace(0,1,14);ang=-1.0+j*.209
   p=np.stack([6.7*sin(ang)*(1-t*.58)-2.15*t,166.38+5.73*sin(t*1.89)+.62*sin(ang),9.52*cos(ang)-9*t**1.5],-1)
   cord(p,.08+1*sin(pi*t)**.66,hair if j%3 else h2)
def ends():
 for s in [-1,1]:
  r=1 if s>0 else 2
  # running watch, hands with individual fingers
  x=arm(90.5)[0]
  fac=.96 if fem>.7 else 1.07
  sphere([s*(x+1.65),85,-1.05],[2.65*fac,5.55,3.56*fac],skin,r,rot=s*.36)
  for j in range(4):
   l=[5.55,6.14,5.73,4.26][j]*fac;z=1.05-j*1.41;spread=(1.5-j)*.78
   cord([[s*(x+2.35+spread*.65),82.3,z],[s*(x+3.25+spread*.85),79.85,z-.12],[s*(x+3.61+spread),81-l*.98,z-.2],[s*(x+3.32+spread),80.3-l,z-.21]],[.93*fac,.76*fac,.68*fac,.18],skin,r)
  cord([[s*(x+1),87,1],[s*(x+.85),84.4,2.66],[s*(x+.57),81.85,3.15],[s*(x+.49),81,3.22]],[1.45,1.14,.86,.24],skin,r)
  if s>0:
   sphere([s*x,91,-1],[3.3,1.45,3.8],'1C2232',r,rot=s*.36)
   sphere([s*(x+2.66),91.82,-.7],[.78,1.84,1.84],trim,r)
   sphere([s*(x+3.08),91.84,-.7],[.54,1.53,1.55],'162839',r)
  # trainers: sculpted midsole, mesh vamp, heel, laces
  l=5 if s>0 else 6
  q=np.arange(40)[None,:]*pi/20
  yy=np.array([.1,.55,1.25,2.2,2.78,3.12,4,5.1,6.2,7.3,8.6,9.6,10.25])[:,None]
  w=np.array([4.3,5,5.1,5.08,4.97,4.8,4.61,4.51,4.4,4.28,4.04,3.99,3.85])[:,None]
  ft=np.array([15.8,16.9,17.2,17.25,17.2,16.99,16.3,14.4,10.1,6.8,4,2.35,1.87])[:,None]
  bk=np.array([-7,-7.9,-8.25,-8.11,-8,-7.91,-7.9,-7.74,-7.61,-7.46,-7.31,-7.1,-6.61])[:,None]
  zz=mix(bk,ft,.5+.5*np.sign(cos(q))*absq(cos(q))**.82)
  xx=13.1+w*sin(q)*(1+.087*cos(q))+.09*(zz+1)
  y=yy+.89*sm(9,17,zz)
  cols=paint(color('E3E9F0'),bandcol,sm(2.6,3.25,yy))
  cols=paint(cols,'30324A',sm(.95,.45,yy))
  cols=paint(cols,trim,.85*ga(yy-4.55-.33*zz,1.02))
  cols=paint(cols,'F6F4EA',ga(yy-9.7,.79))
  grid(np.stack([s*xx,y,zz],-1),cols,l,128)
  sphere([s*13.17,8,-2.14],[3.83,2.23,4.69],bandcol,l)
  for j in range(4):
   cord([[s*(11+.18*j),8.02-j*.63,4.55+j*2],[s*13.8,8.69-j*.69,5+j*2],[s*16.18,7.85-j*.59,5.65+j*2]],.2,'F8F9F9',l)

def weights(v):
 x,y,z=v.T;ax=absq(x);s=np.sign(x);n=len(y)
 blend=np.zeros((n,12,2),'f')
 def put(i,xval,zval,weight):
  blend[:,i,0]+=weight*xval
  blend[:,i,1]+=weight*zval
 isarm=sm(80,84,y)*sm(3.9,7.2,ax-at(torso,y)[0])*sm(146,136,y)
 isarm=np.maximum(isarm,sm(125,115,y)*sm(20,25,ax))
 # limbs, shoulder translation and joint transitions
 legw=sm(83,63,y)
 lk,lw,lt,ll=leg(y)
 ak,aw,at_,al=arm(y)
 under=sm(54,36,y);lower=sm(30,12,y)
 put(2,x-s*lk,z-ll,lower*sm(2,11,y))
 put(11,x-s*lk,z-ll,under*(1-lower))
 put(10,x-s*lk,z-ll,(1-under)*legw)
 torsoWeight=(1-isarm)*(1-legw)
 def band(a,b,c):return sm(a,b,y)*sm(c,b,y)
 put(7,x,z+1.5,torsoWeight*sm(101,88,y))
 put(6,x,z-.15,torsoWeight*band(88,101,110))
 put(5,x,z-.3,torsoWeight*band(101,110,125))
 put(4,x,z+.8,torsoWeight*band(110,125,139))
 put(3,x,z+.4,torsoWeight*band(125,139,149))
 put(0,x,z,torsoWeight*band(139,149,154))
 t=sm(91,119,y); high=sm(122,139,y)
 put(1,x-s*ak,z-al,isarm*(1-t)*sm(76,88,y))
 for k,sg in [(8,1),(9,-1)]:
  put(k,x-s*ak,z-al,isarm*t*(1-high)*(sg==s))
 put(3,s*(18+(ak-18)*high)+high*(x-s*ak),high*z,isarm)
 return blend
def calibrated(v,fa):
 a,b,c=fa.T
 i=np.r_[a,b,c];j=np.r_[b,c,a]
 def girth(y,region):
  sel=(v[i,1]<y)&(v[j,1]>=y)|(v[j,1]<y)&(v[i,1]>=y)
  v1,v2=v[i[sel]],v[j[sel]]
  p=v1+(v2-v1)*((y-v1[:,1])/(v2[:,1]-v1[:,1]))[:,None]
  x=p[:,0]
  take={0:absq(x)<19,1:x>19,2:x>0,3:absq(x)<99,4:x<-19}[region]
  return ConvexHull(p[take][:,[0,2]]).area
 return [girth(y,r) for y,r in [(149,0),(91,1),(12,2),(139,3),(125,0),(110,0),(101,0),(88,0),(119,1),(119,4),(59.5,2),(35,2)]]
def bake(name):
 global meshes
 meshes=[]
 body()
 v,fa,*_=meshes[0]
 refs=calibrated(v,fa)
 print(name,'base',np.round(refs,2))
 head();ends()
 vs=[];fs=[];cs=[];rs=[];ts=[];n=0
 for v,f,c,r,t in meshes:
  vs.append(v);fs.append(f+n);cs.append(c);rs.append(r);ts.append(t);n+=len(v)
 v,fa,c,r,t=map(np.concatenate,(vs,fs,cs,rs,ts))
 normals=np.zeros_like(v)
 q=np.cross(v[fa[:,1]]-v[fa[:,0]],v[fa[:,2]]-v[fa[:,0]])
 for i in range(3):np.add.at(normals,fa[:,i],q)
 normals=unit(normals)
 groups=r[fa[:,0]].astype(int)
 counts=np.bincount(groups,minlength=8)*3
 fa=fa[np.argsort(groups,kind='stable')]
 # Mobile rig stream
 data=np.zeros((len(v),64),'u1')
 data[:,:6].view('<i2')[:]=np.round(v*100)
 data[:,8:11].view('i1')[:]=np.round(normals*127)
 data[:,12:15]=np.round(clip(c,0,1)**2.2*255)
 data[:,15]=t
 # internal order corrected below
 blend=weights(v)
 data[:,16:].view('<i2')[:]=np.round(blend.reshape(n,24)*100)
 assert np.isfinite(v).all() and np.isfinite(blend).all() and fa.max()<n and fa.min()>=0 and counts.sum()==fa.size
 with (out/(name+'.pqa')).open('wb') as stream:
  stream.write(struct.pack('<4s2I12f8I',b'PQA1',n,fa.size,*refs,*counts))
  stream.write(data.tobytes());stream.write(fa.astype('<u4').tobytes())
 print(n,len(fa),counts)
for name in sys.argv[1:] or ['female','male','neutral']:
 fem={'male':0,'female':1,'neutral':.5}[name]
 skin,jersey,panel,trim,pants1,pants2,bandcol={'female':('E2A47E','B363DF','653DA9','F7C0FD','2B2049','6945A4','4B2D7D'),'male':('C58661','179C99','145171','90FDE4','16233A','1B5265','243956'),'neutral':('CE906B','4595C7','304E87','7EE7F5','202E46','366093','20345C')}[name]
 bake(name)
