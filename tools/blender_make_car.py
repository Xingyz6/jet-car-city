"""喷气小汽车：圆润的卡通喷气跑车。Blender 4.x 无头调用。

用法:
  blender -b -P tools/blender_make_car.py
输出: assets/car.glb

坐标: 米；Blender +Y 朝前、Z 朝上；原点在车底中心。
glTF 导出 Yup 后，Godot 里 -Z 为车头。
车轮物体必须以 wheel_ 开头，肚下喷口内芯以 jet_core_ 开头（car.gd 会转轮、缩放焰心）。
车身材质名必须含 Body，这样 V 键能整车换色。
"""
import bpy
import math
import os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "car.glb")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, rough=0.35, metal=0.0, emission=None, strength=1.0,
             alpha=1.0, coat=0.0, coat_rough=0.12):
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


def smooth(obj, angle=45):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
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


def box(name, size, loc, rot=(0, 0, 0), bevel=0.0, segs=2, subdiv=0, mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(45)
    if subdiv > 0:
        sub = obj.modifiers.new("sub", "SUBSURF")
        sub.levels = subdiv
        sub.render_levels = subdiv
    if bevel > 0.0 or subdiv > 0:
        apply_mods(obj)
    if mat:
        obj.data.materials.append(mat)
    smooth(obj, 50 if subdiv else 35)
    return obj


def cyl(name, radius, depth, loc, rot=(0, 0, 0), mat=None, verts=24):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=depth, location=loc, rotation=rot, vertices=verts
    )
    obj = bpy.context.object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    smooth(obj)
    return obj


def sphere(name, radius, loc, scale=(1, 1, 1), mat=None, segs=24, rings=12):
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


def torus(name, major, minor, loc, rot=(0, 0, 0), mat=None, major_seg=28, minor_seg=10):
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


# ---------- 材质 ----------
clear_scene()

BODY = make_mat("CarBody", (0.16, 0.42, 0.82), rough=0.28, metal=0.72, coat=0.9, coat_rough=0.06)
ROOF = make_mat("CarRoof", (0.93, 0.94, 0.96), rough=0.32, metal=0.55, coat=0.7, coat_rough=0.1)
GLASS = make_mat("CarGlass", (0.55, 0.78, 0.92), rough=0.04, metal=0.0, alpha=0.38)
CHROME = make_mat("CarChrome", (0.78, 0.80, 0.83), rough=0.08, metal=1.0)
RUBBER = make_mat("CarRubber", (0.02, 0.02, 0.025), rough=0.72, metal=0.0)
GAP = make_mat("CarGap", (0.01, 0.012, 0.015), rough=0.55, metal=0.15)
INTAKE = make_mat("CarIntake", (0.015, 0.016, 0.02), rough=0.45, metal=0.35)
LIGHT = make_mat("CarLight", (1.0, 0.96, 0.82), rough=0.15, metal=0.0,
                 emission=(1.0, 0.93, 0.7), strength=8.0)
AMBER = make_mat("CarAmber", (1.0, 0.55, 0.12), rough=0.25,
                 emission=(1.0, 0.45, 0.05), strength=3.0)
TAIL = make_mat("CarTail", (0.85, 0.04, 0.03), rough=0.22,
                emission=(1.0, 0.02, 0.015), strength=6.0)
JET = make_mat("CarJet", (0.55, 0.57, 0.62), rough=0.22, metal=0.95)
FLAME = make_mat("CarFlame", (1.0, 0.45, 0.08), rough=0.35,
                 emission=(1.0, 0.35, 0.02), strength=10.0)
GLOW = make_mat("CarUnderglow", (0.15, 0.55, 1.0), rough=0.4,
                emission=(0.2, 0.65, 1.0), strength=6.0)
DARK = make_mat("CarDark", (0.012, 0.014, 0.018), rough=0.6, metal=0.2)

