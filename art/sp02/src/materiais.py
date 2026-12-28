"""Original seamless PBR surfaces for Blender and glTF. Sampling in metres.

Materials list (index -> name):
  0: Reboco          (PBR + normal + roughness + AO)
  1: Vidro laminado  (PBR + clearcoat)
  2: Asfalto         (PBR + normal + roughness + AO + procedural cracks)
  3: Calcada         (PBR + normal + roughness + AO + grout cavities)
  4: Caixilho        (PBR + normal + roughness + AO)
  5: Pastilha        (PBR + normal + roughness + AO + clearcoat)
  6: Cortina         (PBR + normal + roughness + AO + clearcoat)
  7: Metal pintado   (PBR metallic + clearcoat)
  8: Esmalte         (PBR glossy + clearcoat)
  9: Emissivo        (PBR emissive for Impostometro, signs, lamps, tunnels)
 10: Folhagem        (PBR + alpha map cutout + normal + roughness + AO)
 11: Grade           (PBR + alpha map cutout + normal + metallic)
"""
import bpy
import numpy as np
from pathlib import Path
from mesh import Mesh,material,MATERIALS
from math import tau,pi

ROOT=Path(__file__).resolve().parents[1]
MAT_DIR=ROOT/'materiais'
MAT_DIR.mkdir(parents=True,exist_ok=True)
N=512
Y,X=np.indices((N,N),dtype=np.float32)/N
rng=np.random.default_rng(2409)

def noise(n):
    u,v=X*n,Y*n
    i,j=u.astype(int),v.astype(int)
    a,b=u-i,v-j
    a,b=a*a*(3-2*a),b*b*(3-2*b)
    q=rng.normal(0,1,(n,n))
    return (q[i,j]*(1-a)+q[(i+1)%n,j]*a)*(1-b)+(q[i,(j+1)%n]*(1-a)+q[(i+1)%n,(j+1)%n]*a)*b

def image(key,channels,alpha=None):
    data=np.ones((N,N,4),dtype=np.float32)
    data[:,:,:3]=np.clip(channels,0,1)
    has_alpha=alpha is not None
    if has_alpha:
        data[:,:,3]=np.clip(alpha,0,1)
    im=bpy.data.images.new(key,width=N,height=N,alpha=has_alpha)
    im.colorspace_settings.name='sRGB' if key.endswith('cor') else 'Non-Color'
    im.pixels.foreach_set(data.ravel())
    im.update()
    im.filepath_raw=str(MAT_DIR/(key+'.png'))
    im.file_format='PNG'
    im.save()
    im.pack()
    im.filepath_raw='//materiais/'+key+'.png'
    return im

def _set_coat(bs,weight,rough=0.12):
    for name in ('Coat Weight','Clearcoat'):
        if name in bs.inputs:
            bs.inputs[name].default_value=weight
            break
    for name in ('Coat Roughness','Clearcoat Roughness'):
        if name in bs.inputs:
            bs.inputs[name].default_value=rough
            break

