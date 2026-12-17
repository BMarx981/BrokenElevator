# Broken Elevator: builds the broken-building decor props, exports one GLB each,
# renders a preview, and saves BrokenElevatorProps.blend next to this script.
# Run:  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python build_props.py
import bpy, bmesh, math, random, os
from mathutils import Matrix, Vector, Euler

OUT = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.name = "BrokenElevator_Props"
col = bpy.data.collections.new("BE_Props"); scn.collection.children.link(col)

def srgb_to_lin(c):
    return c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4

PALETTE = {  # sRGB 0-255, roughness, metallic, emissive?
 "Concrete": ((128,124,118),0.95,0), "ConcreteDark": ((84,82,78),0.95,0),
 "Rust": ((122,62,32),0.8,0.4), "Wood": ((110,74,44),0.8,0), "WoodDark": ((66,44,28),0.75,0),
 "Metal": ((150,152,156),0.45,0.9), "MetalWhite": ((212,210,200),0.6,0.2),
 "RedPaint": ((165,28,24),0.55,0.1), "Wire": ((25,25,25),0.6,0), "WireYellow": ((200,165,40),0.6,0),
 "Spark": ((255,150,40),0.3,0,True), "Paper": ((228,222,200),0.9,0), "PlasticBlack": ((30,30,32),0.5,0),
 "Mattress": ((176,168,130),0.95,0), "Stuffing": ((235,228,200),1.0,0), "Sheet": ((210,214,205),0.9,0),
 "LockerBlue": ((62,92,120),0.6,0.5), "LockerRust": ((100,80,60),0.8,0.5), "Shadow": ((14,14,16),1.0,0),
 "FabricGray": ((96,100,108),1.0,0), "Glass": ((170,210,225),0.1,0), "Terracotta": ((150,80,52),0.9,0),
 "Soil": ((52,38,28),1.0,0), "DeadLeaf": ((112,88,46),0.9,0), "FabricGreen": ((62,86,64),1.0,0),
 "TubeLight": ((240,245,255),0.2,0,True), "Gum": ((120,18,28),0.6,0), "Tooth": ((226,214,170),0.4,0),
 "Throat": ((30,4,6),1.0,0), "Tongue": ((170,60,80),0.5,0), "EyeGlow": ((255,210,40),0.3,0,True),
 "Pupil": ((5,5,5),0.3,0), "Snack1": ((220,170,30),0.6,0), "Snack2": ((40,120,200),0.6,0), "Snack3": ((60,170,70),0.6,0),
 "Tile": ((196,186,160),0.8,0),
}
MATS = {}
for name,(rgb,rough,metal,*emit) in PALETTE.items():
    m = bpy.data.materials.new("BE_"+name)
    try:
        if not m.node_tree: m.use_nodes = True
    except Exception: pass
    lin = tuple(srgb_to_lin(c/255) for c in rgb)
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*lin,1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*lin,1)
        b.inputs["Emission Strength"].default_value = 4.0
    m.diffuse_color = (*lin,1)
    MATS[name] = m

def rotm(rot):
    return Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()

class P:
    def __init__(self, name):
        self.name = name; self.bm = bmesh.new(); self.mats = []
    def _tag(self, before, m):
        if m not in self.mats: self.mats.append(m)
        idx = self.mats.index(m)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[before:]: f.material_index = idx
    def box(self, size, loc, rot=(0,0,0), m="Concrete"):
        b = len(self.bm.faces)
        M = Matrix.Translation(loc) @ rotm(rot) @ Matrix.Diagonal((*size,1))
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=M); self._tag(b,m)
    def cone(self, r1, r2, depth, loc, rot=(0,0,0), m="Metal", segs=8):
        b = len(self.bm.faces)
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=Matrix.Translation(loc) @ rotm(rot)); self._tag(b,m)
    def sphere(self, r, loc, m, scale=(1,1,1), rot=(0,0,0), sub=1):
        b = len(self.bm.faces)
        M = Matrix.Translation(loc) @ rotm(rot) @ Matrix.Diagonal((*scale,1))
        bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=r, matrix=M); self._tag(b,m)
    def rod(self, a, c, r, m, segs=6):
        a, c = Vector(a), Vector(c); d = c - a
        q = Vector((0,0,1)).rotation_difference(d.normalized())
        b = len(self.bm.faces)
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=d.length, matrix=Matrix.Translation((a+c)/2) @ q.to_matrix().to_4x4()); self._tag(b,m)
    def path(self, pts, r, m, segs=6):
        for i in range(len(pts)-1): self.rod(pts[i], pts[i+1], r, m, segs)
    def xform(self, rot=(0,0,0), loc=(0,0,0)):
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(loc) @ rotm(rot), verts=self.bm.verts)
    def ground(self):
        mz = min(v.co.z for v in self.bm.verts)
        bmesh.ops.translate(self.bm, vec=(0,0,-mz), verts=self.bm.verts)
    def build(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name); self.bm.to_mesh(me); self.bm.free()
        for m in self.mats: me.materials.append(MATS[m])
        ob = bpy.data.objects.new(self.name, me); col.objects.link(ob)
        return ob

