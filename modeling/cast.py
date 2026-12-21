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
        # UV2 stores wear and disruptive dye strengths. The same two
        # channels are read by linen.gdshader on both levels of detail.
        self.fabric=(0.,0.)
        self.masks=[]

    def vert(self,p,c,bone,k=1):
        if callable(bone): bone=bone(p)
        if isinstance(bone,str): bone=(bone,bone,0)
        a,b,t=bone
        self.weights.append((1-clamp(t),clamp(t),0,0))
        self.joints.append((list(J).index(a),list(J).index(b),0,0))
        self.points.append(mul(p,UNIT))
        self.normals.append((0,0,0))
        # The surface is opaque. Pack rest depth in vertex alpha so the
        # shader can project dye across the tops and sides of sleeves
        # without sliding over the mesh when it bends.
        self.uv.append(((p[0]+.6*p[2])/22, (p[1]+.27*p[2])/33))
        self.masks.append(self.fabric)
        self.colors.append(tuple(s**2.2 for s in shade(c,k*1.10))+(clamp(.5+p[2]/80),))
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
               'TEXCOORD_1':accessor(self.masks),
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

LEATHER='514338'
INK='282927'
METAL='867b64'
CANVAS=(.95,0.)
HIDE=(.48,0.)
PLAIN=(0.,0.)
ROLE = {
 'scout': ('65694e','585a49','454632','b98362','522f25',.92),
 'rifleman': ('555c54','4b5049','353d36','ad785a','544f47',1.09),
 'medic': ('505c54','505147','3b413a','905f48','261e1a',.96),
 'engineer': ('706a50','605946','494534','ad7e61','3d3028',1.03)
}
DOCK = {
    'lookout': ('engineer','714c3a','a97946'),
    'gunman': ('medic','59413d','994635'),
    'buyer': ('medic','434751','8d747e'),
    'broker': ('engineer','4e4944','ac8d59'),
    'porter': ('engineer','826439','a78248'),
    'shopper': ('medic','495954','716b5a'),
}

