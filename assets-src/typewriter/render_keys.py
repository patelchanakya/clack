"""Render typewriter key assets. Run:
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_keys.py -- <outdir> [samples]
"""
import bpy, math, sys, os

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/keys"
SAMPLES = int(argv[1]) if len(argv) > 1 else 256
os.makedirs(OUT, exist_ok=True)

PPU = 120          # pixels per blender unit
TILT = math.radians(16)
R = 1.0            # key outer radius

# ---------------------------------------------------------------- scene setup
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
    try:
        sc.view_settings.view_transform = "Standard"
        sc.view_settings.look = "None"
    except Exception:
        pass
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.78, 0.79, 0.82, 1)
    bg.inputs[1].default_value = 0.22
    return sc


def mat(name, base, metallic=0.0, rough=0.3, coat=0.0, coat_rough=0.05):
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


def lights():
    def area(name, loc, size, power, color=(1, 1, 1)):
        d = bpy.data.lights.new(name, "AREA")
        d.size = size
        d.energy = power
        d.color = color
        o = bpy.data.objects.new(name, d)
        o.location = loc
        bpy.context.collection.objects.link(o)
        # aim at origin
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
    # main light: behind-left and high, so shadows fall toward the viewer's lower right
    key = area("Key", (-3.5, 3.0, 7.0), 6.0, 1500, (1.0, 0.98, 0.95))
    key.visible_glossy = False  # big soft light for shadows only; it would glare on the glossy caps
    # small crisp window that shows as the glint on glass-topped keys
    # sits in the camera's mirror direction so the domed glass top shows a soft window glint
    g = area("Glint", (-3.0, 7.5, 17.0), 3.0, 2600)
    noshadow(g)
    g.visible_diffuse = False
    noshadow(area("Fill", (5.0, -4.0, 4.0), 6.0, 380, (0.92, 0.95, 1.0)))
    noshadow(area("Strip", (-1.0, -4.0, 6.0), 1.0, 220))


def camera(w_units, h_units, target_z=0.0):
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w_units, h_units)
    cam = bpy.data.objects.new("Cam", cd)
    dist = 20
    cam.location = (0, -dist * math.sin(TILT), target_z + dist * math.cos(TILT))
    cam.rotation_euler = (TILT, 0, 0)
    bpy.context.collection.objects.link(cam)
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x = round(w_units * PPU)
    sc.render.resolution_y = round(h_units * PPU)
    sc.render.resolution_percentage = 100


def shadow_catcher(z):
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, z))
    p = bpy.context.active_object
    p.is_shadow_catcher = True
    return p

# ---------------------------------------------------------------- geometry
def stadium(L, r, n=96):
    pts = []
    for i in range(n + 1):  # right half circle
        a = -math.pi / 2 + math.pi * i / n
        pts.append((L + r * math.cos(a), r * math.sin(a)))
    for i in range(n + 1):  # left half circle
        a = math.pi / 2 + math.pi * i / n
        pts.append((-L + r * math.cos(a), r * math.sin(a)))
    return pts


def curve_obj(name, pts, z, material, *, filled, extrude=0.0, bevel=0.0, res=6):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D" if filled else "3D"
    if filled:
        cu.fill_mode = "BOTH"
        cu.extrude = extrude
    else:
        cu.fill_mode = "FULL"
    cu.bevel_depth = bevel
    cu.bevel_resolution = res
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, (x, y) in zip(sp.points, pts):
        p.co = (x, y, 0, 1)
    sp.use_cyclic_u = True
    o = bpy.data.objects.new(name, cu)
    o.location.z = z
    o.data.materials.append(material)
    bpy.context.collection.objects.link(o)
    return o


def dome(L, r, z, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=1, location=(0, 0, z))
    o = bpy.context.active_object
    o.scale = (r, r, 0.07)
    bpy.ops.object.shade_smooth()
    o.data.materials.append(material)
    return o


