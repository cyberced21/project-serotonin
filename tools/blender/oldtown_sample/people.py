"""people.py WHO LOOK : builds greta|rosa in look A|B|C, saves work/WHO_LOOK.blend"""
import bpy,bmesh,sys,os,math,random,glob
from mathutils import Vector,noise
sys.stdout.reconfigure(line_buffering=True)
WHO,LOOK=sys.argv[sys.argv.index('--')+1:][:2]
R='E:/Godot/downloads/oldtown-pick'; D=R+'/mh/data'
import addon_utils; addon_utils.enable("bl_ext.user_default.mpfb",default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService as H
from bl_ext.user_default.mpfb.services.targetservice import TargetService as T
for o in list(bpy.data.objects): bpy.data.objects.remove(o,do_unlink=True)
TG=R+'/addon/data/targets/'
P={'greta':dict(macro=dict(gender=.12,age=.6,muscle=.78,weight=.52,proportions=.62,height=.62,cupsize=.45,firmness=.6,race=dict(asian=0,caucasian=1,african=0)),
     t={'chin/chin-width-incr':.35,'chin/chin-bones-incr':.3,'cheek/*-cheek-bones-incr':.45,'nose/nose-hump-incr':.3,'mouth/mouth-angles-up':.8,'head/head-square':.25,'eyes/*-eye-height2-incr':.2},
     skin='middleage_caucasian_female',hair='hair/ponytail01',tint=(.23,.085,.035)),
   'rosa':dict(macro=dict(gender=.03,age=.63,muscle=.42,weight=.74,proportions=.5,height=.40,cupsize=.62,firmness=.5,race=dict(asian=0,caucasian=1,african=0)),
     t={'head/head-round':.5,'cheek/*-cheek-volume-incr':.6,'mouth/mouth-angles-up':1.,'mouth/mouth-dimples-in':.4,'nose/nose-point-up':.3,'nose/nose-scale-horiz-incr':.15,'chin/chin-height-decr':.25,'eyes/*-eye-height2-incr':.25},
     skin='middleage_caucasian_female',hair='hair/rehmanpolanski_hair_bun_brown',tint=(.12,.055,.03))}[WHO]
S={'A':dict(head=1.0,hand=1.0,blur=0,fold=1.0,t={}),
   'B':dict(head=1.10,hand=1.06,blur=5,fold=1.0,t={'eyes/*-eye-scale-incr':.55,'nose/nose-scale-vert-decr':.2,'mouth/mouth-scale-horiz-incr':.2,'cheek/*-cheek-volume-incr':.25}),
   'C':dict(head=1.30,hand=1.2,blur=18,fold=.35,t={'eyes/*-eye-scale-incr':1.0,'eyes/*-eye-height2-incr':.5,'nose/nose-scale-vert-decr':.5,'nose/nose-volume-decr':.3,'mouth/mouth-scale-horiz-incr':.45,'cheek/*-cheek-volume-incr':.5,'chin/chin-height-decr':.3,'legs/*lowerleg-scale-vert-decr':.0})}[LOOK]
body=H.create_human(macro_detail_dict=P['macro'],feet_on_ground=True); body.name=WHO
tt=dict(P['t'])
for k,v in S['t'].items(): tt[k]=min(1.0,tt.get(k,0)+v)
for k,v in tt.items():
    d,n=k.split('/'); fs=glob.glob(TG+d+'/'+n+'.target.gz')
    if v and not fs: print('NO TARGET',k)
    for f in fs:
        if v: T.load_target(body,f,weight=v)
T.bake_targets(body)
rig=H.add_builtin_rig(body,"game_engine"); rig.name='rig_'+WHO
def asset(path,kind):
    f=glob.glob(f'{D}/{path}/*.mhclo')[0]
    return H.add_mhclo_asset(f,body,asset_type=kind,subdiv_levels=0,material_type='MAKESKIN')
eyes=asset('eyes/high-poly','Eyes'); brow=asset('eyebrows/eyebrow00'+('9' if WHO=='greta' else '1'),'Eyebrows'); lash=asset('eyelashes/eyelashes02','Eyelashes'); hair=asset(P['hair'],'Hair')
teeth=asset('teeth/teeth_base','Teeth') if os.path.isdir(D+'/teeth/teeth_base') else None
shoes=asset('clothes/'+('culturalibre_male_boots' if WHO=='greta' else 'toigo_mj_cloth_shoes'),'Clothes')
# ---------- materials
def mat(name,col,rough=.8,weave=0,var=.12,bump=.25,scale=9,sheen=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; l=m.node_tree.links; b=n['Principled BSDF']
    b.inputs['Roughness'].default_value=rough
    if sheen: b.inputs['Sheen Weight'].default_value=sheen
    c=n.new('ShaderNodeTexCoord'); a=n.new('ShaderNodeTexNoise'); a.inputs['Scale'].default_value=scale; a.inputs['Detail'].default_value=6
    l.new(c.outputs['Object'],a.inputs['Vector'])
    r=n.new('ShaderNodeValToRGB'); e=r.color_ramp.elements; e[0].position=.3; e[1].position=.72
    e[0].color=(*[x*(1-var*2) for x in col],1); e[1].color=(*[min(1,x*(1+var)) for x in col],1)
    l.new(a.outputs['Fac'],r.inputs['Fac']); l.new(r.outputs['Color'],b.inputs['Base Color'])
    if weave:
        w=n.new('ShaderNodeTexNoise'); w.inputs['Scale'].default_value=weave; w.inputs['Detail'].default_value=2
        l.new(c.outputs['Object'],w.inputs['Vector']); bp=n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=bump; bp.inputs['Distance'].default_value=.002
        l.new(w.outputs['Fac'],bp.inputs['Height'])
        mp=n.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1,1,.45); l.new(c.outputs['Object'],mp.inputs[0]); cr=n.new('ShaderNodeTexNoise'); cr.inputs['Scale'].default_value=22; cr.inputs['Distortion'].default_value=1.2; l.new(mp.outputs[0],cr.inputs['Vector'])
        b2=n.new('ShaderNodeBump'); b2.inputs['Strength'].default_value=(.5 if weave>200 else .12)*S['fold']; b2.inputs['Distance'].default_value=.012; l.new(cr.outputs['Fac'],b2.inputs['Height']); l.new(bp.outputs['Normal'],b2.inputs['Normal']); l.new(b2.outputs['Normal'],b.inputs['Normal'])
    return m
def image_mat(name,path,rough,blur=0,mult=(1,1,1),alpha=False,cut=.35):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; l=m.node_tree.links; b=n['Principled BSDF']; b.inputs['Roughness'].default_value=rough
    t=n.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(path); x=n.new('ShaderNodeMix'); x.data_type='RGBA'; x.blend_type='MULTIPLY'; x.inputs[0].default_value=1
    x.inputs[7].default_value=(*mult,1); l.new(t.outputs['Color'],x.inputs[6]); l.new(x.outputs[2],b.inputs['Base Color'])
    if alpha: l.new(t.outputs['Alpha'],b.inputs['Alpha'])
    return m
# skin: the diffuse texture, blurred for the softer looks (made by skins.py)
skin=image_mat('skin',f'{R}/work/skin_{WHO}_{LOOK}.jpg',.52); sb=skin.node_tree.nodes['Principled BSDF']; sb.inputs['Subsurface Weight'].default_value=.12; sb.inputs['Subsurface Radius'].default_value=(.012,.005,.003); sb.inputs['Subsurface Scale'].default_value=1
body.data.materials.clear(); body.data.materials.append(skin)
def tint_hair(o,col,name):
    tex=None
    for s in o.material_slots:
        if s.material and s.material.use_nodes:
            for nd in s.material.node_tree.nodes:
                if nd.type=='TEX_IMAGE' and nd.image and not tex and 'norm' not in nd.image.name.lower(): tex=nd.image
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; l=m.node_tree.links; b=n['Principled BSDF']; b.inputs['Roughness'].default_value=.5
    if tex:
        t=n.new('ShaderNodeTexImage'); t.image=tex; bw=n.new('ShaderNodeRGBToBW'); l.new(t.outputs['Color'],bw.inputs[0]); r=n.new('ShaderNodeValToRGB'); e=r.color_ramp.elements
        px=tex.pixels[:]; k=4; lum=sorted((px[i]*.3+px[i+1]*.59+px[i+2]*.11) for i in range(0,len(px),4*997) if px[i+3]>.6) or [0,.5]
        lo,hi=lum[len(lum)//20],lum[-len(lum)//20-1]; e[0].position=max(0,lo); e[1].position=min(1,max(hi,lo+.05))
        e[0].color=(*[c*.35 for c in col],1); e[1].color=(*[min(1,c*2.1) for c in col],1)
        l.new(bw.outputs[0],r.inputs[0]); l.new(r.outputs[0],b.inputs['Base Color']); l.new(t.outputs['Alpha'],b.inputs['Alpha'])
    else: b.inputs['Base Color'].default_value=(*col,1)
    o.data.materials.clear(); o.data.materials.append(m)

if WHO=='greta':
    bm=bmesh.new(); bm.from_mesh(hair.data); zc=rig.data.bones['spine_03'].head_local.z+.10; bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<zc],context='VERTS'); bm.to_mesh(hair.data); bm.free()
