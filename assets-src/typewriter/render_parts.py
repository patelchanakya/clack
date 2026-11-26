"""Typewriter mechanism parts, each rendered alone so the keyboard can move it.
Same lighting, camera tilt and pixel density as the keys (render_keys.py).
Run: Blender -b -P render_parts.py -- <rawdir> [samples] [part ...]
then: python3 ../composite.py <rawdir> <finaldir>
Every part is centred on the origin; the app positions it by its image centre.
"""
import bpy, math, sys, os
argv = sys.argv[sys.argv.index("--") + 1:]
ONLY = set(argv[2:])
sys.argv = [sys.argv[0], "--", argv[0], argv[1] if len(argv) > 1 else "96", "SKIP"]
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "render_keys.py")).read()
exec(src.split("# ---------------------------------------------------------------- keys")[0])
from mathutils import Vector


def mats():
    return dict(
        steel=mat("Steel", (0.55, 0.56, 0.58), metallic=1.0, rough=0.22),
        dark=mat("Dark", (0.06, 0.06, 0.065), metallic=0.9, rough=0.3),
        chrome=mat("Chrome", (0.7, 0.7, 0.73), metallic=1.0, rough=0.1),
        brass=mat("Nickel", (0.78, 0.76, 0.7), metallic=1.0, rough=0.14),
        black=mat("Bakelite", (0.01, 0.01, 0.012), rough=0.25, coat=1.0, coat_rough=0.05),
        felt=mat("Felt", (0.09, 0.16, 0.1), rough=1.0),
        ribbon_k=mat("RibbonK", (0.02, 0.02, 0.02), rough=0.85),
        ribbon_r=mat("RibbonR", (0.2, 0.012, 0.012), rough=0.8),
    )


def wire(name, pts, r, m, res=4):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.fill_mode = "FULL"
    cu.bevel_depth = r
    cu.bevel_resolution = res
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, c in zip(sp.points, pts):
        p.co = (*c, 1)
    o = bpy.data.objects.new(name, cu)
    o.data.materials.append(m)
    bpy.context.collection.objects.link(o)
    return o


def cyl(r, depth, loc, m, rot=(0, 0, 0), verts=48):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    bpy.ops.object.shade_smooth()
    o.data.materials.append(m)
    return o


def sphere(r, loc, m, sz=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=r, location=loc)
    o = bpy.context.active_object
    o.scale.z = sz
    bpy.ops.object.shade_smooth()
    o.data.materials.append(m)
    return o


def box(size, loc, m, bevel=0.01):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        b = o.modifiers.new("b", "BEVEL")
        b.width = bevel
        b.segments = 3
    o.data.materials.append(m)
    return o


# ---------------------------------------------------------------- parts
def lever(M):
    # key lever wire: uniform along its length so the app stretches it
    return [wire("lever", [(0, -0.6, 0), (0, 0.6, 0)], 0.05, M["steel"])]


def clevis(M):
    # where the lever hooks the key stem: an eye round a pin, and the stem stub
    out = [wire("eye", [(0.11 * math.cos(a), 0.11 * math.sin(a) + 0.02, 0.0)
                        for a in [math.pi / 2 + 2 * math.pi * k / 40 * 0.92 for k in range(41)]], 0.035, M["steel"])]
    out.append(cyl(0.05, 0.3, (0, 0.02, 0), M["chrome"], rot=(0, math.pi / 2, 0)))
    out.append(wire("tail", [(0, 0.13, 0), (0, 0.42, 0)], 0.05, M["steel"]))
    return out


def spring(M):
    # return spring: tight coil with a hook at each end
    pts, turns, L, r = [], 13, 0.7, 0.065
    for k in range(turns * 24 + 1):
        t = k / (turns * 24)
        a = 2 * math.pi * turns * t
        pts.append((r * math.cos(a), -L / 2 + L * t, r * math.sin(a)))
    out = [wire("coil", pts, 0.018, M["steel"], res=2)]
    for s in (-1, 1):
        y0 = s * L / 2
        hook = [(r, y0, 0)] + [(r * math.cos(a), y0 + s * (0.09 + 0.08 * math.sin(a)), 0)
                                for a in [math.pi * k / 16 for k in range(17)]]
        out.append(wire("hook", hook, 0.018, M["steel"], res=2))
    return out


