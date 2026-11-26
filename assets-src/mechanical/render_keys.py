"""Render Mechanical (1985 cream/grey keycaps on blue-slider clicky switches) as separate
moving parts. Run:

  /Applications/Blender.app/Contents/MacOS/Blender -b -P render_keys.py -- <outdir> [samples] [preview]

then `python3 ../composite.py <outdir> <final>` and `python3 crop.py <final>`.

Framing contract (KeyRenderer / MechanicalRig): PPU 120 px per unit, every key part is
rendered with the same orthographic camera, tilted TILT about X, centred on the key's
origin, on a canvas 2 + 2*0.8 units square. Parts are cropped symmetrically about the
centre afterwards (crop.py), so a part's image centre always sits on the key's origin.

Parts (all at rest unless named _down):
  key_sq_<color>_up(_glint)   cap only (no switch, no ground), stretched for wide keys
  mk_capshadow_up / _down     the cap's shadow on ground + housing (black, alpha)
  mk_capshadow_float_*        the same without a switch under the cap (switches stripped back)
  mk_housing                  switch housing with its slot, its own contact shadow
  mk_tab                      the blue slider tab that rides in the housing's slot
  mk_leaf                     steel click leaf on the housing face (flicks when the tab passes)
  mk_stab / mk_stabtab        stabiliser insert and its white slider (wide keys)
  mk_rail, mk_badge, mk_leds, mk_screw   case rail along the top edge (separate camera)

Geometry constants are mirrored in Clack/ClackKit/MechanicalRig.swift (`Geo`).
"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/mk"
SAMPLES = int(argv[1]) if len(argv) > 1 else 256
PREVIEW = len(argv) > 2 and argv[2] == "preview"
os.makedirs(OUT, exist_ok=True)

PPU = 120
TILT = math.radians(32)
HALF = 1.0          # half the cap footprint (face = 2 units)
CAP_H = 0.62        # cap height
TOP_INSET = 0.2     # top surface is smaller than the base (sculpted sides)
TRAVEL = 0.35       # switch travel (z)
DISH = 0.085        # cylindrical dish depth at the centre of the top

# switch housing (Alps-style, rectangular) below the cap
H_HALF_X = 0.84
H_HALF_Y = 0.70
H_TOP = -0.45       # housing top; the slider stem is exposed between this and the cap
GROUND = -1.35      # the surface the board stands on (the keyboard's glass)
SLOT_HALF_W = 0.135
SLOT_TOP = -0.50
SLOT_BOT = -1.17
TAB_HALF_W = 0.1
TAB_TOP = -0.53     # tab top at rest
TAB_H = 0.17
LEAF_X = 0.30       # click leaf root, on the housing face right of the slot
LEAF_ROOT_Z = -1.16
LEAF_TIP = (0.15, -0.64)
STAB_HALF_X = 0.27

EXPOSURE = -1.1

# linear-space colours
COLORS = {
    "cream": (0.693, 0.604, 0.402),   # sRGB #d9ccab
    "grey": (0.300, 0.276, 0.222),    # sRGB #938d80
    "orange": (0.42, 0.115, 0.03),    # sRGB #ad5f30
}
HOUSING = (0.085, 0.081, 0.084)
SLIDER_BLUE = (0.03, 0.17, 0.75)     # Alps-style blue slider (clicky)
NYLON = (0.62, 0.62, 0.58)            # stabiliser slider
CASE = (0.42, 0.40, 0.35)             # platinum case plastic, warm grey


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
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.78, 0.79, 0.82, 1)
    bg.inputs[1].default_value = 0.22
    return sc


def mat(name, base, metallic=0.0, rough=0.5, coat=0.0, coat_rough=0.1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*base, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    for k, v in (("Coat Weight", coat), ("Coat Roughness", coat_rough)):
        if k in p.inputs:
            p.inputs[k].default_value = v
    return m


def textured(m, scale, strength, detail=2.0):
    """Fine moulding texture: bump from noise."""
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = detail
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])
    return m


def abs_plastic(name, base):
    """Satin ABS with a fine texture and a little subsurface warmth."""
    m = textured(mat(name, base, rough=0.46), 420.0, 0.08)
    p = m.node_tree.nodes["Principled BSDF"]
    if "Subsurface Weight" in p.inputs:
        p.inputs["Subsurface Weight"].default_value = 0.05
    return m


def lights():
    def area(name, loc, size, power, color=(1, 1, 1)):
        d = bpy.data.lights.new(name, "AREA")
        d.size = size
        d.energy = power
        d.color = color
        o = bpy.data.objects.new(name, d)
        o.location = loc
        bpy.context.collection.objects.link(o)
        direction = -o.location.normalized()
        o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return o

    def noshadow(o):
        try:
            o.data.use_shadow = False
        except Exception:
            pass
        try:
            o.data.cycles.cast_shadow = False
        except Exception:
            pass
    # the typewriter's window: key light from the back left, soft fills from the front
    key = area("Key", (-3.5, 3.0, 7.0), 6.0, 1500, (1.0, 0.98, 0.95))
    key.visible_glossy = False
    g = area("Glint", (-3.0, 4.5, 17.0), 3.0, 900)
    noshadow(g)
    g.visible_diffuse = False
    noshadow(area("Fill", (5.0, -4.0, 4.0), 6.0, 380, (0.92, 0.95, 1.0)))
    noshadow(area("Strip", (-1.0, -4.0, 6.0), 1.0, 220))
    # low front light so the switch faces under the caps read
    noshadow(area("Under", (0.5, -9.0, 0.5), 8.0, 260, (1.0, 0.99, 0.97)))


def camera(w_units, h_units, cx=0.0, cy=0.0):
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w_units, h_units)
    cam = bpy.data.objects.new("Cam", cd)
    dist = 20
    cam.location = (cx, cy - dist * math.sin(TILT), dist * math.cos(TILT))
    cam.rotation_euler = (TILT, 0, 0)
    bpy.context.collection.objects.link(cam)
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x = round(w_units * PPU)
    sc.render.resolution_y = round(h_units * PPU)
    sc.render.resolution_percentage = 100


def rounded_rect(bm, hx, hy, r, z, n=10):
    """Ring of verts: a rectangle of half-size hx, hy with corner radius r, at height z."""
    verts = []
    corners = [(hx - r, hy - r, 0), (-(hx - r), hy - r, 90), (-(hx - r), -(hy - r), 180), (hx - r, -(hy - r), 270)]
    for cx, cy, start in corners:
        for i in range(n + 1):
            a = math.radians(start + 90 * i / n)
            verts.append(bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    return verts


def loft(name, rings):
    bm = bmesh.new()
    built = [rounded_rect(bm, *r) for r in rings]
    for a, b in zip(built, built[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(built[-1])
    bm.faces.new(list(reversed(built[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def smooth(o, angle=35):
    for s in bpy.context.selected_objects:
        s.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    except Exception:
        bpy.ops.object.shade_smooth()


def bevel(o, width, segs=3, angle=30):
    b = o.modifiers.new("bev", "BEVEL")
    b.width = width
    b.segments = segs
    b.limit_method = "ANGLE"
    b.angle_limit = math.radians(angle)
    wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = True


def cut(o, cutter):
    boo = o.modifiers.new("cut", "BOOLEAN")
    boo.operation = "DIFFERENCE"
    boo.object = cutter
    boo.solver = "EXACT"
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="cut")
    bpy.data.objects.remove(cutter, do_unlink=True)


def box(name, x0, x1, y0, y1, z0, z1):
    bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    o.scale = (x1 - x0, y1 - y0, z1 - z0)
    bpy.ops.object.transform_apply(scale=True)
    return o


def keycap(color, z_off=0.0, x=0.0, y=0.0, half_x=HALF):
    """Sculpted cap: rounded base, tapered sides, cylindrical dish across the top."""
    sx = half_x - HALF
    o = loft("Cap", [(half_x - 0.02, HALF - 0.02, 0.16, 0.0),
                     (half_x - TOP_INSET * 0.55, HALF - TOP_INSET * 0.55, 0.2, CAP_H * 0.75),
                     (half_x - TOP_INSET, HALF - TOP_INSET, 0.24, CAP_H)])
    R_DISH = 3.2
    # cylinder axis runs front to back, so the dish curves across the cap like a 1980s cap
    bpy.ops.mesh.primitive_cylinder_add(vertices=256, radius=R_DISH, depth=6,
                                        location=(0, 0, CAP_H + R_DISH - DISH), rotation=(math.pi / 2, 0, 0))
    cyl = bpy.context.active_object
    if sx > 0:
        cyl.scale = (1 + sx / R_DISH * 0.6, 1, 1)
    cut(o, cyl)
    bevel(o, 0.04, 4, 25)
    smooth(o)
    o.location = (x, y, z_off)
    o.data.materials.clear()   # the boolean leaves an empty slot that would win over the plastic
    o.data.materials.append(abs_plastic("ABS", color))
    return o


def stem(z_off=0.0, x=0.0, y=0.0):
    """Slider stem between the cap and the housing (mostly hidden by the cap)."""
    s = box("Stem", -0.36, 0.36, -0.26, 0.26, H_TOP - 0.3, 0.02)
    s.location = (x, y, z_off)
    s.data.materials.append(mat("Slider", SLIDER_BLUE, rough=0.35))
    return s


def housing(x=0.0, y=0.0, half_x=H_HALF_X, slot=True):
    """Switch housing: moulded body with a lip, a wider flange at the foot and a slot in
    its face that the slider's tab rides in."""
    body = loft("Housing", [(half_x + 0.05, H_HALF_Y + 0.05, 0.08, GROUND),
                            (half_x + 0.05, H_HALF_Y + 0.05, 0.08, GROUND + 0.09),
                            (half_x, H_HALF_Y, 0.07, GROUND + 0.1),
                            (half_x, H_HALF_Y, 0.07, H_TOP - 0.06),
                            (half_x - 0.04, H_HALF_Y - 0.04, 0.06, H_TOP)])
    # stem opening in the top
    cut(body, box("Hole", -0.4, 0.4, -0.3, 0.3, H_TOP - 0.4, H_TOP + 0.2))
    if slot:
        cut(body, box("Slot", -SLOT_HALF_W, SLOT_HALF_W, -H_HALF_Y - 0.2, -H_HALF_Y + 0.22, SLOT_BOT, SLOT_TOP))
    bevel(body, 0.018, 2, 30)
    smooth(body)
    body.data.materials.clear()
    body.data.materials.append(textured(mat("Housing", HOUSING, rough=0.42, coat=0.15, coat_rough=0.3), 300.0, 0.05))
    body.location = (x, y, 0)
    return body