R = random.Random(7)
props = []

p = P("Crowbar")
p.rod((-0.35,0,0),(-0.25,0,0),0.014,"Metal")
p.rod((-0.25,0,0),(0.30,0,0),0.014,"RedPaint")
p.path([(0.30,0,0),(0.36,0,0),(0.42,0,0.03),(0.445,0,0.09),(0.42,0,0.14),(0.37,0,0.155)],0.013,"Metal")
p.box((0.03,0.012,0.008),(0.355,0.006,0.158),(0,20,0),"Metal")
p.box((0.03,0.012,0.008),(0.355,-0.006,0.158),(0,20,0),"Metal")
p.box((0.08,0.03,0.008),(-0.39,0,0.012),(0,-14,0),"Metal")
p.ground(); props.append(p.build())

p = P("BrokenChair")
p.box((0.44,0.42,0.05),(0,0,0.45),m="Wood")
for x,y,full in [(-0.19,-0.17,True),(0.19,-0.17,False),(-0.19,0.17,True),(0.19,0.17,True)]:
    p.rod((x,y,0 if full else 0.24),(x,y,0.43),0.02,"Wood")
for x in (-0.19,0.19): p.rod((x,0.19,0.47),(x,0.19,0.95),0.02,"Wood")
p.box((0.38,0.02,0.05),(0,0.19,0.62),m="Wood")
p.box((0.38,0.02,0.05),(0,0.19,0.90),m="Wood")
p.box((0.30,0.02,0.05),(0.03,0.19,0.74),(0,18,0),"Wood")
p.xform(rot=(0,82,0)); p.ground()
p.rod((0.55,-0.25,0.02),(0.72,-0.05,0.02),0.02,"Wood")
props.append(p.build())

p = P("RubblePile")
for i in range(34):
    r = R.uniform(0,0.9); a = R.uniform(0,6.283)
    s = (R.uniform(0.08,0.35),R.uniform(0.08,0.3),R.uniform(0.06,0.22))
    z = (1-r/0.9)*0.45*R.uniform(0.4,1)+s[2]/2
    p.box(s,(math.cos(a)*r,math.sin(a)*r,z),(R.uniform(-40,40),R.uniform(-40,40),R.uniform(0,360)),R.choice(["Concrete","ConcreteDark","Concrete"]))
for i in range(5):
    a = R.uniform(0,6.283)
    p.box((0.3,0.3,0.015),(math.cos(a)*1.0,math.sin(a)*1.0,0.02),(R.uniform(-8,8),R.uniform(-8,8),R.uniform(0,90)),"Tile")
for a0,a1 in [((0,0,0.1),(0.5,0.3,0.9)),((0.2,-0.1,0.1),(-0.4,-0.5,0.7)),((-0.1,0.2,0.1),(-0.2,0.6,1.0))]:
    p.path([a0,((a0[0]+a1[0])/2+0.05,(a0[1]+a1[1])/2,(a0[2]+a1[2])/2),a1],0.012,"Rust")
p.ground(); props.append(p.build())

p = P("HangingCeilingPanel")
for y in (-0.3,0.3): p.box((1.2,0.03,0.03),(0,y,-0.015),m="MetalWhite")
for x in (-0.6,0,0.6): p.box((0.03,1.2,0.03),(x,0,-0.015),m="MetalWhite")
p.box((0.58,0.58,0.02),(0.3,-0.3+0.3*math.cos(math.radians(55)),-0.03-0.3*math.sin(math.radians(55))),(-55,0,0),"Tile")
p.path([(-0.2,0.1,0),(-0.17,0.15,-0.4),(-0.22,0.12,-0.8),(-0.14,0.1,-1.05)],0.008,"Wire")
p.path([(-0.25,0.05,0),(-0.3,0.0,-0.5),(-0.26,-0.05,-0.9)],0.008,"WireYellow")
p.sphere(0.025,(-0.14,0.1,-1.07),"Spark")
props.append(p.build())

