"""Render the Cash Register (No. 03) assets. Run:
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_parts.py -- <rawdir> <finaldir> [samples] [only,parts]

Writes three-pass renders (<name>_lit/_bare/_obj, plus _glint for keys) to <rawdir>, and
single-pass tiles straight to <finaldir>. Then: python3 assets-src/composite.py <rawdir> <finaldir>.
(build.sh does both.)

Units: 1 unit = half a key face (KeyRenderer `unit`). PPU 72 px per unit. Keys and the key
bank are seen from a 34 degree tilt (so the plunger stems show below the caps); the display
window, flags, bell and crank stand upright and are seen face-on. The light rig is defined in
screen terms (light from the top left, a little behind) and rotated with each camera, so
upright and sloped parts are lit alike. Tiles use sun lamps and a direction-only world so
every column of pixels is lit the same and the tile repeats without a seam.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RAW = argv[0] if argv else "/tmp/cr_raw"
FINAL = argv[1] if len(argv) > 1 else "/tmp/cr_final"
SAMPLES = int(argv[2]) if len(argv) > 2 else 160
ONLY = set(argv[3].split(",")) if len(argv) > 3 and argv[3] else None
os.makedirs(RAW, exist_ok=True)
os.makedirs(FINAL, exist_ok=True)

PPU = 72
KB_TILT = 34.0          # key bank camera tilt from straight down
PLATE = 2.3             # key face height above the key-bank plate
TRAVEL = 0.65           # plunger travel in the "down" render
EXPOSURE = -0.35

# ---------------------------------------------------------------- scene
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = "GPU"
    except Exception as e:
        print("GPU unavailable", e)
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "8"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = EXPOSURE
    return sc


def rig_rot(tilt):
    """Lights are authored for the key bank camera; rotate them with other cameras."""
    return Matrix.Rotation(math.radians(tilt - KB_TILT), 3, "X")


KEY_DIR = Vector((-1.8, 2.6, 9.0)).normalized()     # sun: behind-left, high
FILL_DIR = Vector((5.0, -4.0, 4.0)).normalized()
GLINT_DIR = Vector((-0.28, 0.56, 0.83)).normalized()  # camera mirror direction off a level face
SHEEN_DIR = Vector((-0.6, -0.1, 0.8)).normalized()    # broad window over the left shoulder


def world(tilt, base=0.35, glint=0.0, sheen=1.0):
    """Direction-only world: grey gradient (brighter overhead) plus two soft 'windows'."""
    R = rig_rot(tilt)
    w = bpy.data.worlds.new("W")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    N = nt.nodes
    L = nt.links
    bg = N["Background"]
    tc = N.new("ShaderNodeTexCoord")
    up = R @ Vector((0, 0, 1))

    def dot(v):
        d = N.new("ShaderNodeVectorMath")
        d.operation = "DOT_PRODUCT"
        L.new(tc.outputs["Generated"], d.inputs[0])
        d.inputs[1].default_value = v
        return d.outputs["Value"]

    def ramp(x, a, b):
        m = N.new("ShaderNodeMapRange")
        m.clamp = True
        L.new(x, m.inputs["Value"])
        m.inputs["From Min"].default_value = a
        m.inputs["From Max"].default_value = b
        return m.outputs["Result"]

    def mul(x, k):
        m = N.new("ShaderNodeMath")
        m.operation = "MULTIPLY"
        L.new(x, m.inputs[0])
        m.inputs[1].default_value = k
        return m.outputs[0]

    def add(a, b):
        m = N.new("ShaderNodeMath")
        m.operation = "ADD"
        L.new(a, m.inputs[0])
        L.new(b, m.inputs[1])
        return m.outputs[0]

    grad = mul(ramp(dot(up), -0.4, 1.0), base)
    g = mul(ramp(dot(R @ GLINT_DIR), 0.975, 0.993), glint)
    s = mul(ramp(dot(R @ SHEEN_DIR), 0.80, 0.95), sheen)
    total = add(add(grad, g), s)
    # camera rays see black: the softboxes exist only in reflections
    lp = N.new("ShaderNodeLightPath")
    inv = N.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    L.new(lp.outputs["Is Camera Ray"], inv.inputs[1])
    m = N.new("ShaderNodeMath")
    m.operation = "MULTIPLY"
    L.new(total, m.inputs[0])
    L.new(inv.outputs[0], m.inputs[1])
    L.new(m.outputs[0], bg.inputs["Strength"])
    bg.inputs["Color"].default_value = (1.0, 0.98, 0.95, 1)


def suns(tilt, key=3.2, fill=0.7):
    R = rig_rot(tilt)
    out = []
    for name, d, e, ang, shadow in (("Key", KEY_DIR, key, 7.0, True), ("Fill", FILL_DIR, fill, 30.0, False)):
        ld = bpy.data.lights.new(name, "SUN")
        ld.energy = e
        ld.angle = math.radians(ang)
        try:
            ld.use_shadow = shadow
            ld.cycles.cast_shadow = shadow
        except Exception:
            pass
        o = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(o)
        o.rotation_euler = (R @ d).to_track_quat("Z", "Y").to_euler()
        out.append(o)
    return out


def camera(tilt, x0, x1, u0, u1):
    """Ortho camera framing screen-x [x0,x1] and screen-up [u0,u1] (units)."""
    t = math.radians(tilt)
    up = Vector((0, math.cos(t), math.sin(t)))
    back = Vector((0, -math.sin(t), math.cos(t)))
    w, h = x1 - x0, u1 - u0
    c = Vector(((x0 + x1) / 2, 0, 0)) + up * ((u0 + u1) / 2)
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w, h)
    cd.clip_end = 200
    cam = bpy.data.objects.new("Cam", cd)
    cam.location = c + back * 40
    cam.rotation_euler = (t, 0, 0)
    bpy.context.collection.objects.link(cam)
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x = round(w * PPU)
    sc.render.resolution_y = round(h * PPU)
    sc.render.resolution_percentage = 100


# ---------------------------------------------------------------- materials
def principled(name, base, metallic=0.0, rough=0.4, coat=0.0, coat_rough=0.05):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*base, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    if coat:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = coat_rough
    return m, p


def _noise(nt, scale, detail=3.0):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    return n


def _bump(nt, p, height, strength):
    b = nt.nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = strength
    nt.links.new(height, b.inputs["Height"])
    nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return b


def brass(name="Brass", patina=1.0):
    """Cast brass: fine casting grain, polished highs, dark patina gathered in recesses (AO)."""
    m, p = principled(name, (0.58, 0.37, 0.12), metallic=1.0, rough=0.3)
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    grain = _noise(nt, 90.0, 4.0)
    _bump(nt, p, grain.outputs["Fac"], 0.06)
    ao = N.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.18
    ao.samples = 16
    cr = N.new("ShaderNodeValToRGB")         # 0 = recess, 1 = open surface
    cr.color_ramp.elements[0].position = 0.45
    cr.color_ramp.elements[1].position = 0.97
    L.new(ao.outputs["AO"], cr.inputs["Fac"])
    inv = N.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    L.new(cr.outputs["Color"], inv.inputs[1])
    amt = N.new("ShaderNodeMath")
    amt.operation = "MULTIPLY"
    amt.inputs[1].default_value = patina
    L.new(inv.outputs[0], amt.inputs[0])
    mixc = N.new("ShaderNodeMix")
    mixc.data_type = "RGBA"
    L.new(amt.outputs[0], mixc.inputs["Factor"])
    mixc.inputs["A"].default_value = (0.58, 0.37, 0.12, 1)
    mixc.inputs["B"].default_value = (0.07, 0.075, 0.035, 1)
    L.new(mixc.outputs["Result"], p.inputs["Base Color"])
    met = N.new("ShaderNodeMapRange")
    L.new(amt.outputs[0], met.inputs["Value"])
    met.inputs["To Min"].default_value = 1.0
    met.inputs["To Max"].default_value = 0.15
    L.new(met.outputs["Result"], p.inputs["Metallic"])
    rgh = N.new("ShaderNodeMapRange")
    L.new(amt.outputs[0], rgh.inputs["Value"])
    rgh.inputs["To Min"].default_value = 0.26
    rgh.inputs["To Max"].default_value = 0.85
    L.new(rgh.outputs["Result"], p.inputs["Roughness"])
    return m


def nickel(name="Nickel", rough=0.13):
    m, p = principled(name, (0.70, 0.69, 0.66), metallic=1.0, rough=rough)
    n = _noise(m.node_tree, 140.0, 2.0)
    _bump(m.node_tree, p, n.outputs["Fac"], 0.02)
    return m


def ivory(name, col):
    m, p = principled(name, col, rough=0.42, coat=1.0, coat_rough=0.04)
    nt = m.node_tree
    p.inputs["Subsurface Weight"].default_value = 0.12
    p.inputs["Subsurface Radius"].default_value = (0.6, 0.4, 0.25)
    p.inputs["Subsurface Scale"].default_value = 0.05
    # celluloid mottling: faint grain streaks
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = 3.0
    wave.inputs["Distortion"].default_value = 9.0
    wave.inputs["Detail"].default_value = 4.0
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["Factor"].default_value = 0.0
    fac = nt.nodes.new("ShaderNodeMath")
    fac.operation = "MULTIPLY"
    fac.inputs[1].default_value = 0.35
    nt.links.new(wave.outputs["Fac"], fac.inputs[0])
    nt.links.new(fac.outputs[0], mix.inputs["Factor"])
    mix.inputs["A"].default_value = (*col, 1)
    mix.inputs["B"].default_value = (col[0] * 0.9, col[1] * 0.86, col[2] * 0.78, 1)
    nt.links.new(mix.outputs["Result"], p.inputs["Base Color"])
    return m


def felt(name="Felt", col=(0.012, 0.032, 0.018)):
    m, p = principled(name, col, rough=1.0)
    p.inputs["Sheen Weight"].default_value = 0.8
    p.inputs["Sheen Tint"].default_value = (0.4, 0.6, 0.45, 1)
    n = _noise(m.node_tree, 260.0, 6.0)
    _bump(m.node_tree, p, n.outputs["Fac"], 0.25)
    return m


def plain(name, col, rough=0.9):
    return principled(name, col, rough=rough)[0]


def ground(z=None, y=None, col=(0.8, 0.8, 0.8)):
    if y is None:
        bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, z))
    else:
        bpy.ops.mesh.primitive_plane_add(size=120, location=(0, y, 0), rotation=(math.pi / 2, 0, 0))
    g = bpy.context.active_object
    g.name = "Ground"
    g.data.materials.append(plain("Ground", col, 1.0))
    return g


# ---------------------------------------------------------------- geometry
def lathe(name, profile, mat, segs=128, loc=(0, 0, 0), radial=None, axis="Z"):
    """Revolve (r, h) points about an axis. `radial(angle)` scales r (petals, knurls)."""
    bm = bmesh.new()
    rings = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        f = radial(a) if radial else 1.0
        ring = []
        for r, h in profile:
            x, y = r * f * math.cos(a), r * f * math.sin(a)
            co = (x, y, h) if axis == "Z" else (x, -h, y)    # "Y": faces the viewer (-y)
            ring.append(bm.verts.new(co))
        rings.append(ring)
    for i in range(segs):
        a, b = rings[i], rings[(i + 1) % segs]
        for k in range(len(profile) - 1):
            bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.location = loc
    bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    smooth(o)
    return o


def smooth(o, angle=40):
    """Smooth across shallow edges, sharp across corners (boxes stay flat-faced)."""
    o.data.set_sharp_from_angle(angle=math.radians(angle))


def box(name, size, loc, mat, bevel=0.02, segs=3, rot=(0, 0, 0)):
    """Box built from data (no operators, so nothing else in the scene is touched)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    if bevel:
        b = o.modifiers.new("bev", "BEVEL")
        b.width = bevel
        b.segments = segs
    me.materials.append(mat)
    smooth(o, 35)
    return o


