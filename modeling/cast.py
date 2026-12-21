"""Author Breakwater's original skinned cast, in cm, facing -Z.

Run python modeling/cast.py. Only the standard library is required. Output
is a set of glTF 2.0 binary scenes with a single indexed surface and skin.
The LOD shares bone names and rest transforms with the full-size actors.
"""
from math import sin, cos, pi, sqrt, exp, floor, tau
from pathlib import Path
from struct import pack
import random
import json
import zlib

OUT = Path(__file__).resolve().parent.parent / 'actors'
UNIT = 1/143
J = {'hips': (None, (0, 92, 0)), 'spine': ('hips',(0, 103, 0)),
     'chest': ('spine',(0,124,0)), 'neck': ('chest',(0,148,-1)),
     'head': ('neck',(0,153,-3)), 'carry': ('chest',(0,122,-24))}
for d, side in [(-1,'L'),(1,'R')]:
    J['shoulder_'+side] = ('chest',(d*10,143,0))
    J['arm_'+side] = ('shoulder_'+side,(d*20,142,0))
    J['fore_'+side] = ('arm_'+side,(d*24,113,0))
    J['hand_'+side] = ('fore_'+side,(d*10,120,-22))
    J['thigh_'+side] = ('hips',(d*9,92,0))
    J['calf_'+side] = ('thigh_'+side,(d*9,51,-1))
    J['foot_'+side] = ('calf_'+side,(d*9,9,0))

