# Broken Elevator: builds the jumpscare monster, a possessed elevator whose doors
# are jaws, bakes PBR textures for it, exports ElevatorScare.glb and renders
# previews. Blender only runs Python, hence Python here.
# Run:  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
#         --python build_scare.py -- [--nobake] [--preview=<dir>]
#
# Layout (metres, Blender Z up): the wall's front face is y = 0, the monster
# faces -Y, the floor is z = 0 and the door opening is centred on x = 0.
# Each part is its own mesh so the game can animate the doors (they slam shut
# as the final bite), the dial needle and the glow.
import bpy, bmesh, math, random, os, sys
from mathutils import Matrix, Vector, Euler, noise

OUT = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = next((a.split("=", 1)[1] for a in ARGS if a.startswith("--preview=")), OUT)
BAKE = "--nobake" not in ARGS
TEX = 1024
R = random.Random(666)

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.name = "BrokenElevator_Scare"
col = bpy.data.collections.new("BE_Scare")
scn.collection.children.link(col)

OW, OH = 1.3, 2.3          # door opening
HW = OW / 2


def lin(c):
    c = c / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# Flat preview values (sRGB, roughness, metallic, emission). The baked
# shaders in bake_material() add the detail on top of these.
PALETTE = {
    "Brass": ((150, 112, 52), 0.4, 0.85),
    "Steel": ((118, 120, 124), 0.45, 0.9),
    "Tile": ((186, 176, 150), 0.7, 0.0),
    "Floor": ((92, 86, 78), 0.8, 0.0),
    "Flesh": ((128, 22, 32), 0.3, 0.0),
    "Throat": ((74, 8, 12), 0.25, 0.0),
    "Vein": ((46, 26, 52), 0.3, 0.0),
    "Tooth": ((220, 204, 160), 0.35, 0.0),
    "Skin": ((122, 126, 110), 0.55, 0.0),
    "Nail": ((26, 22, 20), 0.3, 0.0),
    "Sclera": ((226, 212, 196), 0.15, 0.0),
    "Pupil": ((4, 4, 4), 0.1, 0.0),
    "Cable": ((34, 34, 36), 0.5, 0.8),
    "DialFace": ((222, 210, 176), 0.6, 0.0),
    "Ink": ((28, 24, 20), 0.6, 0.0),
    "EyeGlow": ((255, 186, 30), 0.3, 0.0, 6.0),
    "ButtonGlow": ((255, 60, 24), 0.3, 0.0, 6.0),
}
MATS = {}
for name, (rgb, rough, metal, *emit) in PALETTE.items():
    m = bpy.data.materials.new("BE_" + name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = m.node_tree.nodes.get("Principled BSDF")
    c = (*[lin(v) for v in rgb], 1)
    b.inputs["Base Color"].default_value = c
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = emit[0]
    m.diffuse_color = c
    MATS[name] = m


def rotm(rot):
    return Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()


def frame_for(d):
    d = Vector(d).normalized()
    up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    u = d.cross(up).normalized()
    return d, u, d.cross(u).normalized()


class P:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _tag(self, before, m):
        if m not in self.mats:
            self.mats.append(m)
        idx = self.mats.index(m)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[before:]:
            f.material_index = idx

    def box(self, size, loc, rot=(0, 0, 0), m="Tile", bevel=0.0, cuts=0):
        b = len(self.bm.faces)
        M = Matrix.Translation(loc) @ rotm(rot) @ Matrix.Diagonal((*size, 1))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        verts = r["verts"]
        edges = list({e for v in verts for e in v.link_edges})
        if cuts:
            bmesh.ops.subdivide_edges(self.bm, edges=edges, cuts=cuts, use_grid_fill=True)
            self.bm.faces.ensure_lookup_table()
            verts = list({v for f in self.bm.faces[b:] for v in f.verts})
        elif bevel:
            bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=2, profile=0.5, affect='EDGES')
        self._tag(b, m)
        return verts

    def sphere(self, r, loc, m, scale=(1, 1, 1), rot=(0, 0, 0), sub=2):
        b = len(self.bm.faces)
        M = Matrix.Translation(loc) @ rotm(rot) @ Matrix.Diagonal((*scale, 1))
        out = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=r, matrix=M)
        self._tag(b, m)
        return out["verts"]

    def loft(self, rings, m, cap0=True, cap1=True):
        """Quads between rings of equal size; a ring of one point closes to a tip."""
        b = len(self.bm.faces)
        vs = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        for i in range(len(vs) - 1):
            A, B = vs[i], vs[i + 1]
            if len(B) == 1:
                for j in range(len(A)):
                    self.bm.faces.new((A[j], A[(j + 1) % len(A)], B[0]))
            elif len(A) == 1:
                for j in range(len(B)):
                    self.bm.faces.new((A[0], B[(j + 1) % len(B)], B[j]))
            else:
                n = len(A)
                for j in range(n):
                    self.bm.faces.new((A[j], A[(j + 1) % n], B[(j + 1) % n], B[j]))
        if cap0 and len(vs[0]) > 2:
            self.bm.faces.new(list(reversed(vs[0])))
        if cap1 and len(vs[-1]) > 2:
            self.bm.faces.new(vs[-1])
        self._tag(b, m)
        return [v for ring in vs for v in ring]

    def tube(self, pts, radii, m, sides=8, cap=True, squash=(1, 1)):
        """A tube along a polyline, radius per point (0 = pointed tip)."""
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            _, u, w = frame_for(d)
            r = radii[i]
            if r <= 1e-5:
                rings.append([p])
                continue
            rings.append([p + (u * math.cos(a) * squash[0] + w * math.sin(a) * squash[1]) * r
                          for a in (2 * math.pi * k / sides for k in range(sides))])
        return self.loft(rings, m, cap0=cap, cap1=cap)

    def fang(self, base, direction, length, radius, bend=(0, 0, 0), m="Tooth", segs=6, sides=8):
        d, _, _ = frame_for(direction)
        bend = Vector(bend)
        pts, radii = [], []
        for i in range(segs + 1):
            t = i / segs
            pts.append(Vector(base) + d * length * t + bend * length * t * t)
            radii.append(radius * (1 - t) ** 0.75 if i < segs else 0)
        # sink the root a little so it grows out of whatever it sits on
        pts.insert(0, Vector(base) - d * radius)
        radii.insert(0, radius * 1.05)
        return self.tube(pts, radii, m, sides=sides)

    def skin(self, chains, m, sub=1):
        """Organic limbs/veins from point chains [(co, radius), ...] via the Skin modifier."""
        me = bpy.data.meshes.new("tmp_skin")
        verts, edges, radii = [], [], []
        for ch in chains:
            base = len(verts)
            for i, (co, r) in enumerate(ch):
                verts.append(co)
                radii.append(r)
                if i:
                    edges.append((base + i - 1, base + i))
        me.from_pydata(verts, edges, [])
        ob = bpy.data.objects.new("tmp_skin", me)
        col.objects.link(ob)
        ob.modifiers.new("Skin", 'SKIN')
        if not me.skin_vertices:
            me.skin_vertices.new()
        for i, r in enumerate(radii):
            me.skin_vertices[0].data[i].radius = (r, r)
        if sub:
            ob.modifiers.new("Sub", 'SUBSURF').levels = sub
        dg = bpy.context.evaluated_depsgraph_get()
        ev = me_eval = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        b = len(self.bm.faces)
        self.bm.from_mesh(me_eval)
        self._tag(b, m)
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
        bpy.data.meshes.remove(ev)

    def wobble(self, verts, amp, scale, along=None, seed=0.0):
        self.bm.normal_update()
        off = Vector((seed, seed * 1.7, seed * 2.3))
        for v in verts:
            n = noise.noise(v.co * scale + off)
            v.co += (Vector(along) if along else v.normal) * n * amp

    def build(self, smooth=True, inside=None):
        """Roblox draws front faces only, so make every face point outward,
        except faces of the `inside` material, which are seen from within."""
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        if inside in self.mats:
            idx = self.mats.index(inside)
            for f in self.bm.faces:
                if f.material_index == idx:
                    f.normal_flip()
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(MATS[m])
        ob = bpy.data.objects.new(self.name, me)
        col.objects.link(ob)
        for poly in me.polygons:
            poly.use_smooth = smooth
        return ob