tint_hair(hair,P['tint'],'hair'); tint_hair(brow,[c*.7 for c in P['tint']],'brow')
shoes.data.materials.clear(); shoes.data.materials.append(mat('boots',(.10,.05,.028),.55,60,.25,.3))
# ---------- clothes cut from the body's own helper shapes
gi={g.name:g.index for g in body.vertex_groups}
rb={b.name:b for b in rig.data.bones}
Z=lambda n: rb[n].head_local.z
waist=Z('spine_02')+.015; hip=Z('pelvis'); chest=Z('spine_03'); neck=Z('neck_01'); knee=Z('calf_l'); ank=Z('foot_l')
def dom(v,names): return sum(g.weight for g in v.groups if body.vertex_groups[g.group].name in names)
def cut(bm,f):
    """trims the mesh along f(co)=0, keeping f>0, with a clean edge."""
    val={v:f(v.co) for v in bm.verts}
    for v in val:
        if abs(val[v])<1e-5: val[v]=1e-5
    new=[]
    for e in list(bm.edges):
        p,q=e.verts; x,y=val[p],val[q]
        if x*y<0:
            _,n=bmesh.utils.edge_split(e,p,x/(x-y)); val[n]=0.; new.append(n)
    ns=set(new)
    for fc in list(bm.faces):
        on=[v for v in fc.verts if v in ns]
        if len(on)==2 and not any(set(e.verts)==set(on) for e in fc.edges):
            try: bmesh.utils.face_split(fc,on[0],on[1])
            except ValueError: pass
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if val.get(v,0)<0],context='VERTS')
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
def piece(name,src,cuts,m,off,sub=2,thick=.004,shape=None,fold=.006,fscale=(7,7,3),smooth=0,weights=None,rough=None):
    """the faces of helper group `src`, trimmed by each field in `cuts` (kept where >0), same bone weights."""
    me=body.data.copy(); o=bpy.data.objects.new(f'{WHO}_{name}',me); bpy.context.collection.objects.link(o)
    for g in body.vertex_groups: o.vertex_groups.new(name=g.name)
    if me.shape_keys: o.shape_key_clear()
    gidx=gi[src]; ok={v.index for v in me.vertices if any(g.group==gidx and g.weight>.5 for g in v.groups) and (not rough or rough(v.co))}
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index not in ok],context='VERTS')
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
    for _ in range(smooth): bmesh.ops.smooth_vert(bm,verts=bm.verts,factor=.5,use_axis_x=True,use_axis_y=True,use_axis_z=False)
    if sub: bmesh.ops.subdivide_edges(bm,edges=bm.edges,cuts=sub,use_grid_fill=True,smooth=.35)
    if cuts: bmesh.ops.triangulate(bm,faces=bm.faces)
    for f in cuts: cut(bm,f)
    bm.normal_update(); seed=Vector((sum(map(ord,name))%97,3,7)); mv=[]
    for v in bm.verts:
        c=v.co; k=off(c) if callable(off) else off
        f=noise.noise(Vector((c.x*fscale[0],c.y*fscale[1],c.z*fscale[2]))+seed)+.5*noise.noise(Vector((c.x*fscale[0]*2.3,c.y*fscale[1]*2.3,c.z*fscale[2]*2.3))+seed)
        mv.append(v.normal*(k+f*fold*S['fold']))
    for v,d in zip(bm.verts,mv): v.co+=d
    if shape:
        for v in bm.verts: shape(v.co)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(me); bm.free(); me.materials.clear(); me.materials.append(m)
    for p in me.polygons: p.use_smooth=True; p.material_index=0
    if weights:
        for g in o.vertex_groups: g.remove(range(len(me.vertices)))
        for v in me.vertices:
            for n,w in weights(v.co).items():
                if w>.001: o.vertex_groups[n].add([v.index],w,'REPLACE')
    a=o.modifiers.new('arm','ARMATURE'); a.object=rig
    if thick: q=o.modifiers.new('solid','SOLIDIFY'); q.thickness=thick; q.offset=1
    o.parent=rig; print(name,len(me.vertices)); return o
