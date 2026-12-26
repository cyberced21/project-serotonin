"""town.py STATE(1 faded|2 mended|3 loved) OUT W H SPP CAM [WHO_LOOK people]"""
import bpy,bmesh,sys,math,random,os
from mathutils import Vector,Matrix,noise,Euler
sys.stdout.reconfigure(line_buffering=True)
R='E:/Godot/downloads/oldtown-pick'; a=sys.argv[sys.argv.index('--')+1:]
ST=int(a[0]); OUT=a[1]; W,Hh,SPP=(int(x) for x in a[2:5]); CAM=a[5]; PEOPLE=a[6] if len(a)>6 else ''
for o in list(bpy.data.objects): bpy.data.objects.remove(o,do_unlink=True)
rnd=random.Random(7); C=bpy.context.scene.collection
def link(o,p=None):
    C.objects.link(o); 
    if p: o.parent=p
    return o
# ---------------- materials
def nodes(name):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; return m,n,m.node_tree.links,n['Principled BSDF']
def img(n,name,kind,col=True):
    t=n.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(f'{R}/tex/{name}/{kind}.jpg',check_existing=True)
    if not col: t.image.colorspace_settings.name='Non-Color'
    return t
def mixc(n,l,f,x,y,mode='MIX'):
    k=n.new('ShaderNodeMix'); k.data_type='RGBA'; k.blend_type=mode
    for s,v in((k.inputs[0],f),(k.inputs[6],x),(k.inputs[7],y)):
        if hasattr(v,'node'): l.new(v,s)
        elif isinstance(v,(int,float)): s.default_value=v
        else: s.default_value=(*v,1)
    return k.outputs[2]
def math_(n,l,op,x,y=0.,clamp=False):
    k=n.new('ShaderNodeMath'); k.operation=op; k.use_clamp=clamp
    for s,v in zip(k.inputs,(x,y)):
        if hasattr(v,'node'): l.new(v,s)
        else: s.default_value=v
    return k.outputs[0]
def nz(n,l,vec,scale,detail=6,dist=0.):
    t=n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=scale; t.inputs['Detail'].default_value=detail; t.inputs['Distortion'].default_value=dist; l.new(vec,t.inputs['Vector']); return t.outputs['Fac']
def ramp(n,l,v,p0,p1):
    k=n.new('ShaderNodeMapRange'); k.interpolation_type='SMOOTHSTEP'; k.inputs[1].default_value=p0; k.inputs[2].default_value=p1; l.new(v,k.inputs[0]); return k.outputs[0]
def scaled(n,l,vec,sc):
    k=n.new('ShaderNodeMapping'); k.inputs['Scale'].default_value=sc; l.new(vec,k.inputs[0]); return k.outputs[0]
def photo(name,tex,scale,mult=(1,1,1),rough=None,bump=.6,hue=None):
    m,n,l,b=nodes(name); u=n.new('ShaderNodeUVMap'); v=scaled(n,l,u.outputs[0],(1/scale,1/scale,1)); d=img(n,tex,'Diffuse'); nm=img(n,tex,'nor_gl',False); r=img(n,tex,'Rough',False)
    for t in(d,nm,r): l.new(v,t.inputs[0])
    l.new(mixc(n,l,1.,d.outputs[0],mult,'MULTIPLY'),b.inputs['Base Color']); 
    if rough is None: l.new(r.outputs[0],b.inputs['Roughness'])
    else: b.inputs['Roughness'].default_value=rough
    k=n.new('ShaderNodeNormalMap'); k.inputs[0].default_value=bump; l.new(nm.outputs[0],k.inputs[1]); l.new(k.outputs[0],b.inputs['Normal']); return m
def plaster(name,col,h):
    """painted plaster over bare stone: how much has flaked off and how stained it is goes with the state."""
    m,n,l,b=nodes(name); u=n.new('ShaderNodeUVMap').outputs[0]; sep=n.new('ShaderNodeSeparateXYZ'); l.new(u,sep.inputs[0]); z=sep.outputs[1]
    wear={1:.27,2:.125,3:.095}[ST]; stain={1:.9,2:.62,3:.5}[ST]; fade={1:.42,2:.14,3:.0}[ST]; col=tuple(c**1.15 for c in col)
    grey=tuple(.55*.6+c*.4 for c in(.62,.56,.47)); paint=tuple(c*(1-fade)+g*fade for c,g in zip(col,(.50,.44,.35)))
    big=nz(n,l,u,.55,5,.4); mid=nz(n,l,u,2.2,8,.6); fine=nz(n,l,u,16,8)
    c1=mixc(n,l,ramp(n,l,big,.35,.68),tuple(x*.82 for x in paint),tuple(min(1,x*1.12) for x in paint)); c1=mixc(n,l,ramp(n,l,mid,.5,.75),c1,tuple(min(1,x*.9+.09) for x in paint))
    c1=mixc(n,l,math_(n,l,'MULTIPLY',ramp(n,l,fine,.45,.8),.25),c1,tuple(x*.6 for x in paint))
    st=nz(n,l,scaled(n,l,u,(3.2,.22,1)),1.6,6); top=ramp(n,l,z,h-2.6,h-.1); low=math_(n,l,'SUBTRACT',1.,ramp(n,l,z,.1,1.5)); zone=math_(n,l,'ADD',math_(n,l,'MULTIPLY',top,.8),low,True); zone=math_(n,l,'ADD',zone,.22,True)
    c1=mixc(n,l,math_(n,l,'MULTIPLY',math_(n,l,'MULTIPLY',ramp(n,l,st,.42,.72),zone),stain),c1,(.13,.105,.075))
    # flaked patches: more by the ground and the corners
    f=math_(n,l,'ADD',nz(n,l,u,.9,9,.7),math_(n,l,'MULTIPLY',math_(n,l,'SUBTRACT',1.,ramp(n,l,z,.2,2.4)),.14)); hole=ramp(n,l,f,.80-wear,.815-wear); rim=ramp(n,l,f,.765-wear,.80-wear)
    s=img(n,'byzantine_stone_wall','Diffuse'); sn=img(n,'byzantine_stone_wall','nor_gl',False); sv=scaled(n,l,u,(1/2.4,1/2.4,1)); l.new(sv,s.inputs[0]); l.new(sv,sn.inputs[0])
    stone=mixc(n,l,1.,s.outputs[0],(1.25,1.12,.92),'MULTIPLY'); c2=mixc(n,l,math_(n,l,'MULTIPLY',rim,.45),c1,(.60,.54,.44)); l.new(mixc(n,l,hole,c2,stone),b.inputs['Base Color']); b.inputs['Roughness'].default_value=.93
    pb=n.new('ShaderNodeBump'); pb.inputs['Distance'].default_value=.05; pb.inputs['Strength'].default_value=.9
    hgt=math_(n,l,'ADD',math_(n,l,'MULTIPLY',math_(n,l,'SUBTRACT',1.,hole),.5),math_(n,l,'ADD',math_(n,l,'MULTIPLY',mid,.16),math_(n,l,'MULTIPLY',fine,.05)))
    l.new(hgt,pb.inputs['Height']); nn=n.new('ShaderNodeNormalMap'); l.new(sn.outputs[0],nn.inputs[1]); l.new(math_(n,l,'MULTIPLY',hole,1.),nn.inputs[0]); l.new(nn.outputs[0],pb.inputs['Normal']); l.new(pb.outputs[0],b.inputs['Normal']); return m