def sculpt(role,hostile,low,dock=None):
    m=Mesh(low)
    R,P,B,A,T=m.rings,m.patch,m.ball,m.bar,m.tube
    coat,pants,vest,skin,hair,build=ROLE[role]
    if hostile:
        coat,pants,vest,skin,hair='62403a','474443','352f30','a37654','3d322b'
    badge='873f32' if hostile else '567477'
    if dock:
        _,coat,badge=DOCK[dock]
        vest='39342f' if dock in ('gunman','lookout') else shade(coat,.74)
        pants='464947' if dock in ('porter','buyer') else '45413e'
        if dock=='porter': skin,hair='976649','62554a'
        if dock=='shopper': skin,hair='af785d','35271f'
        if dock=='broker': skin,hair='9f7257','75675a'
    colorbag=shade(vest,1.22)
    if role=='medic': colorbag='8f8668' if not hostile else '776c5b'
    def torso(p):
        y=p[1]
        return ('hips','spine',(y-97)/10) if y<110 else ('spine','chest',(y-110)/12)
    civilian=dock in ('porter','shopper')
    shell=CANVAS if dock else (1.,.95 if role in ('scout','engineer') else .76)
    trousers=(.89,0. if dock else .49)
    m.fabric=trousers
    R([(81,25,17,1,0,.63),(88,33,23,1),(96,34,23),(105,32,20)],pants,'hips',16,.82,.025)
    m.fabric=shell
    rows=[(92,36,25,0,.57),(94,38,26,0,.91),(97,37,25,0,1.02),(100,34,22,0,.64),
          (105,34,23,0,.69),(107,36,25,0,.91),(110,35,23,-.2,.77),(113,36,25,0,.95),
          (124,39,26,-.4,.86),(135,41,26,0,.98),(141,45,23,0,1.02),
          (144,41,20,0,1.05),(147,29,17,0,.86),(149,20,15,0,.65)]
    R([(y,w*build,d,z,0,k) for y,w,d,z,k in rows],coat,torso,18,.85,.058)
    m.fabric=CANVAS
    if dock:
        waterfront_kit(m,dock,coat,vest,torso,build)
    else:
        R([(107,34*build,26,-1,0,.72),(110,36*build,28,-1),(118,36*build,28,-1),
           (122,39*build,29,-1,0,.94),(135,41*build,29,-1),(139,36*build,26,-1)],vest,torso,16,.68,.018)
        # Reinforced vest, straps and utility belt, in visibly different materials.
        R([(98,37*build,26,0,0,.67),(99,38*build,27),(104,37*build,27),(105,36*build,25)],LEATHER,torso,16,.68)
        P((0,101,-13.6),(7,4.1,1.8),METAL,'spine')
        P((0,128,-15),(23*build,19,3),shade(vest,1.09),'chest')
        strap=shade(vest,1.47)
        for i in range(-2,3):
            x=i*6.1*build
            z=-17+abs(i)**2*.67
            P((x,113,z),(5.9,13,5),shade(vest,1.26+.14*(i%2)),torso)
            if not low:
                P((x,116,z-2.7),(5.1,4.6,1.5),shade(coat,.87),torso)
                P((x,112,z-2.8),(1.6,5.9,1),shade(vest,.79),torso)
        if not low:
            for yy in (124,128,132):
                P((0,yy,-16.5),(21,1.65,1.25),shade(vest,1.38),'chest')
            for x in (-6,0,6):
                P((x,128,-17),(1.9,10,1.3),shade(vest,.88),'chest')
        for s in (-1,1):
            P((s*17*build,99,-4),(6,10,11),shade(LEATHER,1.16),'hips')
            # A single length of webbing passes over each shoulder into
            # the ruck. Keep the buckles clear of the folding collar.
            points=[(10,121,-16.1),(13,137,-13),(13,146,-8),(13,147,6),(10,137,14)]
            for (x,y,z),(xx,yy,zz) in zip(points,points[1:]):
                A((s*x*build,y,z),(s*xx*build,yy,zz),5.2,3.3,strap,'chest')
            if not low:
                P((s*12.6*build,135,-13.9),(6.1,4,2.7),INK,'chest')
                P((s*12.6*build,135,-15.4),(4.2,2.4,1.3),METAL,'chest')
        if role in ('rifleman','scout'):
            radio(m,build)
        if role=='medic':
            medical_patch(m,-17.7,130,badge,.68)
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
            medical_patch(m,28.3,123,'3a5050',1.)
            for s in (-1,1):
                P((s*16,120,18),(6.2,19.4,11),shade(colorbag,.75),'chest',.62)
                if not low: P((s*16,125,18),(7.2,4,12),LEATHER,'chest',.66)
        else:
            m.fabric=PLAIN
            P((0,126,28.4),(9,2.6,.7),badge,'chest')
        m.fabric=CANVAS
        if role=='engineer':
            A((-18,143,19),(18,143,19),9,9,'7a6847','chest',12,1)
            for x in [-11,11]:
                A((x-1,143,19),(x+1,143,19),9.4,9.4,INK,'chest',10,1)
            if not low:
                # Tool roll in a loop on the side of the pack.
                A((15,110,18),(16,139,18),5.6,5.3,LEATHER,'chest')
                A((16,136,18),(16,144,18),4.1,4.6,INK,'chest')
        if role=='rifleman':
            P((0,118,27),(16,10,4),shade(vest,1.64),'chest')
            P((0,121,29),(16,4,2),shade(vest,1.25),'chest')
    # Trouser folds are part of the continuous mesh crossing the knee.
    for s,side in [(-1,'L'),(1,'R')]:
        x=s*9
        thigh,calf,foot=('thigh_'+side,'calf_'+side,'foot_'+side)
        def leg(p):
            y=p[1]
            if y<17: return (foot,calf,(y-9)/8)
            if y<61: return (calf,thigh,(y-44)/14)
            return (thigh,'hips',(y-84)/12)
        m.fabric=trousers
        rows=[(12,12,13,0,.78),(19,13,14,0,.82),(22,14.5,15.5,0,.95),
          (25,13.6,15,.2,.83),(29,15.1,16,.45,.96),(34,15,16,.2,.92),(40,13,14,0,.97),
          (45,14,14,-.9,.83),(49,14.3,14.6,-1.1,.93),(52,14,15,-1,.99),(56,15,16,-.8,.89),
          (59,16,16,-.6,.98),(62,15,16.7,-.3,.81),(67,16,18,-.5,1.04),
          (76,17,21,-.3,.98),(84,17.5,22,0,.89),(92,16,19,0,.88)]
        if low:rows=[rows[i] for i in [0,2,5,7,9,11,14,16]]
        R([(y,w*build,d,z,x,k) for y,w,d,z,k in rows],pants,leg,12,.87,.083)
        if not civilian:
            P((x+s*7.7,70,0),(4.2,15.3,13),shade(pants,1.13),thigh,.37,-.08*s)
            if not low:
                P((x+s*9.3,75,0),(2.6,4.9,13.9),shade(pants,1.26),thigh)
                P((x+s*10.2,72,0),(1.3,5,2.1),shade(pants,.75),thigh)
            m.fabric=CANVAS
            R([(44,14,15,-1,x,.73),(46,15,15.6,-1,x,.9),(55,15,16.2,-1,x),
               (57,15,16.6,-1,x,.73)],shade(vest,.85),leg,12,.84,.04)
            P((x,51,-7.4),(11.8,14.5,5),shade(pants,.68),leg,.68)
            if not low:
                P((x,51,-9.1),(10,9.8,3.1),shade(pants,1.08),leg,.72)
                for y in (49,53): P((x,y,-10.5),(7,.8,.9),shade(pants,.66),leg)
        m.fabric=HIDE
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
        # Low, sloping shoulders flow into wrinkled canvas. Hand-painted
        # values put shadow under the folded sleeve and pocket flap.
        m.fabric=shell
        rows=[(-.035,10,11,.85),(.035,14,16,1.02),(.14,16.8,18,1.03),
              (.31,17,18,.91),(.47,16,16.3,.89),(.56,16.8,17.1,.99),
              (.60,15,15,.68),(.66,16,16.3,.94),(.77,14,14,.65),
              (.83,15,15.5,.9),(.91,14,13,.8),(1,12,13,.74),(1.11,7,7,.68)]
        if low: rows=[rows[i] for i in (0,2,4,6,9,11,12)]
        T((s*17.4,145.5,0),elbow,rows,coat,sleeve,14,.86,.064)
        if not civilian:
            m.fabric=CANVAS
            P((s*27.2,134,0),(4,13,12),shade(coat,.78),upper,.42,-.18*s)
            if not low:
                P((s*28.6,138,0),(2,4.5,12.1),shade(coat,1.04),upper)
                P((s*29,132,0),(1,5.6,9),shade(vest,.82),upper)
            m.fabric=PLAIN
            P((s*29.4,132,0),(1,3.4,7.8),badge,upper)
        m.fabric=shell
        B(elbow,(11.8,12.8,12.6),shade(coat,.88),(upper,lower,.5),10,4)
        def forearm(p):
            t=-p[2]/22
            if t<.25: return (upper,lower,.55+t*2.2)
            return (lower,hand,(t-.87)/.18)
        T(elbow,wrist,[(-.05,12.3,13,.65),(.13,14.2,14.9,1),(.26,12,12,.71),
           (.34,13.8,14.4,.93),(.45,13,13,.78),(.56,13.4,13,.96),(.69,11.2,12,.73),
           (.8,11.9,12.1,1),(.89,9.1,10,.72),(1,8,9,.77)],
           coat,forearm,12,.88,.073)
        m.fabric=HIDE
        T(elbow,wrist,[(.82,11.9,12,.74),(.91,11.8,11.9,1),(.99,10,10,.81)],
          shade(coat,.67) if civilian else LEATHER,lower,10)
        B((s*9,121,-25),(9.5,10.2,9.6),LEATHER,hand)
        if not low:
            for i in range(4):
                B((s*(6.2+i*1.8),121.3,-28.4),(2.3,6.8,3.3),shade(LEATHER,1.27),hand,6,3)
    m.fabric=PLAIN
    if not civilian:
        # One silhouette at both distances. Keep the muzzle at the
        # carry socket used by the live poses and the firing effect.
        stock=shade(vest,.89) if not dock else LEATHER
        P((-1,123,-25),(25,7.8,5),'292e2c','carry',.25,-.06)
        P((16,122,-25),(20,5.9,5.6),stock,'carry',.4,-.06)
        A((23,121,-25),(42,119.5,-25),2,2,'1f2121','carry')
        A((37,119.9,-25),(42,119.5,-25),3,3,INK,'carry')
        A((-29,126,-25),(-12,124,-25),5,4,INK,'carry')
        P((-26,124,-25),(12,9,4),stock,'carry',.56,-.1)
        P((-32,124,-25),(2,10,4.8),INK,'carry')
        A((-8,121,-25),(-11,112,-25),4.6,4.1,INK,'carry')
        A((1,120,-25),(3,108,-25),6,4.6,'323530','carry',8,.29)
        if not low:
            A((-12,128,-25),(11,126.7,-25),1.2,3.8,'54554d','carry')
            P((-3,129,-25),(7,3,3.8),INK,'carry')
            A((-9,131,-25),(4,130.2,-25),4.5,4.5,'393b38','carry',10,1)
            P((24,124,-25),(2,6,3),INK,'carry')
            P((0,123,-27.6),(10,2.5,1),'43453f','carry')
            for x in (14,17,20):
                P((x,123,-27.6),(1.5,3.9,1.3),INK,'carry')
    neckwear(m,role,skin,coat,hostile,dock)
    m.fabric=PLAIN
    sculpt_head(m,role,skin,hair,hostile,dock)
    return m