ARM=lambda s:{f'upperarm_{s}',f'lowerarm_{s}',f'hand_{s}',f'clavicle_{s}'}
def along(c):  # 0 at shoulder .. 1 at wrist, on whichever arm
    s='l' if c.x>0 else 'r'; a,b,d=(rb[f'{x}_{s}'].head_local for x in('upperarm','lowerarm','hand')); u=(b-a).length; w=(d-b).length
    t2=(c-b).dot((d-b).normalized()); 
    return (u+t2)/(u+w) if t2>0 else max(0,(c-a).dot((b-a).normalized())/(u+w))
sh=abs(rb['upperarm_l'].head_local.x)
def isarm(c): return abs(c.x)>sh*.98 and (c.z>chest-.02 or abs(c.x)>sh+.13) and c.z>hip*.9
def theta(c): return math.atan2(c.x,-(c.y-.02))  # 0 = front
if WHO=='greta':
    linen=mat('linen',(.52,.47,.37),.9,700,.08,.3); wool=mat('wool',(.105,.088,.075),.95,500,.15,.4); leather=mat('leather',(.17,.085,.042),.55,90,.3,.35,14); scarf=mat('scarf',(.36,.07,.05),.9,600,.1,.3)
else:
    linen=mat('linen',(.74,.68,.57),.9,700,.05,.3); wool=mat('skirt',(.30,.085,.065),.92,500,.1,.3); leather=mat('apron',(.80,.76,.68),.9,650,.05,.25); scarf=mat('scarf',(.70,.42,.12),.9,600,.08,.3)