def tab(z_off=0.0, x=0.0, color=SLIDER_BLUE, name="Tab"):
    t = box(name, -TAB_HALF_W, TAB_HALF_W, -H_HALF_Y - 0.01, -H_HALF_Y + 0.2, TAB_TOP - TAB_H, TAB_TOP)
    bevel(t, 0.012, 2, 30)
    t.location = (x, 0, z_off)
    t.data.materials.append(mat(name, color, rough=0.3))
    return t


def leaf(x=0.0):
    """Click leaf: a thin bent strip of spring steel from a rivet low on the housing face
    up to the slot edge, where the tab trips it."""
    rx, rz = LEAF_X, LEAF_ROOT_Z
    tx, tz = LEAF_TIP
    y = -H_HALF_Y - 0.03
    dx, dz = tx - rx, tz - rz
    length = math.hypot(dx, dz)
    s = box("Leaf", -0.025, 0.025, -0.012, 0.012, 0, length)
    s.location = (rx + x, y, rz)
    s.rotation_euler = (0, math.atan2(dx, dz), 0)
    steel = mat("Steel", (0.82, 0.82, 0.84), metallic=1.0, rough=0.22)
    s.data.materials.append(steel)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.05, depth=0.03,
                                        location=(rx + x, y - 0.005, rz), rotation=(math.pi / 2, 0, 0))
    rivet = bpy.context.active_object
    rivet.data.materials.append(steel)
    return [s, rivet]