def medical_patch(m,z,y,ink,scale):
    # Distressed canvas with an inset contrasting cloth cross.
    m.fabric=(.35,0.)
    m.patch((0,y,z),(15*scale,15*scale,1.3),'bcae8b','chest')
    m.fabric=PLAIN
    for w,h in [(11.5,3.7),(3.7,11.5)]:
        m.patch((0,y,z+(.74 if z>0 else -.74)),(w*scale,h*scale,.7),ink,'chest')
    m.fabric=CANVAS

def radio(m,build):
    x=-14*build
    m.fabric=HIDE
    m.patch((x,132,-14),(6.5,12.2,5),INK,'chest')
    m.patch((x,130,-15),(7.4,8.2,5.1),'515241','chest')
    m.bar((x,137,-14),(x-2,151,-10),1.35,1.35,INK,'chest')
    if not m.low:
        m.patch((x+1,137,-16.4),(2.6,2.5,1.5),METAL,'chest')
        m.patch((x,130,-17.4),(4.4,3,1.4),'353734','chest')
    m.fabric=CANVAS

def waterfront_kit(m,dock,coat,vest,torso,build):
    R,P,A=m.rings,m.patch,m.bar
    # A longer, loose oilskin hem for dockworkers and a belted raincoat
    # with a shoulder bag for shoppers. The hem moves with each thigh.
    if dock in ('porter','shopper','broker','buyer'):
        bottom={'porter':86,'shopper':74,'broker':79,'buyer':84}[dock]
        def tails(p):
            if p[1]>=97: return torso(p)
            return ('hips','thigh_'+('L' if p[0]<0 else 'R'),clamp((94-p[1])/22)*.76)
        R([(bottom,43,32,0,0,.66),(bottom+2,44,33,0,0,.9),(90,41,30),(96,40,29),
           (102,37,26,0,0,.88),(109,37,26,0,0,.87),(114,35,24)],coat,tails,18,.83,.059)
        for side in (-1,1):
            P((side*13,98,-10),(10,12,5),shade(coat,.83),tails,.48,side*.17)
            P((side*13,102,-12),(11,4,3),shade(coat,1.14),tails,.49,side*.17)
        A((0,93,-15),(0,143,-14),2.8,1.6,shade(coat,.6),torso)
        if not m.low:
            for y in range(98,141,8): P((0,y,-15),(1.6,1.6,1.5),INK,torso)
        if dock=='porter':
            # Storm yoke, oversized breast pocket and turned collar.
            R([(129,43,29,-.4,0,.65),(131,44,30),(140,45,25),(145,40,17)],
              shade(coat,1.06),torso,16,.87,.044)
            P((-10,123,-13),(11,14,4),shade(coat,.82),'chest')
            P((-10,129,-14.7),(12,5,2),shade(coat,1.16),'chest')
        else:
            R([(103,39,28,0,0,.69),(108,39,28)],vest,torso,16,.69)
            for side in (-1,1):
                A((0,121,-13),(side*11,145,-10),7,3,shade(coat,1.21),'chest')
        if dock=='shopper':
            # A folded hood and a long strap running across both panels.
            R([(126,9,5,12,0,.61),(135,26,14,11),(142,33,16,8),
               (146,29,13,6,0,.76),(149,25,10,5)],shade(coat,.82),'chest',16,.9,.09)
            m.fabric=HIDE
            for side in (-1,1):
                A((-12,145,side*11),(3,121,side*15),4.7,2.2,LEATHER,torso)
                A((3,121,side*15),(17,96,side*10),4.7,2.2,LEATHER,torso)
            A((-12,145,11),(-12,145,-11),4.7,2.2,LEATHER,'chest')
            P((18,91,-3),(10,18,21),'664b35','hips',.47)
            P((22,94,-3),(4,10,22),'755538','hips')
            P((24,91,-4),(1.3,4,4),METAL,'hips')
        return
    # A weathered, improvised chest rig distinguishes the dock guards
    # from both the armoured squad and the people in work coats.
    R([(106,36,28,0,0,.78),(109,38,29),(117,38,29),(119,39,28)],vest,torso,16,.75)
    for side in (-1,1):
        x=side*13
        A((x*.6,113,-14.2),(x,144,-10),5.2,4.7,vest,torso)
        A((x,144,-10),(x,146,9),5.2,4.8,vest,'chest')
        A((x,146,9),(-x*.56,116,14),5.2,3.8,vest,torso)
        P((x*.85,132,-13),(6.4,3.2,3),LEATHER,'chest')
    for x in (-11,-3.5,3.5,11):
        z=-16 if abs(x)<8 else -14
        P((x,114,z),(7,15,6),shade(vest,1.43),torso)
        if not m.low: P((x,118,z-3),(6.8,6,1.7),shade(vest,1.16),torso)
    if dock=='lookout': radio(m,build)