def flat(name,col,rough=.7,var=.18,sc=6,metal=0.,bump=.0,vcol=False,trans=0.):
    m,n,l,b=nodes(name); t=n.new('ShaderNodeTexCoord'); f=nz(n,l,t.outputs['Object'],sc,7); c=mixc(n,l,ramp(n,l,f,.3,.72),tuple(x*(1-var*1.6) for x in col),tuple(min(1,x*(1+var)) for x in col))
    if vcol: vc=n.new('ShaderNodeVertexColor'); vc.layer_name='Col'; c=mixc(n,l,1.,c,vc.outputs[0],'MULTIPLY')
    l.new(c,b.inputs['Base Color']); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if trans: b.inputs['Subsurface Weight'].default_value=trans; b.inputs['Subsurface Radius'].default_value=(.05,.08,.02)
    if bump: q=n.new('ShaderNodeBump'); q.inputs['Strength'].default_value=bump; q.inputs['Distance'].default_value=.02; l.new(nz(n,l,t.outputs['Object'],sc*3,8),q.inputs['Height']); l.new(q.outputs[0],b.inputs['Normal'])
    return m
M=dict(stone=flat('stone',(.47,.42,.35),.9,.22,3.5,bump=.7,vcol=True),tile=flat('tile',(.50,.17,.075) if ST>1 else (.36,.16,.095),.85,.3,5,bump=.35,vcol=True),
 wood=photo('wood','rough_wood',1.4,(.42,.26,.16) if ST>1 else (.62,.55,.48)),door=photo('door','rough_wood',1.1,(.36,.15,.07) if ST>1 else (.50,.42,.36)),
 shutter=flat('shutter',{1:(.16,.21,.17),2:(.055,.17,.115),3:(.03,.165,.10)}[ST],.6,{1:.45,2:.2,3:.1}[ST],14,bump=.2),iron=flat('iron',(.035,.033,.032) if ST>1 else (.12,.06,.035),.55,.3,20,.6),
 glass=nodes('glass')[0],curtain=flat('curtain',(.72,.68,.60),.95,.05),dark=flat('dark',(.02,.017,.015),1),pot=flat('pot',(.46,.17,.085),.85,.22,8,bump=.2),soil=flat('soil',(.06,.04,.025),1),
 leaf=flat('leaf',(.085,.19,.035),.55,.4,9,vcol=True,trans=.15),dry=flat('dry',(.28,.21,.10),.9,.3,9,vcol=True),petal=flat('petal',(1,1,1),.6,.05,9,vcol=True,trans=.2),pave=flat('pave',(.27,.225,.175),.82,.2,4,bump=.6,vcol=True),
 grout=flat('grout',(.17,.135,.095),1,.3,8,bump=.5),bread=flat('bread',(.52,.27,.09),.8,.35,12,bump=.3),cloth=flat('cloth',(.78,.72,.60),.95,.05,30),clothr=flat('clothr',(.50,.075,.045),.95,.08,30))
gb=M['glass'].node_tree.nodes['Principled BSDF']; gb.inputs['Base Color'].default_value=(.045,.055,.06,1); gb.inputs['Roughness'].default_value=.08 if ST>1 else .45
gb.inputs['Alpha'].default_value=.38 if ST>1 else .8
if 0: gb.inputs['Emission Color'].default_value=(1,.62,.28,1); gb.inputs['Emission Strength'].default_value=.12
gl,gn,gll,ge=nodes('glow'); ge.inputs['Emission Color'].default_value=(1,.6,.25,1); ge.inputs['Emission Strength'].default_value=9 if ST>1 else 0; ge.inputs['Base Color'].default_value=(.8,.6,.35,1)
# ---------------- mesh builder
class B:
    def __init__(s): s.v=[];s.f=[];s.c=[];s.uv=[]
    def poly(s,p,col=(1,1,1),uv=None):
        i=len(s.v); s.v+=[tuple(q) for q in p]; s.f.append(tuple(range(i,i+len(p)))); s.c.append(col)
        if uv is None:
            nrm=(Vector(p[1])-Vector(p[0])).cross(Vector(p[2])-Vector(p[0])); k=max(range(3),key=lambda j:abs(nrm[j])); uv=[((q[1],q[2]) if k==0 else (q[0],q[2]) if k==1 else (q[0],q[1])) for q in p]
        s.uv.append(uv)
    def box(s,x0,y0,z0,x1,y1,z1,col=(1,1,1),j=0.,m=None):
        P=[Vector((x+rnd.uniform(-j,j),y+rnd.uniform(-j,j),z+rnd.uniform(-j,j))) for x in(x0,x1) for y in(y0,y1) for z in(z0,z1)]
        if m: P=[m@p for p in P]
        for q in((0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)): s.poly([P[i] for i in q],col)
    def obj(s,name,mat,par=None,bevel=0,smooth=False,seg=2):
        me=bpy.data.meshes.new(name); me.from_pydata(s.v,[],s.f); me.update(); ul=me.uv_layers.new(name='UVMap'); ca=me.color_attributes.new('Col','FLOAT_COLOR','CORNER'); i=0
        for p,c,u in zip(me.polygons,s.c,s.uv):
            for li,q in zip(p.loop_indices,u): ul.data[li].uv=q; ca.data[li].color=(*c,1)
            p.use_smooth=smooth
        o=link(bpy.data.objects.new(name,me),par); me.materials.append(mat)
        if bevel or smooth: w=o.modifiers.new('w','WELD'); w.merge_threshold=.0006
        if bevel: q=o.modifiers.new('b','BEVEL'); q.width=bevel; q.segments=seg; q.limit_method='ANGLE'
        return o