def vadd(a,b): return tuple(i+j for i,j in zip(a,b))
def sub(a,b): return tuple(i-j for i,j in zip(a,b))
def mul(a,s): return tuple(i*s for i in a)
def cross(a,b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def norm(a): return mul(a,1/max(1e-9,sqrt(sum(i*i for i in a))))
def mix(a,b,s): return vadd(a,mul(sub(b,a),s))
def signed(x,p): return (-1 if x<0 else 1)*abs(x)**p
def clamp(x): return min(1,max(0,x))
def shade(c,k):
    if isinstance(c,str):
        c=tuple(int(c[i:i+2],16)/255 for i in (0,2,4))
    return tuple(clamp(x*k) for x in c)

# Seamless embedded cloth modulation. Directional streaks and broken
# cross-threads soften edges without extra material passes.
def cloth_grain():
    def chunk(tag,data):
        return pack('>I',len(data))+tag+data+pack('>I',zlib.crc32(tag+data))
    rng=random.Random(12)
    scan=bytearray()
    for j in range(128):
        scan.append(0)
        for i in range(128):
            u,v=i*tau/128,j*tau/128
            p=sin(2*v+sin(5*u))+sin(13*v+4*u+sin(2*u))+sin(31*v-2*u+sin(17*u))
            weave=sin(53*u+27*v)+cos(49*v-33*u)
            value=round(min(255,231+5*p+3*weave+rng.gauss(0,7)))
            scan.extend([value,value,min(255,value+1)])
    hdr=pack('>IIBBBBB',128,128,8,2,0,0,0)
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',hdr)+chunk(b'IDAT',zlib.compress(scan,9))+chunk(b'IEND',b'')

class Mesh:
    def __init__(self, low):
        self.low=low
        self.points=[]
        self.colors=[]
        self.weights=[]
        self.joints=[]
        self.indices=[]
        self.normals=[]
        self.uv=[]

    def vert(self,p,c,bone,k=1):
        if callable(bone): bone=bone(p)
        if isinstance(bone,str): bone=(bone,bone,0)
        a,b,t=bone
        self.weights.append((1-clamp(t),clamp(t),0,0))
        self.joints.append((list(J).index(a),list(J).index(b),0,0))
        self.points.append(mul(p,UNIT))
        self.normals.append((0,0,0))
        self.uv.append(((p[0]+.6*p[2])/22, (p[1]+.27*p[2])/33))
        self.colors.append(tuple(s**2.2 for s in shade(c,k*1.10))+(1.,))
        return len(self.points)-1

    def tri(self,a,b,c):
        x,y,z=(self.points[i] for i in (a,b,c))
        n=norm(cross(sub(y,x),sub(z,x)))
        self.indices.extend([a,b,c])
        for i in a,b,c: self.normals[i]=vadd(self.normals[i],n)

    def surface(self,sections,n,c,bone,squareness=1,fold=0,tilt=0,axis=(0,1,0)):
        n=max(5,int(n*.55)) if self.low else n
        u=norm(cross(axis,(1,0,0) if abs(axis[0])<.92 else (0,0,1)))
        v=cross(u,axis)
        first=len(self.points)
        for row,(p,wx,wz,k) in enumerate(sections):
            for i in range(n):
                a=tau*i/n
                dx=wx*signed(sin(a),squareness)
                dz=wz*signed(cos(a),squareness)
                detail=.68*sin(4*a+p[1]*.53)+.32*cos(7*a-p[1]*.27)
                edge=mul(vadd(mul(v,dx),mul(u,dz)),1.+fold*detail)
                pt=vadd(p,edge)
                if tilt:
                    pt=vadd(pt,(0,dx*tilt,0))
                idx=self.vert(pt,c,bone,k*(1.+fold*detail*.9))
            if row:
                for i in range(n):
                    idx=first+n*row+i
                    prev=idx-n
                    nxt=idx+1 if i<n-1 else idx-n+1
                    self.tri(prev,idx,nxt)
                    self.tri(prev,nxt,nxt-n)
        # Separate end-cap normals retain the rim of boots and leather.
        for end in (0,-1):
            p,wx,wz,k=sections[end]
            start=first if end==0 else first+n*(len(sections)-1)
            cap=self.vert(p,c,bone,k)
            pts=[self.vert(mul(self.points[start+i],1/UNIT),c,bone,k) for i in range(n)]
            for i in range(n):
                a,b=pts[i],pts[(i+1)%n]
                self.tri(cap,a,b) if end==0 else self.tri(cap,b,a)

    def rings(self,sections,c,bone,n=14,shape=1,fold=0,tilt=0):
        rows=[]
        for row in sections:
            y,w,d,z,x,k=(*row,*(0,0,1)[len(row)-3:])
            rows.append(((x,y,z),w/2,d/2,k))
        self.surface(rows,n,c,bone,shape,fold,tilt)

    def patch(self,p,size,c,bone,shape=.36,tilt=0,n=8):
        x,y,z=p
        a,h,b=size
        h/=2
        self.rings([(y-h,.85*a,.86*b,z,x,.7),(y-h*.77,a,b,z,x,.83),
                    (y+h*.78,a,b,z,x,1),(y+h,.88*a,.84*b,z,x,1.06)],c,bone,n,shape,.01,tilt)

    def ball(self,p,size,c,bone,n=10,r=6):
        a,h,b=size
        if self.low:r=max(3,r//2)
        rows=[]
        for j in range(r+1):
            t=-1.4+2.8*j/r
            rows.append((p[1]+sin(t)*h/2,a*cos(t),b*cos(t),p[2],p[0],.90+.1*sin(t)))
        self.rings(rows,c,bone,n)

    def bar(self,a,b,w,d,c,bone,n=7,shape=.57):
        self.surface([(a,w*.5,d*.5,.88),(b,w*.5,d*.5,1)],n,c,bone,shape,axis=norm(sub(b,a)))

    def tube(self,a,b,rows,c,bone,n=12,shape=.94,fold=0):
        self.surface([(mix(a,b,t),w*.5,h*.5,k) for t,w,h,k in rows],n,c,bone,shape,fold,axis=norm(sub(b,a)))

    def export(self,out):
        blob=bytearray()
        views=[]
        accessors=[]
        def view(data):
            while len(blob)%4: blob.append(0)
            views.append({'buffer':0,'byteLength':len(data),'byteOffset':len(blob)})
            blob.extend(data)
            return len(views)-1
        def accessor(rows,kind='f',bounds=False):
            dim=len(rows[0])
            fmt='<'+str(dim)+kind
            loc=view(b''.join(pack(fmt,*v) for v in rows))
            acc={'bufferView':loc,'componentType':{'f':5126,'H':5123,'B':5121}[kind],
                 'count':len(rows),'type':{1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4',16:'MAT4'}[dim]}
            if bounds:
                acc.update(min=list(map(min,zip(*rows))),max=list(map(max,zip(*rows))))
            accessors.append(acc)
            return len(accessors)-1
        nodes=[]
        ibm=[]
        ids={name:i for i,name in enumerate(J)}
        for name,(parent,p) in J.items():
            pos=mul(sub(p,J[parent][1]) if parent else p,UNIT)
            node={'name':name,'translation':pos}
            kids=[ids[k] for k,v in J.items() if v[0]==name]
            if kids:node['children']=kids
            nodes.append(node)
            ibm.append((1,0,0,0,0,1,0,0,0,0,1,0,*mul(p,-UNIT),1))
        nodes.append({'name':'uniform','skin':0,'mesh':0})
        attrs={'POSITION':accessor(self.points,bounds=True),'NORMAL':accessor([norm(x) for x in self.normals]),
               'COLOR_0':accessor(self.colors),'TEXCOORD_0':accessor(self.uv),
               'JOINTS_0':accessor(self.joints,'B'),'WEIGHTS_0':accessor(self.weights)}
        prim={'attributes':attrs,'indices':accessor([(x,) for x in self.indices],'H'),'material':0}
        doc={'asset':{'version':'2.0','generator':'Breakwater wardrobe'},
             'scene':0,'scenes':[{'nodes':[0,len(J)]}],'nodes':nodes,
             'meshes':[{'name':out.stem,'primitives':[prim]}],
             'skins':[{'joints':list(ids.values()),'skeleton':0,'inverseBindMatrices':accessor(ibm)}],
             'materials':[{'name':'linen','pbrMetallicRoughness':{'baseColorTexture':{'index':0},
                         'metallicFactor':0,'roughnessFactor':.83}}],
             'images':[{'bufferView':view(GRAIN),'name':'grain_'+out.stem,'mimeType':'image/png'}],
             'textures':[{'source':0}],'accessors':accessors,'bufferViews':views,
             'buffers':[{'byteLength':len(blob)}]}
        data=json.dumps(doc,separators=(',',':')).encode()
        data+=b' '*((-len(data))%4)
        blob+=b'\0'*((-len(blob))%4)
        out.write_bytes(pack('<4sIII4s',b'glTF',2,28+len(data)+len(blob),len(data),b'JSON')+data+
                        pack('<I4s',len(blob),b'BIN\x00')+blob)
        print(out.name,len(self.indices)//3,'triangles')

GRAIN=cloth_grain()

LEATHER='493b31'
INK='252930'
METAL='837961'
OFFWHITE='d8c6a2'
ROLE = {
 'scout': ('50645b','464a3e','333c35','c38d68','6c3829',.92),
 'rifleman': ('48575b','404847','323b3a','ae795d','48423d',1.09),
 'medic': ('496661','454847','303d3d','8f5d45','261f1c',.96),
 'engineer': ('60604c','5d5542','433e31','b48262','433429',1.03)
}
DOCK = {
    'lookout': ('engineer','70422e','d8a452'),
    'gunman': ('medic','442f34','b34035'),
    'buyer': ('medic','343e56','9f81c5'),
    'broker': ('engineer','4d4260','e6c986'),
    'porter': ('engineer','ac7931','e4c26e'),
    'shopper': ('medic','547c74','d4bfa3'),
}

def sculpt(role,hostile,low,dock=None):
    m=Mesh(low)
    R,P,B,A,T=m.rings,m.patch,m.ball,m.bar,m.tube
    coat,pants,vest,skin,hair,build=ROLE[role]
    if hostile:
        coat,pants,vest,skin,hair='62403a','474443','352f30','a37654','3d322b'
    badge='9f4032' if hostile else '558694'
    trim='bb6043' if hostile else '75b0bc'
    if dock:
        _,coat,badge=DOCK[dock]
        trim=badge
        vest=shade(coat,.8)
    colorbag=shade(vest,1.31)
    if role=='medic': colorbag='d0c4a7' if not hostile else '938677'
    def torso(p):
        y=p[1]
        return ('hips','spine',(y-97)/10) if y<110 else ('spine','chest',(y-110)/12)
    R([(81,25,17,1,0,.63),(88,33,23,1),(96,34,23),(105,32,20)],pants,'hips',16,.82,.025)
    rows=[(93,36,25,0,.75),(96,37,26,0,.94),(101,33,23,0,.75),(107,33,22,0,.75),
          (112,35,25,-.2,.96),(124,38,26,-.4,.89),(136,41,26,0,1.01),
          (142,44,22,0,1.12),(145,39,18,0,1.15),(148,23,16,0,.94)]
    R([(y,w*build,d,z,0,k) for y,w,d,z,k in rows],coat,torso,18,.89,.035)
    if not dock:
        R([(107,34*build,26,-1,0,.72),(110,36*build,28,-1),(118,36*build,28,-1),
           (122,39*build,29,-1,0,.94),(135,41*build,29,-1),(139,36*build,26,-1)],vest,torso,16,.68,.018)
        # Reinforced vest, straps and utility belt, in visibly different materials.
        R([(98,37*build,26,0,0,.67),(99,38*build,27),(104,37*build,27),(105,36*build,25)],LEATHER,torso,16,.68)
        P((0,101,-13.6),(7,4.1,1.8),METAL,'spine')
        P((0,129,-15),(21*build,17,3),shade(vest,1.18),'chest')
        if not low:
            for yy in (126,130,134):
                P((0,yy,-16.56),(19,1.1,1),shade(vest,1.39),'chest')
            for i in range(-2,3):
                x=i*6.1*build
                z=-17+abs(i)**2*.67
                P((x,112,z),(5.9,13,5),shade(vest,1.16+.07*(i%2)),torso)
                P((x,116,z-2.7),(4.8,3.9,1),shade(coat,.85),torso)
        for s in [-1,1]:
            P((s*17*build,99,-4),(6,10,11),shade(LEATHER,1.16),'hips')
            A((s*11*build,131,-13),(s*13*build,146,-5),5,3,shade(vest,1.25),'chest')
            A((s*13*build,146,-5),(s*13*build,145,8),5,3,shade(vest,1.14),'chest')
            if not low:P((s*11.7*build,137,-10.6),(4.6,3.1,2.5),METAL,'chest')
        # Pack and split lid. Scout travels light, engineer carries a rolled blanket.
        span={'scout':21,'medic':31,'engineer':29,'rifleman':27}[role]
        height={'scout':24,'medic':34,'engineer':35,'rifleman':28}[role]
        P((0,125,18),(span,height,14),colorbag,'chest',.52,n=12)
        P((0,123,25),(span-5,height*.62,6),shade(colorbag,.9),'chest',.46)
        P((0,124+height*.36,20),(span+2,height*.27,15),shade(colorbag,1.08),'chest',.5)
        for s in [-1,1]:
            P((s*span*.33,124,27.6),(2.1,height*.85,1.3),LEATHER,'chest')
            if not low:
                P((s*span*.33,129,28.2),(3.3,3.9,1.3),METAL,'chest')
                P((s*span*.33,125,28.5),(1.5,8,.7),shade(LEATHER,.82),'chest')
        if role=='medic':
            P((0,123,28.15),(12,3,1),badge,'chest')
            P((0,123,28.18),(3,12,1),badge,'chest')
        else:
            P((0,126,28.4),(10,3.4,.7),badge,'chest')
        if role=='engineer':
            A((-18,143,19),(18,143,19),9,9,'8e7850','chest',12,1)
            for x in [-11,11]:
                A((x-1,143,19),(x+1,143,19),9.4,9.4,INK,'chest',10,1)
    # Trouser folds are part of the continuous mesh crossing the knee.
    for s,side in [(-1,'L'),(1,'R')]:
        x=s*9
        thigh,calf,foot=('thigh_'+side,'calf_'+side,'foot_'+side)
        def leg(p):
            y=p[1]
            if y<17: return (foot,calf,(y-9)/8)
            if y<61: return (calf,thigh,(y-44)/14)
            return (thigh,'hips',(y-84)/12)
        rows=[(12,12,13,0,.78),(19,13,14,0,.82),(22,14.5,15.5,0,.95),
          (25,13.6,15,.2,.83),(29,15.1,16,.45,.96),(34,15,16,.2,.92),(40,13,14,0,.97),
          (45,14,14,-.9,.83),(49,14.3,14.6,-1.1,.93),(52,14,15,-1,.99),(56,15,16,-.8,.89),
          (59,16,16,-.6,.98),(62,15,16.7,-.3,.81),(67,16,18,-.5,1.04),
          (76,17,21,-.3,.98),(84,17.5,22,0,.89),(92,16,19,0,.88)]
        if low:rows=[rows[i] for i in [0,2,5,7,9,11,14,16]]
        R([(y,w*build,d,z,x,k) for y,w,d,z,k in rows],pants,leg,12,.9,.058)
        P((x+s*7.7,70,0),(4.2,15.3,13),shade(pants,1.16),thigh,.37,-.08*s)
        if not low:P((x+s*9.3,76,0),(2.6,4.9,13.9),shade(pants,1.28),thigh)
        P((x,51,-7.6),(11.9,13.8,5.5),INK,leg,.72)
        if not low:P((x,51,-9.1),(9.9,10,3.5),shade(vest,1.32),leg,.72)
        R([(1,11,25,-4,x,.70),(4,12,26,-4,x,.95),(7,11.6,24,-4,x,1.05),
           (9,10.9,18,-2,x,.85),(13,11,13,0,x,.86),(17.2,12,14,0,x,1),
           (20,12.8,14.4,0,x,.9)],shade(LEATHER,.79),leg,12,.64,.019)
        R([(0,11,25,-4.5,x,.8),(1,12,26,-4.5,x),(3.2,12,26,-4.5,x)],'222325',foot,12,.58)
        if not low:
            for y in (10,12,14,16):
                A((x-3,y,-8.3+(y-10)*.26),(x+3,y+.3,-8.3+(y-10)*.26),.9,.8,'837158',leg,5)
        # Continuous fabric around independent shoulder, elbow and hand joints.
        upper,lower,hand=('arm_'+side,'fore_'+side,'hand_'+side)
        elbow=(s*24,113,0)
        wrist=(s*10,120,-22)
        def sleeve(p):
            y=p[1]
            if y>132:return (upper,'shoulder_'+side,clamp((y-132)/15)*clamp((25-abs(p[0]))/14))
            return (upper,lower,.48*clamp((117-y)/7))
        T((s*19.5,146,0),elbow,[(-.05,7,7,1.1),(.04,13,14,1.13),(.16,16,16.6,1),
          (.4,15.6,15.9,.91),(.55,15,14,1),(.73,14,13,.94),(.83,15,14,.82),(1,11.7,12,.92),(1.11,7,7,.83)],
          coat,sleeve,12,.9,.035)
        T((s*19.5,146,0),elbow,[(.34,16,17,.94),(.49,16.3,16.8,1)],badge,upper,12)
        if not low:
            P((s*27.3,138,0),(1.5,6.7,9),shade(coat,.75),upper,.5)
            P((s*28.2,138.3,0),(1.1,3.8,6.5),trim,upper)
        B(elbow,(11.8,12.8,12.6),shade(coat,.88),(upper,lower,.5),10,4)
        def forearm(p):
            t=-p[2]/22
            if t<.25: return (upper,lower,.55+t*2.2)
            return (lower,hand,(t-.87)/.18)
        T(elbow,wrist,[(-.05,11.6,12,.81),(.18,13,14,1),(.31,12,12,.9),(.43,13,12.9,.96),
           (.54,11.7,12,.88),(.7,11.4,11.5,.93),(.89,9.1,10,1.03),(1,8,9,.78)],
           coat if role!='engineer' else shade(coat,.84),forearm,10,.92,.044)
        T(elbow,wrist,[(.82,10.9,11,.88),(.98,9.8,10,1.09)],LEATHER,lower,10)
        B((s*9,121,-25),(9.5,10.2,9.6),LEATHER,hand)
        if not low:
            for i in range(4):
                B((s*(6.2+i*1.8),121.3,-28.4),(2.3,6.8,3.3),shade(LEATHER,1.27),hand,6,3)
    if dock not in ('porter','shopper'):
        # A simple dark silhouette shared by the squad, parented to chest.
        P((0,123,-25),(43,6.8,6.2),INK,'carry',.29,-.08)
        P((15,122,-25),(26,5.5,6.4),shade(vest,1.11),'carry',.42,-.08)
        A((23,121,-25),(42,119.5,-25),3,3,'242729','carry')
        P((-24,125,-25),(13,8,5),'383a38','carry',.59,-.08)
        P((-4,119,-25),(6.1,10,4),'292b2c','carry')
        if not low:
            A((-18,127,-25),(7,125,-25),1,3,'686961','carry')
            A((-18,127,-25),(-15,144,-8),3,2.4,'766856','chest')
    neckwear(m,role,skin,coat,hostile)
    sculpt_head(m,role,skin,hair,hostile)
    return m

def neckwear(m,role,skin,coat,hostile):
    m.rings([(143,15,15,0),(149,12,13,-2),(158,10.8,11,-3)],shade(skin,.88),'neck')
    color='8d443b' if hostile else {'scout':'b4803d','engineer':'875f45','rifleman':'424a45','medic':'7b8274'}[role]
    m.rings([(139,18,15,-5,0,.77),(145,24,22,-3,0,.94),(147,23,22,-3,0,.85),
        (150,22,21,-3,0,1.06),(153,19,18,-2,0,.92)],color,'neck',14,.93,.055,-.11)
    if role in ('scout','engineer'):
        m.rings([(132,3,2,-17,6,.73),(143,11,9,-11,4,1),(149,16,11,-8,2,1.1)],color,'chest',10,.7,.09)
    if role=='scout':
        m.bar((7,150,5),(18,135,29),5,2,color,'chest')
        m.bar((17,136,29),(17,124,31),5,1.4,shade(color,.9),'chest')

def sculpt_head(m,role,skin,hair,hostile):
    R,B,A=m.rings,m.ball,m.bar
    h='head'
    jaw=13.4 if role in ('rifleman','engineer') else 11.5
    R([(153,6,8,-7,.0,.69),(155,jaw,14,-5,0,.89),
       (158,jaw+1.8,17,-4,0,1),(162,15.8,18,-3.6,0,1.05),
       (164,15.7,18,-3.4,0,.88),(166,16,18.8,-3.75,0,1.08),
       (170,16,18,-3,0,1),(173,13,15,-3,0,1),(175,8,8,-2,0,1)],
          skin,h,18,.92)
    if not m.low:
        R([(159,3.1,2.5,-13,0,.89),(160,3.5,4,-13.4,0,1),
           (161,2.4,4.3,-13.3,0,1.09),(165,1.7,1.8,-12.1,0,1)],skin,h,9)
        A((-2.1,157.1,-12.4),(2.1,157.1,-12.4),.38,.44,shade(skin,.59),h)
        for d in [-1,1]:
            B((d*7.88,161.5,-2),(2,4.6,2.8),shade(skin,.95),h,6,4)
            B((d*3.35,163.5,-11.64),(3.9,1.3,1.22),shade(skin,.65),h,7,4)
            B((d*3.3,163.6,-12.07),(2.85,.61,.74),'bba895',h,7,4)
            B((d*3.1,163.65,-12.38),(.8,.78,.36),INK,h,6,3)
            A((d*1.37,164.72,-12.94),(d*5.65,165.2,-11.7),.7,.83,hair,h)
    # Cropped hairline with lower nape, individual temple locks and specialist details.
    R([(166,16.8,18.9,-2.7),(169,17.8,20,-2.9),(172,16,18.6,-2.8),
       (175,12,13,-2.2),(176,7,8,-2.3)],hair,h,16,.99,.026)
    B((0,164,2.8),(15.5,19,11),hair,h,14)
    for d in (-1,1):
        B((d*7,166.3,-2.1),(3.1,8,12),hair,h,9,5)
    if hostile:
        R([(151,11,11,-5),(155,15,17,-5.3),(160,16.9,18.7,-4.5),
           (161.9,16.7,20,-4.6)],'342f30',h,14,.96,.045)
        R([(165,20,23,-3),(169,21,23,-3),(174,17.5,20,-2),(177,11,13,-2),
           (178,6,7,-2)],'403c38',h,14,.96,.02)
        R([(165,20.7,24,-3),(167,21.5,24,-3)],'8d463b',h)
        return
    if role in ('rifleman','engineer'):
        R([(150.7,6.8,8.9,-8,0,.74),(153,12.2,14,-6.6),(156,jaw+1.5,16.7,-4.75),
           (158,jaw+1.7,17.1,-4.2)],hair,h,16,.87,.038)
        for d in [-1,1]:
            A((d*6.5,155,-6.4),(d*7.34,164,-4),3.4,5.4,hair,h)
            A((d*.34,158.64,-12.98),(d*4.1,156.72,-11.8),1.63,1.6,hair,h)
            if role=='rifleman' and not m.low:
                for j in range(3):
                    A((d*(j+.7),154,-13.55),(d*(j+1),151.5,-12.1),.65,1.1,'8e8880',h)
                A((d*7.8,161,-6),(d*7.4,156,-8.2),1.6,1.8,'86817b',h)
    if role=='scout':
        B((-1,170,9),(8,8.3,9),hair,h)
        T=m.tube
        T((-1,171,9),(-5,151,22),[(0,4.2,4.5,.7),(.19,7,8,1),(.49,6.7,6.2,.91),
           (.74,4.2,5,.96),(1,2,3,.8)],hair,h,11,.91,.08)
        A((-.5,170,9.2),(-1.7,168,11.5),6.2,6.2,LEATHER,h)
        A((-6.4,172,-7),(-7.1,157,-8.6),2,1.3,hair,h)
        if not m.low:
            for j in range(7):
                A((j-4,173,-9),(j-5,166,-12),1.25,1.26,'79422e',h)
    if role=='engineer':
        R([(165.7,21,23,-3),(166.7,20.5,23,-3),(171.6,20,22,-3),(176,16,16,-3),(178,9,10,-3)],
          '555e61',h,16)
        R([(166.1,21.2,23.6,-3),(168.2,21.2,23.6,-3)],'be8b3f',h)
        R([(165.5,21.5,26,-4.4),(166.55,21.5,26,-4.4)],'424950',h)
    if role=='medic':
        for i in range(7 if m.low else 18):
            a=2.4*i
            y=167+(i*7)%10
            k=1.0-(y-167)**2/155
            B((sin(a)*6.8*k,y,-2+cos(a)*8.8*k),(5.8,5.8,6),shade(hair,1+(i%3)*.07),h,7,4)
    if role=='rifleman':
        R([(166.2,18.1,21,-3),(168,20,21.4,-3),(171,24,23,-2,2),(174,19,20,-2,2),
           (176.6,12,13,-2,1)],'2b3939',h,16,.95,.023,-.19)
        R([(165.4,18.9,21.4,-3),(166.9,18.9,21.3,-3)],'22272b',h,16,.97,0,-.19)
        B((-4,171,-12.3),(2.55,3.22,1.24),METAL,h)

def dock_cast():
    for key,(role,_,_) in DOCK.items():
        for low in [False,True]:
            name='dock_'+key+('_far' if low else '')
            sculpt(role,False,low,key).export(OUT/(name+'.glb'))

if __name__=='__main__':
    dock_cast()
    OUT.mkdir(exist_ok=True)
    for job in ROLE:
        for enemy in [False,True]:
            for low in [False,True]:
                name=('red_' if enemy else 'blue_')+job+('_far' if low else '')
                sculpt(job,enemy,low).export(OUT/(name+'.glb'))
