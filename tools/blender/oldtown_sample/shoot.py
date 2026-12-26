"""shoot.py WHO_LOOK CLIP FRAMES OUT [w h samples cam] : FRAMES 'n' stills f1,f2 or 'loop:N'. cam full|face|34"""
import bpy,sys,math,os
from mathutils import Matrix,Vector,Quaternion
sys.stdout.reconfigure(line_buffering=True)
R='E:/Godot/downloads/oldtown-pick'; a=sys.argv[sys.argv.index('--')+1:]
def retarget(rig,clip,relax=.55):
    """returns f(frame) posing `rig` from the clip: each bone's world turn since rest, limbs lined up first."""
    f=R+('/anim/ual2/Universal Animation Library 2 [Standard]/Unreal-Godot/UAL2_Standard.glb' if clip in U2 else '/anim/ual1/Animation Library[Standard]/Godot/AnimationLibrary_Godot_Standard.glb')
    old=set(bpy.data.objects); oa=set(bpy.data.actions); bpy.ops.import_scene.gltf(filepath=f); new=[o for o in bpy.data.objects if o not in old]
    src=next(o for o in new if o.type=='ARMATURE')
    for o in new:
        if o!=src: o.hide_render=True; o.hide_viewport=True
    src.hide_render=True
    act=next(x for x in bpy.data.actions if x not in oa and x.name.split('.')[0]==clip)
    for t in list(src.animation_data.nla_tracks): src.animation_data.nla_tracks.remove(t)
    src.animation_data.action=act
    if act.slots: src.animation_data.action_slot=act.slots[0]
    nm={}
    for b in rig.data.bones:
        n=b.name
        c=[n,n.lower()]
        if n=='head': c+=['Head','DEF-head']
        if n[-2:] in('_l','_r'):
            s=n[-1].upper(); k=n[:-2]
            c+=['DEF-'+{'clavicle':'shoulder','upperarm':'upper_arm','lowerarm':'forearm','hand':'hand','thigh':'thigh','calf':'shin','foot':'foot','ball':'toe'}.get(k,'?')+'.'+s]
            if '_0' in k: q,i=k.split('_'); c+=[f'DEF-{"" if q=="thumb" else "f_"}{q}.{i}.{s}']
        c+={'pelvis':['DEF-hips'],'spine_01':['DEF-spine.001'],'spine_02':['DEF-spine.002'],'spine_03':['DEF-spine.003'],'neck_01':['DEF-neck']}.get(n,[])
        h=[x for x in c if x in src.data.bones]
        if h: nm[n]=h[0]
    sw=src.matrix_world.to_3x3().normalized().to_4x4(); A={}
    for t,s in nm.items():
        tb,sb=rig.data.bones[t],src.data.bones[s]; al=Quaternion()
        limb=any(k in t for k in('arm','thigh','calf')) or any(k in t for k in('index','middle','ring','pinky','thumb'))
        if limb:
            # rest direction head->next joint, both rigs
            ch=lambda b:(b.children[0].head_local-b.head_local) if b.children else (b.tail_local-b.head_local)
            al=ch(tb).normalized().rotation_difference((sw@ch(sb)).normalized())
        elif t.startswith('hand'):
            ch=lambda b,m:(next(c for c in b.children if 'middle' in c.name).head_local-b.head_local)
            ix=lambda b:(next(c for c in b.children if 'index' in c.name).head_local-next(c for c in b.children if 'pinky' in c.name).head_local)
            def fr(b,m):
                y=(m@ch(b,0)).normalized(); x=(m@ix(b)); x=(x-y*x.dot(y)).normalized(); return Matrix((x,y,x.cross(y))).transposed()
            al=(fr(sb,sw.to_3x3())@fr(tb,Matrix.Identity(3)).transposed()).to_quaternion()
        A[t]=(sw.to_3x3()@sb.matrix_local.to_3x3().normalized()).inverted(), al.to_matrix()@tb.matrix_local.to_3x3()
    hs=src.data.bones[nm['pelvis']]; h0=src.matrix_world@hs.head_local; k=rig.data.bones['pelvis'].head_local.z/h0.z
    order=[b.name for b in rig.data.bones if b.name in nm]; r0,r1=act.frame_range
    def pose(fr):
        bpy.context.scene.frame_set(int(fr),subframe=fr-int(fr)); hd=rig['headscale'];hn=rig['handscale']
        W={}
        for b in rig.data.bones:
            t=b.name; pb=rig.pose.bones[t]; par=W.get(b.parent.name) if b.parent else None
            rest=(b.parent.matrix_local.inverted()@b.matrix_local) if b.parent else b.matrix_local
            base=(par@rest) if par else rest.copy()
            if t in nm:
                sp=(sw.to_3x3()@src.pose.bones[nm[t]].matrix.to_3x3().normalized())
                rot=(sp@A[t][0]@A[t][1]).normalized(); loc=base.to_translation()
                if t=='pelvis':
                    d=(src.matrix_world@src.pose.bones[nm[t]].matrix).to_translation()-h0; loc=b.matrix_local.to_translation()+d*k
                m=Matrix.Translation(loc)@rot.to_4x4()
            else: m=base
            W[t]=m; L=base.inverted()@m
            q_=L.to_quaternion()
            if relax and any(k in t for k in('index','middle','ring','pinky','thumb')): q_=q_.slerp(Quaternion(),relax)
            pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=q_; pb.location=L.to_translation() if t=='pelvis' else (0,0,0)
        rig.pose.bones['head'].scale=(hd,)*3
        for s in 'lr': rig.pose.bones['hand_'+s].scale=(hn,)*3
    return pose,r0,r1