def neckwear(m,role,skin,coat,hostile,dock):
    m.rings([(143,15,15,0),(149,12,13,-2),(158,10.8,11,-3)],shade(skin,.88),'neck')
    m.fabric=CANVAS
    if dock:
        raised=dock in ('gunman','shopper','lookout')
        collar='4f4940' if raised else shade(coat,.78)
        m.rings([(141,21,18,-4,0,.63),(145,26,25,-3,0,.92),(147,23,23,-3,0,.8),
                 (151,24,23,-3),(155 if raised else 152,21,21,-3,0,.84)],
                collar,'neck',16,.88,.084,.13)
        return
    color='6e4136' if hostile else {'scout':'987040','engineer':'645444','rifleman':'464a41','medic':'666657'}[role]
    m.rings([(139,18,15,-5,0,.61),(142,24,21,-4,0,.86),(144,26,24,-3,0,1.02),
        (146,23,22,-3,0,.68),(148,25,23,-3,0,1),(150,23,22,-3,0,.85),
        (152,22,21,-3,0,1.),(153,18,17,-2,0,.73)],color,'neck',16,.91,.085,-.15)
    if role=='scout':
        m.rings([(132,4,2,-17,6,.73),(139,10,6,-15,4,1),(142,14,6,-12,4,.72),
                 (146,19,9,-10,2,1.1)],color,'chest',10,.7,.09,-.22)
        m.rings([(116,3.5,2,28,6,.72),(120,5,2,28.5,8),(130,4.6,2,28,9,0.87),
                 (135,6,3,25,8),(138,7,4,20,8,.78),(143,5,3,10,9),
                 (149,6,3,5,7)],color,'chest',10,.72,.12,-.24)

