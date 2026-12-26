"""Block-out of an old-town layout: blender -b -P massing.py -- KEY(A|B|C|today) VIEW(air|plan|street) W H SAMPLES.
Reads layouts.json (tools/valley/oldtown_layouts.py) and H.npy from the folder in OLDTOWN_DIR."""
import os
import bpy,json,math,sys,random
from mathutils import Vector,Matrix
S=os.environ['OLDTOWN_DIR']+'/'
a=sys.argv[sys.argv.index('--')+1:]; key,view,W,Hh,spp=a[0],a[1],int(a[2]),int(a[3]),int(a[4])
D=json.load(open(S+'layouts.json')); T=next(t for t in D['towns'] if t['key']==key); import numpy as np; G=np.load(S+'H.npy')
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
def gr(x,z): return float(G[int(max(0,min(1023,(z-210)*2+512))),int(max(0,min(1023,(x-86)*2+512)))])
def ins(p,P):
    s=0
    for u,v in zip(P,P[1:]+P[:1]):
        if (u[1]>p[1])!=(v[1]>p[1]) and p[0]<(v[0]-u[0])*(p[1]-u[1])/(v[1]-u[1])+u[0]: s^=1
    return s
def sd(p,u,v):
    dx,dz=v[0]-u[0],v[1]-u[1]; t=max(0,min(1,((p[0]-u[0])*dx+(p[1]-u[1])*dz)/(dx*dx+dz*dz+1e-9))); return math.hypot(p[0]-u[0]-dx*t,p[1]-u[1]-dz*t)
ld=lambda p,L:min(sd(p,u,v) for u,v in zip(L,L[1:]))
def h(x,z):
    if ld((x,z),D['river'])<3.2 : return 1.2
    g=gr(x,z)
    if 92<x<207 and 150<z<300: g=min(g,3.0) if g>2 else g
    if x>=207 and x<225 and 188<z<226 and ld((x,z),D['river'])>4: g=3.2
    R=T['raised']
    if R:
        P=R['poly']; d=min(sd((x,z),u,v) for u,v in zip(P,P[1:]+P[:1])); k=ins((x,z),P)
        up=min(1,d/6) if k else 0
        for l in T['lanes']:
            if l['id'] in('steps','ramp') and ld((x,z),l['pts'])<l['w']/2+.3:
                pts=l['pts'][::-1] if l['id']=='ramp' else l['pts']
                best=min(range(len(pts)),key=lambda i:math.dist(pts[i],(x,z))); f=best/(len(pts)-1)
                return 3+R['h']*(min(1,f*1.15) if l['id']=='steps' else 1-min(1,f*1.05))
        g=max(g,3)+R['h']*up if up else g
    return g
def mat(n,c,r=.85):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*[x**2.2 for x in c],1); b.inputs['Roughness'].default_value=r; return m
def mesh(n,vs,fs,mats,mi=None):
    me=bpy.data.meshes.new(n); me.from_pydata([(x,-z,y) for x,y,z in vs],[],fs); o=bpy.data.objects.new(n,me); bpy.context.collection.objects.link(o)
    for m in mats: me.materials.append(m)
    if mi: me.polygons.foreach_set('material_index',mi)
    return o
grass=mat('g',(.50,.56,.33)); pave=mat('p',(.74,.65,.52)); water=mat('w',(.20,.42,.48),.15); roof=[mat('r%d'%i,c) for i,c in enumerate([(.72,.38,.25),(.66,.34,.23),(.76,.44,.30)])]
walls=[mat('w%d'%i,c) for i,c in enumerate([(.90,.72,.42),(.86,.55,.42),(.93,.86,.70),(.88,.64,.36),(.82,.47,.36),(.92,.78,.58),(.86,.70,.62)])]
barnm=mat('barn',(.55,.42,.30)); stone=mat('s',(.72,.68,.60)); shut=mat('sh',(.16,.40,.28)); glass=mat('gl',(.14,.16,.18),.2); door=mat('d',(.34,.22,.14)); red=mat('re',(.80,.24,.18)); crm=mat('cr',(.95,.90,.80)); wood=mat('wo',(.45,.31,.20)); leaf=mat('lf',(.30,.42,.20)); fl=mat('fl',(.85,.30,.40)); skin=mat('person',(.25,.30,.42))
# ground
st=1.0; X=range(60,262); Z=range(110,330); vs=[(x,h(x,z),z) for z in Z for x in X]; n=len(X); fs=[(j*n+i,(j+1)*n+i,(j+1)*n+i+1,j*n+i+1) for j in range(len(Z)-1) for i in range(n-1)]
g=mesh('ground',vs,fs,[grass]); g.data.polygons.foreach_set('use_smooth',[True]*len(fs))
wv=[]; wf=[]; R_=D['river']; n_=len(R_)
for i in range(n_):
    a,b=R_[max(0,i-1)],R_[min(n_-1,i+1)]; L=math.dist(a,b); nx,nz=-(b[1]-a[1])/L*5.2,(b[0]-a[0])/L*5.2; wv+=[(R_[i][0]+nx,2.25,R_[i][1]+nz),(R_[i][0]-nx,2.25,R_[i][1]-nz)]