p = P("BrokenReceptionDesk")
p.box((1.3,0.7,0.05),(-0.55,0,1.1),m="WoodDark")
p.box((1.05,0.7,0.05),(0.66,0,1.04),(0,-8,0),"WoodDark")
p.box((1.2,0.05,1.08),(-0.6,-0.33,0.54),m="Wood")
p.box((1.1,0.05,0.45),(0.65,-0.33,0.225),m="Wood")
p.box((1.1,0.05,0.18),(0.65,-0.33,0.95),(0,-6,0),"Wood")
for x in (-1.2,1.2): p.box((0.05,0.7,1.08),(x,0,0.54),m="Wood")
p.box((2.3,0.6,0.04),(0,0.03,0.72),m="WoodDark")
p.box((0.25,0.04,0.2),(0.7,-0.65,0.02),(90,0,25),"Wood")
p.box((0.18,0.04,0.14),(0.4,-0.8,0.02),(90,0,-40),"Wood")
p.box((0.5,0.05,0.32),(-0.3,-0.8,0.03),(88,0,20),"PlasticBlack")
for i in range(9):
    p.box((0.21,0.29,0.003),(R.uniform(-1.6,1.6),R.uniform(-1.3,-0.5),0.002),(0,0,R.uniform(0,180)),"Paper")
p.box((0.21,0.29,0.003),(-0.6,0.05,1.128),(0,0,12),"Paper")
props.append(p.build())

p = P("HospitalBedRusty")
for y in (-0.45,0.45): p.box((2.0,0.04,0.04),(0,y,0.55),m="Metal")
for x,y,top in [(0.95,0.43,0.55),(0.95,-0.43,0.55),(-0.95,0.43,0.55)]:
    p.rod((x,y,0.1),(x,y,top),0.02,"Metal"); p.cone(0.06,0.06,0.04,(x,y,0.06),(90,0,0),"Rust",10)
p.rod((-0.95,-0.43,0.3),(-0.95,-0.43,0.55),0.02,"Metal")
p.cone(0.06,0.06,0.04,(-1.15,-0.7,0.02),(0,0,0),"Rust",10)
p.box((0.95,0.85,0.15),(0.47,0,0.65),m="Mattress")
p.box((0.9,0.85,0.15),(-0.5,0.02,0.63),(0,4,3),"Mattress")
for i in range(5): p.sphere(R.uniform(0.06,0.1),(R.uniform(-0.1,0.1),R.uniform(-0.3,0.3),0.72),"Stuffing",(1,1,0.6))
p.box((0.04,0.9,0.6),(1.0,0,0.8),m="MetalWhite")
p.box((0.04,0.9,0.4),(-1.0,0,0.7),m="MetalWhite")
p.box((0.9,0.03,0.25),(0.2,-0.52,0.42),(28,0,0),"MetalWhite")
p.box((0.8,0.02,0.5),(-0.3,-0.5,0.38),(12,0,0),"Sheet")
p.rod((0.6,-0.9,0.03),(1.6,-1.4,0.03),0.015,"Metal")
p.box((0.3,0.3,0.03),(0.55,-0.88,0.015),(0,0,25),"Metal")
props.append(p.build())

p = P("LockerBankDented")
for i in range(4):
    x = (i-1.5)*0.42; body = "LockerRust" if i==1 else "LockerBlue"
    p.box((0.4,0.45,1.8),(x,0,0.9),m=body)
    if i == 2:
        p.box((0.36,0.01,1.7),(x,-0.228,0.9),m="Shadow")
        a = math.radians(-100)
        p.box((0.38,0.02,1.75),(x-0.19+0.19*math.cos(a),-0.235+0.19*math.sin(a),0.9),(0,0,-100),body)
    elif i == 0:
        p.box((0.36,0.01,1.7),(x,-0.228,0.9),m="Shadow")
        p.box((0.38,1.75,0.02),(x-0.15,-1.05,0.012),(0,0,14),body)
    else:
        p.box((0.38,0.02,1.75),(x,-0.235,0.9),(0,0,6 if i==3 else 0),body)
        for z in (1.55,1.6,1.65): p.box((0.25,0.01,0.015),(x,-0.247,z),m="Shadow")
        p.box((0.03,0.02,0.1),(x+0.14,-0.25,1.0),m="Metal")
props.append(p.build())