def surface(key,base,depth,rough,strength,ao=None,metal=None,coat=0.0,alpha=None):
    m=material(key,.8,0)
    nodes,links=m.node_tree.nodes,m.node_tree.links
    bs=nodes.get('Principled BSDF')
    vc=next(n for n in nodes if n.type=='VERTEX_COLOR')
    links.remove(bs.inputs['Base Color'].links[0])
    vc.location=(-800,450)
    def tex(suffix,channels,y,a=None):
        n=nodes.new('ShaderNodeTexImage')
        n.image=image(key+'_'+suffix,channels,alpha=a)
        n.location=(-880,y)
        return n
    if base.ndim==2: base=base[...,None]
    base_node=tex('cor',base,130,a=alpha)
    mix=nodes.new('ShaderNodeMixRGB')
    mix.blend_type='MULTIPLY'
    mix.inputs[0].default_value=1.0
    mix.location=(-360,300)
    links.new(vc.outputs[0],mix.inputs[1])
    links.new(base_node.outputs['Color'],mix.inputs[2])
    links.new(mix.outputs[0],bs.inputs['Base Color'])
    if alpha is not None:
        links.new(base_node.outputs['Alpha'],bs.inputs['Alpha'])
        m.use_backface_culling=False
        if hasattr(m,'blend_method'):
            m.blend_method='CLIP'
        if hasattr(m,'alpha_threshold'):
            m.alpha_threshold=0.45
    nx,ny=[(np.roll(depth,1,axis)-np.roll(depth,-1,axis))*strength for axis in (1,0)]
    normals=np.stack((nx,ny,np.ones_like(nx)),axis=-1)
    normals=.5+.5*normals/np.linalg.norm(normals,axis=2)[...,None]
    normal=nodes.new('ShaderNodeNormalMap')
    normal.location=(-390,-410)
    links.new(tex('normal',normals,-530).outputs['Color'],normal.inputs['Color'])
    links.new(normal.outputs[0],bs.inputs['Normal'])
    roughness=nodes.new('ShaderNodeSeparateColor')
    roughness.location=(-380,-60)
    ao_arr=np.clip(ao if ao is not None else (.82+.18*np.clip(depth+.5,0,1)),.35,1.0)
    met_arr=np.clip(metal if metal is not None else np.zeros_like(depth),0.0,1.0)
    orm=np.stack((ao_arr,np.clip(rough,.08,1),met_arr),axis=-1)
    orm_node=tex('orm',orm,-200)
    links.new(orm_node.outputs['Color'],roughness.inputs[0])
    links.new(roughness.outputs[1],bs.inputs['Roughness'])
    links.new(roughness.outputs[2],bs.inputs['Metallic'])
    # Wire glTF Occlusion node so AO exports cleanly to glTF/Godot ORM R-channel.
    gltf_ao=nodes.new('ShaderNodeGroup')
    ao_tree=bpy.data.node_groups.get('glTF Material Output')
    if ao_tree is None:
        ao_tree=bpy.data.node_groups.new('glTF Material Output','ShaderNodeTree')
        if hasattr(ao_tree,'interface'):
            ao_tree.interface.new_socket('Occlusion',in_out='INPUT',socket_type='NodeSocketFloat')
        else:
            ao_tree.inputs.new('NodeSocketFloat','Occlusion')
    gltf_ao.node_tree=ao_tree
    gltf_ao.location=(-140,-200)
    links.new(roughness.outputs[0],gltf_ao.inputs['Occlusion'])
    if coat>0:
        _set_coat(bs,coat,0.14)
    return m

def emissive_material(name='Emissivo',strength=2.8):
    m=material(name,.25,0)
    nodes,links=m.node_tree.nodes,m.node_tree.links
    bs=nodes.get('Principled BSDF')
    vc=next(n for n in nodes if n.type=='VERTEX_COLOR')
    if 'Emission Color' in bs.inputs:
        links.new(vc.outputs['Color'],bs.inputs['Emission Color'])
        bs.inputs['Emission Strength'].default_value=strength
    elif 'Emission' in bs.inputs:
        links.new(vc.outputs['Color'],bs.inputs['Emission'])
        bs.inputs['Emission Strength'].default_value=strength
    _set_coat(bs,0.5,0.1)
    return m

def generate_hdri(path=None,w=1024,h=512):
    """Write a Radiance RGBE (.hdr) sunny São Paulo sky with HDR sun disc for IBL."""
    out=Path(path) if path else MAT_DIR/'ceu_sp_hdri.hdr'
    yy,xx=np.mgrid[0:h,0:w].astype(np.float32)
    theta=(yy+0.5)/h*pi          # 0 at zenith, pi at nadir
    phi=(xx+0.5)/w*tau           # azimuth
    sin_t=np.sin(theta)
    dx=sin_t*np.cos(phi)
    dy=sin_t*np.sin(phi)
    dz=np.cos(theta)
    # Sun direction (golden late-morning São Paulo sun matching DirectionalLight3D).
    sx,sy,sz=-0.42,-0.55,0.72
    sn=np.sqrt(sx*sx+sy*sy+sz*sz)
    sx,sy,sz=sx/sn,sy/sn,sz/sn
    cos_sun=np.clip(dx*sx+dy*sy+dz*sz,-1.0,1.0)
    up=np.clip(dz,0.0,1.0)
    # Rayleigh sky gradient + warm horizon scattering.
    horizon=np.exp(-up*5.5)
    zenith=np.array([0.14,0.44,0.98],dtype=np.float32)
    hor_col=np.array([0.96,0.89,0.76],dtype=np.float32)
    sky=zenith[None,None,:]*(1.0-horizon[...,None])+hor_col[None,None,:]*horizon[...,None]
    # Procedural cumulus wisps in upper hemisphere.
    u_c=(xx/w*6.0)
    v_c=(yy/h*3.0)
    cl=0.5+0.25*np.sin(tau*(u_c+0.3*np.sin(tau*v_c)))+0.25*np.cos(tau*(u_c*2.1-v_c*1.7))
    cloud_mask=np.clip((cl-0.58)*3.2,0.0,1.0)*np.clip(up*3.5,0.0,1.0)*(1.0-up*0.65)
    sky=sky*(1.0-cloud_mask[...,None]*0.45)+np.array([1.25,1.20,1.12],dtype=np.float32)[None,None,:]*(cloud_mask[...,None]*0.65)
    # Mie solar aureole + intense HDR solar disc (> 18.0 luminance for IBL & bloom).
    mie=np.power(np.clip(cos_sun,0.0,1.0),14.0)*0.85+np.power(np.clip(cos_sun,0.0,1.0),120.0)*4.0
    disc=np.where(cos_sun>0.9991,22.0,0.0)
    sun_col=np.array([1.0,0.90,0.72],dtype=np.float32)
    sky=sky+sun_col[None,None,:]*(mie+disc)[...,None]
    # Warm urban ground bounce below horizon.
    ground_t=np.clip(-dz*4.0,0.0,1.0)
    ground=np.array([0.24,0.22,0.20],dtype=np.float32)*(1.0-0.35*ground_t[...,None])+hor_col[None,None,:]*0.32*(1.0-ground_t[...,None])
    rgb=np.where((dz>=0)[...,None],sky,ground)
    rgb=np.maximum(rgb,1e-5).astype(np.float32)
    # Encode Radiance RGBE (uncompressed scanlines).
    m=np.max(rgb,axis=2)
    mant,exp=np.frexp(m)
    scale=np.where(m>1e-32,mant*256.0/m,0.0)
    rgbe=np.zeros((h,w,4),dtype=np.uint8)
    rgbe[:,:,0]=np.clip(rgb[:,:,0]*scale,0,255).astype(np.uint8)
    rgbe[:,:,1]=np.clip(rgb[:,:,1]*scale,0,255).astype(np.uint8)
    rgbe[:,:,2]=np.clip(rgb[:,:,2]*scale,0,255).astype(np.uint8)
    rgbe[:,:,3]=np.where(m>1e-32,np.clip(exp+128,0,255),0).astype(np.uint8)
    header=f"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {h} +X {w}\n".encode('ascii')
    out.write_bytes(header+rgbe.tobytes())
    return out