cuff=.60 if WHO=='greta' else .66
def torso(c): return not isarm(c)
def shirt_off(c):
    if isarm(c):
        a=along(c); return .009+.016*math.sin(min(1,max(0,(a-.12)/(cuff-.12)))*math.pi)**.8
    return .009+.010*max(0,min(1,(chest+.05-c.z)/.12))
nl=neck-(.03 if WHO=='greta' else .045)
def neckline(c):  # a round scoop in front, close at the back
    if isarm(c): return 1.
    r=math.hypot(c.x/1.0,max(0,c.z-(neck-.115))*0+(c.y+.02)*.85); lim=.066 if WHO=='greta' else .082
    top=neck+.012 if c.y>0 else neck-.02-.055*max(0,1-abs(c.x)/.085)*(1.25 if WHO=='rosa' else .7)
    return top-c.z if abs(c.x)<.13 else 1.
sleeve=lambda c:(cuff-along(c)) if isarm(c) else 1.
WR=mat('sash' ,(.62,.57,.48),.9,650,.05,.25)
piece('shirt','helper-tights',[neckline,sleeve,lambda c:c.z-(waist-.015) if torso(c) else 1.],linen,shirt_off,fold=.013,fscale=(12,12,7),sub=3)
piece('cuffs','helper-tights',[lambda c:cuff+.012-along(c),lambda c:along(c)-(cuff-.075)],linen,.017,thick=.006,fold=.004,rough=isarm)
def skirtw(c):  # hangs from the hips; each side follows its own leg, only part of the way
    k=max(0,min(1,(hip+.04-c.z)/(hip-ank))); g=WHO=='greta'; side=.5+.5*max(-1,min(1,c.x/(.09 if g else .13))); lw=(.96 if g else .78)*min(1,k*(3.5 if g else 2.2)); cf=(.0 if g else .30)*max(0,(k-.5)*2)
    return {'pelvis':1-lw,'thigh_l':side*lw*(1-cf),'thigh_r':(1-side)*lw*(1-cf),'calf_l':side*lw*cf,'calf_r':(1-side)*lw*cf}