def ground(z=GROUND):
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, z))
    g = bpy.context.active_object
    g.data.materials.append(mat("Ground", (0.8, 0.8, 0.8), rough=1.0))
    return g


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


def set_visible(objs, camera=True, shadow=True):
    for o in objs:
        o.visible_camera = camera
        o.visible_shadow = shadow
        o.visible_diffuse = camera
        o.visible_glossy = camera
        o.visible_transmission = camera


def shadowed_object(base, subject, context):
    """lit/bare/obj passes for composite.py: `subject` over its own soft contact shadow on
    the ground. `context` objects shade the subject but never show."""
    sc = bpy.context.scene
    g = ground()
    set_visible(context, camera=False, shadow=True)
    sc.render.film_transparent = False
    sc.view_settings.exposure = 0.0     # shadow passes at exposure 0 (see HANDOFF)
    render(base + "_lit.png")
    for o in subject:
        o.hide_render = True
    render(base + "_bare.png")
    for o in subject:
        o.hide_render = False
    g.hide_render = True
    sc.render.film_transparent = True
    sc.view_settings.exposure = EXPOSURE
    render(base + "_obj.png")


def object_only(base, subject, context):
    sc = bpy.context.scene
    set_visible(context, camera=False, shadow=True)
    sc.render.film_transparent = True
    sc.view_settings.exposure = EXPOSURE
    render(base + "_obj.png")


