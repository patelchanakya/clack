"""Render the Shelf's boxes. Run after labels.py:
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_boxes.py -- <outdir> [samples]
(labels/stamps are read from <outdir>/tex). Then: python3 ../composite.py <outdir> <final>

Outputs per theme: box_<id>_body (open box, with contact shadow) and box_<id>_lid (lid alone,
same camera, so the app can stack them and lift the lid off), plus box_workshop."""
import bpy, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/boxes"
SAMPLES = int(argv[1]) if len(argv) > 1 else 192
TEX = os.path.join(OUT, "tex")
THEMES = ["typewriter", "mechanical"]

W, D, H = 2.2, 1.5, 1.55     # box width, depth, height (units)
LID_H, LID_LIP = 0.3, 0.035
RES = (960, 900)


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
    sc.render.resolution_x, sc.render.resolution_y = RES
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.9, 0.88, 0.85, 1)
    bg.inputs[1].default_value = 0.35
    return sc


def principled(name, base=(0.8, 0.8, 0.8), rough=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*base, 1)
    p.inputs["Roughness"].default_value = rough
    return m, p


def kraft(name, base=(0.58, 0.38, 0.19), dark=0.76, crumple=0.0):
    """Corrugated kraft: fibre noise in colour and bump; optional crumple for wrapping paper."""
    m, p = principled(name, base, 0.82)
    nt = m.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 60; n.inputs["Detail"].default_value = 8
    nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (base[0] * dark, base[1] * dark, base[2] * dark, 1)
    ramp.color_ramp.elements[1].color = (*base, 1)
    nt.links.new(n.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
    bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.12
    if crumple:
        v = nt.nodes.new("ShaderNodeTexVoronoi"); v.inputs["Scale"].default_value = 3.5
        nt.links.new(tc.outputs["Object"], v.inputs["Vector"])
        mix = nt.nodes.new("ShaderNodeMath"); mix.operation = "ADD"
        sc = nt.nodes.new("ShaderNodeMath"); sc.operation = "MULTIPLY"; sc.inputs[1].default_value = crumple
        nt.links.new(v.outputs["Distance"], sc.inputs[0])
        nt.links.new(n.outputs["Fac"], mix.inputs[0]); nt.links.new(sc.outputs[0], mix.inputs[1])
        nt.links.new(mix.outputs[0], bump.inputs["Height"])
        bump.inputs["Strength"].default_value = 0.35
    else:
        nt.links.new(n.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])
    return m


def image_mat(name, path, alpha=False, rough=0.7):
    m, p = principled(name, rough=rough)
    nt = m.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path)
    nt.links.new(tex.outputs["Color"], p.inputs["Base Color"])
    if alpha:
        nt.links.new(tex.outputs["Alpha"], p.inputs["Alpha"])
        try:
            m.blend_method = "BLEND"
        except Exception:
            pass
    return m


def tape_mat():
    m, p = principled("Tape", (0.86, 0.8, 0.68), 0.12)
    p.inputs["Alpha"].default_value = 0.32
    if "Coat Weight" in p.inputs:
        p.inputs["Coat Weight"].default_value = 0.6
    return m


def cube(name, size, loc, mat, bevel=0.012):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = 2
    o.data.materials.append(mat)
    return o


def plane(name, w, h, loc, mat, rot=(math.pi / 2, 0, 0)):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = (w, h, 1)
    o.data.materials.append(mat)
    return o


def lights():
    def area(name, loc, size, power, color=(1, 1, 1)):
        d = bpy.data.lights.new(name, "AREA"); d.size = size; d.energy = power; d.color = color
        o = bpy.data.objects.new(name, d); o.location = loc
        bpy.context.collection.objects.link(o)
        o.rotation_euler = (-o.location.normalized()).to_track_quat("-Z", "Y").to_euler()
        return o
    area("Spot", (0.4, -2.2, 7.0), 3.0, 420, (1.0, 0.96, 0.9))   # warm spotlight from above
    area("Fill", (-5, -7, 2.5), 7, 320, (0.92, 0.94, 1.0))
    area("Rim", (4, 4, 3), 3, 160)


def camera():
    cd = bpy.data.cameras.new("Cam"); cd.lens = 205
    cam = bpy.data.objects.new("Cam", cd)
    cam.location = (0, -21, 6.2)
    bpy.context.collection.objects.link(cam)
    target = Vector((0, 0, H * 0.55))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam


def body(theme):
    k = kraft("Kraft")
    inside = kraft("Inside", (0.28, 0.18, 0.09), dark=0.7)
    t = 0.03
    parts = [
        cube("Front", (W, t, H - LID_H * 0.6), (0, -D / 2, (H - LID_H * 0.6) / 2), k),
        cube("Back", (W, t, H - LID_H * 0.6), (0, D / 2, (H - LID_H * 0.6) / 2), inside),
        cube("Left", (t, D, H - LID_H * 0.6), (-W / 2, 0, (H - LID_H * 0.6) / 2), k),
        cube("Right", (t, D, H - LID_H * 0.6), (W / 2, 0, (H - LID_H * 0.6) / 2), k),
        cube("Floor", (W, D, t), (0, 0, t / 2), inside),
    ]
    zf = -D / 2 - t / 2 - 0.004
    parts.append(plane("Label", 0.86, 0.86 * 760 / 1200, (-0.6, zf, 0.66), image_mat("Label", f"{TEX}/label_{theme}.png")))
    parts.append(plane("Stamp", 0.8, 0.8 * 300 / 1400, (0.6, zf - 0.001, 0.3), image_mat("Stamp", f"{TEX}/stamp_{theme}.png", alpha=True),
                       rot=(math.pi / 2, math.radians(4), 0)))
    parts.append(plane("TapeF", 0.2, H - LID_H * 0.6, (0, zf - 0.002, (H - LID_H * 0.6) / 2), tape_mat()))
    return parts


def lid():
    k = kraft("KraftLid", (0.62, 0.42, 0.22))
    z0 = H - LID_H
    o = [cube("Lid", (W + 2 * LID_LIP, D + 2 * LID_LIP, LID_H), (0, 0, z0 + LID_H / 2), k, bevel=0.02)]
    zf = -D / 2 - LID_LIP - 0.004
    o.append(plane("TapeL", 0.2, LID_H, (0, zf, z0 + LID_H / 2), tape_mat()))
    o.append(plane("TapeTop", 0.2, D + 2 * LID_LIP, (0, 0, H + 0.003), tape_mat(), rot=(0, 0, 0)))
    return o


def workshop():
    paper = kraft("Wrap", (0.66, 0.55, 0.38), dark=0.88, crumple=0.6)
    o = [cube("Wrapped", (W * 0.92, D * 0.92, H * 0.78), (0, 0, H * 0.39), paper, bevel=0.06)]
    twine, _ = principled("Twine", (0.42, 0.33, 0.2), 0.9)
    o.append(cube("TwineV", (0.035, D * 0.92 + 0.02, H * 0.78 + 0.02), (0.55, 0, H * 0.39), twine, bevel=0.01))
    o.append(cube("TwineH", (W * 0.92 + 0.02, 0.035, H * 0.78 + 0.02), (0, -0.1, H * 0.39), twine, bevel=0.01))
    o.append(plane("Stamp", 1.5, 1.5 * 300 / 1600, (-0.1, -D * 0.46 - 0.02, H * 0.42),
                   image_mat("WStamp", f"{TEX}/stamp_workshop.png", alpha=True), rot=(math.pi / 2, math.radians(-3), 0)))
    return o


def ground():
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    g = bpy.context.active_object
    m, _ = principled("Ground", (0.8, 0.8, 0.8), 1.0)
    g.data.materials.append(m)
    return g


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


def three_pass(objs, base):
    sc = bpy.context.scene
    g = ground()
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


def scene():
    reset(); lights(); camera()


ONLY = os.environ.get("BOX_ONLY")
for theme in THEMES:
    if ONLY and ONLY != theme:
        continue
    scene()
    b = body(theme)
    l = lid()
    for o in l:
        o.hide_render = True
    three_pass(b, os.path.join(OUT, f"box_{theme}_body"))
    # lid alone (no shadow pass): the body under it stays hidden
    for o in b:
        o.hide_render = True
    for o in l:
        o.hide_render = False
    render(os.path.join(OUT, f"box_{theme}_lid.png"))
    # sealed preview (body + lid) for checking only
    for o in b:
        o.hide_render = False
    render(os.path.join(OUT, f"check_{theme}_sealed.png"))

if not ONLY or ONLY == "workshop":
    scene()
    three_pass(workshop(), os.path.join(OUT, "box_workshop"))