stop=max(v.co.z for v in body.data.vertices if any(g.group==gi['helper-skirt'] and g.weight>.5 for g in v.groups)); print('skirt top',stop,'waist',waist,'hip',hip)
if WHO=='greta':
    piece('trousers','helper-tights',[lambda c:c.z-(ank+.13),lambda c:waist+.02-c.z],wool,lambda c:.010+.012*max(0,min(1,(hip-.1-c.z)/.2)),fold=.012,fscale=(10,10,8),sub=3,rough=torso)
    w=.16
    front=lambda c:min(w+.02-abs(c.x),.0-c.y)
    piece('apron_skirt','helper-skirt',[front,lambda c:c.z-(knee+.03)],leather,lambda c:.030+.035*max(0,min(1,(stop-c.z)/.15)),fold=.006,thick=.005,smooth=3,sub=3,weights=skirtw)
    piece('apron_yoke','helper-tights',[front,lambda c:c.z-(stop-.05),lambda c:waist+.02-c.z],leather,.036,fold=.002,thick=.005,smooth=2,sub=3,rough=torso)
    piece('apron_bib','helper-tights',[lambda c:.118+.25*max(0,(waist+.12-c.z))*.5-abs(c.x) if c.y<.02 else -1.,lambda c:c.z-(waist-.02),lambda c:neck-.095-c.z],leather,.028,fold=.003,thick=.005,smooth=3,sub=3,rough=torso)
    for sx in(-1,1): piece('strap'+str(sx),'helper-tights',[lambda c,sx=sx:.013-abs(c.x-sx*.088),lambda c:c.z-(neck-.115 if c.y<.0 else waist)],leather,.028,fold=0,thick=.004,sub=5,rough=lambda c,sx=sx:torso(c) and abs(c.x-sx*.088)<.07)
    piece('belt','helper-tights',[lambda c:c.z-(waist-.022),lambda c:waist+.022-c.z],mat('belt',(.07,.035,.02),.5,60),.042,thick=.006,fold=0,smooth=2,sub=3,rough=torso)
    piece('neckerchief','body',[lambda c:c.z-(neck-.030-.015*max(0,-c.y*12)),lambda c:neck+.028-c.z],scarf,.027,fold=.006,fscale=(25,25,30),thick=.004,sub=3,rough=lambda c:abs(c.x)<.12 and torso(c))
