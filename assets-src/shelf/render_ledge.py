"""Render the oak shelf ledge (front lip + top surface), seen from the shelf camera.
/Applications/Blender.app/Contents/MacOS/Blender -b -P render_ledge.py -- <outdir> [samples]
Then python3 ../composite.py <outdir> <final>. Grain runs along the plank, so the app
can stretch the image horizontally to any shelf width."""
import bpy, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/ledge"
SAMPLES = int(argv[1]) if len(argv) > 1 else 128
L, DEPTH, T = 8.0, 0.9, 0.22      # plank length, depth, thickness

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
try:
    prefs.compute_device_type = "METAL"; prefs.get_devices()
    for d in prefs.devices: d.use = True
    sc.cycles.device = "GPU"
except Exception as e:
    print("GPU unavailable", e)
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.render.film_transparent = True
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 2400, 240
world = bpy.data.worlds.new("W"); sc.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.88, 0.85, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.4

# oak: wave-texture grain along x, with noise distortion; satin oil finish
m = bpy.data.materials.new("Oak"); m.use_nodes = True
nt = m.node_tree; p = nt.nodes["Principled BSDF"]
p.inputs["Roughness"].default_value = 0.42
if "Coat Weight" in p.inputs:
    p.inputs["Coat Weight"].default_value = 0.25
tc = nt.nodes.new("ShaderNodeTexCoord")
mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (0.25, 6.0, 6.0)
nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
wave = nt.nodes.new("ShaderNodeTexWave"); wave.wave_type = "BANDS"; wave.bands_direction = "Y"
wave.inputs["Scale"].default_value = 2.2; wave.inputs["Distortion"].default_value = 7.5
wave.inputs["Detail"].default_value = 6; wave.inputs["Detail Roughness"].default_value = 0.7
nt.links.new(mp.outputs["Vector"], wave.inputs["Vector"])
ramp = nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (0.40, 0.21, 0.08, 1)     # sRGB ~ #a87c48
ramp.color_ramp.elements[1].color = (0.57, 0.35, 0.16, 1)     # sRGB ~ #c79f6e
nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])
nt.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.08
nt.links.new(wave.outputs["Fac"], bump.inputs["Height"]); nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])

bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -T / 2))
plank = bpy.context.active_object; plank.scale = (L, DEPTH, T)
bpy.ops.object.transform_apply(scale=True)
b = plank.modifiers.new("b", "BEVEL"); b.width = 0.025; b.segments = 3
plank.data.materials.append(m)

def area(name, loc, size, power):
    d = bpy.data.lights.new(name, "AREA"); d.size = size; d.energy = power
    o = bpy.data.objects.new(name, d); o.location = loc; bpy.context.collection.objects.link(o)
    o.rotation_euler = (-o.location.normalized()).to_track_quat("-Z", "Y").to_euler()
area("Spot", (0, -2.0, 6.0), 6.0, 900)
area("Fill", (0, -6, 1.5), 9.0, 260)

# same elevation as the box camera, orthographic so the plank is an even strip
cd = bpy.data.cameras.new("Cam"); cd.type = "ORTHO"; cd.ortho_scale = L * 0.98
cam = bpy.data.objects.new("Cam", cd); bpy.context.collection.objects.link(cam)
cam.location = (0, -21, 6.2 - 0.85)
cam.rotation_euler = (Vector((0, 0, -0.05)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.camera = cam

# ground below for the shadow the ledge throws on the wall is drawn in-app; render the plank only,
# but keep the 3-pass names so composite.py handles it like every other asset
os.makedirs(OUT, exist_ok=True)
bpy.ops.mesh.primitive_plane_add(size=60, location=(0, DEPTH / 2 + 0.01, 0), rotation=(math.pi / 2, 0, 0))
wall = bpy.context.active_object
wm = bpy.data.materials.new("Wall"); wm.use_nodes = True
wm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)
wall.data.materials.append(wm)
def render(path):
    sc.render.filepath = path; bpy.ops.render.render(write_still=True); print("wrote", path)
sc.render.film_transparent = False
render(os.path.join(OUT, "ledge_lit.png"))
plank.hide_render = True
render(os.path.join(OUT, "ledge_bare.png"))
plank.hide_render = False; wall.hide_render = True; sc.render.film_transparent = True
render(os.path.join(OUT, "ledge_obj.png"))