def shadow_only(base, caster, receivers):
    """The caster's shadow on ground + receivers, as a lit/bare pair with the caster
    invisible to the camera (composite.py turns it into black with alpha)."""
    sc = bpy.context.scene
    ground()
    set_visible(caster, camera=False, shadow=True)
    sc.render.film_transparent = False
    sc.view_settings.exposure = 0.0
    render(base + "_lit.png")
    for o in caster:
        o.hide_render = True
    render(base + "_bare.png")


def key_canvas():
    camera(2 * HALF + 1.6, 2 * HALF + 1.6)


def glint_pass(base):
    for n in ("Key", "Fill", "Strip", "Under"):
        bpy.data.objects[n].hide_render = True
    bpy.data.objects["Glint"].hide_render = False
    bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0
    bpy.context.scene.render.film_transparent = False
    bpy.context.scene.view_settings.exposure = EXPOSURE
    render(base + "_glint.png")


def scene():
    reset()
    lights()
    bpy.data.objects["Glint"].hide_render = True


def build_assembly(x, y, color, pressed, width_units=1.0, cell=2.33):
    """Preview only: one whole key (cap, stem, housing, tab, leaf, stabs) in place."""
    z = -TRAVEL if pressed else 0.0
    half_x = HALF + (width_units - 1) * cell / 2
    objs = [keycap(color, z, x, y, half_x)]
    objs.append(stem(z, x, y))
    h = housing(x, y)
    objs.append(h)
    t = tab(z, x)
    t.location.y = y
    objs.append(t)
    for o in leaf(x):
        o.location.y += y
        objs.append(o)
    if width_units > 1.2:
        sx = half_x - 0.55
        for s in (-1, 1):
            objs.append(housing(x + s * sx, y, STAB_HALF_X))
            st = tab(z, x + s * sx, NYLON, "StabTab")
            st.location.y = y
            objs.append(st)
    return objs


if PREVIEW:
    # a small patch of keyboard to judge the look: two rows and a wide key, one pressed
    scene()
    pitch_x, pitch_y = 2.33, 2.9
    for i in range(4):
        build_assembly((i - 1.5) * pitch_x, pitch_y / 2, COLORS["cream"], pressed=(i == 2))
    build_assembly(-pitch_x * 1.0, -pitch_y / 2, COLORS["grey"], pressed=False, width_units=1.5)
    build_assembly(pitch_x * 1.25, -pitch_y / 2, COLORS["orange"], pressed=False, width_units=2.5)
    ground()
    camera(4 * pitch_x + 1.0, 2 * pitch_y + 1.0)
    bpy.context.scene.view_settings.exposure = EXPOSURE + 0.4
    render(os.path.join(OUT, "preview.png"))
    sys.exit(0)

ONLY = os.environ.get("MK_ONLY")


def want(name):
    return not ONLY or ONLY in name


# caps: object pass and glint pass, cap alone at rest
for color_name, color in COLORS.items():
    base = os.path.join(OUT, f"key_sq_{color_name}_up")
    if not want(base):
        continue
    scene()
    key_canvas()
    c = keycap(color)
    object_only(base, [c], [])
    glint_pass(base)

# the cap's shadow on the ground and the switch, at rest and pressed
for state, z in (("up", 0.0), ("down", -TRAVEL)):
    base = os.path.join(OUT, f"mk_capshadow_{state}")
    if not want(base):
        continue
    scene()
    key_canvas()
    shadow_only(base, [keycap(COLORS["cream"], z), stem(z)], [housing()])

# the same with no switch under it (MechanicalDetail.switches off: caps float on the glass)
for state, z in (("up", 0.0), ("down", -TRAVEL)):
    base = os.path.join(OUT, f"mk_capshadow_float_{state}")
    if not want(base):
        continue
    scene()
    key_canvas()
    shadow_only(base, [keycap(COLORS["cream"], z)], [])

if want("mk_housing"):
    scene()
    key_canvas()
    shadowed_object(os.path.join(OUT, "mk_housing"), [housing()], [])

if want("mk_stab"):
    scene()
    key_canvas()
    shadowed_object(os.path.join(OUT, "mk_stab"), [housing(half_x=STAB_HALF_X)], [])

if want("mk_tab"):
    scene()
    key_canvas()
    object_only(os.path.join(OUT, "mk_tab"), [tab()], [housing()])

if want("mk_stabtab"):
    scene()
    key_canvas()
    object_only(os.path.join(OUT, "mk_stabtab"), [tab(color=NYLON, name="StabTab")], [housing(half_x=STAB_HALF_X)])

if want("mk_leaf"):
    scene()
    key_canvas()
    object_only(os.path.join(OUT, "mk_leaf"), leaf(), [housing()])


