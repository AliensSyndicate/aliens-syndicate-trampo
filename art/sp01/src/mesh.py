"""Small mesh builder. Local units in metres; XY plane, positive Z up."""
from math import cos,sin,tau
from functools import lru_cache
from mathutils import Vector
import bpy
from array import array

@lru_cache(None)
def color(hexcode):
    def linear(v):
        v = v/255
        return v/12.92 if v<=0.04045 else ((v+.055)/1.055)**2.4
    return tuple(linear(x) for x in bytes.fromhex(hexcode))+(1.0,)

def material(name,rough,metal):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    m.use_backface_culling=True
    nodes=m.node_tree.nodes
    bs=nodes.get('Principled BSDF')
    bs.inputs['Roughness'].default_value=rough
    bs.inputs['Metallic'].default_value=metal
    vc=nodes.new('ShaderNodeVertexColor')
    vc.layer_name='Tint'
    vc.location=(-340,200)
    m.node_tree.links.new(vc.outputs['Color'],bs.inputs['Base Color'])
    return m

@lru_cache(None)
def lettering(word):
    font=bpy.data.curves.new('Letras','FONT')
    font.body=word
    font.align_x='CENTER'
    font.align_y='CENTER'
    font.space_character=1.08
    font.resolution_u=4
    font.offset=.001
    obj=bpy.data.objects.new('Sign',font)
    bpy.context.collection.objects.link(obj)
    dg=bpy.context.evaluated_depsgraph_get()
    m=obj.evaluated_get(dg).to_mesh()
    pts=[v.co.copy() for v in m.vertices]
    faces=[tuple(poly.vertices) for poly in m.polygons]
    x0,x1=min(p.x for p in pts),max(p.x for p in pts)
    z0,z1=min(p.y for p in pts),max(p.y for p in pts)
    pts=[((p.x-(x1+x0)/2)/(x1-x0),(p.y-(z1+z0)/2)/(z1-z0)) for p in pts]
    obj.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(obj,do_unlink=True)
    bpy.data.curves.remove(font)
    return pts,faces

class Mesh:
    def __init__(self):
        self.verts=[]
        self.faces=[]
        self.colors=array('f')
        self.mats=[]
        self.gloss=0
    def face(self,ids,tint):
        self.faces.append(ids)
        self.colors.extend(color(tint)*len(ids))
        self.mats.append(self.gloss)
    def quad(self,pts,tint):
        pts=list(dict.fromkeys(tuple(v) for v in pts))
        if len(pts)<3: return
        n=len(self.verts)
        self.verts.extend(pts)
        self.face(tuple(range(n,n+len(pts))),tint)
    def prism(self,pts,bottom,top,tint):
        n=len(self.verts)
        count=len(pts)
        for z in (bottom,top):
            self.verts.extend((x,y,z) for x,y in pts)
        self.face(tuple(reversed(range(n,n+count))),tint)
        self.face(tuple(range(n+count,n+2*count)),tint)
        for i in range(count):
            j=(i+1)%count
            self.face((n+i,n+j,n+j+count,n+i+count),tint)
    def box(self,center,size,tint):
        x,y,z=center
        w,d,h=(v*.5 for v in size)
        self.prism([(x-w,y-d),(x+w,y-d),(x+w,y+d),(x-w,y+d)],z-h,z+h,tint)
    def cyl(self,center,radius,height,tint,sides=12):
        x,y,z=center
        self.prism([(x+cos(tau*i/sides)*radius,y+sin(tau*i/sides)*radius) for i in range(sides)],z-height/2,z+height/2,tint)
    def beam(self,a,b,r,tint,sides=5):
        a,b=Vector(a),Vector(b)
        axis=(b-a).normalized()
        u=axis.orthogonal().normalized()*r
        v=axis.cross(u)
        n=len(self.verts)
        for p in (a,b):
            self.verts.extend(tuple(p+u*cos(i*tau/sides)+v*sin(i*tau/sides)) for i in range(sides))
        for i in range(sides):
            j=(i+1)%sides
            self.face((n+i,n+j,n+j+sides,n+i+sides),tint)
    def text(self,word,pos,width,height,tint,angle=0):
        pts,faces=lettering(word)
        x,y,z=pos
        n=len(self.verts)
        self.verts.extend((x+u*width*cos(angle),y+u*width*sin(angle),z+v*height) for u,v in pts)
        for f in faces:
            self.face(tuple(n+i for i in f),tint)
    def place(self,name,collection,loc=(0,0,0),angle=0):
        if not self.faces: return
        data=bpy.data.meshes.new(name)
        data.from_pydata(self.verts,[],self.faces)
        assert len(data.loops)*4==len(self.colors),name
        layer=data.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='CORNER')
        layer.data.foreach_set('color',self.colors)
        for i in range(max(self.mats)+1):
            data.materials.append(MATERIALS[i])
        data.polygons.foreach_set('material_index',array('i',self.mats))
        data.update()
        o=bpy.data.objects.new(name,data)
        collection.objects.link(o)
        o.location=loc
        o.rotation_euler.z=angle
        return o

MATERIALS=[material('Mineral • SP01',.83,0),material('Vidro fumê • SP01',.24,.25)]
