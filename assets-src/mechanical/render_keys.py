"""Render Mechanical (1980s cream/grey keycap) key assets. Run:
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_keys.py -- <outdir> [samples]

Same framing contract as the typewriter keys (KeyRenderer): PPU 120 px per unit, key face
2 units across, 0.8 units of shadow room on each side, camera tilted 16 degrees. Each key
is rendered with its switch housing beneath it, so the keyboard needs no plate or case
(themes never paint a background).
"""
import bpy, bmesh, math, sys, os

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/mk"
SAMPLES = int(argv[1]) if len(argv) > 1 else 256
os.makedirs(OUT, exist_ok=True)

PPU = 120
TILT = math.radians(16)
HALF = 1.0          # half the cap footprint (face = 2 units)
CAP_H = 0.62        # cap height
TOP_INSET = 0.2     # top surface is smaller than the base (sculpted sides)
PRESS = 0.2         # switch travel shown in the "down" render
DISH = 0.06         # dish depth at the centre of the top

EXPOSURE = -1.1

# linear-space colours (sRGB #d9ccab cream, #938d80 warm grey, #ad5f30 muted orange)
COLORS = {
    "cream": (0.693, 0.604, 0.402),
    "grey": (0.300, 0.276, 0.222),
    "orange": (0.42, 0.115, 0.03),
}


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
        sc.view_settings.exposure = EXPOSURE   # light caps under the rig tuned for black ones
    except Exception:
        pass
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


def abs_plastic(name, base):
    """Satin ABS with a fine sparkle-free texture: bump from noise, slight subsurface warmth."""
    m = mat(name, base, rough=0.48)
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 420.0
    noise.inputs["Detail"].default_value = 2.0
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.08
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])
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
    # same rig as the typewriter so both themes are lit from the same window
    key = area("Key", (-3.5, 3.0, 7.0), 6.0, 1500, (1.0, 0.98, 0.95))
    key.visible_glossy = False
    g = area("Glint", (-3.0, 7.5, 17.0), 3.0, 900)
    noshadow(g)
    g.visible_diffuse = False
    noshadow(area("Fill", (5.0, -4.0, 4.0), 6.0, 380, (0.92, 0.95, 1.0)))
    noshadow(area("Strip", (-1.0, -4.0, 6.0), 1.0, 220))


def camera(w_units, h_units):
    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w_units, h_units)
    cam = bpy.data.objects.new("Cam", cd)
    dist = 20
    cam.location = (0, -dist * math.sin(TILT), dist * math.cos(TILT))
    cam.rotation_euler = (TILT, 0, 0)
    bpy.context.collection.objects.link(cam)
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x = round(w_units * PPU)
    sc.render.resolution_y = round(h_units * PPU)
    sc.render.resolution_percentage = 100


def rounded_rect(bm, half, r, z, n=10):
    """Ring of verts: a square of half-size `half` with corner radius `r`, at height z."""
    verts = []
    corners = [(half - r, half - r, 0), (-(half - r), half - r, 90), (-(half - r), -(half - r), 180), (half - r, -(half - r), 270)]
    for cx, cy, start in corners:
        for i in range(n + 1):
            a = math.radians(start + 90 * i / n)
            verts.append(bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    return verts


def keycap(color, z_off):
    """Sculpted cap: rounded square base, tapered sides, cylindrical dish cut into the top."""
    bm = bmesh.new()
    base = rounded_rect(bm, HALF - 0.02, 0.16, 0.0)
    mid = rounded_rect(bm, HALF - TOP_INSET * 0.55, 0.2, CAP_H * 0.75)
    top = rounded_rect(bm, HALF - TOP_INSET, 0.24, CAP_H)
    for a, b in ((base, mid), (mid, top)):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(top)
    bm.faces.new(list(reversed(base)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Cap")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("Cap", me)
    bpy.context.collection.objects.link(o)
    # dish: a big cylinder running front to back, sunk DISH below the top at its centre
    R_DISH = 3.2
    bpy.ops.mesh.primitive_cylinder_add(vertices=256, radius=R_DISH, depth=6,
                                        location=(0, 0, CAP_H + R_DISH - DISH), rotation=(math.pi / 2, 0, 0))
    cyl = bpy.context.active_object
    boo = o.modifiers.new("dish", "BOOLEAN")
    boo.operation = "DIFFERENCE"
    boo.object = cyl
    boo.solver = "EXACT"
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dish")
    bpy.data.objects.remove(cyl, do_unlink=True)
    bev = o.modifiers.new("bev", "BEVEL")
    bev.width = 0.04
    bev.segments = 4
    bev.limit_method = "ANGLE"
    bev.angle_limit = math.radians(25)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    except Exception:
        bpy.ops.object.shade_smooth()
    wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    o.location.z = z_off
    o.data.materials.clear()   # the boolean leaves an empty slot that would win over the plastic
    o.data.materials.append(abs_plastic("ABS", color))
    return o


def housing():
    """Dark switch housing beneath the cap: what peeks between and below keys."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.25))
    h = bpy.context.active_object
    h.scale = (1.5, 1.5, 0.5)
    m = h.modifiers.new("bev", "BEVEL")
    m.width = 0.06
    m.segments = 3
    h.data.materials.append(mat("Housing", (0.018, 0.018, 0.02), rough=0.55))
    return [h]


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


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
    # shadow passes at the typewriter's exposure so both themes cast the same shadow
    sc.view_settings.exposure = 0.0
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


ONLY = os.environ.get("MK_ONLY")
for color_name, color in COLORS.items():
    if ONLY and color_name != ONLY:
        continue
    for state, z in (("up", 0.0), ("down", -PRESS)):
        reset()
        lights()
        camera(2 * HALF + 1.6, 2 * HALF + 1.6)
        base = os.path.join(OUT, f"key_sq_{color_name}_{state}")
        glint = bpy.data.objects["Glint"]
        glint.hide_render = True
        three_pass(lambda: [keycap(color, z)] + housing(), -0.56, base)
        for n in ("Key", "Fill", "Strip"):
            bpy.data.objects[n].hide_render = True
        glint.hide_render = False
        bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0
        bpy.context.scene.render.film_transparent = False
        render(base + "_glint.png")