parts = []

# ---------------------------------------------------------------- frame
# Wall, floor, brass casing, the floor dial, lantern housings, call panel and
# the veins creeping out of the doorway across the wall.
p = P("Frame")
WALL_W, WALL_H = 4.4, 3.6
side = (WALL_W - OW) / 2
for sx in (-1, 1):
    v = p.box((side, 0.3, WALL_H), (sx * (HW + side / 2), 0.15, WALL_H / 2), m="Tile", cuts=10)
    # the wall bulges more the closer it is to the doorway, as if something pushes behind it
    front = [x for x in v if x.co.y < 0.01]
    for x in front:
        near = max(0.0, 1 - (abs(x.co.x) - HW) / 0.9)
        x.co.y -= (noise.noise(x.co * 2.2) * 0.5 + 0.5) * 0.07 * near ** 2
v = p.box((OW, 0.3, WALL_H - OH), (0, 0.15, OH + (WALL_H - OH) / 2), m="Tile", cuts=8)
for x in v:
    if x.co.y < 0.01:
        x.co.y -= (noise.noise(x.co * 2.2 + Vector((3, 0, 0))) * 0.5 + 0.5) * 0.05
p.box((WALL_W, 3.0, 0.1), (0, -1.2, -0.05), m="Floor", cuts=3)
p.box((OW, 0.36, 0.03), (0, 0.16, 0.015), m="Brass", bevel=0.006)                 # sill
# casing
p.box((0.13, 0.11, OH + 0.13), (-(HW + 0.065), -0.03, (OH + 0.13) / 2), m="Brass", bevel=0.012)
p.box((0.13, 0.11, OH + 0.13), ((HW + 0.065), -0.03, (OH + 0.13) / 2), m="Brass", bevel=0.012)
p.box((OW + 0.26, 0.11, 0.13), (0, -0.03, OH + 0.065), m="Brass", bevel=0.012)
p.box((OW + 0.4, 0.13, 0.05), (0, -0.04, OH + 0.155), m="Brass", bevel=0.01)
# floor dial: a half-disc of brass with a cream face and tick marks
DIAL_C = Vector((0, -0.09, OH + 0.32))
DIAL_R = 0.36
arc = [DIAL_C + Vector((math.cos(a) * DIAL_R, 0, math.sin(a) * DIAL_R))
       for a in (math.pi * k / 24 for k in range(25))]
p.tube([DIAL_C + Vector((math.cos(math.pi * k / 24) * DIAL_R, 0, math.sin(math.pi * k / 24) * DIAL_R)) for k in range(25)],
       [0.025] * 25, "Brass", sides=8)
face_ring = [DIAL_C + Vector((0, 0.03, 0))] + [a + Vector((0, 0.03, 0)) for a in arc]
b = len(p.bm.faces)
fv = [p.bm.verts.new(x) for x in face_ring]
bv = [p.bm.verts.new(x + Vector((0, 0.05, 0))) for x in face_ring]
for i in range(1, len(fv) - 1):
    p.bm.faces.new((fv[0], fv[i + 1], fv[i]))
    p.bm.faces.new((bv[0], bv[i], bv[i + 1]))
p._tag(b, "DialFace")
p.box((DIAL_R * 2 + 0.08, 0.05, 0.05), DIAL_C + Vector((0, 0.03, -0.01)), m="Brass", bevel=0.008)
for k in range(9):
    a = math.pi * (0.1 + 0.8 * k / 8)
    c = DIAL_C + Vector((math.cos(a) * 0.29, 0.02, math.sin(a) * 0.29))
    p.box((0.012, 0.01, 0.06 if k % 2 == 0 else 0.035), c, (0, -math.degrees(a) + 90, 0), m="Ink")
p.sphere(0.035, DIAL_C + Vector((0, 0.0, 0)), "Brass", (1, 0.6, 1), sub=2)
# hall lanterns, where the eyes sit
EYES = [Vector((sx * 1.2, -0.16, 2.35)) for sx in (-1, 1)]
for e in EYES:
    p.box((0.4, 0.12, 0.52), (e.x, -0.04, e.z), m="Brass", bevel=0.03)
    p.tube([Vector((e.x, -0.11, e.z)) + Vector((math.cos(a) * 0.19, 0, math.sin(a) * 0.19))
            for a in (2 * math.pi * k / 20 for k in range(21))], [0.018] * 21, "Brass", sides=6)