def shade(v=.18): k=rnd.uniform(1-v,1+v); w=rnd.uniform(-.05,.05); return (k+w,k,k-w)
def arch_pts(x,z,w,h,n=12): # x centre, springs so the top is at z+h
    r=w/2; return [(x+r*math.cos(t),z+h-r+r*math.sin(t)) for t in(math.pi*i/n for i in range(n+1))]
def leafblob(b,fl,cen,rad,nl,nf,cols,droop=0.,dry=False,size=.05):
    for i in range(nl):
        d=Vector((rnd.gauss(0,1),rnd.gauss(0,1),rnd.gauss(0,1))).normalized(); r=rnd.uniform(.55,1)
        p=cen+Vector((d.x*rad[0]*r,d.y*rad[1]*r,d.z*rad[2]*r-(droop*rnd.random()**2 if d.y<.3 else 0)))
        leaf(b,p,(d+Vector((0,0,.4))).normalized(),size*rnd.uniform(.7,1.3),dry)
    for i in range(nf):
        d=Vector((rnd.gauss(0,1),rnd.gauss(-.6,1),rnd.gauss(.35,.9))).normalized(); p=cen+Vector((d.x*rad[0],d.y*rad[1],d.z*rad[2]-(droop*rnd.random()**1.5 if d.y<.2 else 0)))+d*.02; flower(fl,p,d,rnd.choice(cols),size*rnd.uniform(.8,1.25))
def frame(d):
    u=d.cross(Vector((0,0,1)));  u=u.normalized() if u.length>.01 else Vector((1,0,0)); return u,d.cross(u)
def leaf(b,p,d,s,dry=False):
    u,v=frame(d); t=rnd.uniform(0,6.3); a_=u*math.cos(t)+v*math.sin(t); c_=d.cross(a_); k=rnd.uniform(.4,1.4); g=(k*rnd.uniform(.8,1.7),k,k*rnd.uniform(.5,1.1)); f=d*s*.22
    b.poly([p-a_*s,p-a_*s*.2+c_*s*.62+f,p+a_*s,],g); b.poly([p-a_*s,p+a_*s,p-a_*s*.2-c_*s*.62+f],g)
def flower(b,p,d,col,s):
    u,v=frame(d); k=rnd.uniform(.8,1.15); col=tuple(c*k for c in col)
    for r_,h,n in((1.,.0,5),(.6,.25,4)):
        for i in range(n):
            t=6.283*i/n+h; q=u*math.cos(t)+v*math.sin(t); w=(d.cross(q))*s*.42*r_; e=p+q*s*.72*r_+d*s*(.12+h); b.poly([p+d*s*h*.5,p+q*s*.4*r_+w+d*s*h,e,p+q*s*.4*r_-w+d*s*h],col)
RED=(.62,.022,.02);PINK=(.70,.10,.24);PUR=(.30,.10,.55);WHT=(.85,.82,.76);ORG=(.75,.22,.03)
leaves,dryl,petals=B(),B(),B()
def pot(x,y,r,h,cols,par,big=1.,parT=None):
    T=parT or Matrix.Identity(4); b=B(); pr=[(0,0),(.68,0),(.95,.82),(1.08,.82),(1.08,1.),(.92,1.),(.9,.9),(0,.9)]; n=20
    for (r0,z0),(r1,z1) in zip(pr,pr[1:]):
        for i in range(n):
            t0,t1=6.2832*i/n,6.2832*(i+1)/n; b.poly([T@Vector((x+r*q*math.cos(t),y+r*q*math.sin(t),z*h)) for q,z,t in((r0,z0,t0),(r0,z0,t1),(r1,z1,t1),(r1,z1,t0))])
    b.obj('pot',M['pot'],smooth=True)
    c=T@Vector((x,y,h+r*.75*big))
    if ST==1: leafblob(dryl,petals,T@Vector((x,y,h+r*.4)),(r*.7,r*.7,r*.6),26,0,[],size=.045)
    else: leafblob(leaves,petals,c,(r*1.25*big,r*1.25*big,r*1.1*big),int((170 if ST==2 else 330)*big),int((10 if ST==2 else 46)*big),cols,size=.05)