# ---- case rail along the top edge: badge, lock lights, screws, the case seam ----
RAIL_HX = 4.0
RAIL_HY = 0.36
RAIL_TOP = -0.55
LED_XS = (-0.42, 0.0, 0.42)      # num, caps, scroll


def rail_body():
    r = loft("Rail", [(RAIL_HX, RAIL_HY, 0.3, GROUND),
                      (RAIL_HX, RAIL_HY, 0.3, RAIL_TOP - 0.05),
                      (RAIL_HX - 0.04, RAIL_HY - 0.04, 0.27, RAIL_TOP)])
    # the seam where the top and bottom halves of the case meet
    cut(r, box("Seam", -RAIL_HX - 1, RAIL_HX + 1, -RAIL_HY - 0.2, -RAIL_HY + 0.025, GROUND + 0.3, GROUND + 0.335))
    bevel(r, 0.03, 3, 30)
    smooth(r)
    r.data.materials.clear()
    r.data.materials.append(textured(abs_plastic("Case", CASE), 160.0, 0.12, 3.0))
    return r


def badge():
    b = box("Badge", -0.62, 0.62, -0.13, 0.13, RAIL_TOP - 0.02, RAIL_TOP + 0.015)
    bevel(b, 0.012, 2, 30)
    b.data.materials.append(mat("BadgeMetal", (0.05, 0.05, 0.055), metallic=0.6, rough=0.35))
    bpy.ops.object.text_add(location=(0, 0, RAIL_TOP + 0.015))
    t = bpy.context.active_object
    t.data.body = "CLACK"
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    t.data.size = 0.17
    t.data.space_character = 1.35
    t.data.extrude = 0.008
    t.data.materials.append(mat("BadgeText", (0.8, 0.78, 0.72), metallic=1.0, rough=0.25))
    return [b, t]


def leds(lit=None):
    out = []
    for i, x in enumerate(LED_XS):
        w = box(f"LED{i}", x - 0.085, x + 0.085, -0.05, 0.05, RAIL_TOP - 0.03, RAIL_TOP + 0.006)
        bevel(w, 0.01, 2, 30)
        if lit == i:
            m = mat("LEDOn", (0.2, 1.0, 0.25), rough=0.2)
            p = m.node_tree.nodes["Principled BSDF"]
            p.inputs["Emission Color"].default_value = (0.25, 1.0, 0.2, 1)
            p.inputs["Emission Strength"].default_value = 2.5
        else:
            m = mat("LEDOff", (0.02, 0.06, 0.025), rough=0.15, coat=0.6, coat_rough=0.05)
        w.data.materials.append(m)
        out.append(w)
    return out


def screw():
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.075, location=(0, 0, RAIL_TOP - 0.045))
    s = bpy.context.active_object
    s.scale = (1, 1, 0.45)
    smooth(s, 80)
    s.data.materials.append(mat("ScrewSteel", (0.55, 0.55, 0.57), metallic=1.0, rough=0.3))
    a = box("SlotA", -0.06, 0.06, -0.008, 0.008, RAIL_TOP - 0.03, RAIL_TOP + 0.05)
    b = box("SlotB", -0.008, 0.008, -0.06, 0.06, RAIL_TOP - 0.03, RAIL_TOP + 0.05)
    a.rotation_euler.z = b.rotation_euler.z = math.radians(20)
    cut(s, a)
    cut(s, b)
    s.data.materials.clear()
    s.data.materials.append(mat("ScrewSteel", (0.55, 0.55, 0.57), metallic=1.0, rough=0.3))
    return [s]


def rail_canvas(w_units):
    camera(w_units, 2.4)


if want("mk_rail"):
    scene()
    rail_canvas(2 * RAIL_HX + 1.2)
    shadowed_object(os.path.join(OUT, "mk_rail"), [rail_body()], [])

if want("mk_badge"):
    scene()
    rail_canvas(2.4)
    object_only(os.path.join(OUT, "mk_badge"), badge(), [rail_body()])

if want("mk_leds"):
    scene()
    rail_canvas(2.4)
    object_only(os.path.join(OUT, "mk_leds"), leds(), [rail_body()])

if want("mk_ledon"):
    scene()
    rail_canvas(2.4)
    lamps = leds(lit=1)
    for i, o in enumerate(lamps):
        o.hide_render = i != 1
    object_only(os.path.join(OUT, "mk_ledon"), [lamps[1]], [rail_body()])

if want("mk_screw"):
    scene()
    rail_canvas(2.4)
    object_only(os.path.join(OUT, "mk_screw"), screw(), [rail_body()])