def sculpt_head(m,role,skin,hair,hostile,dock):
    R,B,A=m.rings,m.ball,m.bar
    h='head'
    jaw=13.4 if role in ('rifleman','engineer') else 11.5
    # Shadow the eye sockets and temples below the brow. A small iris
    # survives close views without the white pinpoints at normal zoom.
    R([(153,6,8,-7,0,.62),(154.8,jaw,14,-5.2,0,.83),
       (157,jaw+1,16.8,-4.3,0,.91),(159,jaw+1.9,17.2,-4,0,.86),
       (161,16.3,18.1,-3.9,0,1.),(162.2,16.3,17.9,-3.6,0,.92),
       (163.6,15.5,17.7,-3.2,0,.66),(165.3,16.2,19,-3.7,0,.99),
       (166,16.3,18.9,-3.6,0,.95),(170,16,18,-3,0,.77),
       (173,13,15,-3,0,.82),(175,8,8,-2,0,.9)],skin,h,18,.86)
    if not m.low:
        R([(159,3.1,2.5,-13,0,.69),(160,3.5,4,-13.4,0,.89),
           (161,2.4,4.3,-13.3,0,1.04),(165,1.7,1.8,-12.1,0,.88)],skin,h,9)
        A((-2.2,157.1,-12.65),(2.2,157.1,-12.65),.36,.44,shade(skin,.49),h)
        for d in (-1,1):
            B((d*7.88,161.5,-2),(2,4.6,2.8),shade(skin,.83),h,6,4)
            B((d*3.35,163.5,-11.64),(3.7,1.25,1.28),shade(skin,.54),h,7,4)
            B((d*3.3,163.6,-12.07),(2.5,.54,.68),'877666',h,7,4)
            B((d*3.1,163.65,-12.38),(1.19,.81,.38),'28211b',h,6,3)
            A((d*1.45,164.62,-13.1),(d*5.65,165.1,-11.6),.91,1.13,shade(hair,.72),h)
    m.fabric=(.34,0.)
    # Cropped hairline with lower nape, individual temple locks and specialist details.
    if dock not in ('porter','lookout','gunman','broker') and role not in ('rifleman','engineer') and not hostile:
        R([(166,16.8,18.9,-2.7,0,.76),(169,17.8,20,-2.9,0,.89),(172,16.5,19,-2.8),
           (175,12,13,-2.2),(176,7,8,-2.3)],hair,h,16,.99,.057)
    else:
        R([(165,16,18,-3),(169,17,19,-3),(172,13,14,-3)],hair,h,14)
    B((0,164,2.8),(15.5,19,11),hair,h,14)
    for d in (-1,1):
        B((d*7,166.3,-2.1),(3.1,8,12),hair,h,9,5)
    if hostile:
        m.fabric=CANVAS
        R([(151,11,11,-5),(155,15,17,-5.3),(160,16.9,18.7,-4.5),
           (161.9,16.7,20,-4.6)],'342f30',h,14,.96,.045)
        R([(165,20,23,-3),(169,21,23,-3),(174,17.5,20,-2),(177,11,13,-2),
           (178,6,7,-2)],'403c38',h,14,.96,.02)
        R([(165,20.7,24,-3),(167,21.5,24,-3)],'8d463b',h)
        return
    if role in ('rifleman','engineer'):
        grizzled=role=='rifleman' or dock in ('porter','broker')
        R([(149.9,7.8,9.2,-8,0,.71),(152.9,13,15.8,-6.4),(156,jaw+2,17.6,-5.1),
           (158,jaw+1.8,17.4,-4.22,0,.82)],hair,h,16,.87,.069)
        for d in (-1,1):
            A((d*6.5,155,-6.4),(d*7.34,164,-4),3.4,5.4,hair,h)
            A((d*.34,158.64,-13.2),(d*4.1,156.72,-12.3),1.9,1.8,hair,h)
            if grizzled and not m.low:
                for j in range(4):
                    A((d*(j+.9),155,-14.1+j*.27),(d*(j+1),150.6+j*.49,-12.35+j*.27),
                      1.15,1.4,shade(hair,1.22+.25*(j%2)),h)
                A((d*7.8,161,-6),(d*7.4,156,-8.2),1.6,1.8,'797366',h)
    if role=='scout':
        B((-1,170,9),(8,8.3,9),hair,h)
        T=m.tube
        T((-1,171,9),(-5,151,22),[(0,4.2,4.5,.7),(.19,7,8,1),(.49,6.7,6.2,.91),
           (.74,4.2,5,.96),(1,2,3,.8)],hair,h,11,.91,.08)
        A((-.5,170,9.2),(-1.7,168,11.5),6.2,6.2,LEATHER,h)
        A((-6.4,172,-7),(-7.1,157,-8.6),2,1.3,hair,h)
        if not m.low:
            for j in range(7):
                A((j-4,173,-9),(j-5,166,-12),1.25,1.26,'653829',h)
                A((j-3,172,-10),(j*.68-2,176,2),1.54,1.37,shade(hair,.84+.27*(j%2)),h)
    if not dock:
        # Low-profile earpiece, cable and boom, visible from overhead.
        m.fabric=HIDE
        B((-8.3,162,-2),(5.3,9,8.4),INK,h)
        B((-10,162,-2),(3.1,7.3,6.8),'504f43',h)
        if not m.low:
            A((-9,161,-5),(-5,157,-14),1.04,1.,INK,h)
            B((-4.5,157,-14),(3.5,1.9,1.8),INK,h,7,3)
            A((-8,159,1),(-7,151,4),1.4,1.3,INK,h)
    if dock in ('porter','lookout','gunman'):
        m.fabric=CANVAS
        knit={'porter':'4c4840','lookout':'403934','gunman':'353634'}[dock]
        R([(164.7,18,21,-2.6),(167,20,23,-2.7),(171,19,22,-2.6),
           (176,15,17,-1),(178,9,10,0)],knit,h,16,.99,.038)
        R([(164.7,19,22,-2.7,0,.7),(165.2,20.2,23.4,-2.7),(168.6,20.2,23.4,-2.7),
           (169.7,19,22,-2.7,0,.75)],shade(knit,1.24),h,16,.97,.026,-.08)
        if dock=='lookout':
            m.patch((0,166.6,-14),(17,1.7,10),knit,h,.67,-.06)
        if dock=='gunman':
            R([(151,17,17,-4),(156,17,21,-5.5),(160,17,22,-5.9),
               (162,16,21,-5.3,0,.85)],'423b35',h,14,.88,.038)
        return
    if dock=='broker':
        m.fabric=CANVAS
        R([(165,19,22,-3),(168,20,24,-4),(170,21,26,-4),(173,19,18,-3),
           (175,12,13,-2)],'393832',h,16,.94,.03,-.08)
        m.patch((0,166,-13),(16,1.8,10),INK,h,.68)
        return
    if dock=='shopper':
        B((-2,165,8),(11,13,10),hair,h)
        for d in (-1,1):
            A((d*7,169,-6),(d*8,154,-5),4.2,6.4,hair,h)
        return
    if role=='engineer':
        m.fabric=(.81,.32)
        R([(165.9,21,23,-2,0,.8),(167,22,25,-3),(169,22,24.5,-3),
           (174,19,21,-2),(177.2,14,14,-2),(178.3,8,9,-2)],'4b5149',h,16,.89,.019)
        m.fabric=HIDE
        R([(166.6,22.3,25.3,-3),(168.3,22.3,25.3,-3)],'957343',h)
        R([(165.7,23,26,-3.8),(166.7,23.2,26.5,-3.8)],'313632',h)
        m.patch((0,169.3,-15),(6.5,5.7,2.25),'3a3d39',h)
        for d in (-1,1):
            A((d*9.2,166,-4),(d*5.8,154,-9),2,2.2,'373530',h)
            m.patch((d*10.5,169,-2),(2.2,4,12),'323532',h)
    m.fabric=(.3,0.)
    if role=='medic':
        for i in range(7 if m.low else 18):
            a=2.4*i
            y=167+(i*7)%10
            k=1.0-(y-167)**2/155
            B((sin(a)*6.8*k,y,-2+cos(a)*8.8*k),(5.8,5.8,6),shade(hair,1+(i%3)*.07),h,7,4)
    if role=='rifleman':
        m.fabric=CANVAS
        R([(166.2,18.1,21,-3),(168,20,21.4,-3),(171,24,23,-2,2),(174,19,20,-2,2),
           (176.6,12,13,-2,1)],'323630',h,16,.95,.041,-.19)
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