def crank(M):
    # bellcrank: flat dark plate pivoting on a rivet, an arm out to each link
    import bmesh
    me = bpy.data.meshes.new("crank")
    bm = bmesh.new()
    pts = [(-0.08, -0.36), (0.08, -0.36), (0.1, -0.05), (0.38, 0.02), (0.38, 0.16), (-0.02, 0.14), (-0.1, 0.0)]
    vs = [bm.verts.new((x, y, 0)) for x, y in pts]
    f = bm.faces.new(vs)
    bmesh.ops.solidify(bm, geom=[f], thickness=0.05)
    bm.to_mesh(me)
    o = bpy.data.objects.new("crank", me)
    bpy.context.collection.objects.link(o)
    b = o.modifiers.new("b", "BEVEL"); b.width = 0.012; b.segments = 2
    o.data.materials.append(M["dark"])
    return [o, sphere(0.075, (0, 0, 0.05), M["chrome"], 0.5),
            sphere(0.04, (0, -0.3, 0.04), M["chrome"], 0.5), sphere(0.04, (0.32, 0.09, 0.04), M["chrome"], 0.5)]


def slot(M):
    # one block of the typebar segment: slotted, with the pivot wire running through
    out = [box((0.82, 0.34, 0.16), (0, 0, 0), M["dark"], 0.02)]
    out.append(box((0.1, 0.36, 0.1), (0, 0, 0.06), M["black"], 0.0))   # slot
    out.append(cyl(0.03, 0.86, (0, -0.06, 0.09), M["chrome"], rot=(0, math.pi / 2, 0), verts=16))
    return out


def screw(M):
    head = sphere(0.12, (0, 0, 0), M["chrome"], 0.45)
    s = box((0.24, 0.035, 0.08), (0, 0, 0.05), M["dark"], 0)
    s.rotation_euler.z = math.radians(35)
    return [head, s]


def rivet(M):
    return [sphere(0.075, (0, 0, 0), M["steel"], 0.5)]


def bell(M):
    out = [sphere(0.55, (0, 0, 0), M["brass"], 0.42)]
    out.append(sphere(0.12, (0, 0, 0.21), M["chrome"], 0.6))
    out.append(cyl(0.05, 0.08, (0, 0, 0.27), M["dark"], verts=6))
    return out


def hammer(M):
    return [wire("arm", [(0, -0.5, 0), (0, 0.15, 0.02)], 0.03, M["steel"]),
            sphere(0.1, (0, 0.2, 0.04), M["chrome"])]


def bracket(M):
    # space bar bracket: a steel strap that runs back from under the bar and ends in an
    # open hook round the bar's front edge, seen from above as a J
    pts = [(0, 0.75, 0.0), (0, -0.35, 0.0)] + [(0.14 - 0.14 * math.cos(a), -0.35 - 0.16 * math.sin(a), 0.0)
                                              for a in [math.pi * k / 16 for k in range(17)]] + [(0.28, -0.2, 0.0)]
    o = wire("strap", pts, 0.045, M["steel"], res=4)
    o.scale.z = 0.55
    return [o, sphere(0.07, (0, 0.6, 0.03), M["chrome"], 0.5), sphere(0.05, (0, 0.2, 0.03), M["chrome"], 0.5)]


def vibrator(M):
    # ribbon vibrator: a thin fork that pops up to the printing point on each strike
    u = [(-0.3, 0.3, 0), (-0.3, -0.12, 0)] + [(-0.3 * math.cos(math.pi * k / 16), -0.12 - 0.12 * math.sin(math.pi * k / 16), 0) for k in range(17)] + [(0.3, 0.3, 0)]
    return [wire("fork", u, 0.04, M["dark"]), wire("stem", [(0, -0.24, 0), (0, -0.6, 0)], 0.04, M["dark"])]