def build_key(L, cap_color, z_off=0.0):
    black = mat("Cap", cap_color, rough=0.6, coat=1.0, coat_rough=0.06)
    p = black.node_tree.nodes["Principled BSDF"]
    if "Specular IOR Level" in p.inputs:
        p.inputs["Specular IOR Level"].default_value = 0.0
    chrome = mat("Chrome", (0.62, 0.62, 0.65), metallic=1.0, rough=0.16)
    gun = mat("Gun", (0.07, 0.07, 0.08), metallic=0.85, rough=0.35)
    parts = [
        # dark metal skirt (the side wall you see below the rim)
        curve_obj("Skirt", stadium(L, R), z_off + 0.0, gun, filled=True, extrude=0.16, bevel=0.03),
        # chrome retaining ring
        curve_obj("Ring", stadium(L, R - 0.05), z_off + 0.19, chrome, filled=False, bevel=0.045, res=8),
        # glossy cap face under the ring
        curve_obj("Cap", stadium(L, R - 0.11), z_off + 0.13, black, filled=True, extrude=0.06, bevel=0.03),
        # glass dome over the legend: gives a localized glint instead of a flat sheet
        dome(L, R - 0.1, z_off + 0.19, black),
        # short stem toward the lever
        curve_obj("Stem", stadium(0, 0.16), z_off - 0.55, gun, filled=True, extrude=0.4),
    ]
    return parts


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)

# ---------------------------------------------------------------- 3-pass shadow
# Pass "obj": subject only, transparent.  Pass "lit"/"bare": white ground with and
# without the subject; the luminance ratio is the shadow. Combined later in PIL.
def ground(z):
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, z))
    g = bpy.context.active_object
    g.data.materials.append(mat("Ground", (0.8, 0.8, 0.8), rough=1.0))
    return g


def three_pass(build, ground_z, base):
    sc = bpy.context.scene
    objs = build()
    g = ground(ground_z)
    sc.render.film_transparent = False
    render(base + "_lit.png")
    for o in objs:
        o.hide_render = True
    render(base + "_bare.png")
    for o in objs:
        o.hide_render = False
    g.hide_render = True
    sc.render.film_transparent = True
    render(base + "_obj.png")

# ---------------------------------------------------------------- keys
VARIANTS = {"round": 0.0}
COLORS = {"black": (0.004, 0.004, 0.005), "red": (0.16, 0.004, 0.008)}
PRESS = 0.16
for shape, L in VARIANTS.items():
    for color_name, color in COLORS.items():
        for state, z in (("up", 0.0), ("down", -PRESS)):
            reset()
            lights()
            camera(2 * L + 2 * R + 1.6, 2 * R + 1.6)
            base = os.path.join(OUT, f"key_{shape}_{color_name}_{state}")
            glint = bpy.data.objects["Glint"]
            glint.hide_render = True
            three_pass(lambda: build_key(L, color, z_off=z), -0.7, base)
            # glint-only pass, composited over the legend in-app (legend sits under the glass)
            for n in ("Key", "Fill", "Strip"):
                bpy.data.objects[n].hide_render = True
            glint.hide_render = False
            bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0
            bpy.context.scene.render.film_transparent = False
            render(base + "_glint.png")

# ---------------------------------------------------------------- typebar fan
# Bars lie back (+y) from the viewer and end in a flat "?" hook, so from the
# near-top camera they read as tall wires with hooks, like the reference.
reset()
lights()
metal = mat("Bar", (0.05, 0.05, 0.055), metallic=0.9, rough=0.25)
N, SP, LEN, HR = 18, 0.42, 1.6, 0.14
span = (N - 1) * SP


def bars():
    out = []
    for i in range(N):
        x = -span / 2 + i * SP
        pts = [(x, LEN * k / 15, 0.25 * k / 15) for k in range(16)]
        for k in range(1, 21):  # hook: up and over to the left, then down
            a = math.pi * k / 20
            pts.append((x - HR + HR * math.cos(a), LEN + HR * math.sin(a) * 1.2, 0.25))
        cu = bpy.data.curves.new(f"bar{i}", "CURVE")
        cu.dimensions = "3D"
        cu.fill_mode = "FULL"
        cu.bevel_depth = 0.032
        cu.bevel_resolution = 4
        sp = cu.splines.new("POLY")
        sp.points.add(len(pts) - 1)
        for p, c in zip(sp.points, pts):
            p.co = (*c, 1)
        o = bpy.data.objects.new(f"bar{i}", cu)
        o.data.materials.append(metal)
        bpy.context.collection.objects.link(o)
        out.append(o)
    return out


camera(span + 0.8, 2.3)
bpy.context.scene.camera.location.y += 0.9 * math.cos(TILT)
three_pass(bars, -0.35, os.path.join(OUT, "typebars"))