def cyl(name, r, depth, loc, mat, rot=(0, 0, 0), verts=64, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    if bevel:
        b = o.modifiers.new("bev", "BEVEL")
        b.width = bevel
        b.segments = 3
    o.data.materials.append(mat)
    smooth(o, 35)
    return o


def sphere(name, r, loc, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=r, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    smooth(o, 80)
    return o


def screw(loc, mat, r=0.11, axis="Z", slot_angle=0.6):
    """Domed slotted screw head."""
    prof = [(0.001, 0.07), (r * 0.5, 0.065), (r * 0.85, 0.045), (r, 0.015), (r, 0.0)]
    s = lathe("Screw", prof, mat, segs=48, axis=axis)
    s.location = loc
    slot = box("Slot", (r * 2.2, 0.025, 0.08) if axis == "Z" else (r * 2.2, 0.08, 0.025),
               loc, plain("SlotDark", (0.02, 0.015, 0.01)), bevel=0)
    slot.location = loc   # set explicitly: the operator's location doesn't survive here
    if axis == "Z":
        slot.location.z += 0.07
        slot.rotation_euler = (0, 0, slot_angle)
    else:
        slot.location.y -= 0.07
        slot.rotation_euler = (0, slot_angle, 0)
    return [s, slot]


def rosette(name, r, loc, mat, petals=8, axis="Z", h=0.09):
    prof = [(0.001, h), (r * 0.25, h * 0.95), (r * 0.35, h * 0.7), (r * 0.42, h * 0.75),
            (r * 0.7, h * 0.55), (r * 0.92, h * 0.25), (r, 0.0)]
    o = lathe(name, prof, mat, segs=petals * 16, axis=axis,
              radial=lambda a: 0.82 + 0.18 * abs(math.cos(a * petals / 2)) ** 0.6)
    o.location = loc
    return o


# ---------------------------------------------------------------- render passes
def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


def three_pass(objs, g, base, tilt):
    sc = bpy.context.scene
    sc.render.film_transparent = False
    sc.view_settings.exposure = 0.0      # shadow passes at the shared exposure (see HANDOFF)
    render(base + "_lit.png")
    for o in objs:
        o.hide_render = True
    render(base + "_bare.png")
    for o in objs:
        o.hide_render = False
    g.hide_render = True
    sc.render.film_transparent = True
    sc.view_settings.exposure = EXPOSURE
    render(base + "_obj.png")
    g.hide_render = False


def glint_pass(base, tilt):
    """Reflections of the small window only: composited over the legend in-app."""
    sc = bpy.context.scene
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            o.hide_render = True
        if o.name.startswith("Ground"):
            o.hide_render = True
    world(tilt, base=0.0, glint=9.0, sheen=0.0)
    sc.render.film_transparent = False
    sc.view_settings.exposure = 0.0
    render(base + "_glint.png")


def want(name):
    return ONLY is None or name in ONLY or any(name.startswith(o) for o in ONLY)


def objects_except(*keep):
    return [o for o in bpy.data.objects if o.type == "MESH" and o not in keep]


# ================================================================ keys
KEY_FRAME = (-1.5, 1.9, -3.2, 1.3)     # screen x0,x1,u0,u1 — margins L.5 R.9 T.3 B2.2
CAP_COLORS = {
    "ivory": (0.84, 0.75, 0.55),
    "aged": (0.72, 0.58, 0.32),
    "red": (0.34, 0.014, 0.012),
    "black": (0.012, 0.011, 0.010),
}


def key_cap(col_name, z):
    col = CAP_COLORS[col_name]
    face_m = ivory("Face", col) if col_name in ("ivory", "aged") else principled("Face", col, rough=0.35, coat=1.0, coat_rough=0.04)[0]
    nk = nickel("Bezel", 0.12)
    parts = []
    # celluloid face, a shallow dome under the bezel lip
    parts.append(lathe("Face", [(0.001, 0.085), (0.3, 0.078), (0.6, 0.058), (0.84, 0.03), (0.86, 0.0)], face_m, loc=(0, 0, z)))
    # knurled nickel bezel: inner lip, rolled top, knurled outer wall, flared foot
    bez = [(0.82, 0.04), (0.84, 0.10), (0.88, 0.135), (0.94, 0.14), (0.985, 0.115), (1.0, 0.06), (1.0, -0.06), (0.97, -0.09)]
    parts.append(lathe("Bezel", bez, nk, segs=360, loc=(0, 0, z),
                       radial=lambda a: 1.0 + 0.008 * math.sin(a * 90)))
    # nickel cup under the cap, tapering into the plunger collar
    cup = [(0.97, -0.09), (0.86, -0.16), (0.6, -0.27), (0.36, -0.36), (0.25, -0.40), (0.25, -0.62), (0.2, -0.66), (0.08, -0.68)]
    parts.append(lathe("Cup", cup, nickel("Cup", 0.2), segs=96, loc=(0, 0, z)))
    return parts


def stem_parts():
    nk = nickel("Rod", 0.18)
    br = brass("Grommet", 0.8)
    parts = [cyl("Rod", 0.075, PLATE - 0.5, (0, 0, -0.5 - (PLATE - 0.5) / 2), nk, verts=32)]
    # green felt washer, then the brass grommet the plunger slides through
    parts.append(lathe("Felt", [(0.1, -PLATE + 0.115), (0.26, -PLATE + 0.115), (0.3, -PLATE + 0.08), (0.3, -PLATE + 0.06)],
                       felt("Washer", (0.02, 0.06, 0.03)), segs=64))
    parts.append(lathe("Grommet", [(0.09, -PLATE + 0.075), (0.16, -PLATE + 0.08), (0.27, -PLATE + 0.05),
                                   (0.34, -PLATE + 0.015), (0.35, -PLATE)], br, segs=64))
    return parts


def render_keys():
    for c in CAP_COLORS:
        for state, z in (("up", 0.0), ("down", -TRAVEL)):
            name = f"cr_key_{c}_{state}"
            if not want(name):
                continue
            reset()
            world(KB_TILT, sheen=0.0)
            suns(KB_TILT)
            camera(KB_TILT, *KEY_FRAME)
            objs = key_cap(c, z)
            g = ground(z=-PLATE)
            base = os.path.join(RAW, name)
            three_pass(objs, g, base, KB_TILT)
            glint_pass(base, KB_TILT)


STEM_FRAME = (-0.45, 0.65, -1.85, -0.25)


def render_stem():
    if not want("cr_stem"):
        return
    reset()
    world(KB_TILT, sheen=0.6)
    suns(KB_TILT)
    camera(KB_TILT, *STEM_FRAME)
    objs = stem_parts()
    g = ground(z=-PLATE)
    three_pass(objs, g, os.path.join(RAW, "cr_stem"), KB_TILT)


# ================================================================ key bank rail
RAIL_P = 1.6
RAIL_YB, RAIL_YF, RAIL_T = 1.44, -1.305, 0.2


def rail_geometry(x0, x1, rosettes=True):
    br = brass("Rail", 1.0)
    L = x1 - x0
    cx = (x0 + x1) / 2
    parts = [box("Slab", (L, RAIL_YB - RAIL_YF, RAIL_T), (cx, (RAIL_YB + RAIL_YF) / 2, -RAIL_T / 2), br, bevel=0.0)]
    # beads front and back, a fillet line inside each
    for y in (RAIL_YB - 0.13, RAIL_YF + 0.13):
        parts.append(cyl("Bead", 0.085, L, (cx, y, -0.02), br, rot=(0, math.pi / 2, 0), verts=32))
    for y in (RAIL_YB - 0.3, RAIL_YF + 0.3):
        parts.append(cyl("Fillet", 0.03, L, (cx, y, 0.0), br, rot=(0, math.pi / 2, 0), verts=16))
    if rosettes:
        k0 = math.floor(x0 / RAIL_P) - 1
        for k in range(k0, k0 + int(L / RAIL_P) + 3):
            x = k * RAIL_P
            # rosette centred on the band, with small bosses between
            parts.append(rosette("Ros", 0.3, (x, 0.07, 0.0), br, petals=8))
            parts.append(sphere("Dot", 0.07, (x + RAIL_P / 2, 0.07, 0.0), br, scale=(1, 1, 0.5)))
            for dy in (-0.55, 0.62):
                parts.append(sphere("Pip", 0.045, (x + RAIL_P / 2, dy, 0.0), br, scale=(1, 1, 0.45)))
    return parts


def render_rail():
    if want("cr_rail_tile"):
        reset()
        world(KB_TILT)
        suns(KB_TILT)
        camera(KB_TILT, -RAIL_P / 2, RAIL_P / 2, -1.195, 1.195)
        rail_geometry(-6 * RAIL_P, 6 * RAIL_P)
        sc = bpy.context.scene
        sc.render.film_transparent = True
        render(os.path.join(FINAL, "cr_rail_tile.png"))
    if want("cr_rail_boss"):
        # raised end boss with a slotted screw; covers the rail's ends in-app
        reset()
        world(KB_TILT)
        suns(KB_TILT)
        camera(KB_TILT, -0.6, 0.9, -1.4, 1.3)
        br = brass("Boss", 1.2)
        objs = [box("Boss", (0.78, RAIL_YB - RAIL_YF + 0.06, 0.16), (0, (RAIL_YB + RAIL_YF) / 2, 0.08), br, bevel=0.05, segs=4)]
        objs.append(box("Step", (0.6, RAIL_YB - RAIL_YF - 0.3, 0.08), (0, (RAIL_YB + RAIL_YF) / 2, 0.19), br, bevel=0.03))
        for y in (0.7, -0.6):
            objs += screw((0, y, 0.23), nickel("Screw"), r=0.12, slot_angle=0.4 + y)
        g = ground(z=0.0)
        three_pass(objs, g, os.path.join(RAW, "cr_rail_boss"), KB_TILT)


# ================================================================ latch (lock dog for caps lock)
def render_latch():
    if not want("cr_latch"):
        return
    reset()
    world(KB_TILT)
    suns(KB_TILT)
    camera(KB_TILT, -0.75, 0.95, -0.5, 0.4)
    # blued steel, so the dog reads against the brass rail it slides on
    br = principled("Blued", (0.05, 0.075, 0.14), metallic=1.0, rough=0.22)[0]
    objs = [box("Dog", (1.1, 0.3, 0.08), (0, 0, 0.04), br, bevel=0.03)]
    objs.append(box("Tip", (0.2, 0.2, 0.06), (-0.62, 0, 0.03), br, bevel=0.02))
    knob = cyl("Knob", 0.12, 0.16, (0.46, 0, 0.15), nickel("Knob", 0.2), verts=96, bevel=0.02)
    objs.append(knob)
    objs += screw((-0.2, 0, 0.07), nickel("S"), r=0.07)
    g = ground(z=0.0)
    three_pass(objs, g, os.path.join(RAW, "cr_latch"), KB_TILT)


# ================================================================ display window (upright)
UP = 90.0
WIN_H = 1.235      # half height of the window band
OPEN_H = 0.765     # half height of the glass opening
WIN_P = 1.0


def window_frame(x0, x1):
    br = brass("Frame", 1.0)
    L = x1 - x0
    cx = (x0 + x1) / 2
    parts = []
    # top rail: flat band, cove, egg-and-dart, bead
    parts.append(box("Top", (L, 0.3, WIN_H - OPEN_H), (cx, 0.05, (WIN_H + OPEN_H) / 2), br, bevel=0.0))
    parts.append(cyl("TopBead", 0.06, L, (cx, -0.12, WIN_H - 0.07), br, rot=(0, math.pi / 2, 0), verts=24))
    parts.append(cyl("LipBead", 0.05, L, (cx, -0.12, OPEN_H + 0.04), br, rot=(0, math.pi / 2, 0), verts=24))
    k0 = math.floor(x0 / WIN_P) - 1
    for k in range(k0, k0 + int(L / WIN_P) + 3):
        for e in (0.25, 0.75):
            x = k * WIN_P + e - 0.5
            parts.append(sphere("Egg", 0.1, (x, -0.1, (WIN_H + OPEN_H) / 2 + 0.01), br, scale=(0.95, 0.55, 1.35)))
            parts.append(box("Dart", (0.03, 0.06, 0.2), (x + 0.25, -0.1, (WIN_H + OPEN_H) / 2), br, bevel=0.012))
    # sill: projecting nosing over a reeded band
    parts.append(box("Sill", (L, 0.42, WIN_H - OPEN_H), (cx, -0.02, -(WIN_H + OPEN_H) / 2), br, bevel=0.0))
    parts.append(cyl("Nose", 0.09, L, (cx, -0.24, -OPEN_H - 0.08), br, rot=(0, math.pi / 2, 0), verts=32))
    for k in range(int(x0 / 0.125) - 2, int(x1 / 0.125) + 3):
        parts.append(cyl("Reed", 0.03, 0.2, (k * 0.125, -0.24, -WIN_H + 0.13), br, verts=16))
    return parts


def render_window():
    if want("cr_window_front"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -WIN_P / 2, WIN_P / 2, -WIN_H, WIN_H)
        window_frame(-6, 6)
        bpy.context.scene.render.film_transparent = True
        render(os.path.join(FINAL, "cr_window_front.png"))
    if want("cr_window_back"):
        # green baize behind the flags, shaded by the frame (the frame casts, but isn't seen)
        reset()
        world(UP)
        suns(UP)
        camera(UP, -WIN_P / 2, WIN_P / 2, -WIN_H, WIN_H)
        for o in window_frame(-6, 6):
            o.visible_camera = False
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0.55, 0), rotation=(math.pi / 2, 0, 0))
        f = bpy.context.active_object
        f.scale = (14, 2 * WIN_H + 0.4, 1)
        f.data.materials.append(felt("Baize"))
        bpy.context.scene.render.film_transparent = True
        render(os.path.join(FINAL, "cr_window_back.png"))
    if want("cr_window_glass"):
        reset()
        camera(UP, -WIN_P / 2, WIN_P / 2, -WIN_H, WIN_H)
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0.02, 0), rotation=(math.pi / 2 - 0.05, 0, 0))
        gl = bpy.context.active_object
        gl.scale = (14, 2 * OPEN_H, 1)
        m, p = principled("Glass", (1, 1, 1), rough=0.02)
        p.inputs["Transmission Weight"].default_value = 1.0
        gl.data.materials.append(m)
        world(UP, base=0.0, glint=0.0, sheen=2.2)
        sc = bpy.context.scene
        sc.render.film_transparent = False
        sc.view_settings.exposure = 0.0
        render(os.path.join(RAW, "cr_window_glass_glint.png"))
    if want("cr_window_end"):
        for side in ("l", "r"):
            reset()
            world(UP)
            suns(UP)
            camera(UP, -0.5, 0.6, -1.35, 1.35)
            br = brass("Pilaster", 1.2)
            objs = [box("Pil", (0.62, 0.5, 2 * WIN_H + 0.12), (0, -0.1, 0), br, bevel=0.04)]
            objs.append(box("Cap", (0.74, 0.58, 0.16), (0, -0.12, WIN_H - 0.02), br, bevel=0.04))
            objs.append(box("Base", (0.74, 0.62, 0.2), (0, -0.14, -WIN_H + 0.04), br, bevel=0.04))
            for dx in (-0.16, 0.0, 0.16):
                objs.append(cyl("Flute", 0.045, 1.2, (dx, -0.36, -0.15), plain("FluteDark", (0.08, 0.06, 0.02), 0.6), verts=16))
            objs.append(rosette("Ros", 0.2, (0, -0.35, 0.72), br, petals=8, axis="Y", h=0.08))
            g = ground(y=0.4)
            three_pass(objs, g, os.path.join(RAW, f"cr_window_end_{side}"), UP)