grain=rng.normal(0,1,X.shape)
dust=noise(11)*.43+noise(25)*.27+noise(68)*.17+noise(157)*.13
cloud=noise(4)
joint=np.minimum(abs((X*4)%1-.5),abs((Y*4)%1-.5))
grout=np.exp(-(joint/.018)**2)

# 0: Reboco (plaster with procedural noise + AO)
MATERIALS[0]=surface('Reboco',.951+.018*cloud+.04*dust+.021*grain,dust+.3*grain,.8+.1*dust,.08,
    ao=.90+.08*dust)

# 1: Vidro laminado (glossy architectural glass with clearcoat)
MATERIALS[1].name='Vidro laminado'
bs_glass=MATERIALS[1].node_tree.nodes.get('Principled BSDF')
bs_glass.inputs['Roughness'].default_value=0.14
bs_glass.inputs['Metallic'].default_value=0.05
_set_coat(bs_glass,0.9,0.08)

# 2: Asfalto (aggregate + healed tar veins + AO in cracks)
vein=np.exp(-np.abs(np.sin(tau*(X*2+Y+.05*dust+.12*cloud)))*40)*np.clip(cloud+.42,0,1)
MATERIALS.append(surface('Asfalto',.804+.039*cloud+.076*dust+.065*grain-.31*vein,
    grain*.27+dust-vein*2,.83+.08*dust+.044*grain-.18*vein,.23,
    ao=.92-.35*vein+.05*dust))

# 3: Calcada (tiled São Paulo sidewalk with grout AO)
slab=.93+.05*dust+.021*grain-.29*grout+.028*np.sin(2*tau*Y)
MATERIALS.append(surface('Calcada',slab,dust*.23+grain*.08-grout,.82+.07*dust,.46,
    ao=.95-.42*grout))

# 4, 5, 6: Caixilho, Pastilha (clearcoat), Cortina (clearcoat)
for i in range(3):
    u,v=X*2%1,Y*2%1
    pane=(u>(.06,.15,.016)[i])&(u<(.94,.85,.984)[i])&(v>(.25,.23,.08)[i])&(v<(.91,.86,.99)[i])
    div=np.abs(u-.5)<.014
    refl=.22+.27*v+.019*cloud+.025*np.cos(tau*X*12)+.025*noise(12)
    blind=(X<.5)&(Y>.5)&(v>.62)
    refl=np.where(blind,.52+.075*np.sin(44*tau*Y),refl)
    glass=np.stack((refl*.76,refl*1.11,refl*1.31),axis=-1)
    frame=np.where(div|(np.abs(v-.72)<.015),.84,.0)
    wall=np.where(v<.07,.68,.96)+.03*dust+.015*grain
    rgb=np.where(pane[...,None],np.where(frame[...,None]>.1,frame[...,None],glass),wall[...,None])
    ao_fac=np.where(pane,.78+.18*v,np.where(v<.09,.68,.94))
    MATERIALS.append(surface(['Caixilho','Pastilha','Cortina'][i],rgb,
        np.where(pane,frame-.75,0)+.015*dust,np.where(pane,.18,.82)+.01*dust,.35,
        ao=ao_fac,coat=(0.0,0.65,0.85)[i]))

