"""Original seamless PBR surfaces for Blender and glTF. Sampling in metres."""
import bpy
import numpy as np
from pathlib import Path
from mesh import Mesh,material,MATERIALS
from math import tau
ROOT=Path(__file__).resolve().parents[1]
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

def image(key,channels):
    data=np.ones((N,N,4),dtype=np.float32)
    data[:,:,:3]=np.clip(channels,0,1)
    im=bpy.data.images.new(key,width=N,height=N,alpha=False)
    im.colorspace_settings.name='sRGB' if key.endswith('cor') else 'Non-Color'
    im.pixels.foreach_set(data.ravel())
    im.update()
    im.filepath_raw=str(ROOT/'materiais'/(key+'.png'))
    im.file_format='PNG'
    im.save()
    im.pack()
    im.filepath_raw='//materiais/'+key+'.png'
    return im

def surface(key,base,depth,rough,strength):
    m=material(key,.8,0)
    nodes,links=m.node_tree.nodes,m.node_tree.links
    bs=nodes.get('Principled BSDF')
    vc=next(n for n in nodes if n.type=='VERTEX_COLOR')
    links.remove(bs.inputs['Base Color'].links[0])
    vc.location=(-800,450)
    def tex(suffix,channels,y):
        n=nodes.new('ShaderNodeTexImage')
        n.image=image(key+'_'+suffix,channels)
        n.location=(-880,y)
        return n.outputs['Color']
    if base.ndim==2: base=base[...,None]
    base_tex=tex('cor',base,130)
    mix=nodes.new('ShaderNodeMixRGB')
    mix.blend_type='MULTIPLY'
    mix.inputs[0].default_value=1.0
    mix.location=(-360,300)
    links.new(vc.outputs[0],mix.inputs[1])
    links.new(base_tex,mix.inputs[2])
    links.new(mix.outputs[0],bs.inputs['Base Color'])
    nx,ny=[(np.roll(depth,1,axis)-np.roll(depth,-1,axis))*strength for axis in (1,0)]
    normals=np.stack((nx,ny,np.ones_like(nx)),axis=-1)
    normals=.5+.5*normals/np.linalg.norm(normals,axis=2)[...,None]
    normal=nodes.new('ShaderNodeNormalMap')
    normal.location=(-390,-410)
    links.new(tex('normal',normals,-530),normal.inputs['Color'])
    links.new(normal.outputs[0],bs.inputs['Normal'])
    roughness=nodes.new('ShaderNodeSeparateColor')
    roughness.location=(-380,-60)
    orm=np.stack((np.ones_like(depth),np.clip(rough,.08,1),np.zeros_like(depth)),axis=-1)
    links.new(tex('orm',orm,-200),roughness.inputs[0])
    links.new(roughness.outputs[1],bs.inputs['Roughness'])
    links.new(roughness.outputs[2],bs.inputs['Metallic'])
    return m

grain=rng.normal(0,1,X.shape)
dust=noise(11)*.43+noise(25)*.27+noise(68)*.17+noise(157)*.13
cloud=noise(4)
joint=np.minimum(abs((X*4)%1-.5),abs((Y*4)%1-.5))
grout=np.exp(-(joint/.018)**2)
# Patina, tiled sidewalk, aggregate and healed cracks.
MATERIALS[0]=surface('Reboco',.951+.018*cloud+.04*dust+.021*grain,dust+.3*grain,.8+.1*dust,.08)
MATERIALS[1].name='Vidro laminado'
MATERIALS[1].node_tree.nodes.get('Principled BSDF').inputs['Metallic'].default_value=0
vein=np.exp(-np.abs(np.sin(tau*(X*2+Y+.05*dust+.12*cloud)))*40)*np.clip(cloud+.42,0,1)
MATERIALS.append(surface('Asfalto',.804+.039*cloud+.076*dust+.065*grain-.31*vein,grain*.27+dust-vein*2,.83+.08*dust+.044*grain,.23))
slab=.93+.05*dust+.021*grain-.29*grout+.028*np.sin(2*tau*Y)
MATERIALS.append(surface('Calcada',slab,dust*.23+grain*.08-grout,.82+.07*dust,.46))
# Repeating two-bay facade, window mullions, roller blinds and reflected sky bands.
for i in range(3):
    u,v=X*2%1,Y*2%1
    pane=(u>(.06,.15,.016)[i])&(u<( .94,.85,.984)[i])&(v>(.25,.23,.08)[i])&(v<(.91,.86,.99)[i])
    div=np.abs(u-.5)<.014
    refl=.22+.27*v+.019*cloud+.025*np.cos(tau*X*12)+.025*noise(12)
    blind=(X<.5)&(Y>.5)&(v>.62)
    refl=np.where(blind,.52+.075*np.sin(44*tau*Y),refl)
    glass=np.stack((refl*.76,refl*1.11,refl*1.31),axis=-1)
    frame=np.where(div|(np.abs(v-.72)<.015),.84,.0)
    wall=np.where(v<.07,.68,.96)+.03*dust+.015*grain
    rgb=np.where(pane[...,None],np.where(frame[...,None]>.1,frame[...,None],glass),wall[...,None])
    MATERIALS.append(surface(['Caixilho','Pastilha','Cortina'][i],rgb,
        np.where(pane,frame-.75,0)+.015*dust,np.where(pane,.23,.82)+.01*dust,.35))
MATERIALS.append(material('Metal pintado',.38,.58))
MATERIALS.append(material('Esmalte',.55,0))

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
    meters=np.array([5,6,5,3.2,6,5,6,3,3],dtype=np.float32)
    uv/=meters[idx,None]
    mesh.uv_layers.new(name='UVMap',do_init=False).data.foreach_set('uv',uv.astype('f').ravel())
    mesh.update()
    return obj
Mesh.place=place
