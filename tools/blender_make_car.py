"""流线型喷气跑车。Blender 4.x 无头调用。

用法:
  blender -b -P tools/blender_make_car.py
输出: assets/car.glb

坐标: 米；Blender +Y 朝前、Z 朝上；原点在车底中心。
glTF Yup 之后 Godot 里 -Z 为车头。
wheel_* 会转，jet_core_* 是焰心。车身材质名含 Body，V 键整车换色。
"""
import bpy
import bmesh
import math
import os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "car.glb")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, rough=0.35, metal=0.0, emission=None, strength=1.0,
             alpha=1.0, coat=0.0, coat_rough=0.1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if "Alpha" in b.inputs:
        b.inputs["Alpha"].default_value = alpha
    if alpha < 0.999:
        m.blend_method = "BLEND"
        m.use_backface_culling = False
    if emission is not None and "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    if coat > 0.0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
        if "Coat Roughness" in b.inputs:
            b.inputs["Coat Roughness"].default_value = coat_rough
    return m


def smooth(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(60))
    except Exception:
        bpy.ops.object.shade_smooth()
    obj.select_set(False)


def apply_mods(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for mod in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception as exc:
            print("MOD FAIL", obj.name, mod.name, exc)
    obj.select_set(False)


def box(name, size, loc, rot=(0, 0, 0), mat=None, subdiv=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if subdiv > 0:
        sub = obj.modifiers.new("sub", "SUBSURF")
        sub.levels = subdiv
        sub.render_levels = subdiv
        apply_mods(obj)
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def cyl(name, radius, depth, loc, rot=(0, 0, 0), mat=None, verts=20):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=depth, location=loc, rotation=rot, vertices=verts
    )
    obj = bpy.context.object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def cone(name, r1, r2, depth, loc, rot=(0, 0, 0), mat=None, verts=20):
    bpy.ops.mesh.primitive_cone_add(
        radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=verts
    )
    obj = bpy.context.object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def sphere(name, radius, loc, scale=(1, 1, 1), mat=None, segs=28, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(
        radius=radius, location=loc, segments=segs, ring_count=rings
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def torus(name, major, minor, loc, rot, mat=None, major_seg=24, minor_seg=8):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major,
        minor_radius=minor,
        major_segments=major_seg,
        minor_segments=minor_seg,
        location=loc,
        rotation=rot,
    )
    obj = bpy.context.object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def parent_keep(child, parent):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def tri_count():
    total = 0
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total


def loft_body(name, stations, n=20, mat=None, subdiv=2):
    """stations: (y, half_width, z_center, half_height). 底部压扁，顶面圆。"""
    bm = bmesh.new()
    rings = []
    for y, hw, zc, hh in stations:
        ring = []
        for i in range(n):
            a = math.tau * i / n
            x = math.cos(a) * hw
            z = math.sin(a) * hh
            if z < 0.0:
                z *= 0.42
            ring.append(bm.verts.new((x, y, zc + z)))
        rings.append(ring)
    for ra, rb in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((ra[i], ra[j], rb[j], rb[i]))
    # 两端收成尖，法线后面统一翻 outward
    for ring, inward in ((rings[0], 1), (rings[-1], -1)):
        y = ring[0].co.y + inward * 0.04
        z = sum(v.co.z for v in ring) / len(ring)
        c = bm.verts.new((0.0, y, z))
        for i in range(n):
            j = (i + 1) % n
            if inward > 0:
                bm.faces.new((c, ring[j], ring[i]))
            else:
                bm.faces.new((c, ring[i], ring[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    sub = obj.modifiers.new("sub", "SUBSURF")
    sub.levels = subdiv
    sub.render_levels = subdiv
    apply_mods(obj)
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def fender(name, x, y, mat):
    """贴着胎冠的一小段轮眉，从车肩翻到胎外侧，不做成大圆环。"""
    bm = bmesh.new()
    sign = 1.0 if x >= 0.0 else -1.0
    radius = 0.47
    z0 = 0.44
    steps = 8
    rails = []
    for xi in (0.82, abs(x) + 0.13):
        rail = []
        for i in range(steps + 1):
            ang = math.radians(42.0 + 96.0 * i / steps)
            rail.append(bm.verts.new((
                sign * xi,
                y + math.cos(ang) * radius,
                z0 + math.sin(ang) * radius,
            )))
        rails.append(rail)
    for i in range(steps):
        bm.faces.new((rails[0][i], rails[0][i + 1], rails[1][i + 1], rails[1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    sub = obj.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    apply_mods(obj)
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


# ---------- 材质 ----------
clear_scene()

BODY = make_mat("CarBody", (0.12, 0.36, 0.78), rough=0.22, metal=0.82, coat=1.0, coat_rough=0.04)
GLASS = make_mat("CarGlass", (0.62, 0.84, 0.95), rough=0.02, metal=0.0, alpha=0.32)
CHROME = make_mat("CarChrome", (0.82, 0.84, 0.88), rough=0.06, metal=1.0)
RUBBER = make_mat("CarRubber", (0.015, 0.015, 0.018), rough=0.7, metal=0.0)
LIGHT = make_mat("CarLight", (0.85, 0.93, 1.0), rough=0.18,
                 emission=(0.75, 0.9, 1.0), strength=6.0)
TAIL = make_mat("CarTail", (1.0, 0.05, 0.04), rough=0.25,
                emission=(1.0, 0.02, 0.02), strength=5.0)
JET = make_mat("CarJet", (0.45, 0.48, 0.52), rough=0.18, metal=1.0)
FLAME = make_mat("CarFlame", (1.0, 0.42, 0.08), rough=0.4,
                 emission=(1.0, 0.32, 0.02), strength=8.0)
GLOW = make_mat("CarUnderglow", (0.15, 0.55, 1.0), rough=0.45,
                emission=(0.25, 0.6, 1.0), strength=4.0)
DARK = make_mat("CarDark", (0.01, 0.012, 0.016), rough=0.55, metal=0.1)

# 长、低、宽。座舱那一段故意压低，水滴罩才是车顶。
# y 正方向是车头。
loft_body("body", [
    (2.42, 0.06, 0.40, 0.05),
    (2.18, 0.32, 0.42, 0.09),
    (1.90, 0.62, 0.44, 0.13),
    (1.58, 0.88, 0.46, 0.16),
    (1.20, 0.96, 0.46, 0.17),
    (0.82, 0.90, 0.44, 0.16),
    (0.45, 0.84, 0.42, 0.15),
    (0.05, 0.86, 0.41, 0.15),
    (-0.40, 0.92, 0.43, 0.16),
    (-0.85, 0.98, 0.46, 0.17),
    (-1.25, 0.96, 0.50, 0.16),
    (-1.65, 0.82, 0.58, 0.13),
    (-2.00, 0.62, 0.66, 0.08),
    (-2.28, 0.28, 0.72, 0.035),
], n=20, mat=BODY, subdiv=2)

# 水滴座舱：前伸、后收，嵌进引擎盖
canopy = sphere("canopy", 1.0, (0.0, 0.28, 0.78), scale=(0.58, 0.95, 0.30), mat=GLASS, segs=32, rings=16)
for v in canopy.data.vertices:
    if v.co.y > 0.0:
        v.co.y *= 1.35
        v.co.z -= v.co.y * 0.10
    else:
        v.co.y *= 0.72
canopy.data.update()
interior = sphere("interior", 1.0, (0.0, 0.22, 0.74), scale=(0.42, 0.62, 0.18), mat=DARK, segs=16, rings=8)

# 尾翼从尾盖后面长出去，稍微带一点迎角，根部和车身连在一起
box("spoiler", (1.72, 0.72, 0.045), (0.0, -2.15, 0.86),
    rot=(math.radians(-12), 0, 0), mat=BODY, subdiv=2)

# 轮拱
for sx, tag in ((1, "R"), (-1, "L")):
    fender(f"fender_f_{tag}", sx * 1.05, 1.42, BODY)
    fender(f"fender_b_{tag}", sx * 1.08, -1.48, BODY)

# 前灯：埋进鼻锥两侧的细灯带
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"light_{tag}", (0.38, 0.016, 0.022), (sx * 0.42, 1.85, 0.50), mat=LIGHT)
# 尾灯：贴在尾盖后沿的两条灯带
box("tail_bar", (1.05, 0.02, 0.028), (0.0, -1.95, 0.62), mat=TAIL)
box("tail_deck", (0.70, 0.018, 0.02), (0.0, -2.15, 0.74), mat=TAIL)

# 后喷口：收在车尾里面，外环 + 内锥
for sx, tag in ((1, "R"), (-1, "L")):
    rot = (math.radians(90), 0, 0)
    cyl(f"jet_rear_{tag}", 0.13, 0.22, (sx * 0.28, -2.08, 0.46), rot=rot, mat=JET, verts=24)
    cyl(f"jet_rear_ring_{tag}", 0.105, 0.03, (sx * 0.28, -2.18, 0.46), rot=rot, mat=CHROME, verts=24)
    cone(f"jet_core_rear_{tag}", 0.07, 0.02, 0.10, (sx * 0.28, -2.12, 0.46), rot=rot, mat=FLAME, verts=16)

# 肚下四个小喷口，位置仍让 car.gd 的火焰对得上（Godot z = -Y）
for sx, tx in ((1, "R"), (-1, "L")):
    for sy, ty in ((1, "F"), (-1, "B")):
        x, y = sx * 0.58, sy * 1.20
        cyl(f"jet_{tx}{ty}", 0.14, 0.06, (x, y, 0.16), mat=JET, verts=16)
        cyl(f"jet_core_{tx}{ty}", 0.07, 0.02, (x, y, 0.12), mat=FLAME, verts=12)

box("underglow", (0.9, 2.4, 0.015), (0.0, -0.1, 0.12), mat=GLOW)

# ---------- 轮子（外半径 0.44）----------
AXLE = (0.0, math.radians(90.0), 0.0)
wheel_pos = {
    "wheel_FL": (-1.05, 1.42, 0.44),
    "wheel_FR": (1.05, 1.42, 0.44),
    "wheel_BL": (-1.08, -1.48, 0.44),
    "wheel_BR": (1.08, -1.48, 0.44),
}
for name, (x, y, z) in wheel_pos.items():
    tire = torus(name, 0.32, 0.12, (x, y, z), AXLE, RUBBER, 28, 10)
    side = 1.0 if x > 0.0 else -1.0
    rim = cyl(name.replace("wheel", "rim"), 0.18, 0.08, (x + side * 0.05, y, z), AXLE, CHROME, 20)
    parent_keep(rim, tire)
    cap = cyl(name.replace("wheel", "cap"), 0.055, 0.03, (x + side * 0.09, y, z), AXLE, BODY, 12)
    parent_keep(cap, tire)
    for k in range(5):
        ang = k * math.tau / 5.0
        spoke = box(
            f"spoke_{name}_{k}",
            (0.012, 0.16, 0.028),
            (x + side * 0.05, y + math.cos(ang) * 0.08, z + math.sin(ang) * 0.08),
            rot=(0.0, 0.0, ang),
            mat=CHROME,
        )
        parent_keep(spoke, tire)

print("TRIS", tri_count())
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT,
    export_format="GLB",
    export_apply=True,
    export_yup=True,
    use_selection=False,
)
print("EXPORTED", OUT, os.path.getsize(OUT))