wf=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(n_-1)]
mesh('water',wv,wf,[water])
def ribbon(l,up=.06):
    P=l['pts']; V=[];F=[]; tot=0; Q=[]
    for u,v in zip(P,P[1:]):
        m=max(1,int(math.dist(u,v)/.8)); Q+=[(u[0]+(v[0]-u[0])*i/m,u[1]+(v[1]-u[1])*i/m) for i in range(m)]
    Q.append(P[-1])
    for i,p in enumerate(Q):
        a,b=Q[max(0,i-1)],Q[min(len(Q)-1,i+1)]; L=math.dist(a,b); nx,nz=-(b[1]-a[1])/L*l['w']/2,(b[0]-a[0])/L*l['w']/2
        y=h(*p)+up
        if l['id'] in('bridge','east') and 205<p[0]<219: y=3.1+1.1*math.cos((p[0]-212)/7*math.pi/2)
        V+=[(p[0]+nx,y,p[1]+nz),(p[0]-nx,y,p[1]-nz)]
    F=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(Q)-1)]; mesh('lane',V,F,[pave])
    if l['id']=='bridge':
        for s in(0,1):
            B=[V[2*i+s] for i in range(len(Q)) if 204.5<Q[i][0]<219.5]; k=len(B)
            if k: mesh('par',[(x,y+.9,z) for x,y,z in B]+[(x,y-1.0 if abs(x-212)<4.5 else y-3,z) for x,y,z in B],[(i,i+1,k+i+1,k+i) for i in range(k-1)],[stone])
for i,l in enumerate(T['lanes']): ribbon(l,.05+.012*i)
for i,q in enumerate(T['squares']):
    y=max(h(*p) for p in q)
    if T['raised'] and i==1: y=3+T['raised']['h']
    mesh('sk',[(x,y+.09,z) for x,z in q]+[(x,y-2,z) for x,z in q],[(j,(j+1)%len(q),len(q)+(j+1)%len(q),len(q)+j) for j in range(len(q))],[stone])
    mesh('sq',[(x,y+.15,z) for x,z in q],[tuple(range(len(q)))],[pave])