p = P("CollapsedCubicle")
p.box((1.6,0.06,1.4),(0,0.8,0.7),m="FabricGray")
p.box((0.06,1.6,1.4),(-0.8,0,0.7),m="FabricGray")
p.box((1.6,0.06,1.4),(0.1,-0.75,0.42),(62,0,8),"FabricGray")
p.box((1.62,0.08,0.03),(0,0.8,1.41),m="Metal")
p.box((0.08,1.62,0.03),(-0.8,0,1.41),m="Metal")
p.box((1.4,0.7,0.04),(-0.05,0.4,0.66),(0,-7,0),"WoodDark")
p.box((0.04,0.6,0.72),(-0.72,0.4,0.36),m="Metal")
for i in range(6): p.box((0.21,0.29,0.003),(R.uniform(-0.5,0.7),R.uniform(-0.3,0.4),0.002),(0,0,R.uniform(0,180)),"Paper")
props.append(p.build())

p = P("SmashedVendingMachine")
p.box((0.9,0.8,1.85),(0,0,0.925),m="RedPaint")
p.box((0.55,0.01,1.3),(-0.12,-0.405,1.05),m="Shadow")
for row,z in enumerate((0.6,0.85,1.1,1.35,1.6)):
    for c in range(4):
        if R.random()<0.7: p.box((0.08,0.02,0.14),(-0.33+c*0.14,-0.415,z),m="Snack%d"%(1+(row+c)%3))
p.box((0.2,0.01,0.5),(0.32,-0.405,1.2),m="Metal")
for i in range(6):
    p.box((R.uniform(0.05,0.18),0.005,R.uniform(0.1,0.3)),(-0.12+R.choice([-0.24,0.24])*R.uniform(0.7,1),-0.42,R.uniform(0.5,1.6)),(0,R.uniform(-30,30),0),"Glass")
p.xform(rot=(0,7,0)); p.ground()
for i in range(8):
    p.box((0.08,0.02,0.14),(R.uniform(-0.6,0.6),R.uniform(-1.1,-0.5),0.01),(90,0,R.uniform(0,180)),"Snack%d"%(1+i%3))
for i in range(6):
    p.box((R.uniform(0.05,0.15),R.uniform(0.05,0.15),0.004),(R.uniform(-0.5,0.5),R.uniform(-0.9,-0.45),0.003),(0,0,R.uniform(0,180)),"Glass")
props.append(p.build())

p = P("DeadPlant")
p.cone(0.13,0.18,0.35,(0,0,0.175),m="Terracotta",segs=12)
p.cone(0.165,0.165,0.02,(0,0,0.33),m="Soil",segs=12)
p.path([(0,0,0.33),(0.02,0.01,0.6),(0.08,0.03,0.8),(0.2,0.05,0.85)],0.008,"DeadLeaf")
p.path([(0.03,-0.02,0.33),(-0.03,-0.04,0.55),(-0.12,-0.06,0.62)],0.008,"DeadLeaf")
for loc in [(0.2,0.05,0.83),(-0.12,-0.06,0.6),(0.07,0.03,0.75)]: p.sphere(0.05,loc,"DeadLeaf",(1,0.5,0.12),(0,0,R.uniform(0,90)))
p.sphere(0.05,(0.35,-0.2,0.006),"DeadLeaf",(1,0.5,0.12))
p.box((0.1,0.06,0.08),(-0.3,0.15,0.04),(0,30,40),"Terracotta")
props.append(p.build())

p = P("TornSofa")
p.box((2.0,0.85,0.4),(0,0,0.25),m="FabricGreen")
p.box((2.0,0.2,0.55),(0,0.33,0.72),(-6,0,0),"FabricGreen")
for x in (-1.0,1.0): p.box((0.2,0.85,0.6),(x,0,0.35),m="FabricGreen")
p.box((0.6,0.62,0.15),(-0.6,-0.05,0.52),(0,0,3),"FabricGreen")
p.box((0.6,0.62,0.15),(0.05,-0.05,0.5),(0,-5,0),"FabricGreen")
p.box((0.6,0.62,0.15),(0.6,-0.9,0.12),(70,0,25),"FabricGreen")
for i in range(6): p.sphere(R.uniform(0.06,0.11),(R.uniform(0.35,0.85),R.uniform(-0.3,0.2),0.48),"Stuffing",(1,1,0.6))
for x,y in [(-0.9,-0.35),(0.9,-0.35),(-0.9,0.35),(0.9,0.35)]: p.box((0.06,0.06,0.06),(x,y,0.03),m="WoodDark")
props.append(p.build())