else:
    def pleat(c):
        k=max(0,min(1,(stop-c.z)/(stop-ank))); t=theta(c); r=1+k*(.20+.035*math.sin(t*17+.8*math.sin(t*3))+.02*math.sin(t*29+1)); c.x*=r; c.y=.02+(c.y-.02)*r
        if c.z<knee: c.z-=.03*(knee-c.z)/(knee-ank)
    piece('skirt','helper-skirt',[],wool,.012,shape=pleat,fold=.005,smooth=2,sub=3,weights=skirtw)
    piece('yoke','helper-tights',[lambda c:c.z-(stop-.04),lambda c:waist+.03-c.z],wool,.022,fold=.003,smooth=2,sub=3,rough=torso)
    aw=lambda c:(.125+.12*max(0,(waist-c.z)))-abs(c.x) if c.y<.05 else -1.
    piece('apron','helper-skirt',[aw,lambda c:c.z-(knee-.13)],leather,.026,shape=pleat,fold=.004,smooth=2,sub=4,weights=skirtw)
    piece('apron_yoke','helper-tights',[aw,lambda c:c.z-(stop-.04),lambda c:waist+.03-c.z],leather,.032,fold=.002,smooth=3,sub=3,rough=torso)
    piece('sash','helper-tights',[lambda c:c.z-(waist-.01),lambda c:waist+.032-c.z],WR,.040,thick=.006,fold=.003,smooth=2,sub=3,rough=torso)
    piece('stockings','helper-tights',[lambda c:knee-c.z,lambda c:c.z-(ank+.045)],mat('stock',(.55,.5,.42),.9),.003,fold=0,thick=0,sub=1,rough=torso)
    vest=lambda c:(neck-.10-c.z if c.y>0 else (neck-.055-.5*max(0,.115-abs(c.x)))-c.z)
    piece('bodice','helper-tights',[lambda c:c.z-(waist+.0),vest,lambda c:sh*.86-abs(c.x),lambda c:neck-.012-c.z,lambda c:abs(c.x)-.014-.06*max(0,c.z-waist-.05) if c.y<0 else 1.],mat('bodice',(.10,.13,.085),.9,500,.1,.3),.024,fold=.004,thick=.005,smooth=1,sub=3,rough=torso)
hz=[v.co for v in body.data.vertices if any(g.group==gi['body'] for g in v.groups)]; top=max(c.z for c in hz); headz=Z('head')
if WHO=='rosa':  # a kerchief tied over the crown, the bun out behind
    hy=min(c.y for c in hz if c.z>headz+.08); ey=(hy+max(c.y for c in hz if c.z>headz+.08))/2
    piece('kerchief','body',[lambda c:(c.y-(hy+.052))-.55*(top-c.z)+.0,lambda c:c.z-(top-.15),lambda c:ey+.075-c.y],scarf,.015,fold=.004,thick=.004,smooth=2,sub=3,rough=lambda c:c.z>headz)
# the body itself: only what shows (head, neck, forearms, hands)
bm=bmesh.new(); bm.from_mesh(body.data); dl=bm.verts.layers.deform.active; bi=gi['body']
kill=[]
for v in bm.verts:
    c=v.co
    show=(bi in v[dl]) and (c.z>nl-.10 or (isarm(c) and along(c)>cuff-.12)) and not(isarm(c) and along(c)<cuff-.12) and not(torso(c) and abs(c.x)>.17 and c.z<neck)
    if not show: kill.append(v)
bmesh.ops.delete(bm,geom=kill,context='VERTS'); bm.to_mesh(body.data); bm.free()
for m in list(body.modifiers):
    if m.type=='MASK': body.modifiers.remove(m)
for o in (body,):
    s=o.modifiers.new('sub','SUBSURF'); s.levels=s.render_levels=1
for p in body.data.polygons: p.use_smooth=True
pb=rig.pose.bones
pb['head'].scale=(S['head'],)*3
for s in 'lr': pb['hand_'+s].scale=(S['hand'],)*3
rig['headscale']=S['head']; rig['handscale']=S['hand']
print('TRIS',sum(len(p.vertices)-2 for o in bpy.data.objects if o.type=='MESH' for p in o.data.polygons))
bpy.ops.wm.save_as_mainfile(filepath=f'{R}/work/{WHO}_{LOOK}.blend',compress=False)