U2='Chest_Open Consume Farm_Harvest Farm_PlantSeed Farm_Watering Idle_FoldArms_Loop Idle_Lantern_Loop Idle_No_Loop Idle_Rail_Loop Idle_TalkingPhone_Loop OverhandThrow Sword_Regular_A Sword_Regular_B TreeChopping_Loop Walk_Carry_Loop Yes'.split()
def studio(cam,h,w,hh,spp):
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=spp; s.cycles.use_denoising=True; s.cycles.max_bounces=5; s.render.use_persistent_data=True
    s.render.resolution_x=w; s.render.resolution_y=hh; s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'; s.view_settings.exposure=.25
    wd=bpy.data.worlds.new('w'); s.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.55,.66,.80,1); wd.node_tree.nodes['Background'].inputs[1].default_value=.55
    l=bpy.data.objects.new('sun',bpy.data.lights.new('sun','SUN')); l.data.energy=4.2; l.data.angle=.03; l.data.color=(1,.86,.68); l.rotation_euler=(math.radians(52),0,math.radians(-38)); s.collection.objects.link(l)
    bpy.ops.mesh.primitive_plane_add(size=40); g=bpy.context.object; m=bpy.data.materials.new('g'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(.42,.34,.25,1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=1; g.data.materials.append(m)
    bpy.ops.mesh.primitive_plane_add(size=40,location=(0,5,0),rotation=(math.pi/2,0,0)); bpy.context.object.data.materials.append(m)
    c=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); s.collection.objects.link(c); s.camera=c
    H=h
    if cam=='face': tgt=Vector((0,-.06,H*.915)); c.location=(.42,-1.25,H*.93); c.data.lens=70
    elif cam=='hand': tgt=Vector((.28,0,H*.5)); c.location=(1.0,-1.8,H*.55); c.data.lens=70
    elif cam=='work': tgt=Vector((0,-.25,H*.5)); c.location=(2.9,-3.0,H*.86); c.data.lens=66
    elif cam=='34': tgt=Vector((0,0,H*.52)); c.location=(2.3,-3.3,H*.8); c.data.lens=72
    else: tgt=Vector((0,0,H*.51)); c.location=(.9,-4.1,H*.68); c.data.lens=76
    c.rotation_euler=(tgt-c.location).to_track_quat('-Z','Y').to_euler(); return c
def lerp(a,b,t): return a+(b-a)*t
def ease(t): return t*t*(3-2*t)
def work(rig,who,h):
    """hammering or kneading: a standing pose with the hands led by targets; returns pose(u), u 0..1."""
    pose,r0,r1=retarget(rig,'Idle_Loop',relax=0.); k=h/1.7; C=bpy.context.scene.collection; B=rig.data.bones; E={}
    def F0(s):
        hb=B['hand_'+s]; x=(B['index_01_'+s].head_local-B['pinky_01_'+s].head_local).normalized(); y=(B['middle_01_'+s].head_local-hb.head_local); y=(y-x*y.dot(x)).normalized(); return Matrix((x,y,x.cross(y))).transposed(),hb.matrix_local.to_3x3()
    for s in 'lr':
        e=bpy.data.objects.new('ik_'+s,None); C.objects.link(e); E[s]=e; pb=rig.pose.bones
        c=pb['lowerarm_'+s].constraints.new('IK'); c.target=e; c.chain_count=2; c=pb['hand_'+s].constraints.new('COPY_ROTATION'); c.target=e
    def hand(s,loc,idx,fing):
        x=Vector(idx).normalized(); y=Vector(fing); y=(y-x*y.dot(x)).normalized(); f,rest=F0(s); E[s].matrix_world=Matrix.Translation(Vector(loc)*k)@(Matrix((x,y,x.cross(y))).transposed()@f.transposed()@rest).to_4x4()
    def lean(an,tw=0):
        for n in('spine_01','spine_02','spine_03'):
            pb=rig.pose.bones[n]; m=B[n].matrix_local.to_3x3(); ax=m.inverted()@Vector((1,0,0)); az=m.inverted()@Vector((0,0,1)); pb.rotation_quaternion=pb.rotation_quaternion@Quaternion(ax,an/3)@Quaternion(az,tw/3)
    def grip(s,am):
        for f in('index','middle','ring','pinky'):
            for i,q in(('01',1.),('02',1.15),('03',.8)):
                n=f'{f}_{i}_{s}'; b=B[n]; m=b.matrix_local.to_3x3(); y=(b.tail_local-b.head_local).normalized(); hx=(B['index_01_'+s].head_local-B['pinky_01_'+s].head_local).normalized(); ax=(m.inverted()@hx).normalized(); rig.pose.bones[n].rotation_quaternion=Quaternion(ax,am*q*(GS[s]))
        rig.pose.bones['thumb_01_'+s].rotation_quaternion=Quaternion()
    # which way the fingers curl: towards the palm (the thumb's side of the hand)
    GS={}
    for s in 'lr':
        hx=(B['index_01_'+s].head_local-B['pinky_01_'+s].head_local).normalized(); y=(B['middle_01_'+s].head_local-B['hand_'+s].head_local).normalized(); th=(B['thumb_03_'+s].tail_local-B['index_01_'+s].head_local); GS[s]=1. if hx.cross(y).dot(th)>0 else -1.
    def mk(n,col,rough=.6,metal=0): 
        m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs[0].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal; return m
    def box(n,c,sz,m,bev=.006,cyl=False):
        (bpy.ops.mesh.primitive_cylinder_add(radius=.5,depth=1,vertices=24) if cyl else bpy.ops.mesh.primitive_cube_add(size=1)); o=bpy.context.object; o.data.transform(Matrix.Translation(c)@Matrix.Diagonal((*sz,1))); o.data.materials.append(m); q=o.modifiers.new('b','BEVEL'); q.width=bev; q.segments=2; return o
    iron=mk('irn',(.05,.05,.055),.42,.85); wd=mk('wdd',(.20,.10,.045),.75); 
    if who=='greta':
        old=set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath='E:/Godot/downloads/art-packs/fantasy_props/Exports/FBX/Anvil_Log.fbx'); an=[o for o in bpy.data.objects if o not in old]; bpy.context.view_layer.update()
        P=[o.matrix_world@v.co for o in an if o.type=='MESH' for v in o.data.vertices]; zt=max(p.z for p in P); cx=(max(p.x for p in P)+min(p.x for p in P))/2; cy=(max(p.y for p in P)+min(p.y for p in P))/2; f=.80*k/zt; print('ANVIL',zt,f)
        M_=Matrix.Translation((-.04*k,-.70*k,0))@Matrix.Scale(f,4)@Matrix.Translation((-cx,-cy,0))
        for o in an:
            for sl in o.material_slots: print('SLOT',sl.material.name); sl.material=(mk('stump',(.20,.11,.055),.85) if 'wood' in sl.material.name.lower() else iron)
            if o.parent is None: o.matrix_world=M_@o.matrix_world
        hot=mk('hot',(.9,.25,.05)); hot.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value=(1,.22,.03,1); hot.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value=5; box('bar',Vector((.02,-.70,.815))*k,(.26,.035,.022),hot,.003)
        # hammer built along +x (the index side of the fist), held at the palm
        ham=[box('hh',(.13,0,0),(.40,.026,.034),wd),box('hd',(.31,0,0),(.055,.075,.17),iron,.008)]; T_=bpy.data.objects.new('hammer',None); C.objects.link(T_)
        for o in ham: o.parent=T_
        tg=[box('tg',(.13,0,0),(.36,.016,.02),iron,.003)]; T2=bpy.data.objects.new('tongs',None); C.objects.link(T2); tg[0].parent=T2
        def pose2(u):
            pose(r0+(r1-r0)*u*.0+3)
            # lift .0-.55, hang to .66, strike .66-.78, rest on the iron to 1
            q=ease(u/.55) if u<.55 else 1. if u<.64 else 1-((u-.64)/.12)**2 if u<.76 else .06*math.sin((u-.76)/.24*math.pi)
            an_=lerp(-.12,1.75,q); d=Vector((0,-math.cos(an_),math.sin(an_))); fi=Vector((.12,-math.sin(an_)*.9+0,-math.cos(an_))); loc=Vector((lerp(-.10,-.30,q),lerp(-.44,-.20,q)-.10*math.sin(q*math.pi),lerp(.93,1.38,q)))
            lean(lerp(.30,.05,q),lerp(.10,-.16,q)); hand('r',loc,d,fi); hand('l',(.26,-.42,.93),(-.45,-.85,-.10),(-.5,-.25,-.8)); grip('r',1.25); grip('l',1.2); bpy.context.view_layer.update()
            for T,s in((T_,'r'),(T2,'l')):
                x=Vector(d if s=='r' else(-.45,-.85,-.10)).normalized(); pb=rig.pose.bones; mid=(pb['middle_01_'+s].head+pb['index_01_'+s].head+pb['ring_01_'+s].head)/3; tp=(pb['middle_03_'+s].head); z_=(E[s].matrix_world.to_3x3().normalized()); y=Vector((1,0,0)).cross(x).normalized(); c_=mid.lerp(tp,.5); T.matrix_world=Matrix.Translation(c_)@Matrix((x,x.cross(y).normalized()*-1,y)).transposed().to_4x4()
        return pose2
    tz=.80; box('top',Vector((0,-.62,tz-.03))*k,(1.35*k,.62*k,.05),wd)
    for x in(-.6,.6):
        for y in(-.86,-.38): box('leg',Vector((x,y,tz/2-.03))*k,(.07,.07,(tz-.06)*k),wd)
    fl=mk('flour',(.85,.80,.70),1.); dg=mk('dough',(.80,.62,.40),.75); box('fl',Vector((0,-.62,tz-.003))*k,(.62,.42,.004),fl,.0005,True)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16,radius=1); do=bpy.context.object; do.data.materials.append(dg); [setattr(p,'use_smooth',True) for p in do.data.polygons]
    br=mk('crust',(.45,.20,.055),.7)
    for i,(x,y) in enumerate(((-.50,-.72),(-.48,-.52),(.50,-.70),(.47,-.50))):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,radius=1); o=bpy.context.object; o.scale=(.10*k,.085*k,.062*k); o.location=Vector((x,y,tz+.035))*k; o.data.materials.append(br); [setattr(p,'use_smooth',True) for p in o.data.polygons]
    def pose2(u):
        pose(r0+3); q=.5-.5*math.cos(u*2*math.pi); lean(lerp(.20,.46,q),0.05*math.sin(u*6.283)); y=lerp(-.44,-.60,q); z=tz+lerp(.115,.07,q)
        do.location=Vector((0,lerp(-.60,-.655,q),tz+.028))*k; do.scale=(lerp(.135,.15,q)*k,lerp(.10,.155,q)*k,lerp(.068,.05,q)*k)
        for s,x in(('l',.075),('r',-.075)): sx=1 if s=='l' else -1; hand(s,(x+sx*.01,y,z),(-sx,-.25,0.05),(-sx*.25,-1,lerp(-.25,-.10,q))); grip(s,.28)
        bpy.context.view_layer.update()
    return pose2
if __name__=='__main__':
    who,clip,frames,out=a[:4]; w,hh,spp=(int(x) for x in (a[4:7] or (520,760,24))); cam=a[7] if len(a)>7 else 'full'
    bpy.ops.wm.open_mainfile(filepath=f'{R}/work/{who}.blend'); rig=next(o for o in bpy.data.objects if o.type=='ARMATURE'); nm=who.split('_')[0]
    body=bpy.data.objects[nm]; h=max(v.co.z for v in body.data.vertices)
    if clip=='WORK': pose=work(rig,nm,h); r0,r1=0.,1.
    else: pose,r0,r1=retarget(rig,clip)
    print('RANGE',r0,r1); studio(cam,h,w,hh,spp); s=bpy.context.scene; s.render.image_settings.file_format='PNG'
    if frames.startswith('loop:'): n=int(frames[5:]); fs=[r0+(r1-r0)*i/n for i in range(n)]
    else: fs=[r0+(r1-r0)*float(x) for x in frames.split(',')]
    for i,f in enumerate(fs):
        pose(f); bpy.context.view_layer.update(); s.render.filepath=f'{R}/work/out/{out}_{i:02d}.png'; bpy.ops.render.render(write_still=True)