# 7: Metal pintado (metallic + clearcoat)
m_metal=material('Metal pintado',.32,.68)
_set_coat(m_metal.node_tree.nodes.get('Principled BSDF'),0.85,0.12)
MATERIALS.append(m_metal)

# 8: Esmalte (lacquered enamel + clearcoat)
m_esmalte=material('Esmalte',.28,0.0)
_set_coat(m_esmalte.node_tree.nodes.get('Principled BSDF'),0.9,0.1)
MATERIALS.append(m_esmalte)

# 9: Emissivo (neon signs, Impostometro, tunnel lights, traffic signals)
MATERIALS.append(emissive_material('Emissivo',3.2))

# 10: Folhagem (alpha-cutout leaf cluster texture + normal + roughness + AO)
leaf_d=np.zeros_like(X)
leaf_rng=np.random.default_rng(7712)
for _ in range(95):
    cx,cy=leaf_rng.uniform(0,1),leaf_rng.uniform(0,1)
    rx,ry=leaf_rng.uniform(0.05,0.11),leaf_rng.uniform(0.03,0.06)
    ang=leaf_rng.uniform(0,tau)
    dx=((X-cx+0.5)%1.0)-0.5
    dy=((Y-cy+0.5)%1.0)-0.5
    lx=dx*np.cos(ang)+dy*np.sin(ang)
    ly=-dx*np.sin(ang)+dy*np.cos(ang)
    d=1.0-((lx/rx)**2+(ly/ry)**2)
    leaf_d=np.maximum(leaf_d,np.clip(d,0,1))
leaf_alpha=(leaf_d>0.12).astype(np.float32)
leaf_col=np.stack((
    0.42+0.26*leaf_d+0.06*dust,
    0.66+0.28*leaf_d+0.06*dust,
    0.32+0.14*leaf_d+0.04*dust,
),axis=-1)
MATERIALS.append(surface('Folhagem',leaf_col,leaf_d*1.4+.15*dust,.62+.12*dust,.42,
    ao=.65+.35*leaf_d,alpha=leaf_alpha))

# 11: Grade (alpha-cutout architectural iron railing / grille)
gx=np.abs((X*8)%1.0-0.5)
gy=np.abs((Y*4)%1.0-0.5)
bar=(gx<0.09)|(gy<0.07)|(Y<0.08)|(Y>0.92)
grade_alpha=bar.astype(np.float32)
grade_col=np.full((N,N,3),0.72,dtype=np.float32)+0.06*dust[...,None]
MATERIALS.append(surface('Grade',grade_col,grade_alpha*.8,.38+.08*dust,.30,
    ao=.75+.25*grade_alpha,metal=np.full_like(X,0.75),coat=0.4,alpha=grade_alpha))

# Always ensure HDRI exists alongside materials.
generate_hdri()

original=Mesh.place
def place(self,*args,**kwargs):
    obj=original(self,*args,**kwargs)
    if obj is None:return
    mesh=obj.data
    count=len(mesh.loops)
    coords=np.empty(3*len(mesh.vertices),dtype=np.float32)
    mesh.vertices.foreach_get('co',coords)
    ids=np.empty(count,dtype=np.int32)
    mesh.loops.foreach_get('vertex_index',ids)
    xyz=coords.reshape(-1,3)[ids]
    normals=np.empty(3*len(mesh.polygons),dtype=np.float32)
    mesh.polygons.foreach_get('normal',normals)
    sizes=np.fromiter(map(len,self.faces),dtype=np.int32)
    axis=np.repeat(np.abs(normals.reshape(-1,3)).argmax(1),sizes)
    idx=np.repeat(np.asarray(self.mats,dtype=np.int32),sizes)
    uv=np.column_stack((np.where(axis==0,xyz[:,1],xyz[:,0]),np.where(axis==2,xyz[:,1],xyz[:,2])))
    meters=np.array([5,6,5,3.2,6,5,6,3,3,4,2.5,2.0],dtype=np.float32)
    uv/=meters[idx,None]
    mesh.uv_layers.new(name='UVMap',do_init=False).data.foreach_set('uv',uv.astype('f').ravel())
    mesh.update()
    return obj
Mesh.place=place
