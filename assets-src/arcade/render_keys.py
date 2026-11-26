"""Render Arcade (control-panel push-button) assets. Run:
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_keys.py -- <outdir> [samples]
then: python3 assets-src/arcade/composite.py <outdir> Clack/ClackKit/Resources

Framing contract (KeyRenderer): key face (the bezel's outer diameter) is 2 units across with
0.8 units of shadow room each side, camera tilted 16 degrees. Rendered at RPPU px/unit and
downsampled to 64 px/unit by composite.py (KeyRenderer.ppu for the arcade theme).

Each button is a bezel ring sitting on the deck (z = 0) with a translucent plunger in it.
"down" lowers the plunger only: a real arcade bezel never moves. Passes:
  <cap>_<state>_{lit,bare,obj}  shadow-composited body (composite.py)
  <glint>_<state>_glint         window reflection only (screen-blended in the app)
  ar_led_<profile>_<state>      the LED inside a white plunger, light only (tinted in the app)
Sprites: ar_switch_{up,down} (microswitch inspection window), ar_bolt, ar_coindoor.

Env: AR_ONLY=<cap name or sprite> renders just that one.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/ar"
SAMPLES = int(argv[1]) if len(argv) > 1 else 192
os.makedirs(OUT, exist_ok=True)
ONLY = os.environ.get("AR_ONLY")

RPPU = 128                 # render resolution; composite.py halves it to 64
TILT = math.radians(16)
EXPOSURE = -0.55

# geometry (units; face = 2 units = bezel outer diameter)
BEZEL_R = 1.0
BEZEL_IN = 0.72
BEZEL_H = 0.13
PLUNGER_R = 0.665
PLUNGER_TOP = 0.38         # plunger top above the deck when up
TRAVEL = 0.2              # plunger travel (down render)
DISH = 0.1                 # concave dish depth
DOME = 0.09                # convex dome height


def srgb(h):
    """'#rrggbb' -> linear rgb."""
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


# name: plunger colour, profile, bezel ("match" = opaque plastic in the plunger's hue,
# "black", "chrome"), glint group
CAPS = {
    "ar_blue":   dict(col=srgb("#2a6cf0"), prof="cc", bezel="match", glint="ar_cc"),
    "ar_yellow": dict(col=srgb("#f6c81c"), prof="cc", bezel="match", glint="ar_cc"),
    "ar_green":  dict(col=srgb("#27c25a"), prof="cc", bezel="match", glint="ar_cc"),
    "ar_white":  dict(col=srgb("#eeeae2"), prof="cv", bezel="black", glint="ar_white"),
    "ar_red":    dict(col=srgb("#e8261e"), prof="cv", bezel="chrome", glint="ar_red"),
    "ar_bar":    dict(col=srgb("#f2f0ea"), prof="cc", bezel="chrome", glint="ar_bar"),
    "ar_start":  dict(col=srgb("#ff8a12"), prof="cc", bezel="chrome", glint="ar_start"),
}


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
    sc.cycles.max_bounces = 16
    sc.cycles.transmission_bounces = 12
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


def principled(name, base, metallic=0.0, rough=0.4, **kw):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*base, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    names = {"transmission": "Transmission Weight", "ior": "IOR", "coat": "Coat Weight",
             "coat_rough": "Coat Roughness", "sss": "Subsurface Weight", "emit": "Emission Strength"}
    for k, v in kw.items():
        if k == "emit_col":
            p.inputs["Emission Color"].default_value = (*v, 1)
        elif names.get(k) in p.inputs:
            p.inputs[names[k]].default_value = v
    return m


def micro_bump(m, scale=380.0, strength=0.06):
    """Fine moulding texture so plastic and chrome never look CG-perfect."""
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = 3.0
    b = nt.nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = strength
    nt.links.new(n.outputs["Fac"], b.inputs["Height"])
    nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return m


def chrome():
    m = principled("Chrome", (0.93, 0.93, 0.95), metallic=1.0, rough=0.13)
    # faint polishing swirls: anisotropic look approximated with stretched noise in roughness
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1, 40, 1)
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = 12
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["To Min"].default_value = 0.09
    ramp.inputs["To Max"].default_value = 0.2
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
    nt.links.new(n.outputs["Fac"], ramp.inputs["Value"])
    nt.links.new(ramp.outputs["Result"], p.inputs["Roughness"])
    return m


def acrylic(name, col):
    """Frosted translucent plunger: rough transmission, a touch of subsurface."""
    m = principled(name, col, rough=0.22, transmission=0.9, ior=1.49, sss=0.15)
    return micro_bump(m, 260, 0.04)


def lights():
    def area(name, loc, size, power, color=(1, 1, 1)):
        d = bpy.data.lights.new(name, "AREA")
        d.size = size
        d.energy = power
        d.color = color
        o = bpy.data.objects.new(name, d)
        o.location = loc
        bpy.context.collection.objects.link(o)
        o.rotation_euler = (-o.location.normalized()).to_track_quat("-Z", "Y").to_euler()
        return o

    def noshadow(o):
        try:
            o.data.use_shadow = False
        except Exception:
            pass
    # same window as the typewriter and mechanical rigs
    key = area("Key", (-3.5, 3.0, 7.0), 6.0, 1500, (1.0, 0.98, 0.95))
    key.visible_glossy = False
    g = area("Glint", (-3.0, 7.5, 17.0), 3.0, 900)
    noshadow(g)
    g.visible_diffuse = False
    g.visible_transmission = False
    noshadow(area("Fill", (5.0, -4.0, 4.0), 6.0, 380, (0.92, 0.95, 1.0)))
    noshadow(area("Strip", (-1.0, -4.0, 6.0), 1.0, 220))


def camera(w_units, h_units, center=(0, 0)):
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w_units, h_units)
    cam = bpy.data.objects.new("Cam", cd)
    dist = 20
    cam.location = (center[0], center[1] - dist * math.sin(TILT), dist * math.cos(TILT))
    cam.rotation_euler = (TILT, 0, 0)
    bpy.context.collection.objects.link(cam)
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x = round(w_units * RPPU)
    sc.render.resolution_y = round(h_units * RPPU)
    sc.render.resolution_percentage = 100


# ---------------------------------------------------------------- geometry
def lathe(name, profile, steps=160):
    """Spin an (r, z) profile around Z into a closed solid. Points with r == 0 sit on the axis."""
    bm = bmesh.new()
    rings = []
    for i in range(steps):
        a = 2 * math.pi * i / steps
        rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for r, z in profile])
    for i in range(steps):
        a, b = rings[i], rings[(i + 1) % steps]
        for j in range(len(profile) - 1):
            vs = [a[j], b[j], b[j + 1], a[j + 1]]
            try:
                bm.faces.new(vs)
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o


def arc(c, r, a0, a1, n):
    return [(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             c[1] + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def bezel(kind, col):
    """Opaque ring with a rounded crown and a flat skirt on the deck."""
    prof = [(BEZEL_IN, -0.45), (BEZEL_IN, BEZEL_H - 0.04)]
    prof += arc((BEZEL_IN + 0.04, BEZEL_H - 0.04), 0.04, 180, 90, 6)
    prof += arc((BEZEL_R - 0.08, BEZEL_H - 0.08), 0.08, 90, 0, 8)
    prof += [(BEZEL_R, 0.012), (BEZEL_R - 0.01, 0.0), (BEZEL_IN + 0.02, -0.45)]
    o = lathe("Bezel", prof)
    if kind == "chrome":
        o.data.materials.append(chrome())
    elif kind == "black":
        o.data.materials.append(micro_bump(principled("Black", (0.012, 0.012, 0.014), rough=0.32, coat=0.4, coat_rough=0.2)))
    else:
        # opaque plastic in the plunger's hue, a shade deeper
        o.data.materials.append(micro_bump(principled("BezelPl", tuple(c * 0.55 for c in col), rough=0.3, coat=0.5, coat_rough=0.15)))
    return o


def plunger(prof_kind, z_off, material):
    top = PLUNGER_TOP
    R = PLUNGER_R
    lip = 0.05
    if prof_kind == "cc":
        # spherical dish: sag DISH at the centre, flush at r = R - lip
        rr = R - lip
        sph = (rr ** 2 + DISH ** 2) / (2 * DISH)
        dish = [(rr * i / 14, top - DISH + (sph - math.sqrt(max(0.0, sph ** 2 - (rr * i / 14) ** 2)))) for i in range(15)]
        prof = dish + arc((R - lip, top - lip), lip, 90, 0, 6)
    else:
        rr = R - lip
        sph = (rr ** 2 + DOME ** 2) / (2 * DOME)
        dome = [(rr * i / 14, top + DOME - (sph - math.sqrt(max(0.0, sph ** 2 - (rr * i / 14) ** 2)))) for i in range(15)]
        prof = dome + arc((R - lip, top - lip), lip, 90, 0, 6)
    prof += [(R, -0.5), (0, -0.5)]
    o = lathe("Plunger", prof)
    o.location.z = z_off
    o.data.materials.append(material)
    return o


def housing():
    """What the translucent plunger shows through: white switch housing floor and a dark sleeve."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=BEZEL_IN - 0.01, depth=0.05, location=(0, 0, -0.62))
    f = bpy.context.active_object
    f.data.materials.append(principled("Housing", (0.85, 0.84, 0.8), rough=0.6))
    sleeve = lathe("Sleeve", [(BEZEL_IN - 0.005, -0.64), (BEZEL_IN - 0.005, -0.02), (BEZEL_IN - 0.03, -0.02), (BEZEL_IN - 0.03, -0.64)], 96)
    sleeve.data.materials.append(principled("Sleeve", (0.05, 0.05, 0.05), rough=0.6))
    return [f, sleeve]