# call panel with its button (the button glows, see Glow)
CALL = Vector((HW + 0.45, -0.03, 1.15))
p.box((0.18, 0.04, 0.38), CALL, m="Brass", bevel=0.012)
parts.append(p.build())

# dark veins crawling out of the doorway over the wall, half sunk into it and
# branching as they thin out
p = P("Veins")


def vein(co, d, r0, n, depth=0):
    pts, radii = [], []
    for k in range(n):
        t = k / max(1, n - 1)
        r = r0 * (1 - 0.8 * t) + 0.004
        pts.append(Vector((co.x, -r * 0.35, co.z)))
        radii.append(r)
        if depth < 2 and k > 1 and R.random() < 0.22:
            dd = Vector((d.z, 0, -d.x)) * R.choice((-1, 1))
            vein(co.copy(), (d + dd).normalized(), r * 0.7, max(3, (n - k) // 1), depth + 1)
        d = (d + Vector((R.uniform(-0.45, 0.45), 0, R.uniform(-0.45, 0.45)))).normalized()
        co = co + d * R.uniform(0.09, 0.16)
        co.x = max(-WALL_W / 2 + 0.05, min(WALL_W / 2 - 0.05, co.x))
        co.z = max(0.03, min(WALL_H - 0.05, co.z))
        if abs(co.x) < HW + 0.14 and co.z < OH + 0.2:
            co.x = math.copysign(HW + 0.14, co.x)   # never across the doorway
    radii[-1] = 0.0
    p.tube(pts, radii, "Vein", sides=6, squash=(1, 0.7))


for i in range(22):
    sx = -1 if i % 2 else 1
    if i < 16:
        co = Vector((sx * (HW + 0.14), 0, R.uniform(0.1, OH)))
        d = Vector((sx * R.uniform(0.6, 1.0), 0, R.uniform(-0.7, 0.7))).normalized()
    else:
        co = Vector((R.uniform(-HW - 0.1, HW + 0.1), 0, OH + 0.2))
        d = Vector((R.uniform(-0.6, 0.6), 0, 1)).normalized()
    vein(co, d, R.uniform(0.018, 0.032), R.randint(7, 13))
parts.append(p.build())

# ---------------------------------------------------------------- doors
# Built shut. The inner edges are torn into interlocking metal teeth with
# real fangs and a strip of gum growing between them.
TOOTH_STEP = 0.19
for name, sx in (("DoorL", -1), ("DoorR", 1)):
    p = P(name)
    y0, y1 = 0.07, 0.12
    outline = [(-sx * HW * 0 + sx * HW, 0.03), (sx * HW, OH)]
    zs = []
    z = OH
    k = 0
    off = 0 if sx < 0 else TOOTH_STEP / 2
    edge = []
    zz = OH - 0.04 - off
    while zz > 0.08:
        edge.append((sx * 0.05, zz))                      # valley
        edge.append((-sx * 0.07, zz - TOOTH_STEP / 2 + R.uniform(-0.02, 0.02)))   # tip crosses the centre
        zz -= TOOTH_STEP
    pts2 = [(sx * HW, 0.03), (sx * HW, OH), (sx * 0.05, OH)] + edge + [(sx * 0.05, 0.03)]
    if sx > 0:
        pts2 = list(reversed(pts2))
    b = len(p.bm.faces)
    front = [p.bm.verts.new((x, y0, z)) for x, z in pts2]
    back = [p.bm.verts.new((x, y1, z)) for x, z in pts2]
    p.bm.faces.new(front)
    p.bm.faces.new(list(reversed(back)))
    n = len(front)
    for i in range(n):
        p.bm.faces.new((front[(i + 1) % n], front[i], back[i], back[(i + 1) % n]))
    p._tag(b, "Steel")
    # raised panels on the face
    cx = sx * HW / 2
    for (zc, h) in ((0.55, 0.7), (1.55, 1.1)):
        p.box((HW * 0.62, 0.012, h), (cx + sx * 0.04, y0 - 0.004, zc), m="Steel", bevel=0.004)
    p.box((HW * 0.9, 0.012, 0.06), (cx, y0 - 0.006, 0.12), m="Brass", bevel=0.004)
    # fangs from the valleys, pointing across the gap
    for i in range(0, len(edge), 2):
        vx, vz = edge[i]
        L = R.uniform(0.16, 0.26)
        p.fang((vx, (y0 + y1) / 2, vz - 0.03), (-sx, 0, R.uniform(-0.3, 0.05)), L, 0.038,
               bend=(0, -0.08, -0.2), segs=5, sides=7)
    parts.append(p.build())

# ---------------------------------------------------------------- jaws
# Gums bulging out of the door head and the sill, full of long fangs.
p = P("Jaws")
for top in (True, False):
    zc = OH - 0.06 if top else 0.1
    rings = []
    for i in range(41):
        x = -HW - 0.02 + (OW + 0.04) * i / 40
        ring = []
        for k in range(12):
            a = 2 * math.pi * k / 12
            r = 1 + 0.25 * noise.noise(Vector((x * 4, k * 0.5, zc)))
            ring.append(Vector((x, 0.42 + math.cos(a) * 0.24 * r, zc + math.sin(a) * 0.12 * r)))
        rings.append(ring)
    p.loft(rings, "Flesh")
    n = 11
    for i in range(n):
        x = -HW + 0.08 + i * (OW - 0.16) / (n - 1) + R.uniform(-0.02, 0.02)
        big = i in (1, n - 2)
        L = R.uniform(0.32, 0.5) * (1.5 if big else 1) if top else R.uniform(0.2, 0.32) * (1.3 if big else 1)
        rad = R.uniform(0.04, 0.06) * (1.3 if big else 1)
        p.fang((x, R.uniform(0.25, 0.3), zc + (-0.08 if top else 0.08)), (0, -0.07, -1 if top else 1), L, rad,
               bend=(0, -0.05, 0))
    # a second, ragged row behind
    for i in range(n - 1):
        x = -HW + 0.14 + i * (OW - 0.28) / (n - 2)
        L = R.uniform(0.15, 0.3)
        p.fang((x, 0.46, zc + (-0.06 if top else 0.06)), (0, -0.1, -1 if top else 1), L, 0.035, bend=(0, -0.1, 0))
parts.append(p.build())

# ---------------------------------------------------------------- throat
# Starts as the car's square doorway and narrows into a ribbed gullet.
p = P("Throat")
rings = []
N_RING, N_SIDE = 46, 48
for i in range(N_RING):
    t = i / (N_RING - 1)
    c = Vector((0.18 * math.sin(t * 2.4), 0.1 + t * 5.0, 1.15 + 0.15 * t - 0.45 * t * t))
    ex = 8 * (1 - t) ** 2 + 2.0
    hw = 0.78 * (1 - t) + 0.5 * t
    hh = 1.26 * (1 - t) + 0.52 * t
    rib = 1 + 0.07 * max(0.0, math.sin(t * 46)) ** 3 * min(1.0, t * 6)
    ring = []
    for k in range(N_SIDE):
        a = 2 * math.pi * k / N_SIDE
        ca, sa = math.cos(a), math.sin(a)
        sxp = math.copysign(abs(ca) ** (2 / ex), ca)
        szp = math.copysign(abs(sa) ** (2 / ex), sa)
        pt = Vector((c.x + sxp * hw * rib, c.y, c.z + szp * hh * rib))
        nz = noise.noise(pt * 2.5) * 0.09 * min(1.0, t * 4 + 0.15)
        pt += Vector((sxp, 0, szp)) * nz
        ring.append(pt)
    rings.append(ring)
throat_verts = p.loft(rings, "Throat", cap0=False, cap1=True)   # build() turns it to face inward
# remains of the car: the handrails, half swallowed, and a lit button panel
for sx in (-1, 1):
    p.tube([(sx * 0.7, 0.25, 0.95), (sx * 0.69, 0.8, 0.97), (sx * 0.62, 1.5, 0.92), (sx * 0.5, 2.0, 0.85)],
           [0.022] * 4, "Brass", sides=8)
p.box((0.04, 0.2, 0.42), (0.72, 0.7, 1.3), m="Brass", bevel=0.01)
# tendons hanging from the roof of the mouth
for i in range(9):
    x = R.uniform(-0.55, 0.55)
    y = R.uniform(0.4, 2.4)
    top = 2.3 - 0.13 * y
    L = R.uniform(0.25, 0.7)
    r = R.uniform(0.018, 0.032)
    pts = [Vector((x + 0.015 * math.sin(k * 1.3 + i), y + 0.02 * k, top + 0.1 - L * k / 6)) for k in range(7)]
    p.tube(pts, [r * (1 - k / 8) for k in range(6)] + [0.0], "Vein", sides=6)
parts.append(p.build(inside="Throat"))

# ---------------------------------------------------------------- tongue
# Lolls out over the sill onto the floor, towards whoever is looking.
p = P("Tongue")
spine = [(0, 2.6, 0.32), (0, 1.9, 0.22), (0.03, 1.2, 0.2), (0, 0.55, 0.16), (-0.04, 0.1, 0.12),
         (-0.02, -0.25, 0.07), (0.05, -0.6, 0.035), (0.1, -0.85, 0.025)]
rings = []
pts = [Vector(s) for s in spine]
# resample
dense = []
for i in range(len(pts) - 1):
    for k in range(6):
        dense.append(pts[i].lerp(pts[i + 1], k / 6))
dense.append(pts[-1])
for i, c in enumerate(dense):
    t = i / (len(dense) - 1)
    w = 0.3 * (1 - t) + 0.17 * t
    th = 0.07 * (1 - t) + 0.035 * t
    ring = []
    for k in range(18):
        a = 2 * math.pi * k / 18
        x = math.cos(a) * w
        z = math.sin(a) * th
        if z > 0:
            z -= 0.03 * math.exp(-(x / (w * 0.3)) ** 2)        # the groove down the middle
        ring.append(c + Vector((x, 0, z)))
    rings.append(ring)
rings.append([dense[-1] + Vector((0.02, -0.06, 0.0))])
p.loft(rings, "Flesh", cap0=True, cap1=False)
parts.append(p.build())

# ---------------------------------------------------------------- fingers
# Long grey fingers reaching round the casing from inside.
p = P("Fingers")
for sx in (-1, 1):
    for j in range(4):
        z = 1.2 + j * 0.15 + (0.05 if sx > 0 else 0)
        L = 1 + 0.15 * (1.5 - abs(j - 1.5))
        # they come out of the gap behind the casing, where the doors slide
        chain = [
            (Vector((sx * 0.7, 0.16, z - 0.03)), 0.026),
            (Vector((sx * 0.72, 0.02, z)), 0.02),
            (Vector((sx * 0.76, -0.1, z + 0.01)), 0.024),        # knuckle, over the casing
            (Vector((sx * (0.84 + 0.04 * L), -0.115, z - 0.01)), 0.016),
            (Vector((sx * (0.9 + 0.06 * L), -0.1, z - 0.05)), 0.019),   # knuckle
            (Vector((sx * (0.95 + 0.08 * L), -0.07, z - 0.11)), 0.012),
        ]
        p.skin([chain], "Skin", sub=1)
        tip = chain[-1][0]
        prev = chain[-2][0]
        p.fang(tip + (tip - prev).normalized() * 0.005, (tip - prev) + Vector((0, 0.03, -0.02)), 0.09, 0.017,
               bend=(0, 0.2, -0.3), m="Nail", segs=4, sides=6)
parts.append(p.build())

# ---------------------------------------------------------------- eyes
# Bloodshot eyeballs bulging out of the hall lanterns and the throat walls.
p = P("Eyes")
INNER_EYES = [(Vector((-0.5, 1.0, 1.95)), 0.09), (Vector((0.48, 1.6, 0.6)), 0.07), (Vector((-0.25, 2.4, 1.75)), 0.06),
              (Vector((0.4, 0.55, 2.05)), 0.07)]
ALL_EYES = [(e, 0.17) for e in EYES] + INNER_EYES
for c, r in ALL_EYES:
    p.sphere(r, c, "Sclera", sub=3)
parts.append(p.build())

p = P("Glow")
for c, r in ALL_EYES:
    p.sphere(r * 0.58, c + Vector((0, -r * 0.78, 0)), "EyeGlow", (1, 0.4, 1), sub=2)
p.sphere(0.04, CALL + Vector((0, -0.035, 0.06)), "ButtonGlow", (1, 0.5, 1), sub=2)
for k in range(4):
    p.sphere(0.022, Vector((0.7, 0.62 + 0.05 * (k % 2), 1.18 + 0.09 * (k // 2))), "ButtonGlow", (0.5, 1, 1), sub=1)
parts.append(p.build(smooth=True))

p = P("Pupils")
for c, r in ALL_EYES:
    p.sphere(r * 0.42, c + Vector((0, -r * 1.02, 0)), "Pupil", (0.22, 0.3, 1.0), sub=2)   # proud of the glow
parts.append(p.build())

# ---------------------------------------------------------------- dial needle
# Symmetric about its hinge so the part's centre is the hinge in Roblox.
p = P("Needle")
p.box((0.018, 0.01, 0.56), DIAL_C + Vector((0, -0.03, 0)), m="Ink")
p.sphere(0.022, DIAL_C + Vector((0, -0.04, 0)), "Brass", (1, 0.5, 1), sub=2)
parts.append(p.build())

for ob in parts:
    tris = sum(len(poly.vertices) - 2 for poly in ob.data.polygons)
    print(f"PART {ob.name}: tris={tris} mats={[m.name for m in ob.data.materials]}")
    assert tris < 20000, ob.name


# ---------------------------------------------------------------- shaders
# Procedural looks for each material, in object space (metres). They are only
# used to bake the textures that ship with the GLB.
class NB:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self._co = None

    def node(self, kind, props=None, **ins):
        n = self.nt.nodes.new(kind)
        for k, v in (props or {}).items():
            setattr(n, k, v)
        for k, v in ins.items():
            self.set(n.inputs[k] if not k.startswith("i") or not k[1:].isdigit() else n.inputs[int(k[1:])], v)
        return n

    def set(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.nt.links.new(v, sock)
        elif isinstance(v, bpy.types.Node):
            self.nt.links.new(v.outputs[0], sock)
        else:
            if isinstance(v, (int, float)) and hasattr(sock, "default_value") and hasattr(sock.default_value, "__len__"):
                v = (v,) * len(sock.default_value)
            elif isinstance(v, tuple) and len(v) == 3 and len(sock.default_value) == 4:
                v = (*v, 1.0)
            sock.default_value = v

    @property
    def co(self):
        if not self._co:
            self._co = self.node("ShaderNodeTexCoord").outputs["Object"]
        return self._co

    def map(self, scale=(1, 1, 1), rot=(0, 0, 0), vec=None):
        return self.node("ShaderNodeMapping", Vector=vec or self.co, Scale=scale, Rotation=rot).outputs[0]

    def noise(self, scale, detail=4.0, rough=0.55, vec=None, distort=0.0):
        return self.node("ShaderNodeTexNoise", Vector=vec or self.co, Scale=scale, Detail=detail, Roughness=rough,
                         Distortion=distort)

    def voronoi(self, scale, vec=None, feature="F1", rnd=1.0):
        return self.node("ShaderNodeTexVoronoi", {"feature": feature}, Vector=vec or self.co, Scale=scale, Randomness=rnd)

    def ramp(self, fac, stops):
        n = self.node("ShaderNodeValToRGB", Fac=fac)
        els = n.color_ramp.elements
        while len(els) > 2:
            els.remove(els[-1])
        for i, (pos, col_) in enumerate(stops):
            e = els[i] if i < 2 else els.new(pos)
            e.position = pos
            e.color = (*col_, 1) if len(col_) == 3 else col_
        return n.outputs["Color"]

    def mask(self, fac, a, b):
        """0 below a, 1 above b (a > b flips it)."""
        lo, hi, flip = (a, b, False) if a < b else (b, a, True)
        n = self.node("ShaderNodeMapRange", Value=fac)
        n.inputs["From Min"].default_value = lo
        n.inputs["From Max"].default_value = hi
        n.inputs["To Min"].default_value = 1.0 if flip else 0.0
        n.inputs["To Max"].default_value = 0.0 if flip else 1.0
        return n.outputs[0]

    def math(self, op, a, b=0.0, clamp=True):
        n = self.node("ShaderNodeMath", {"operation": op, "use_clamp": clamp})
        self.set(n.inputs[0], a)
        self.set(n.inputs[1], b)
        return n.outputs[0]

    def mul(self, *xs):
        out = xs[0]
        for x in xs[1:]:
            out = self.math("MULTIPLY", out, x)
        return out

    def mix(self, fac, a, b, blend="MIX"):
        n = self.node("ShaderNodeMix", {"data_type": "RGBA", "blend_type": blend, "clamp_result": True})
        self.set(n.inputs[0], fac)
        self.set(n.inputs[6], a)
        self.set(n.inputs[7], b)
        return n.outputs[2]

    def fmix(self, fac, a, b):
        n = self.node("ShaderNodeMix", {"data_type": "FLOAT"})
        self.set(n.inputs[0], fac)
        self.set(n.inputs[2], a)
        self.set(n.inputs[3], b)
        return n.outputs[0]

    def xyz(self, vec=None):
        return self.node("ShaderNodeSeparateXYZ", Vector=vec or self.co).outputs

    def ao(self, dist=0.05):
        n = self.node("ShaderNodeAmbientOcclusion", {"samples": 16, "only_local": True}, Distance=dist)
        return n.outputs["AO"]

    def fac(self, n):
        return n.outputs["Fac"] if "Fac" in n.outputs else n.outputs[0]


def lc(r, g, b):
    return (lin(r), lin(g), lin(b))


def sh_tile(n):
    x, y, z = n.xyz()
    v = n.map(rot=(math.pi / 2, 0, 0))
    brick = n.node("ShaderNodeTexBrick", {"offset": 0.0}, Vector=v, Color1=lc(196, 186, 160), Color2=lc(176, 168, 140),
                   Mortar=lc(70, 64, 56), Scale=1.0, **{"Mortar Size": 0.004})
    brick.inputs["Brick Width"].default_value = 0.15
    brick.inputs["Row Height"].default_value = 0.15
    base = brick.outputs["Color"]
    grout = brick.outputs["Fac"]
    ax = n.math("ABSOLUTE", x)
    near = n.mask(ax, 1.7, 0.7)
    low = n.mask(z, 0.8, 0.0)
    grime = n.mul(n.mask(n.fac(n.noise(2.5, 8, 0.6)), 0.4, 0.75), 0.85)
    col_ = n.mix(n.math("MAXIMUM", grime, n.mul(low, 0.7)), base, lc(52, 40, 28), "MULTIPLY")
    cracks = n.mask(n.node("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=n.co, Scale=3.5).outputs[0], 0.012, 0.0)
    cracks = n.mul(cracks, n.mask(n.fac(n.noise(1.2, 2)), 0.45, 0.6))
    col_ = n.mix(cracks, col_, lc(30, 24, 20))
    streak = n.mask(n.fac(n.noise(1.0, 6, 0.6, vec=n.map((22, 22, 1.4)))), 0.5, 0.62)
    # water stains and soot spreading from the doorway (no blood)
    stain = n.math("MAXIMUM", n.mul(n.mask(n.fac(n.noise(5, 5, 0.6)), 0.56, 0.6), near),
                   n.mul(streak, near, n.mask(z, 0.6, 2.4)))
    col_ = n.mix(n.mul(stain, 0.85), col_, lc(38, 30, 24))
    rough = n.fmix(grime, 0.55, 0.85)
    height = n.math("SUBTRACT", n.mul(n.fac(n.noise(40, 4)), 0.15), n.math("ADD", n.mul(grout, 0.6), cracks))
    return dict(color=col_, rough=rough, metal=0.0, height=height, bump=0.35)


def sh_floor(n):
    x, y, z = n.xyz()
    brick = n.node("ShaderNodeTexBrick", {"offset": 0.0}, Vector=n.co, Color1=lc(70, 74, 64), Color2=lc(150, 140, 118),
                   Mortar=lc(30, 28, 26), Scale=1.0, **{"Mortar Size": 0.006})
    brick.inputs["Brick Width"].default_value = 0.3
    brick.inputs["Row Height"].default_value = 0.3
    grime = n.mask(n.fac(n.noise(1.8, 8, 0.65)), 0.35, 0.75)
    col_ = n.mix(n.mul(grime, 0.9), brick.outputs["Color"], lc(30, 24, 18), "MULTIPLY")
    pool = n.mul(n.mask(n.math("ABSOLUTE", x), 0.9, 0.3), n.mask(y, -1.3, -0.2))
    smear = n.mask(n.fac(n.noise(1.0, 6, 0.6, vec=n.map((14, 1.2, 14)))), 0.48, 0.58)
    # a dark, damp patch and scuffs in front of the doors (no blood)
    wet = n.math("MAXIMUM", n.mul(pool, n.mask(n.fac(n.noise(3, 4)), 0.4, 0.5)),
                 n.mul(smear, n.mask(n.math("ABSOLUTE", x), 1.2, 0.4)))
    col_ = n.mix(n.mul(wet, 0.7), col_, lc(24, 22, 20))
    rough = n.fmix(wet, n.fmix(grime, 0.5, 0.9), 0.2)
    height = n.math("SUBTRACT", n.mul(n.fac(n.noise(30, 4)), 0.2), n.mul(brick.outputs["Fac"], 0.7))
    return dict(color=col_, rough=rough, metal=0.0, height=height, bump=0.4)


def sh_brass(n):
    tarnish = n.mask(n.fac(n.noise(7, 8, 0.6)), 0.42, 0.7)
    cav = n.math("SUBTRACT", 1.0, n.ao(0.04))
    patina = n.math("MAXIMUM", n.mul(tarnish, 0.8), n.mul(cav, 1.5))
    scratch = n.mask(n.fac(n.noise(2, 2, 0.5, vec=n.map((60, 60, 2)))), 0.62, 0.66)
    col_ = n.mix(patina, lc(176, 132, 62), lc(46, 44, 26))
    col_ = n.mix(n.mul(scratch, 0.6), col_, lc(220, 190, 120))
    return dict(color=col_, rough=n.fmix(patina, 0.28, 0.75), metal=n.fmix(patina, 0.95, 0.35),
                height=n.mul(n.fac(n.noise(25, 6)), 0.4), bump=0.15)


def sh_steel(n):
    x, y, z = n.xyz()
    brushed = n.fac(n.noise(1, 3, 0.5, vec=n.map((260, 260, 2))))
    col_ = n.mix(brushed, lc(96, 98, 102), lc(150, 152, 156))
    rust = n.mask(n.fac(n.noise(3.5, 10, 0.65)), 0.55, 0.64)
    rust = n.math("MAXIMUM", rust, n.mul(n.mask(z, 0.45, 0.05), n.mask(n.fac(n.noise(6, 6)), 0.4, 0.5)))
    col_ = n.mix(rust, col_, n.ramp(n.fac(n.noise(12, 6)), [(0.3, lc(90, 36, 14)), (0.7, lc(40, 18, 10))]))
    edge = n.mask(n.math("ABSOLUTE", x), 0.32, 0.04)
    streak = n.mask(n.fac(n.noise(1, 6, 0.6, vec=n.map((26, 26, 1.1)))), 0.46, 0.56)
    # oily grime and bright scratches where the torn edges meet (no blood)
    grease = n.mul(edge, n.math("MAXIMUM", streak, n.mask(n.math("ABSOLUTE", x), 0.12, 0.04)))
    col_ = n.mix(n.mul(grease, 0.8), col_, lc(26, 24, 22))
    dents = n.fac(n.noise(2.2, 3))
    return dict(color=col_, rough=n.fmix(grease, n.fmix(rust, 0.32, 0.85), 0.5),
                metal=n.fmix(rust, 0.9, 0.2),
                height=n.math("ADD", n.mul(dents, 0.8), n.mul(rust, 0.3)), bump=0.3)


def flesh_common(n, dark=1.0):
    warp = n.node("ShaderNodeTexNoise", Vector=n.co, Scale=3.0, Detail=2.0).outputs["Color"]
    v = n.node("ShaderNodeMix", {"data_type": "VECTOR"})
    n.set(v.inputs[0], 0.25)
    n.set(v.inputs[4], n.co)
    n.set(v.inputs[5], warp)
    veins = n.mask(n.node("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=v.outputs[1], Scale=7).outputs[0], 0.025, 0.0)
    mott = n.fac(n.noise(6, 6, 0.6))
    col_ = n.ramp(mott, [(0.3, lc(150, 26, 38)), (0.75, lc(70, 6, 14))])
    col_ = n.mix(n.mul(veins, 0.8), col_, lc(40, 2, 24))
    col_ = n.mix(n.mul(n.math("SUBTRACT", 1.0, n.ao(0.12)), 1.2), col_, lc(14, 0, 2))
    height = n.math("ADD", n.mul(n.fac(n.noise(14, 6, 0.6)), 0.6), n.mul(veins, 0.5))
    return col_, height


def sh_flesh(n):
    col_, height = flesh_common(n)
    return dict(color=col_, rough=n.fmix(n.fac(n.noise(9, 3)), 0.12, 0.35), metal=0.0, height=height, bump=0.35)


def sh_throat(n):
    x, y, z = n.xyz()
    col_, height = flesh_common(n)
    depth = n.mask(y, 4.0, 0.3)
    col_ = n.mix(n.math("SUBTRACT", 1.0, depth), col_, lc(6, 0, 1))
    return dict(color=col_, rough=0.15, metal=0.0, height=height, bump=0.45)


def sh_vein(n):
    col_ = n.ramp(n.fac(n.noise(10, 4)), [(0.35, lc(70, 40, 78)), (0.7, lc(22, 12, 28))])
    return dict(color=col_, rough=0.22, metal=0.0, height=n.fac(n.noise(30, 4)), bump=0.2)


def sh_tooth(n):
    cav = n.math("SUBTRACT", 1.0, n.ao(0.06))
    stain = n.mask(n.fac(n.noise(9, 6, 0.6)), 0.5, 0.72)
    col_ = n.mix(stain, lc(226, 212, 172), lc(150, 116, 60))
    col_ = n.mix(n.mul(cav, 1.6), col_, lc(70, 34, 20))
    cracks = n.mask(n.node("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=n.co, Scale=40).outputs[0], 0.02, 0.0)
    col_ = n.mix(n.mul(cracks, 0.5), col_, lc(90, 70, 40))
    return dict(color=col_, rough=n.fmix(stain, 0.25, 0.5), metal=0.0, height=n.mul(cracks, -1.0), bump=0.2)


def sh_skin(n):
    mott = n.fac(n.noise(8, 6, 0.6))
    col_ = n.ramp(mott, [(0.3, lc(150, 152, 132)), (0.7, lc(104, 92, 100))])
    col_ = n.mix(n.mul(n.math("SUBTRACT", 1.0, n.ao(0.05)), 1.5), col_, lc(40, 26, 30))
    wr = n.node("ShaderNodeTexWave", {"wave_type": "RINGS"}, Vector=n.co, Scale=60, Distortion=6)
    return dict(color=col_, rough=0.55, metal=0.0, height=n.mul(wr.outputs["Fac"], 0.5), bump=0.25)


def sh_nail(n):
    col_ = n.ramp(n.fac(n.noise(30, 4)), [(0.3, lc(22, 18, 14)), (0.7, lc(60, 46, 30))])
    return dict(color=col_, rough=0.25, metal=0.0, height=n.fac(n.noise(60, 2)), bump=0.2)


def sh_sclera(n):
    nrm = n.node("ShaderNodeNewGeometry").outputs["Normal"]
    back = n.mask(n.xyz(nrm)[1], -0.75, 0.4)          # veins thicken towards the back of the ball
    warp = n.node("ShaderNodeTexNoise", Vector=n.co, Scale=12, Detail=3).outputs["Color"]
    v = n.node("ShaderNodeMix", {"data_type": "VECTOR"})
    n.set(v.inputs[0], 0.35)
    n.set(v.inputs[4], n.co)
    n.set(v.inputs[5], warp)
    veins = n.mask(n.node("ShaderNodeTexVoronoi", {"feature": "DISTANCE_TO_EDGE"}, Vector=v.outputs[1], Scale=40).outputs[0], 0.035, 0.0)
    veins = n.mul(veins, n.fmix(back, 0.25, 1.0))
    col_ = n.mix(n.mul(back, 0.6), lc(236, 226, 206), lc(220, 140, 120))
    col_ = n.mix(veins, col_, lc(170, 10, 10))
    return dict(color=col_, rough=0.08, metal=0.0, height=veins, bump=0.15)


def sh_dial(n):
    stain = n.mask(n.fac(n.noise(5, 6, 0.6)), 0.45, 0.75)
    return dict(color=n.mix(stain, lc(226, 214, 180), lc(120, 96, 60)), rough=0.6, metal=0.0)


def sh_flat(rgb, rough, metal=0.0):
    return lambda n: dict(color=lc(*rgb), rough=rough, metal=metal)


SHADERS = {"Tile": sh_tile, "Floor": sh_floor, "Brass": sh_brass, "Steel": sh_steel, "Flesh": sh_flesh,
           "Throat": sh_throat, "Vein": sh_vein, "Tooth": sh_tooth, "Skin": sh_skin, "Nail": sh_nail,
           "Sclera": sh_sclera, "DialFace": sh_dial, "Ink": sh_flat((28, 24, 20), 0.6),
           "Cable": sh_flat((30, 30, 32), 0.45, 0.8)}
WIRING = {}


def build_shaders():
    for name, fn in SHADERS.items():
        mat = MATS[name]
        n = NB(mat)
        r = fn(n)
        out = n.node("ShaderNodeOutputMaterial")
        bsdf = n.node("ShaderNodeBsdfPrincipled")
        n.set(bsdf.inputs["Base Color"], r["color"])
        n.set(bsdf.inputs["Roughness"], r["rough"])
        n.set(bsdf.inputs["Metallic"], r["metal"])
        if r.get("height") is not None:
            bump = n.node("ShaderNodeBump", Strength=r.get("bump", 0.3), Distance=0.004, Height=r["height"])
            n.set(bsdf.inputs["Normal"], bump.outputs["Normal"])
        mr = n.node("ShaderNodeCombineColor", Red=1.0)
        n.set(mr.inputs["Green"], r["rough"])
        n.set(mr.inputs["Blue"], r["metal"])
        emit = n.node("ShaderNodeEmission", Strength=1.0)
        n.nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
        WIRING[name] = dict(nb=n, out=out, bsdf=bsdf, emit=emit, color=r["color"], mr=mr.outputs[0])


def wire(name, mode):
    w = WIRING[name]
    n = w["nb"]
    if mode == "NORMAL":
        n.nt.links.new(w["bsdf"].outputs[0], w["out"].inputs["Surface"])
    else:
        n.set(w["emit"].inputs["Color"], w["color"] if mode == "COLOR" else w["mr"])
        n.nt.links.new(w["emit"].outputs[0], w["out"].inputs["Surface"])


# ---------------------------------------------------------------- bake
BAKE_SIZE = {"Frame": 1024, "Veins": 512, "DoorL": 1024, "DoorR": 1024, "Jaws": 1024, "Throat": 1024,
             "Tongue": 512, "Fingers": 512, "Eyes": 512}
TEXDIR = os.path.join(OUT, "textures")


def select_only(ob):
    for o in scn.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def bake_part(ob, size):
    select_only(ob)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode='OBJECT')
    names = [m.name[3:] for m in ob.data.materials]
    imgs = {}
    for kind in ("COLOR", "MR", "NORMAL"):
        img = bpy.data.images.new(f"{ob.name}_{kind}", size, size, alpha=False)
        if kind != "COLOR":
            img.colorspace_settings.name = "Non-Color"
        holders = []
        for nm in names:
            wire(nm, kind)
            t = WIRING[nm]["nb"].node("ShaderNodeTexImage")
            t.image = img
            WIRING[nm]["nb"].nt.nodes.active = t
            holders.append((nm, t))
        if kind == "NORMAL":
            bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT', margin=8, use_clear=True)
        else:
            bpy.ops.object.bake(type='EMIT', margin=8, use_clear=True)
        for nm, t in holders:
            WIRING[nm]["nb"].nt.nodes.remove(t)
        os.makedirs(TEXDIR, exist_ok=True)
        img.filepath_raw = os.path.join(TEXDIR, f"{ob.name}_{kind}.png")
        img.file_format = 'PNG'
        img.save()
        imgs[kind] = img
    for nm in names:
        wire(nm, "NORMAL")
    # one textured material per part, named after it
    mat = bpy.data.materials.new(ob.name)
    try:
        mat.use_nodes = True
    except Exception:
        pass
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = imgs["COLOR"]
    tm = nt.nodes.new("ShaderNodeTexImage"); tm.image = imgs["MR"]
    tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = imgs["NORMAL"]
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nm_ = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tm.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nt.links.new(tn.outputs["Color"], nm_.inputs["Color"])
    nt.links.new(nm_.outputs["Normal"], bsdf.inputs["Normal"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for poly in ob.data.polygons:
        poly.material_index = 0


def bake_all():
    scn.render.engine = 'CYCLES'
    scn.cycles.device = 'CPU'
    scn.cycles.samples = 16
    scn.render.bake.margin = 8
    build_shaders()
    for ob in parts:
        if ob.name in BAKE_SIZE:
            print("BAKING", ob.name, flush=True)
            bake_part(ob, BAKE_SIZE[ob.name])


def export():
    # single-material parts for the rest, so each imports as one MeshPart
    for ob in parts:
        if ob.name == "Needle":
            ob.data.materials.clear()
            ob.data.materials.append(MATS["Ink"])
            for poly in ob.data.polygons:
                poly.material_index = 0
    for o in scn.objects:
        o.select_set(o in parts)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "ElevatorScare.glb"), export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_cameras=False, export_lights=False,
                              export_image_format='AUTO')
    lines = []
    for ob in parts:
        tris = sum(len(poly.vertices) - 2 for poly in ob.data.polygons)
        xs = [v.co for v in ob.data.vertices]
        lo = [round(min(c[i] for c in xs), 3) for i in range(3)]
        hi = [round(max(c[i] for c in xs), 3) for i in range(3)]
        lines.append(f"{ob.name}: tris={tris} min={lo} max={hi} mats={[m.name for m in ob.data.materials]}")
    with open(os.path.join(OUT, "scare_report.txt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))


# ---------------------------------------------------------------- preview
def preview(tag):
    pc = bpy.data.collections.get("BE_Preview") or bpy.data.collections.new("BE_Preview")
    if pc.name not in scn.collection.children:
        scn.collection.children.link(pc)
    def light(name, kind, loc, color, energy, size=0.2, rot=None):
        ob = bpy.data.objects.get(name)
        if not ob:
            ob = bpy.data.objects.new(name, bpy.data.lights.new(name, kind))
            pc.objects.link(ob)
        ob.location = loc
        ob.data.color = color
        ob.data.energy = energy
        if kind == "AREA":
            ob.data.size = size
        else:
            ob.data.shadow_soft_size = size
        if rot:
            ob.rotation_euler = rot
        return ob
    light("Gullet", "POINT", (0, 1.6, 1.2), (1, 0.12, 0.05), 120, 0.3)
    light("Fluoro", "AREA", (0, -1.0, 3.3), (0.8, 0.9, 1.0), 220, 1.2)
    light("Fill", "POINT", (0, -2.2, 1.6), (1, 0.85, 0.75), 25, 0.5)
    cam = bpy.data.objects.get("BE_Cam") or bpy.data.objects.new("BE_Cam", bpy.data.cameras.new("BE_Cam"))
    if cam.name not in pc.objects:
        pc.objects.link(cam)
    scn.camera = cam
    scn.world = scn.world or bpy.data.worlds.new("BE_World")
    scn.world.color = (0.0, 0.0, 0.0)
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scn.render.engine = eng
            break
        except Exception:
            pass
    scn.render.resolution_x, scn.render.resolution_y = 1280, 720
    for m in bpy.data.materials:   # show what Roblox will: no back faces
        m.use_backface_culling = True
    # doors slid open into the wall, as the game shows them before the bite
    doors = [bpy.data.objects[n] for n in ("DoorL", "DoorR")]
    doors[0].location.x, doors[1].location.x = -(HW + 0.02), HW + 0.02
    # lens 15 ~ Roblox's 70 degree vertical field of view
    shots = {"game": ((0, -2.3, 1.6), (0, 1.0, 1.35), 15), "close": ((0.05, -1.0, 1.4), (0, 1.0, 1.2), 15),
             "side": ((-2.2, -2.6, 2.0), (0, 0.3, 1.2), 24)}
    for nm, (loc, look, lens) in shots.items():
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cam.data.lens = lens
        scn.render.filepath = os.path.join(PREVIEW, f"scare_{tag}_{nm}.png")
        bpy.ops.render.render(write_still=True)
    for d in doors:
        d.location.x = 0

if BAKE:
    bake_all()
    preview("baked")
    export()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "ElevatorScare.blend"))
else:
    preview("raw")
print("DONE")