# ================================================================ flags, rods, shaft
FLAG_W, FLAG_H = 0.74, 0.62   # half sizes of the enamel tab


def render_flag():
    if want("cr_flag"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -0.85, 1.0, -2.3, 0.8)
        enamel = principled("Enamel", (0.80, 0.78, 0.72), rough=0.25, coat=1.0, coat_rough=0.03)[0]
        nk = nickel("FlagRim", 0.16)
        objs = [box("Tab", (2 * FLAG_W, 0.05, 2 * FLAG_H), (0, 0, 0), enamel, bevel=0.06, segs=4)]
        # rolled nickel rim around the enamel, and a thin black keyline inside it
        for sx, sz, x, z in ((2 * FLAG_W + 0.06, 0.06, 0, FLAG_H), (2 * FLAG_W + 0.06, 0.06, 0, -FLAG_H),
                             (0.06, 2 * FLAG_H, FLAG_W, 0), (0.06, 2 * FLAG_H, -FLAG_W, 0)):
            objs.append(box("Rim", (sx, 0.09, sz), (x, -0.01, z), nk, bevel=0.025))
        ink = plain("Ink", (0.02, 0.02, 0.02), 0.5)
        for sx, sz, x, z in ((2 * FLAG_W - 0.2, 0.018, 0, FLAG_H - 0.1), (2 * FLAG_W - 0.2, 0.018, 0, -FLAG_H + 0.1),
                             (0.018, 2 * FLAG_H - 0.2, FLAG_W - 0.1, 0), (0.018, 2 * FLAG_H - 0.2, -FLAG_W + 0.1, 0)):
            objs.append(box("Keyline", (sx, 0.01, sz), (x, -0.03, z), ink, bevel=0))
        objs.append(cyl("Rod", 0.05, 2.0, (0, 0.02, -FLAG_H - 1.0), nk, verts=24))
        objs.append(cyl("Clip", 0.09, 0.14, (0, 0.0, -FLAG_H - 0.02), brass("Clip", 0.5), verts=32, bevel=0.02))
        g = ground(y=0.3)
        three_pass(objs, g, os.path.join(RAW, "cr_flag"), UP)
    if want("cr_rod"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -0.16, 0.24, -0.9, 0.9)
        nk = nickel("Rod", 0.16)
        objs = [cyl("Rod", 0.05, 2.0, (0, 0, 0), nk, verts=24)]
        objs.append(cyl("Collar", 0.09, 0.16, (0, 0, 0.35), brass("Col", 0.6), verts=32, bevel=0.02))
        objs.append(cyl("Pin", 0.025, 0.24, (0, -0.02, 0.35), nk, rot=(0, math.pi / 2, 0), verts=12))
        g = ground(y=0.2)
        three_pass(objs, g, os.path.join(RAW, "cr_rod"), UP)
    if want("cr_shaft"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -0.5, 0.5, -0.24, 0.2)
        objs = [cyl("Shaft", 0.11, 14, (0, 0, 0), nickel("Shaft", 0.15), rot=(0, math.pi / 2, 0), verts=48)]
        g = ground(y=0.25)
        three_pass(objs, g, os.path.join(RAW, "cr_shaft"), UP)