def quad(P,mt,V,F,M): k=len(V); V+=P; F.append((k,k+1,k+2,k+3)); M.append(mt)
rnd=random.Random(5); low={'barn','stable','storehouse','granary','cart_shed','woodshed','timber_yard','ore_store','washhouse'}
for i,H in enumerate(T['houses']):
    a_,b_,c_,d_=[Vector((p[0],0,p[1])) for p in H['poly']]; id=H['id']; cx=(a_+b_+c_+d_)/4
    base=min(h(p.x,p.z) for p in(a_,b_,c_,d_)); 
    if T['raised'] and ins((cx.x,cx.z),T['raised']['poly']): base=3+T['raised']['h']
    base=max(base,2) if id not in('woodcutter','woodshed','timber_yard') else 3.2
    fl_=H['floors']; ht={1:3.0,2:5.9,3:8.6,4:15}[fl_]+rnd.uniform(-.25,.35)
    if id=='chapel': ht=6
    if key=='today' and id!='clock_tower' and fl_!=1: ht=3.3 if id not in low else 3
    mats=[stone if id in('clock_tower','chapel') else (barnm if id in low else walls[(i*3+i//4)%7]),roof[i%3],shut,glass,door,stone,red,crm,leaf,fl]
    V=[];F=[];M=[]; up=Vector((0,1,0)); e=.45 
    y0=base-(3.2 if T['raised'] else .6); q=lambda p,y:(p.x,y,p.z)
    pit=.38 if key!='today' else .85; dep=((c_+d_)/2-(a_+b_)/2).length; rise=dep/2*pit
    ga,gb=(a_+d_)/2,(b_+c_)/2; al=(b_-a_).normalized(); out=((a_+b_)/2-(c_+d_)/2).normalized()
    top=base+ht
    for u,v in((a_,b_),(b_,c_),(c_,d_),(d_,a_)): quad([q(u,y0),q(v,y0),q(v,top),q(u,top)],0,V,F,M)
    if id=='clock_tower':
        k=len(V); ap=(cx.x,top+4.2,cx.z)
        for u,v in((a_,b_),(b_,c_),(c_,d_),(d_,a_)):
            k=len(V); V+=[q(u,top),q(v,top),ap]; F.append((k,k+1,k+2)); M.append(1)
    else:
        for u,v,g_ in((a_,d_,ga),(b_,c_,gb)): k=len(V); V+=[q(u,top),q(v,top),q(g_,top+rise)]; F.append((k,k+1,k+2)); M.append(0)
        ov=al*(.0 if not H.get('alone') else .35)
        for u,v,o in((a_,b_,out),(d_,c_,-out)):
            for dy in(0,.16): quad([q(u+o*e-ov,top-e*pit+dy),q(v+o*e+ov,top-e*pit+dy),q(gb+ov,top+rise+dy),q(ga-ov,top+rise+dy)],1,V,F,M)
            quad([q(u+o*e-ov,top-e*pit),q(v+o*e+ov,top-e*pit),q(v+o*e+ov,top-e*pit+.16),q(u+o*e-ov,top-e*pit+.16)],1,V,F,M)
    # openings
    if id not in low:
        for u,v,o in((a_,b_,out),(c_,d_,-out)):
            L=(v-u).length; nn=max(2,int(L/2.5)); dr=(v-u).normalized(); nm=Vector((dr.z,0,-dr.x)); nm=nm if nm.dot(o)>0 else -nm
            def patch(s,w,y,hh,mt,off=.05): p=u+dr*s+nm*off; quad([q(p-dr*w/2,y),q(p+dr*w/2,y),q(p+dr*w/2,y+hh),q(p-dr*w/2,y+hh)],mt,V,F,M)
            for f in range(max(1,min(3,fl_)) if key!='today' or id=='clock_tower' else 1):
                for j in range(nn):
                    s=L*(j+.5)/nn; y=base+f*2.8+.95
                    if f==0 and j==(i%nn) and o is out: patch(s,1.3,base,2.3,4,.06); patch(s,1.7,base,2.55,5,.03); continue
                    patch(s,1.0,y,1.35,3,.06); patch(s,1.2,y-.1,1.55,5,.03)
                    if key!='today': patch(s-.78,.5,y,1.4,2,.09); patch(s+.78,.5,y,1.4,2,.09)
                    if f>0 and (i+j+f)%2==0 and key!='today':
                        p=u+dr*s; 
                        for zz in(.1,.45): quad([q(p-dr*.6+nm*zz,y-.35),q(p+dr*.6+nm*zz,y-.35),q(p+dr*.6+nm*zz,y+.12),q(p-dr*.6+nm*zz,y+.12)],9 if zz>.2 else 8,V,F,M)
                        quad([q(p-dr*.6+nm*.1,y+.1),q(p+dr*.6+nm*.1,y+.1),q(p+dr*.6+nm*.45,y+.12),q(p-dr*.6+nm*.45,y+.12)],9,V,F,M)
            if id in('baker','tavern') and o is out:
                for j in range(8):
                    s0,s1=L*(.1+.1*j),L*(.2+.1*j); p,r=u+dr*s0,u+dr*s1; quad([q(p+nm*.05,base+3.0),q(r+nm*.05,base+3.0),q(r+nm*1.5,base+2.5),q(p+nm*1.5,base+2.5)],6 if j%2 else 7,V,F,M)
    mesh(id or 'house',V,F,mats,M)
def cube(x,y,z,w,hh,d,m,rot=0):
    c,s=math.cos(rot),math.sin(rot); V=[(x+u*c+v*s,y+t,z-u*s+v*c) for t in(0,hh) for u,v in((-w/2,-d/2),(w/2,-d/2),(w/2,d/2),(-w/2,d/2))]
    mesh('c',V,[(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],[m])
def gable(x,y,z,w,d,r,m):
    V=[(x-w/2,y,z-d/2),(x+w/2,y,z-d/2),(x+w/2,y+r,z),(x-w/2,y+r,z),(x-w/2,y,z+d/2),(x+w/2,y,z+d/2)]; mesh('ro',V,[(0,1,2,3),(3,2,5,4),(0,3,4),(1,2,5)],[m])
if T['hall']:
    x,z,w,d,_=T['hall']; b=3.1; cube(x,b,z,w+1.2,.3,d+1.2,stone)
    nx=5
    for i in range(nx):
        for s in(-1,1): cube(x-w/2+.4+(w-.8)*i/(nx-1),b+.3,z+s*(d/2-.4),.5,3.0,.5,stone)
    cube(x,b+3.3,z,w,.4,d,wood); gable(x,b+3.7,z,w+1.6,d+1.6,2.3,roof[0])
    for i in range(4): cube(x-w/2+2.2+(w-4.4)*i/3,b+.3,z,1.8,.9,1.1,wood)
    for i,(sx,sz) in enumerate(T['stalls']):
        cube(sx,3.1,sz,2.2,.9,1.1,wood)
        for u in(-1.1,1.1):
            for v in(-.8,.8): cube(sx+u,3.1,sz+v,.09,2.3,.09,wood)
        V=[];F=[];M=[]
        for j in range(6): x0,x1=sx-1.3+2.6*j/6,sx-1.3+2.6*(j+1)/6; quad([(x0,5.7,sz),(x1,5.7,sz),(x1,5.25,sz+1.1),(x0,5.25,sz+1.1)],j%2,V,F,M); quad([(x0,5.7,sz),(x1,5.7,sz),(x1,5.25,sz-1.1),(x0,5.25,sz-1.1)],j%2,V,F,M)
        mesh('aw',V,F,[[red,shut,walls[0]][i%3],crm],M)
        for j in range(5): cube(sx-.85+.42*j,4.0,sz,.34,.16,.6,[fl,leaf,walls[0],red][(i+j)%4])
    def person(px,pz,y=None):
        y=h(px,pz)+.08 if y is None else y; c=mat('pp',rnd.choice([(.35,.40,.55),(.62,.28,.22),(.30,.42,.30),(.85,.80,.70),(.55,.42,.28)])); cube(px,y,pz,.42,1.42,.28,c,rnd.random()*3); cube(px,y+1.45,pz,.22,.26,.22,walls[5])
    for sx,sz in T['stalls']: person(sx+rnd.uniform(-.8,.8),sz+rnd.choice([-1.6,1.6]))
    for l in T['lanes']:
        for i in range(3):
            p=rnd.choice(l['pts']); 
            if p[0]<203: person(p[0]+rnd.uniform(-1,1),p[1]+rnd.uniform(-1,1))
# trees
if 1:
    tv=[];tf=[]
    for i in range(520):
        x,z=rnd.uniform(62,260),rnd.uniform(112,328)
        clear=min([ld((x,z),l['pts']) for l in T['lanes']]+[ld((x,z),D['river'])]+[min(math.dist((x,z),p) for p in H['poly'])-4 for H in T['houses']]+[99 if not ins((x,z),q) else 0 for q in T['squares']])
        if clear<5 or (95<x<232 and 150<z<296 and rnd.random()<.55): continue
        y=h(x,z); bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=1,location=(x,-z,y+4)) if i<1 else None
        r=rnd.uniform(1.6,2.8)
        if i<1 or 'TR' not in globals(): 
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=1); TR=bpy.context.object; TR.data.materials.append(leaf); TR.location=(0,0,-50)
        o=bpy.data.objects.new('t',TR.data); bpy.context.collection.objects.link(o); o.location=(x,-z,y+r*1.5); o.scale=(r,r,r*rnd.uniform(1.2,1.9))
sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=spp; sc.cycles.use_denoising=True; sc.render.resolution_x=W; sc.render.resolution_y=Hh; sc.view_settings.view_transform='AgX'; sc.view_settings.look='AgX - Medium High Contrast'; sc.view_settings.exposure=.2
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.50,.68,.92,1); w.node_tree.nodes['Background'].inputs[1].default_value=.75
su=bpy.data.lights.new('s','SUN'); su.energy=3.6; su.angle=.02; su.color=(1,.90,.75); so=bpy.data.objects.new('s',su); bpy.context.collection.objects.link(so); so.rotation_euler=(math.radians(50),0,math.radians(38))
if view=='plan': so.rotation_euler=(math.radians(38),0,math.radians(-140))
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); bpy.context.collection.objects.link(co); sc.camera=co; cam.clip_end=900
def look(p,t,f): co.location=(p[0],-p[1],p[2]); co.rotation_euler=(Vector((t[0],-t[1],t[2]))-co.location).to_track_quat('-Z','Y').to_euler(); cam.angle=math.radians(f)
if view=='air': look((186,325,92),(163,214,0),44)
elif view=='plan':
    cam.type='ORTHO'; cam.ortho_scale=170; co.location=(160,-220,300); co.rotation_euler=(0,0,0)
else:
    e,t=T['eye']; look((e[0],e[1],h(e[0],e[1])+e[2]),(t[0],t[1],h(e[0],e[1])+3.2),62)
sc.render.filepath=S+f'm_{key}_{view}.png'; bpy.ops.render.render(write_still=True)