def led(z_off, strength):
    """LED + reflector at the bottom of the plunger stack."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(0, 0, -0.42 + z_off))
    o = bpy.context.active_object
    o.data.materials.append(principled("LED", (1, 1, 1), emit_col=(1, 0.97, 0.92), emit=strength))
    return o


# ---------------------------------------------------------------- passes
def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


def ground(z=0.0):
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, z - 0.0005))
    g = bpy.context.active_object
    g.data.materials.append(principled("Ground", (0.8, 0.8, 0.8), rough=1.0))
    return g


def three_pass(objs, base):
    """lit (with ground) / bare (ground only) -> contact shadow; obj (transparent) -> subject."""
    sc = bpy.context.scene
    g = ground()
    sc.render.film_transparent = False
    sc.view_settings.exposure = 0.0     # shadow passes at the house exposure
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


def glint_pass(path):
    # reflections only: every non-metal surface becomes black gloss, so a glint shared by
    # several cap colours carries no colour of its own
    spec = principled("SpecOnly", (0, 0, 0), rough=0.2)
    for o in bpy.data.objects:
        if o.type == "MESH" and o.data.materials and o.data.materials[0].name.split(".")[0] != "Chrome":
            o.data.materials[0] = spec
    for n in ("Key", "Fill", "Strip"):
        bpy.data.objects[n].hide_render = True
    bpy.data.objects["Glint"].hide_render = False
    bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0
    bpy.context.scene.render.film_transparent = False
    bpy.context.scene.view_settings.exposure = 0.0
    render(path)


def button(cap, state):
    spec = CAPS[cap]
    z = 0.0 if state == "up" else -TRAVEL
    objs = [bezel(spec["bezel"], spec["col"]), plunger(spec["prof"], z, acrylic("Acrylic", spec["col"]))]
    objs += housing()
    return objs


def scene_key():
    reset()
    lights()
    camera(2 * BEZEL_R + 1.6, 2 * BEZEL_R + 1.6)


done_glints = set()
for cap, spec in CAPS.items():
    if ONLY and ONLY != cap:
        continue
    for state in ("up", "down"):
        scene_key()
        bpy.data.objects["Glint"].hide_render = True
        base = os.path.join(OUT, f"{cap}_{state}")
        three_pass(button(cap, state), base)
        gname = f"{spec['glint']}_{state}"
        if gname not in done_glints:
            done_glints.add(gname)
            glint_pass(os.path.join(OUT, gname + "_glint.png"))

# LED light only: white plunger, every lamp off, black world
for prof in ("cc", "cv"):
    if ONLY and ONLY != f"led_{prof}":
        continue
    for state in ("up", "down"):
        scene_key()
        for n in ("Key", "Glint", "Fill", "Strip"):
            bpy.data.objects[n].hide_render = True
        z = 0.0 if state == "up" else -TRAVEL
        bezel("black", (0, 0, 0))
        plunger(prof, z, acrylic("AcrylicW", (0.95, 0.95, 0.95)))
        housing()
        led(z, 60.0)
        sc = bpy.context.scene
        sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0
        sc.render.film_transparent = False
        sc.view_settings.exposure = 0.0
        render(os.path.join(OUT, f"ar_led_{prof}_{state}_led.png"))


# ---------------------------------------------------------------- microswitch window
def box(name, size, loc, material, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    if bevel:
        m = o.modifiers.new("bev", "BEVEL")
        m.width = bevel
        m.segments = 3
    o.data.materials.append(material)
    return o


def switch_window(state):
    """An inspection window cut in the deck under a button: the lever microswitch the plunger
    stem trips. 'down': stem lowered, lever snapped flat onto the actuator."""
    W, H, D = 1.15, 0.56, 0.42      # window opening and depth
    rim = 0.055
    objs = []
    dark = principled("Recess", (0.02, 0.02, 0.025), rough=0.8)
    # rim: a bevelled bright-metal frame, flush with the deck
    frame_mat = principled("Gunmetal", (0.12, 0.12, 0.13), metallic=1.0, rough=0.35)
    for (sx, sy, lx, ly) in ((W + 2 * rim, rim, 0, (H + rim) / 2), (W + 2 * rim, rim, 0, -(H + rim) / 2),
                             (rim, H, (W + rim) / 2, 0), (rim, H, -(W + rim) / 2, 0)):
        objs.append(box("Rim", (sx, sy, 0.03), (lx, ly, -0.005), frame_mat, bevel=0.012))
    # recess walls and floor
    objs.append(box("Floor", (W, H, 0.02), (0, 0, -D), dark))
    for (sx, sy, lx, ly) in ((W, 0.01, 0, H / 2), (W, 0.01, 0, -H / 2), (0.01, H, W / 2, 0), (0.01, H, -W / 2, 0)):
        objs.append(box("Wall", (sx, sy, D), (lx, ly, -D / 2), dark))
    # switch body (black, with a moulded white label panel) and its red actuator pin
    body = principled("SwitchBody", (0.015, 0.015, 0.017), rough=0.35, coat=0.3)
    objs.append(box("Body", (0.62, 0.22, 0.26), (0.0, 0.0, -D + 0.14), body, bevel=0.015))
    objs.append(box("Label", (0.3, 0.005, 0.1), (-0.06, -0.111, -D + 0.15), principled("Lbl", (0.75, 0.74, 0.7), rough=0.5)))
    for x in (-0.22, 0.0, 0.22):   # solder tabs
        objs.append(box("Tab", (0.05, 0.03, 0.1), (x, 0.0, -D + 0.0), principled("Brass", (0.8, 0.6, 0.3), metallic=1, rough=0.3)))
    pin_down = state == "down"
    objs.append(box("Pin", (0.06, 0.06, 0.06), (0.08, 0.0, -D + 0.29 - (0.025 if pin_down else 0)),
                    principled("Pin", srgb("#d22a1e"), rough=0.35)))
    # steel lever hinged at the left end of the body, roller at the right
    steel = principled("Steel", (0.8, 0.8, 0.82), metallic=1.0, rough=0.22)
    hinge = Vector((-0.28, 0.0, -D + 0.28))
    ang = math.radians(4 if pin_down else 16)
    L = 0.56
    lever = box("Lever", (L, 0.07, 0.014), (0, 0, 0), steel)
    lever.location = hinge + Vector((L / 2 * math.cos(ang), 0, L / 2 * math.sin(ang)))
    lever.rotation_euler = (0, -ang, 0)
    objs.append(lever)
    tip = hinge + Vector((L * math.cos(ang), 0, L * math.sin(ang) + 0.03))
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.035, depth=0.06, location=tip, rotation=(math.pi / 2, 0, 0))
    roller = bpy.context.active_object
    roller.data.materials.append(steel)
    objs.append(roller)
    # plunger stem from the button above, resting on the roller
    stem_bottom = tip.z + 0.035
    stem_top = 0.0
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.05, depth=stem_top - stem_bottom + 0.2,
                                        location=(tip.x, 0.1, (stem_top + stem_bottom + 0.2) / 2 - 0.2 + 0.1))
    stem = bpy.context.active_object
    stem.data.materials.append(principled("Stem", (0.9, 0.9, 0.88), rough=0.35, sss=0.2))
    objs.append(stem)
    # a dim lamp lives in the recess so the switch reads on dark glass too
    ld = bpy.data.lights.new("Peek", "POINT")
    ld.energy = 2.5
    ld.shadow_soft_size = 0.2
    lo = bpy.data.objects.new("Peek", ld)
    lo.location = (-0.3, -0.15, -0.05)
    bpy.context.collection.objects.link(lo)
    # deck around the window (hidden in the obj pass: only the window is the sprite)
    return objs


if not ONLY or ONLY == "switch":
    for state in ("up", "down"):
        reset()
        lights()
        camera(1.6, 0.9)
        objs = switch_window(state)
        # the recess is lit only from above through the opening: a deck plate with a hole
        bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0.0))
        deck = bpy.context.active_object
        cutter = box("Cut", (1.15, 0.56, 0.5), (0, 0, 0), principled("x", (0, 0, 0)))
        bo = deck.modifiers.new("hole", "BOOLEAN")
        bo.operation = "DIFFERENCE"
        bo.object = cutter
        bo.solver = "EXACT"
        bpy.context.view_layer.objects.active = deck
        bpy.ops.object.modifier_apply(modifier="hole")
        bpy.data.objects.remove(cutter, do_unlink=True)
        deck.data.materials.clear()
        deck.data.materials.append(principled("DeckH", (0.05, 0.04, 0.1), rough=0.5))
        deck.visible_camera = False            # shadows the recess, not seen
        sc = bpy.context.scene
        sc.render.film_transparent = True
        render(os.path.join(OUT, f"ar_switch_{state}_obj.png"))


# ---------------------------------------------------------------- bolts and coin door
def carriage_bolt():
    prof = [(0, 0.11)] + [(0.3 * math.sin(math.radians(a)), 0.11 * math.cos(math.radians(a))) for a in range(6, 91, 6)]
    prof += [(0.3, 0.0), (0, 0.0)]
    o = lathe("Bolt", prof, 96)
    o.data.materials.append(micro_bump(chrome(), 500, 0.12))
    return [o]


if not ONLY or ONLY == "bolt":
    reset()
    lights()
    camera(1.0, 1.0)
    bpy.data.objects["Glint"].hide_render = True
    three_pass(carriage_bolt(), os.path.join(OUT, "ar_bolt"))


def coin_door():
    """A small coin door: black plate, chrome frame, lit red coin-slot insert and a reject button."""
    objs = []
    plate = box("Plate", (1.25, 1.7, 0.08), (0, 0, 0.04), principled("Door", (0.02, 0.02, 0.022), rough=0.4, coat=0.5), bevel=0.03)
    objs.append(plate)
    cm = chrome()
    for (sx, sy, lx, ly) in ((1.33, 0.06, 0, 0.88), (1.33, 0.06, 0, -0.88), (0.06, 1.7, 0.66, 0), (0.06, 1.7, -0.66, 0)):
        objs.append(box("Frame", (sx, sy, 0.1), (lx, ly, 0.05), cm, bevel=0.02))
    insert = principled("Insert", srgb("#ff2a14"), rough=0.25, transmission=0.6, emit_col=srgb("#ff3a1a"), emit=3.0)
    objs.append(box("Insert", (0.5, 0.78, 0.06), (0, 0.22, 0.1), insert, bevel=0.03))
    objs.append(box("Slot", (0.06, 0.5, 0.05), (0, 0.22, 0.13), principled("Slot", (0, 0, 0), rough=0.9)))
    objs.append(box("Reject", (0.34, 0.24, 0.08), (0, -0.48, 0.1), cm, bevel=0.03))
    for x in (-0.5, 0.5):
        for y in (-0.72, 0.72):
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.05, location=(x, y, 0.08))
            s = bpy.context.active_object
            s.scale.z = 0.5
            s.data.materials.append(cm)
            objs.append(s)
    return objs


if not ONLY or ONLY == "coindoor":
    reset()
    lights()
    camera(1.9, 2.3)
    bpy.data.objects["Glint"].hide_render = True
    three_pass(coin_door(), os.path.join(OUT, "ar_coindoor"))