# ================================================================ bell and hammer, crank
def render_bell():
    if want("cr_bell"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -1.15, 1.15, -1.25, 1.25)
        br = brass("Bell", 0.5)
        nk = nickel("BellNut")
        objs = []
        # gong bell facing the viewer: domed body with turned rings, nickel centre nut
        prof = [(0.001, 0.36), (0.12, 0.355), (0.14, 0.33), (0.3, 0.29), (0.32, 0.3), (0.34, 0.27), (0.5, 0.2),
                (0.6, 0.15), (0.62, 0.16), (0.64, 0.13), (0.7, 0.07), (0.74, 0.0)]
        objs.append(lathe("Bell", prof, br, axis="Y", loc=(0, 0, 0.18)))
        objs.append(lathe("Nut", [(0.001, 0.46), (0.07, 0.45), (0.1, 0.41), (0.1, 0.35)], nk, segs=6, axis="Y", loc=(0, 0, 0.18)))
        # bracket arm down to a boss
        objs.append(box("Arm", (0.12, 0.08, 0.9), (0, 0.02, -0.5), nickel("Arm", 0.22), bevel=0.03))
        objs.append(rosette("Base", 0.22, (0, -0.06, -0.95), br, petals=8, axis="Y", h=0.08))
        g = ground(y=0.25)
        three_pass(objs, g, os.path.join(RAW, "cr_bell"), UP)
    if want("cr_hammer"):
        # pivot at the image centre; head at rest just clear of the bell's right rim
        reset()
        world(UP)
        suns(UP)
        camera(UP, -0.85, 0.85, -0.85, 0.85)
        st = principled("Steel", (0.34, 0.34, 0.36), metallic=1.0, rough=0.24)[0]
        ang = math.atan2(0.6, -0.36)
        L = 0.7
        hx, hz = L * math.cos(ang), L * math.sin(ang)
        objs = [box("HArm", (L, 0.05, 0.07), (hx / 2, -0.1, hz / 2), st, bevel=0.02, rot=(0, -ang, 0))]
        objs.append(sphere("Head", 0.13, (hx, -0.12, hz), st))
        objs.append(cyl("Pivot", 0.09, 0.12, (0, -0.1, 0), brass("Piv", 0.5), rot=(math.pi / 2, 0, 0), verts=32, bevel=0.02))
        objs += screw((0, -0.17, 0), nickel("S"), r=0.05, axis="Y")
        g = ground(y=0.25)
        three_pass(objs, g, os.path.join(RAW, "cr_hammer"), UP)