def ribbon(M):
    # two-tone ribbon, uniform along x so the app stretches it
    return [box((1.6, 0.1, 0.012), (0, 0.05, 0), M["ribbon_k"], 0), box((1.6, 0.1, 0.012), (0, -0.05, 0), M["ribbon_r"], 0)]


def guide(M):
    # type guide: chrome card holder with the notch the slugs strike into
    out = [box((0.6, 0.12, 0.05), (0, 0, 0), M["chrome"], 0.015)]
    out.append(box((0.12, 0.14, 0.06), (0, 0.02, 0.02), M["black"], 0))
    out.append(box((0.04, 0.3, 0.04), (-0.26, -0.18, 0), M["chrome"], 0.01))
    out.append(box((0.04, 0.3, 0.04), (0.26, -0.18, 0), M["chrome"], 0.01))
    return out


def crlever(M):
    # carriage return lever: chrome arm bent up at the end
    pts = [(-0.7, 0, 0), (0.2, 0.05, 0.03), (0.55, 0.2, 0.12), (0.7, 0.42, 0.2)]
    o = wire("arm", pts, 0.07, M["chrome"], res=6)
    o.data.bevel_mode = "ROUND"
    o.scale.y = 0.75
    return [o, cyl(0.12, 0.08, (-0.7, 0, -0.02), M["dark"]), sphere(0.06, (-0.7, 0, 0.04), M["chrome"], 0.5)]


def ratchet(M):
    import bmesh
    me = bpy.data.meshes.new("wheel")
    bm = bmesh.new()
    n, vs = 22, []
    for k in range(n * 2):
        a = 2 * math.pi * k / (n * 2)
        r = 0.32 if k % 2 == 0 else 0.26
        vs.append(bm.verts.new((r * math.cos(a), r * math.sin(a), 0)))
    f = bm.faces.new(vs)
    bmesh.ops.solidify(bm, geom=[f], thickness=0.06)
    bm.to_mesh(me)
    o = bpy.data.objects.new("wheel", me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(M["steel"])
    return [o, cyl(0.1, 0.1, (0, 0, 0.02), M["dark"]), sphere(0.05, (0, 0, 0.07), M["chrome"], 0.5)]


def stop(M):
    # margin stop: a small sliding block on the scale rail
    return [box((0.16, 0.2, 0.12), (0, 0, 0), M["dark"], 0.02), box((0.04, 0.24, 0.02), (0, 0, 0.07), M["chrome"], 0)]


# name: (builder, width, height in units, ground z)
PARTS = {
    "lever": (lever, 0.4, 1.0, -0.35),
    "clevis": (clevis, 0.6, 1.0, -0.35),
    "spring": (spring, 0.4, 1.2, -0.3),
    "crank": (crank, 1.0, 1.0, -0.3),
    "slot": (slot, 1.0, 0.6, -0.15),
    "screw": (screw, 0.4, 0.4, -0.06),
    "rivet": (rivet, 0.3, 0.3, -0.04),
    "bell": (bell, 1.5, 1.4, -0.24),
    "hammer": (hammer, 0.5, 1.0, -0.2),
    "bracket": (bracket, 0.6, 1.4, -0.3),
    "vibrator": (vibrator, 0.9, 1.1, -0.2),
    "ribbon": (ribbon, 1.2, 0.4, -0.1),
    "guide": (guide, 0.9, 0.7, -0.1),
    "crlever": (crlever, 1.8, 1.0, -0.4),
    "ratchet": (ratchet, 0.9, 0.9, -0.15),
    "stop": (stop, 0.4, 0.45, -0.1),
}

for name, (build, w, h, gz) in PARTS.items():
    if ONLY and name not in ONLY:
        continue
    reset()
    lights()
    bpy.data.objects["Glint"].hide_render = True
    camera(w, h)
    M = mats()
    three_pass(lambda: build(M), gz, os.path.join(OUT, f"tw_{name}"))
