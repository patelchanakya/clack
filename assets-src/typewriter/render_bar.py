"""Single typebar, rendered alone so the app can animate each bar.
Run: Blender -b -P render_bar.py -- <outdir> [samples]"""
import bpy, math, sys, os
argv = sys.argv[sys.argv.index("--") + 1:]
sys.argv = [sys.argv[0], "--", argv[0], argv[1] if len(argv) > 1 else "200", "SKIP"]
src = open(os.path.join(os.path.dirname(os.path.abspath(bpy.data.filepath or __file__)), "render_keys.py")).read()
# reuse helpers only
exec(src.split("# ---------------------------------------------------------------- keys")[0])
reset(); lights()
metal = mat("Bar", (0.05, 0.05, 0.055), metallic=0.9, rough=0.25)
LEN, HR = 1.6, 0.14
def bar():
    pts = [(0, LEN * k / 15, 0.25 * k / 15) for k in range(16)]
    for k in range(1, 21):
        a = math.pi * k / 20
        pts.append((-HR + HR * math.cos(a), LEN + HR * math.sin(a) * 1.2, 0.25))
    cu = bpy.data.curves.new("bar", "CURVE"); cu.dimensions = "3D"; cu.fill_mode = "FULL"
    cu.bevel_depth = 0.032; cu.bevel_resolution = 4
    sp = cu.splines.new("POLY"); sp.points.add(len(pts) - 1)
    for p, c in zip(sp.points, pts): p.co = (*c, 1)
    o = bpy.data.objects.new("bar", cu); o.data.materials.append(metal)
    bpy.context.collection.objects.link(o)
    return [o]
camera(0.8, 2.3)
cam = bpy.context.scene.camera
cam.location.y += 0.9 * math.cos(TILT)
cam.location.x = -0.07
three_pass(bar, -0.35, os.path.join(OUT, "typebar"))