# ---------- 车身 ----------
# 低矮的圆角舱体。细分只放在主壳体上，零件用倒角，总面数控制在 4 万三角以内。
body = box("body", (1.62, 3.55, 0.58), (0, 0.02, 0.70), bevel=0.20, segs=3, subdiv=2, mat=BODY)
skirt = box("skirt", (1.52, 3.35, 0.22), (0, 0.0, 0.40), bevel=0.06, segs=2, subdiv=1, mat=BODY)
# 引擎盖拱起
hood = box("hood", (1.40, 1.15, 0.16), (0, 1.15, 0.98), bevel=0.08, segs=2, subdiv=1, mat=BODY)
# 车顶（双色，不跟着 V 变，好认轮廓）
roof = box("roof", (1.38, 1.45, 0.16), (0, -0.18, 1.42), bevel=0.08, segs=2, subdiv=1, mat=ROOF)

# 玻璃座舱：外壳透明，里面一块深色内饰，避免透视穿帮
canopy = box("canopy", (1.28, 1.35, 0.42), (0, -0.12, 1.22), bevel=0.12, segs=2, subdiv=1, mat=GLASS)
interior = box("interior", (1.10, 1.05, 0.28), (0, -0.12, 1.12), bevel=0.06, segs=1, subdiv=0, mat=DARK)
# 前挡单独一块斜玻璃，高光更清楚
wind = box("windshield", (1.22, 0.05, 0.46), (0, 0.62, 1.22),
           rot=(math.radians(62), 0, 0), bevel=0.02, segs=1, mat=GLASS)

# 分缝（贴在壳体表面的细条）
for y, tag in ((0.55, "door_f"), (-0.85, "door_b")):
    for sx in (1, -1):
        box(f"gap_{tag}_{sx}", (0.012, 0.02, 0.42), (sx * 0.80, y, 0.78), mat=GAP)
box("gap_belt_l", (0.012, 2.6, 0.018), (0.805, 0.05, 0.95), mat=GAP)
box("gap_belt_r", (0.012, 2.6, 0.018), (-0.805, 0.05, 0.95), mat=GAP)
box("gap_hood", (1.35, 0.015, 0.012), (0, 0.55, 1.02), mat=GAP)

# 侧进气
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"intake_lip_{tag}", (0.10, 0.62, 0.20), (sx * 0.82, 0.15, 0.62), bevel=0.02, segs=1, mat=CHROME)
    box(f"intake_{tag}", (0.08, 0.48, 0.12), (sx * 0.86, 0.15, 0.62), mat=INTAKE)

# 铬条
box("trim_rocker_l", (0.04, 3.1, 0.06), (0.78, 0.0, 0.36), bevel=0.015, segs=1, mat=CHROME)
box("trim_rocker_r", (0.04, 3.1, 0.06), (-0.78, 0.0, 0.36), bevel=0.015, segs=1, mat=CHROME)
box("splitter", (1.55, 0.28, 0.06), (0, 1.78, 0.28), bevel=0.02, segs=1, mat=GAP)
box("diffuser", (1.40, 0.32, 0.08), (0, -1.78, 0.30), bevel=0.02, segs=1, mat=GAP)

# 前灯：灯罩 + 发光透镜 + 小转向灯
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"lamp_brow_{tag}", (0.34, 0.08, 0.08), (sx * 0.52, 1.72, 0.92), bevel=0.02, segs=1, mat=CHROME)
    sphere(f"light_{tag}", 0.13, (sx * 0.52, 1.78, 0.78), scale=(1.35, 0.55, 0.85), mat=LIGHT)
    sphere(f"amber_{tag}", 0.045, (sx * 0.78, 1.72, 0.70), mat=AMBER)

# 尾灯
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"tail_chrome_{tag}", (0.42, 0.06, 0.16), (sx * 0.48, -1.78, 0.82), bevel=0.02, segs=1, mat=CHROME)
    box(f"tail_{tag}", (0.34, 0.04, 0.10), (sx * 0.48, -1.80, 0.82), bevel=0.02, segs=1, mat=TAIL)