def render_crank():
    if want("cr_crank_hub"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -1.15, 1.15, -1.15, 1.15)
        br = brass("Hub", 1.0)
        objs = [rosette("Hub", 0.66, (0, 0, 0), br, petals=12, axis="Y", h=0.16)]
        objs.append(lathe("Ring", [(0.36, 0.2), (0.42, 0.24), (0.48, 0.2)], br, axis="Y"))
        g = ground(y=0.2)
        three_pass(objs, g, os.path.join(RAW, "cr_crank_hub"), UP)
    if want("cr_crank_arm"):
        reset()
        world(UP)
        suns(UP)
        camera(UP, -1.15, 1.15, -1.15, 1.15)
        nk = nickel("Arm", 0.14)
        objs = [box("Arm", (0.2, 0.08, 0.86), (0, -0.3, -0.36), nk, bevel=0.035)]
        objs.append(lathe("Boss", [(0.001, 0.4), (0.14, 0.39), (0.19, 0.34), (0.2, 0.26)], nk, axis="Y"))
        ebony = principled("Ebony", (0.025, 0.016, 0.012), rough=0.3, coat=0.6)[0]
        objs.append(lathe("Knob", [(0.001, 0.72), (0.1, 0.71), (0.15, 0.66), (0.16, 0.55), (0.13, 0.46), (0.15, 0.36), (0.12, 0.34)],
                          ebony, axis="Y", loc=(0, 0, -0.74)))
        g = ground(y=0.25)
        three_pass(objs, g, os.path.join(RAW, "cr_crank_arm"), UP)


render_keys()
render_stem()
render_rail()
render_latch()
render_window()
render_flag()
render_bell()
render_crank()
print("DONE")