p = P("BrokenLightFixture")
p.path([(-0.55,0,0),(-0.55,0,-0.25)],0.006,"Metal")
p.path([(0.55,0,0),(0.6,0,-0.12)],0.006,"Metal")
hx, hz = -0.55, -0.25
def fx(local, rot=35):
    a = math.radians(rot); x,y,z = local
    return (hx + x*math.cos(a) + z*math.sin(a), y, hz - x*math.sin(a) + z*math.cos(a))
p.box((1.2,0.3,0.08),fx((0.6,0,0)),(0,35,0),"MetalWhite")
p.cone(0.025,0.025,1.1,fx((0.6,-0.07,-0.06)),(0,90+35,0),"TubeLight",8)
p.cone(0.025,0.025,0.55,fx((0.32,0.07,-0.06)),(0,90+35,0),"TubeLight",8)
props.append(p.build())

p = P("ElevatorMaw")
W, H = 2.2, 2.6
p.box((W+0.4,0.5,0.35),(0,0,H+0.15),m="Gum")
p.box((W+0.4,0.5,0.3),(0,0,0.15),m="Gum")
for x in (-(W/2+0.1),W/2+0.1): p.box((0.3,0.5,H+0.6),(x,0,H/2+0.15),m="Gum")
n = 9
for i in range(n):
    x = -W/2+0.13+i*(W-0.26)/(n-1); L = R.uniform(0.35,0.6)
    p.cone(0.0,0.11,L,(x,-0.12,H-0.02-L/2),m="Tooth")
    L = R.uniform(0.3,0.5)
    p.cone(0.11,0.0,L,(x,-0.12,0.3+L/2),m="Tooth")
for side in (-1,1):
    for j in range(5):
        z = 0.6+j*0.38; L = R.uniform(0.25,0.4)
        p.cone(0.09,0.0,L,(side*(W/2-0.05-L/2),-0.12,z),(0,-90*side,0),"Tooth")
p.box((W+0.6,0.06,H+0.6),(0,2.3,H/2+0.15),m="Throat")
for x in (-(W/2+0.2),W/2+0.2): p.box((0.06,2.3,H+0.6),(x,1.15,H/2+0.15),m="Throat")
p.box((W+0.6,2.3,0.06),(0,1.15,H+0.45),m="Throat")
p.sphere(0.8,(0,1.1,0.32),"Tongue",(0.7,1.3,0.14),sub=2)
for x in (-0.6,0.6):
    p.sphere(0.22,(x,1.7,2.05),"EyeGlow",sub=2)
    p.sphere(0.12,(x,1.5,2.05),"Pupil",(0.3,1,1.1),sub=2)
props.append(p.build())

# ---- export one GLB per prop (object at origin) ----
vl = scn.view_layers[0]
report = []
for ob in props:
    for o in scn.objects: o.select_set(False)
    ob.select_set(True); vl.objects.active = ob
    path = os.path.join(OUT, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_cameras=False, export_lights=False)
    tris = sum(len(poly.vertices) - 2 for poly in ob.data.polygons)
    xs = [v.co for v in ob.data.vertices]
    size = [round(max(c[i] for c in xs) - min(c[i] for c in xs), 3) for i in range(3)]
    report.append(f"{ob.name}: tris={tris} size_m={size} mats={[m.name for m in ob.data.materials]}")

# ---- lay out for preview + save blend ----
for i,ob in enumerate(props):
    ob.location = ((i%5)*3.0, -(i//5)*3.5, 0 if ob.name not in ("HangingCeilingPanel","BrokenLightFixture") else 2.2)
pc = bpy.data.collections.new("BE_Preview"); scn.collection.children.link(pc)
cam = bpy.data.objects.new("BE_Cam", bpy.data.cameras.new("BE_Cam")); cam.data.lens = 30; pc.objects.link(cam)
cam.location = (6, -16, 9); cam.rotation_euler = (Vector((6,-3.5,0.8)) - cam.location).to_track_quat('-Z','Y').to_euler()
scn.camera = cam
sun = bpy.data.objects.new("BE_Sun", bpy.data.lights.new("BE_Sun","SUN")); sun.data.energy = 3.5; pc.objects.link(sun)
sun.rotation_euler = (math.radians(50),0,math.radians(30))
scn.world = bpy.data.worlds.new("BE_World"); scn.world.color = (0.05,0.05,0.06)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "BrokenElevatorProps.blend"))
with open(os.path.join(OUT, "export_report.txt"), "w") as f: f.write("\n".join(report) + "\n")
print("DONE\n" + "\n".join(report))