# 尾翼（名字含 spoiler，运行时就不再叠一层方块）
box("spoiler", (1.48, 0.28, 0.045), (0, -1.62, 1.38), bevel=0.02, segs=1, subdiv=1, mat=BODY)
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"spoiler_leg_{tag}", (0.05, 0.06, 0.28), (sx * 0.48, -1.62, 1.22), mat=CHROME)

# 后视镜
for sx, tag in ((1, "R"), (-1, "L")):
    box(f"mirror_stem_{tag}", (0.10, 0.04, 0.03), (sx * 0.78, 0.48, 1.05), mat=GAP)
    box(f"mirror_{tag}", (0.16, 0.10, 0.07), (sx * 0.92, 0.50, 1.08), bevel=0.02, segs=1, mat=CHROME)

# 天线
cyl("antenna", 0.015, 0.36, (0, -0.85, 1.62), verts=8, mat=CHROME)
sphere("antenna_tip", 0.04, (0, -0.85, 1.82), mat=TAIL, segs=10, rings=6)

# 车底喷口：位置对齐 car.gd 里的火焰（Godot z = -Blender y）
for sx, tx in ((1, "R"), (-1, "L")):
    for sy, ty in ((1, "F"), (-1, "B")):
        x = sx * 0.62
        y = sy * 1.28
        cyl(f"jet_{tx}{ty}", 0.22, 0.10, (x, y, 0.16), mat=JET, verts=20)
        cyl(f"jet_ring_{tx}{ty}", 0.16, 0.03, (x, y, 0.10), mat=CHROME, verts=16)
        cyl(f"jet_core_{tx}{ty}", 0.11, 0.025, (x, y, 0.09), mat=FLAME, verts=16)

# 车尾喷口（朝后，-Y），带内芯
for sx, tag in ((1, "R"), (-1, "L")):
    rot = (math.radians(90), 0, 0)
    cyl(f"jet_rear_{tag}", 0.16, 0.26, (sx * 0.38, -1.92, 0.52), rot=rot, mat=JET, verts=20)
    cyl(f"jet_rear_ring_{tag}", 0.11, 0.06, (sx * 0.38, -2.02, 0.52), rot=rot, mat=CHROME, verts=16)
    cyl(f"jet_core_rear_{tag}", 0.07, 0.04, (sx * 0.38, -2.04, 0.52), rot=rot, mat=FLAME, verts=12)

# 底灯
box("underglow", (1.15, 2.2, 0.02), (0, 0.0, 0.10), mat=GLOW)

# ---------- 轮子 ----------
AXLE = (0, math.radians(90), 0)
wheel_pos = {
    "wheel_FL": (-0.98, 1.25, 0.44),
    "wheel_FR": (0.98, 1.25, 0.44),
    "wheel_BL": (-0.98, -1.28, 0.44),
    "wheel_BR": (0.98, -1.28, 0.44),
}
for name, (x, y, z) in wheel_pos.items():
    # 轮胎外半径 = 0.32 + 0.12 = 0.44，和 car.gd 里的滚动半径一致
    tire = torus(name, 0.32, 0.11, (x, y, z), rot=AXLE, mat=RUBBER, major_seg=24, minor_seg=8)
    side = 1.0 if x > 0 else -1.0
    rim = cyl(name.replace("wheel", "rim"), 0.20, 0.12, (x + side * 0.06, y, z), rot=AXLE, mat=CHROME, verts=18)
    parent_keep(rim, tire)
    cap = cyl(name.replace("wheel", "cap"), 0.07, 0.04, (x + side * 0.12, y, z), rot=AXLE, mat=BODY, verts=12)
    parent_keep(cap, tire)
    for k in range(5):
        ang = k * math.tau / 5.0
        # 辐条在轮平面内：沿局部转过的方向放一根短圆柱
        spoke = cyl(
            f"spoke_{name}_{k}",
            0.018,
            0.18,
            (x + side * 0.07, y + math.cos(ang) * 0.10, z + math.sin(ang) * 0.10),
            rot=(0, math.radians(90), ang),
            mat=CHROME,
            verts=6,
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
print("EXPORTED", OUT, os.path.getsize(OUT), "bytes")