# ---------------- house
def house(x0,wd,dp,floors,col,open_,T,name,roofrise=.36,balcony=None):
    """front on y=0 facing -y in the house's own space; T puts it in the street."""
    root=link(bpy.data.objects.new(name,None)); root.matrix_world=T; H=sum(floors); x1=x0+wd
    wall=B(); xs=sorted({x0,x1,*[v for o in open_ for v in(o['x']-o['w']/2,o['x']+o['w']/2)]}); zs=sorted({0,H,*[v for o in open_ for v in(o['z'],o['z']+o['h'])]})
    # the front, a grid of panels with the openings left out
    for i in range(len(xs)-1):
        for j in range(len(zs)-1):
            cx,cz=(xs[i]+xs[i+1])/2,(zs[j]+zs[j+1])/2
            if any(abs(cx-o['x'])<o['w']/2 and o['z']<cz<o['z']+o['h'] for o in open_): continue
            wall.poly([(xs[i],0,zs[j]),(xs[i+1],0,zs[j]),(xs[i+1],0,zs[j+1]),(xs[i],0,zs[j+1])])
    RV=.26
    for o in open_:
        l,r,b0,t=o['x']-o['w']/2,o['x']+o['w']/2,o['z'],o['z']+o['h']
        for q in(((l,0,b0),(l,0,t),(l,RV,t),(l,RV,b0)),((r,0,b0),(r,RV,b0),(r,RV,t),(r,0,t)),((l,0,t),(r,0,t),(r,RV,t),(l,RV,t)),((l,0,b0),(l,RV,b0),(r,RV,b0),(r,0,b0))): wall.poly(q)
        if o.get('arch'):  # spandrels: fill the corners over the arch
            ap=arch_pts(o['x'],b0,o['w'],o['h'])
            for s_,cor in((ap[:7],(r,t)),(ap[6:],(l,t))): 
                for p,q in zip(s_,s_[1:]): wall.poly([(p[0],0,p[1]),(cor[0],0,cor[1]),(q[0],0,q[1])]); wall.poly([(p[0],0,p[1]),(q[0],0,q[1]),(q[0],RV,q[1]),(p[0],RV,p[1])])
    for x in(x0,x1): wall.poly([(x,0,0),(x,dp,0),(x,dp,H),(x,0,H)]); wall.poly([(x,0,H),(x,dp,H),(x,dp/2,H+dp/2*roofrise)])
    wall.poly([(x0,dp,0),(x1,dp,0),(x1,dp,H),(x0,dp,H)]); wall.obj('wall',plaster('pl_'+name,col,H),root)
    st=B(); wd_=B(); sh_=B(); ir=B(); gls=B(); cur=B(); dr=B(); dk=B(); tl=B(); gw=B(); gs=lambda:shade(.16)
    # quoins and foot course
    for x,s in((x0,1),(x1,-1)):
        z=0; i=0
        while z<H-.2:
            h=rnd.uniform(.26,.36); L=.42 if i%2 else .26; L*=rnd.uniform(.9,1.1); aa,bb=sorted((x-s*.03,x+s*L)); st.box(aa,-.035,z+.008,bb,.2,min(H-.02,z+h-.008),gs(),.008); z+=h; i+=1
    x=x0+.45
    doors=[(o['x']-o['w']/2-.24,o['x']+o['w']/2+.24) for o in open_ if o['z']<.3]
    while x<x1-.45:
        w=min(rnd.uniform(.35,.7),x1-.45-x); 
        if not any(p<x+w and x<q for p,q in doors): st.box(x+.006,-.05,0,x+w-.006,.05,rnd.uniform(.36,.44),gs(),.01)
        x+=w
    st.box(x0,-.05,floors[0]-.06,x1,.02,floors[0]+.05,(1.05,1.05,1.05),.0)
    for o in open_:
        X,Z,w,h=o['x'],o['z'],o['w'],o['h']; l,r,t=X-w/2,X+w/2,Z+h
        if o['z']<.3: # a door in a stone surround
            if o.get('arch'):
                z=Z
                while z<t-w/2-.05:
                    hh=min(rnd.uniform(.28,.4),t-w/2-z); 
                    for s in(-1,1): q=sorted((X+s*w/2,X+s*(w/2+rnd.uniform(.20,.27)))); st.box(q[0],-.07,z+.006,q[1],.16,z+hh-.006,gs(),.006)
                    z+=hh
                n=9
                for i in range(n):
                    t0,t1=math.pi*i/n+.012,math.pi*(i+1)/n-.012; r0,r1=w/2,w/2+(.27 if i==n//2 else .23); yy=-.10 if i==n//2 else -.07; c_=gs()
                    P=[(X+q*math.cos(k),y,t-w/2+q*math.sin(k)) for y in(yy,.16) for q in(r0,r1) for k in(t0,t1)]
                    for f in((0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)): st.poly([P[k] for k in f],c_)
            else:
                for s in(-1,1): q=sorted((X+s*w/2,X+s*(w/2+.18))); st.box(q[0],-.05,Z,q[1],.12,t,gs(),.004)
                st.box(l-.24,-.07,t,r+.24,.12,t+.24,gs(),.006)
            pl=5; 
            for i in range(pl*1): dr.box(l+w*i/pl+.004,.17,Z+.02,l+w*(i+1)/pl-.004,.215,t,shade(.12))
            for z in(.35,1.05,1.75): wd_.box(l+.03,.145,Z+z,r-.03,.175,Z+z+.13,shade(.1))
            ir.box(X+w*.33,.10,Z+1.02,X+w*.37,.16,Z+1.14)
            if o.get('arch'): pass
            st.box(l-.32,-.42,0,r+.32,.12,Z,gs(),.01)
            if o.get('shop') and ST>1: pass
        else:
            st.box(l-.12,-.13,Z-.10,r+.12,.12,Z,gs(),.004); st.box(l-.12,-.045,t,r+.12,.12,t+.17,gs(),.005)
            for q in(l-.10,r): st.box(q,-.03,Z,q+.10,.12,t,gs(),.003)
            fr=.055
            for bx in((l,Z,l+fr,t),(r-fr,Z,r,t),(l,Z,r,Z+fr),(l,t-fr,r,t),(X-.035,Z,X+.035,t),(l,Z+h*.62,r,Z+h*.62+.035)): wd_.box(bx[0],.13,bx[1],bx[2],.19,bx[3],(1,1,1))
            gls.poly([(l,.165,Z),(r,.165,Z),(r,.165,t),(l,.165,t)])
            if ST>1:
                for s in(-1,1):
                    N=8
                    for i in range(N):
                        k0,k1=i/N,(i+1)/N; e=X+s*w/2; d=-s*w*.15; y=lambda k:.20+.02*math.sin(k*19)
                        cur.poly([(e+d*k0,y(k0),Z),(e+d*k1,y(k1),Z),(e+d*k1*.8,y(k1),t),(e+d*k0*.8,y(k0),t)])
            dk.poly([(l,.55,Z),(r,.55,Z),(r,.55,t),(l,.55,t)])
            if o.get('shut',1): # louvred shutters
                for s in(-1,1):
                    sw=w/2; hx=X+s*w/2; mode='open'
                    if ST==1: mode='closed' if o.get('closed',rnd.random()<.6) else 'hang'
                    if mode=='open': m_=Matrix.Translation((hx+s*.10,-.055,Z))@Matrix.Rotation(s*rnd.uniform(.04,.22),4,'Z'); dx=s
                    elif mode=='closed': m_=Matrix.Translation((hx,-.03,Z))@Matrix.Rotation(s*rnd.uniform(.0,.12),4,'Z'); dx=-s
                    else: m_=Matrix.Translation((hx+s*.10,-.07,Z-.02))@Matrix.Rotation(s*.10,4,'Y')@Matrix.Rotation(s*.35,4,'Z'); dx=s
                    b_=lambda xa,za,xb,zb,y0=-.02,y1=.02,rot=0: sh_.box(min(dx*xa,dx*xb),y0,za,max(dx*xa,dx*xb),y1,zb,(1,1,1),m=m_)
                    b_(0,0,.055,h); b_(sw-.055,0,sw,h); b_(0,0,sw,.08); b_(0,h-.08,sw,h); b_(0,h*.48,sw,h*.48+.06)
                    z=.09
                    while z<h-.10:
                        if not(ST==1 and rnd.random()<.13):
                            mm=m_@Matrix.Translation((0,0,z))@Matrix.Rotation(.6,4,'X'); sh_.box(min(dx*.05,dx*(sw-.05)),-.022,0,max(dx*.05,dx*(sw-.05)),.022,.009,(1,1,1),m=mm)
                        z+=.045
            if o.get('box') and ST>1: # flower box on iron brackets
                wd_.box(l+.02,-.36,Z-.13,r-.02,-.14,Z+.06,(1,.8,.7)); 
                for s in(l+.12,r-.12): ir.box(s-.012,-.34,Z-.16,s+.012,-.05,Z-.135)
                nb=max(2,int(w/.24))
                for i in range(nb):
                    c=T@Vector((l+.1+(w-.2)*i/(nb-1),-.25,Z+.14)); leafblob(leaves,petals,c,(.17,.15,.14),70 if ST==2 else 130,3 if ST==2 else 24,o['box'],droop=.05 if ST==2 else .30,size=.042)
    # eaves: rafter tails, gutter, tiles
    ov=.62; k=roofrise; ln=math.sqrt(1+k*k)
    x=x0+.15
    while x<x1: 
        P=[Vector((x+dx,y,H+y*k+dz)) for dx in(0,.09) for y in(-ov+.08,.3) for dz in(-.16,-.04)]
        for f in((0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)): wd_.poly([P[i] for i in f],shade(.1))
        x+=.46
    for sgn,y0,y1 in((1,-ov,dp/2),): wd_.poly([(x0-.1,y0,H+y0*k-.035),(x1+.1,y0,H+y0*k-.035),(x1+.1,y1,H+y1*k-.035),(x0-.1,y1,H+y1*k-.035)])
    wd_.poly([(x0-.1,dp+ov,H-ov*k-.035),(x1+.1,dp+ov,H-ov*k-.035),(x1+.1,dp/2,H+dp/2*k-.035),(x0-.1,dp/2,H+dp/2*k-.035)])
    tw,tlh=.205,.36; nx=int((wd+.24)/tw); ny=int((dp/2+ov)*ln/ (tlh*.80))
    def tile(cx,y,rot,lift,convex,c):
        n=6; m_=Matrix.Translation((cx,y,H+y*k+lift))@Matrix.Rotation(math.atan(k),4,'X')@Matrix.Rotation(rot,4,'Z'); r0,r1=(.098,.080) if convex else (.080,.098); s=1 if convex else -1
        P=[[m_@Vector((r_*math.cos(t),yy,s*r_*math.sin(t)*.8+(.012 if not yy else .0))) for t in(math.pi*i/n for i in range(n+1))] for yy,r_ in((0,r0),(tlh,r1))]
        Q=[[m_@Vector(((r_-.014)*math.cos(t),yy,s*(r_-.014)*math.sin(t)*.8+(.012 if not yy else .0))) for t in(math.pi*i/n for i in range(n+1))] for yy,r_ in((0,r0),)]
        for i in range(n): tl.poly([P[0][i],P[0][i+1],P[1][i+1],P[1][i]],c); tl.poly([P[0][i],Q[0][i],Q[0][i+1],P[0][i+1]],tuple(q*.8 for q in c))
    for j in range(ny):
        y=-ov+j*tlh*.80/ln
        for i in range(nx+1):
            cx=x0-.12+tw*(i+.5); gone=ST==1 and rnd.random()<.05
            c=rnd.choice([(1,1,1),(1.25,1.1,1.0),(.75,.72,.72),(1.12,1.25,1.3),(.9,.85,.8)]); c=tuple(q*rnd.uniform(.85,1.12) for q in c)
            if ST==1 and rnd.random()<.3: c=(c[0]*.62,c[1]*1.0,c[2]*.9)
            tile(cx,y,0,.055,False,tuple(q*.7 for q in c))
            if gone: continue
            r_=rnd.gauss(0,.02 if ST>1 else .06); dy=rnd.uniform(-.015,.015) if ST>1 else (rnd.uniform(-.05,.03) if rnd.random()>.05 else -.16)
            if i<nx: tile(cx+tw/2,y+dy,r_,.075,True,c)
    # chimney
    cx=x0+wd*.72; cy=dp*.34; cz=H+cy*k; wc=B(); wc.box(cx-.30,cy-.25,cz-.3,cx+.30,cy+.25,cz+1.0); wc.obj('chim',plaster('plc_'+name,col,99),root); st.box(cx-.36,cy-.31,cz+1.,cx+.36,cy+.31,cz+1.08,gs())
    for dx in(-.24,0,.24): wc2=st.box(cx+dx-.05,cy-.2,cz+1.08,cx+dx+.05,cy+.2,cz+1.3,gs())
    for s in(-1,1): tl.poly([(cx,cy-.36,cz+1.52),(cx,cy+.36,cz+1.52),(cx+s*.42,cy+.36,cz+1.28),(cx+s*.42,cy-.36,cz+1.28)],(1,1,1))
    # gutter pipe
    gx=x1-.02; gp=[(gx,-.16,H-.35),(gx,-.10,.3)]; ir.box(gx-.045,-.16,.25,gx+.045,-.07,H-.25)
    if balcony:
        bx0,bx1,bz=balcony; by=-1.05; st.box(bx0,by,bz-.16,bx1,0,bz,(1,1,1),.004)
        for x in(bx0+.2,(bx0+bx1)/2,bx1-.2):
            for q in range(4): st.box(x-.09,by*(.9-.2*q),bz-.16-.11*(q+1),x+.09,0,bz-.16-.11*q,gs())
        rh=.98; bars=[]
        x=bx0+.05
        while x<=bx1-.04: bars.append((x,by+.05)); x+=.115
        y=by+.05
        while y<0: bars+= [(bx0+.05,y),(bx1-.05,y)]; y+=.115
        for (x,y) in bars:
            if ST==1 and rnd.random()<.12: continue
            ir.box(x-.008,y-.008,bz,x+.008,y+.008,bz+rh)
        for z in(bz+.09,bz+rh): ir.box(bx0+.03,by+.03,z,bx1-.03,by+.07,z+.025); ir.box(bx0+.03,by+.03,z,bx0+.07,0,z+.025); ir.box(bx1-.07,by+.03,z,bx1-.03,0,z+.025)
        if ST>1:
            wd_.box(bx0+.12,by-.16,bz+.62,bx1-.12,by+.03,bz+.80,(1,.8,.7)); nb=int((bx1-bx0)/.25)
            for i in range(nb+1):
                c=T@Vector((bx0+.2+(bx1-bx0-.4)*i/nb,by-.08,bz+.90)); cols=[RED,RED,PINK] if (i//3)%2 else [PUR,PUR,PINK]
                leafblob(leaves,petals,c,(.19,.17,.16),80 if ST==2 else 150,3 if ST==2 else 34,cols,droop=.08 if ST==2 else .48,size=.045)
    for b,mt,bv in((st,'stone',.018),(wd_,'wood',0),(sh_,'shutter',0),(ir,'iron',0),(gls,'glass',0),(cur,'curtain',0),(dr,'door',.006),(dk,'dark',0),(tl,'tile',0)):
        if b.f: b.obj(mt+'_'+name,M[mt],root,bevel=bv,smooth=mt in('tile','curtain'))
    return root,H
def win(x,z,w=.95,h=1.45,**k): return dict(x=x,z=z,w=w,h=h,**k)
T1=Matrix.Translation((-4.2,0,0)); T2=Matrix.Translation((2.6,0,0))@Matrix.Rotation(-.20,4,'Z')
f1=[3.25,3.0,2.7]; f2=[3.15,2.85]
h1=house(0,6.8,7.5,f1,(.80,.46,.15),[dict(x=1.55,z=.16,w=1.25,h=2.55,arch=1),win(4.55,1.05,1.1,1.45,box=[RED,RED,PINK]),dict(x=3.0,z=3.28,w=1.05,h=2.2),win(5.65,4.15,box=[PUR,PINK]),win(.9,4.15,closed=True),win(1.55,7.0,.9,1.2),win(4.6,7.0,.9,1.2,box=[RED,ORG])],T1,'h1',balcony=(1.9,4.35,3.28))
h2=house(0,6.4,7.0,f2,(.74,.235,.125),[dict(x=4.75,z=.16,w=1.2,h=2.5,arch=1),win(1.95,.95,1.75,1.55,shut=1 if ST==1 else 0,closed=True,box=None),win(1.2,4.0,box=[RED,PINK]),win(3.2,4.0),win(5.2,4.0,box=[PUR,PUR,WHT])],T2,'h2')
# more houses down the lane so the street closes in
T3=T2@Matrix.Translation((6.4,0,0))@Matrix.Rotation(-.42,4,'Z'); keep=ST
house(0,6,6.5,[3.2,2.9],(.80,.66,.42),[win(1.4,1.0),win(4.2,1.0),win(1.4,4.1,box=[PINK]),win(4.2,4.1)],T3,'h3')
T0=Matrix.Translation((-4.2,0,0))@Matrix.Rotation(.75,4,'Z')@Matrix.Translation((-6.0,0,0)); house(0,6.0,6.5,[3.1,2.8],(.78,.70,.55),[win(1.5,1.0),win(4.3,1.0,box=[RED]),win(1.5,4.0),win(4.3,4.0,box=[PUR])],T0,'h0')
TE=Matrix.Translation((18.5,-1.5,0))@Matrix.Rotation(-math.pi/2-.12,4,'Z'); house(0,6.2,6.5,[3.2,2.9],(.72,.36,.17),[win(1.5,1.0),dict(x=4.4,z=.16,w=1.2,h=2.5,arch=1),win(1.5,4.1,box=[RED]),win(4.4,4.1,box=[PUR,PINK])],TE,'h4')
TF=TE@Matrix.Translation((6.2,0,0)); house(0,6,6.5,[3.2,2.9,2.6],(.80,.60,.30),[win(1.5,1.0),win(4.3,1.0),win(1.5,4.1),win(4.3,4.1,box=[RED]),win(1.5,6.9),win(4.3,6.9)],TF,'h5')
bk=B(); bk.box(-16,-14,0,-5.2,-11.2,6.4); bk.box(-5.2,-14,0,-1.5,-11.5,3.9); bk.obj('behind',M['cloth'])  # the row behind you, for its shade
# ---------------- vine
def vine(T,x,z0,top,spread,n,seed):
    r=random.Random(seed); stem=B()
    dens=lambda q:max(.0,min(1.,.75+1.6*noise.noise(Vector((q.x*1.7,q.z*1.1,seed)))-.35*(q.z/top)))
    def grow(p,d,L,w,dep):
        for i in range(int(L/.09)):
            d=(d+Vector((r.gauss(0,.22),0,r.gauss(.05,.16)))).normalized(); q=p+d*.09; q.y=-.05; 
            if q.z>top or abs(q.x-x)>spread: d.x*=-.6; d.z*=.4; q=p+d*.05
            u=Vector((d.z,0,-d.x))*w; stem.poly([T@(p-u),T@(p+u),T@(q+u),T@(q-u)]); 
            for _ in range(int(n*dens(q)+r.random())): c=q+Vector((r.gauss(0,.13),-abs(r.gauss(.06,.05)),r.gauss(0,.13))); leaf(leaves if ST>1 else dryl,T@c,(T.to_3x3()@Vector((r.gauss(0,.4),-1,r.gauss(.35,.4)))).normalized(),r.uniform(.04,.075))
            p=q
            if dep and r.random()<.15: grow(p,Vector((r.choice((-1,1)),0,r.uniform(-.1,.8))).normalized(),L*.55,w*.7,dep-1)
    for k in range(3): grow(Vector((x+r.uniform(-.1,.1),-.05,z0)),Vector((r.uniform(-.3,.3),0,1)),top-z0,.018,2)
    stem.obj('stem',M['wood'])
vine(T1,6.55,.0,{1:4.2,2:4.6,3:6.6}[ST],{1:.45,2:.5,3:.95}[ST],{1:0,2:3,3:6}[ST],3)
if ST==3: vine(T2,6.1,0,4.9,.7,6,5)
# ---------------- shop front dressing on h2
if ST>1:
    wd2=B(); ir2=B(); ir2.box(-.02+3.55,-.75,2.98,3.58,-.02,3.01); wd2.box(3.545,-.70,2.45,3.585,-.15,2.92,(1,.75,.55)); 
    for q in(-.62,-.25): ir2.box(3.56,q,2.9,3.57,q+.01,3.0)
    r2=link(bpy.data.objects.new('sign',None)); r2.matrix_world=T2; wd2.obj('signb',M['wood'],r2,bevel=.01); ir2.obj('signi',M['iron'],r2)
    lf=B(); # a loaf on the sign
    for s in(-1,1):
        n=18; P=[(3.565+s*.025,-.425+.19*math.cos(6.283*i/n),2.68+.115*math.sin(6.283*i/n)) for i in range(n)]; lf.poly(P if s<0 else P[::-1])
    lf.obj('loaf',M['bread'],r2)
if ST==3:
    aw=[B(),B()]; N=12
    for i in range(N):
        x=.75+2.4*i/N; x_=.75+2.4*(i+1)/N; b=aw[i%2]; K=6
        for j in range(K):
            s0,s1=j/K,(j+1)/K; y=lambda s:-.04-1.15*s; z=lambda s:2.92-.55*s-.06*math.sin(s*3.14); b.poly([(x,y(s0),z(s0)),(x_,y(s0),z(s0)),(x_,y(s1),z(s1)),(x,y(s1),z(s1))])
        b.poly([(x,-1.19,2.37),(x_,-1.19,2.37),(x_,-1.20,2.19),((x+x_)/2,-1.20,2.13),(x,-1.20,2.19)])
    for b,m in zip(aw,('cloth','clothr')): o=b.obj('awn',M[m],r2)
    tb=B(); tb.box(.85,-.95,.78,2.95,-.25,.83,(1,.85,.7)); 
    for x in(.92,2.83):
        for y in(-.9,-.32): tb.box(x,y,0,x+.06,y+.06,.78,(1,.85,.7))
    tb.obj('table',M['wood'],r2,bevel=.008); br=B()
    def loaf(x,y,z,L,w,h,ang):
        n,m=10,8
        for i in range(n):
            for j in range(m):
                def P(i,j): 
                    u=math.pi*i/n; v=2*math.pi*j/m; q=math.sin(u)**.6; c=Vector((-math.cos(u)*L,q*w*math.cos(v),max(-.4,q*math.sin(v))*h)); return (x+c.x*math.cos(ang)-c.y*math.sin(ang),y+c.x*math.sin(ang)+c.y*math.cos(ang),z+c.z)
                br.poly([P(i,j),P(i+1,j),P(i+1,j+1),P(i,j+1)])
    for i in range(17): loaf(rnd.uniform(1.0,2.8),rnd.uniform(-.82,-.4),.87+.10*(i%2)*(i>8),rnd.choice((.15,.24,.12)),.065,.065,rnd.uniform(-.5,.9))
    br.obj('breads',M['bread'],r2,smooth=True)
# lanterns
for T,x in((T1,2.62),(T2,5.72)):
    r3=link(bpy.data.objects.new('lamp',None)); r3.matrix_world=T; i3=B(); g3=B(); z=2.35 if T is T2 else 2.45; i3.box(x-.012,-.34,z+.42,x+.012,0,z+.445); i3.box(x-.02,-.03,z+.1,x+.02,0,z+.5); i3.box(x-.10,-.44,z+.30,x+.10,-.24,z+.33); i3.box(x-.08,-.42,z,x+.08,-.26,z+.02); i3.box(x-.05,-.39,z+.33,x+.05,-.29,z+.40)
    for sx in(-1,1):
        for sy in(-1,1): i3.box(x+sx*.08-.008,-.34+sy*.08-.008,z,x+sx*.08+.008,-.34+sy*.08+.008,z+.3)
    g3.box(x-.03,-.37,z+.03,x+.03,-.31,z+.17); i3.obj('li',M['iron'],r3); g3.obj('lg',gl,r3)
# pots along the walls
PT=[(T1,.35,-.42,.24,.42,[RED],1.),(T1,2.95,-.40,.20,.34,[PINK,WHT],.95),(T1,3.5,-.42,.26,.44,[PUR],1.1),(T1,5.95,-.45,.28,.48,[RED,ORG],1.2),(T2,.42,-.42,.22,.38,[WHT,PINK],1.),(T2,3.7,-.45,.27,.46,[RED],1.15),(T2,5.95,-.45,.22,.36,[PUR,PINK],1.)]
for i,(T,x,y,r,h,c,b) in enumerate(PT):
    if ST==1 and i in(1,3,5): continue
    if ST==2 and i in(1,4): continue
    pot(x,y,r,h,c,None,b,T)
if ST==1: # weeds along the walls, a board nailed over the shop window, fallen tiles
    for T,w in((T1,6.8),(T2,6.4)):
        for i in range(60): 
            x=rnd.uniform(.3,w-.2); c=T@Vector((x,-rnd.uniform(.08,.35),0)); g=rnd.uniform(.08,.34)
            for k in range(8): d=Vector((rnd.gauss(0,.35),rnd.gauss(0,.35),1)); s=Vector((d.y,-d.x,0)).normalized()*.008 if abs(d.x)+abs(d.y)>0 else Vector((.01,0,0)); (leaves if rnd.random()<.55 else dryl).poly([c-s,c+s,c+d*g])
    bd=B(); 
    for z,an in((1.15,.12),(1.65,-.09),(2.1,.05)): bd.box(-1.15,-.02,-.09,1.15,.02,.09,shade(.15),m=Matrix.Translation((1.95,-.13,z))@Matrix.Rotation(an,4,'Y'))
    r4=link(bpy.data.objects.new('boards',None)); r4.matrix_world=T2; bd.obj('bds',M['wood'],r4)
leaves.obj('leaves',M['leaf']); 
if dryl.f: dryl.obj('dry',M['dry'])
if petals.f: petals.obj('petals',M['petal'])
# ---------------- paving: laid stones, each a little different
pv=B(); y=-9.5; row=0
while y<1.2:
    d=rnd.uniform(.17,.25); x=-12+rnd.uniform(0,.4); 
    while x<20:
        w=rnd.uniform(.17,.36); cx,cy=x+w/2,y+d/2+.12*math.sin(x*.5); m_=Matrix.Translation((cx,cy,-.05+rnd.uniform(-.008,.008)))@Euler((rnd.gauss(0,.012),rnd.gauss(0,.012),rnd.gauss(0,.03))).to_matrix().to_4x4(); g=.016 if ST>1 else .022
        if not(ST==1 and rnd.random()<.03): pv.box(-w/2+g,-d/2+g,-.05,w/2-g,d/2-g,.05,tuple(q*k for q,k in zip(shade(.24),rnd.choice([(1,1,1),(1.12,.98,.86),(.92,.97,1.04)]))),.018,m_)
        x+=w
    y+=d
pv.obj('paving',M['pave'],bevel=.028,seg=3)
gr=B(); gr.poly([(-60,-60,-.022),(60,-60,-.022),(60,60,-.022),(-60,60,-.022)]); gr.obj('grout',M['grout'])
if ST==1:
    w_=B()
    for i in range(900): 
        c=Vector((rnd.uniform(-8,9),rnd.uniform(-7,0),-.02)); g=rnd.uniform(.03,.10)
        for k in range(4): d=Vector((rnd.gauss(0,.5),rnd.gauss(0,.5),1)); w_.poly([c+Vector((.006,0,0)),c-Vector((.006,0,0)),c+d*g],(.9,1,.7))
    w_.obj('weeds',M['leaf'])
# ---------------- hills and cypresses behind
hl=B(); 
for band,(yy,hh,cc) in enumerate(((70,26,(.32,.46,.20)),(130,60,(.40,.50,.42)))):
    pts=[(yy*1.1*math.sin(x/57.3)+0,yy*1.1*math.cos(x/57.3),hh*(.55+.45*noise.noise(Vector((x*.018+band*9,3,0))))+hh*.25*noise.noise(Vector((x*.06,band,1)))) for x in range(-150,151,3)]
    for p,q in zip(pts,pts[1:]): hl.poly([(p[0]*.7,p[1]*.7,-2),(q[0]*.7,q[1]*.7,-2),q,p],cc)
hl.obj('hills',flat('hill',(.55,.62,.42),1,.2,.15,vcol=True),smooth=True); cy=B()
for x,y,h in((8.6,9.5,14.5),(10.2,11,16.5),(-9.5,13,11),(-7.5,16,13),(12.8,14,11),(4,17,12.5),(15.6,3.5,10.5),(17.2,5.5,12.5)):
    for i in range(2600):
        t=rnd.random()**.8; z=t*h; r=.85*math.sin(min(1,t*1.15+.12)*math.pi)**.6*(1-t*.55); g=rnd.uniform(0,6.283); p=Vector((x+r*math.cos(g),y+r*math.sin(g),z)); leaf(cy,p,Vector((math.cos(g),math.sin(g),.8)).normalized(),.20)
cy.obj('cypress',flat('cyp',(.035,.075,.025),.8,.3,3,vcol=True))
# ---------------- people
if PEOPLE:
    sys.argv=sys.argv[:sys.argv.index('--')+1]+['x']; sys.path.insert(0,R+'/work'); import shoot
    lk=PEOPLE
    for who,clip,fr,at,rz in(('rosa','Idle_Loop',.3,T2@Vector((2.75,-1.75,0)),-.75),('greta','Idle_FoldArms_Loop',.3,T2@Vector((1.35,-2.15,0)),.95)):
        with bpy.data.libraries.load(f'{R}/work/{who}_{lk}.blend') as (s,d): d.objects=s.objects
        got=[o for o in d.objects if o]; [C.objects.link(o) for o in got]; rig=next(o for o in got if o.type=='ARMATURE'); pose,r0,r1=shoot.retarget(rig,clip); pose(r0+(r1-r0)*fr); 
        for t in rig.animation_data_create().nla_tracks: pass
        rig.location=at; rig.rotation_euler=(0,0,rz)
# ---------------- light and camera
s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=SPP; s.cycles.use_denoising=True; s.cycles.max_bounces=6; s.cycles.use_adaptive_sampling=True; s.cycles.adaptive_threshold=.03
s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast' ; s.view_settings.exposure=.35 if ST>1 else .2
wd=bpy.data.worlds.new('w'); s.world=wd; wd.use_nodes=True; n=wd.node_tree.nodes; bg=n['Background']; g=n.new('ShaderNodeTexGradient'); tc=n.new('ShaderNodeTexCoord'); mp=n.new('ShaderNodeSeparateXYZ'); wd.node_tree.links.new(tc.outputs['Generated'],mp.inputs[0]); cr=n.new('ShaderNodeValToRGB'); wd.node_tree.links.new(mp.outputs[2],cr.inputs[0]); e=cr.color_ramp.elements; e[0].position=0; e[0].color=(.80,.74,.64,1); e[1].position=.55; e[1].color=(.17,.36,.72,1); q=e.new(.16); q.color=(.50,.64,.82,1); wd.node_tree.links.new(cr.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=.75
l=link(bpy.data.objects.new('sun',bpy.data.lights.new('sun','SUN'))); l.data.energy=5.2 if ST>1 else 4.2; l.data.angle=.012; l.data.color=(1,.83,.60); l.rotation_euler=(math.radians(54),0,math.radians(-48))
c=link(bpy.data.objects.new('cam',bpy.data.cameras.new('cam'))); s.camera=c
cams={'street':((-3.3,-6.3,1.7),(3.4,-.6,2.75),21),'shop':((1.5,-7.4,1.55),(4.75,-1.2,1.42),31),'wall':((-2.6,-4.6,2.1),(-.2,0,3.6),32)}
p,t,lens=cams[CAM]; c.location=p; c.data.lens=lens; c.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler()
s.render.resolution_x=W; s.render.resolution_y=Hh; s.render.filepath=f'{R}/work/out/{OUT}.png'; print('polys',sum(len(o.data.polygons) for o in bpy.data.objects if o.type=='MESH'))
bpy.ops.render.render(write_still=True)
