"""生成主角小车（早期动画片那种圆润小汽车）。Blender 5.x 无头模式调用。

用法:
  Blender -b -P blender_make_car.py
输出: assets/car.glb
坐标约定: 米为单位；+Y 为车头方向；Z 向上；原点在车底中心。
glTF 导出后 Godot 里 -Z 为前，脚本已按 Blender +Y -> glTF -Z 处理。
"""
import bpy
import math
import os

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "car.glb")

# ---------- 工具 ----------

def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, rough=0.45, metal=0.0, emission=None, strength=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission is not None:
        if "Emission Color" in b.inputs:
            b.inputs["Emission Color"].default_value = (*emission, 1.0)
            b.inputs["Emission Strength"].default_value = strength
    return m


def smooth(o, angle=35):
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    except Exception:
        bpy.ops.object.shade_smooth()


def rounded_box(name, size, loc, bevel=0.12, segs=3, material=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = o.modifiers.new("bev", 'BEVEL')
    mod.width = bevel
    mod.segments = segs
    mod.limit_method = 'ANGLE'
    mod.angle_limit = math.radians(40)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    if material:
        o.data.materials.append(material)
    smooth(o)
    return o


def cyl(name, radius, depth, loc, rot=(0, 0, 0), material=None, verts=32):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc,
                                        rotation=rot, vertices=verts)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    smooth(o)
    return o


def sphere(name, radius, loc, material=None, segs=24, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=loc,
                                         segments=segs, ring_count=rings)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    smooth(o)
    return o


# ---------- 建模 ----------
clear_scene()

BODY = make_mat("CarBody", (0.44, 0.72, 0.92), rough=0.35)      # 天蓝车身
ROOF = make_mat("CarRoof", (0.97, 0.96, 0.92), rough=0.4)       # 奶油白车顶
GLASS = make_mat("CarGlass", (0.42, 0.66, 0.78), rough=0.12)    # 车窗青蓝
DARK = make_mat("CarDark", (0.16, 0.17, 0.19), rough=0.7)       # 轮胎/缝隙
CREAM = make_mat("CarCream", (0.99, 0.94, 0.83), rough=0.5)     # 轮毂/保险杠
LIGHT = make_mat("CarLight", (1.0, 0.97, 0.85), rough=0.2,
                 emission=(1.0, 0.93, 0.72), strength=1.6)       # 前灯
TAIL = make_mat("CarTail", (0.95, 0.32, 0.30), rough=0.25,
                emission=(0.9, 0.15, 0.12), strength=1.2)        # 尾灯
JET = make_mat("CarJet", (0.72, 0.74, 0.78), rough=0.25, metal=0.85)  # 喷口外壳
FLAME = make_mat("CarFlame", (1.0, 0.62, 0.20), rough=0.3,
                 emission=(1.0, 0.55, 0.12), strength=3.0)       # 喷口内焰

parts = []

# 车身：低矮圆润的大盒子
parts.append(rounded_box("body", (1.86, 4.10, 0.78), (0, 0, 0.76),
                         bevel=0.30, segs=5, material=BODY))
# 车身下裙（略窄，显得有重量）
parts.append(rounded_box("skirt", (1.74, 3.86, 0.26), (0, 0, 0.42),
                         bevel=0.10, segs=3, material=BODY))
# 座舱
parts.append(rounded_box("cabin", (1.62, 2.05, 0.62), (0, -0.22, 1.34),
                         bevel=0.24, segs=5, material=ROOF))
# 前挡风（斜插在座舱前部）
parts.append(rounded_box("windshield", (1.46, 0.06, 0.50), (0, 0.80, 1.30),
                         bevel=0.05, segs=2, material=GLASS))
# 侧窗
parts.append(rounded_box("win_L", (0.04, 1.45, 0.38), (0.815, -0.22, 1.38),
                         bevel=0.04, segs=2, material=GLASS))
parts.append(rounded_box("win_R", (0.04, 1.45, 0.38), (-0.815, -0.22, 1.38),
                         bevel=0.04, segs=2, material=GLASS))
# 后窗
parts.append(rounded_box("win_back", (1.38, 0.06, 0.40), (0, -1.24, 1.34),
                         bevel=0.05, segs=2, material=GLASS))

# 保险杠
parts.append(rounded_box("bumper_f", (1.80, 0.22, 0.30), (0, 2.02, 0.60),
                         bevel=0.10, segs=3, material=CREAM))
parts.append(rounded_box("bumper_b", (1.80, 0.22, 0.30), (0, -2.02, 0.60),
                         bevel=0.10, segs=3, material=CREAM))

# 前大灯（圆灯泡，哆啦A梦式大眼）
for sx, tag in ((1, "R"), (-1, "L")):
    parts.append(sphere(f"light_{tag}", 0.20, (sx * 0.62, 2.00, 0.98), LIGHT))
# 尾灯
for sx, tag in ((1, "R"), (-1, "L")):
    parts.append(rounded_box(f"tail_{tag}", (0.30, 0.06, 0.16),
                             (sx * 0.62, -2.02, 0.96), bevel=0.03, segs=2, material=TAIL))

# 车底喷气口（四个，朝下）
for sx, tx in ((1, "R"), (-1, "L")):
    for sy, ty in ((1, "F"), (-1, "B")):
        parts.append(cyl(f"jet_{tx}{ty}", 0.26, 0.16, (sx * 0.62, sy * 1.28, 0.21),
                         material=JET))
        parts.append(cyl(f"jet_core_{tx}{ty}", 0.19, 0.05, (sx * 0.62, sy * 1.28, 0.115),
                         material=FLAME))

# 车轮（圆柱轴沿 X，命名带位置，Godot 里可旋转）
wheel_pos = {
    "wheel_FL": (-0.88, 1.32, 0.44),
    "wheel_FR": (0.88, 1.32, 0.44),
    "wheel_BL": (-0.88, -1.30, 0.44),
    "wheel_BR": (0.88, -1.30, 0.44),
}
for name, (x, y, z) in wheel_pos.items():
    wheel = cyl(name, 0.44, 0.30, (x, y, z), rot=(0, math.radians(90), 0),
                material=DARK)
    wheel["is_wheel"] = True
    parts.append(wheel)
    hub = cyl(name.replace("wheel", "hub"), 0.20, 0.32, (x * 1.02, y, z),
              rot=(0, math.radians(90), 0), material=CREAM, verts=20)
    hub.parent = wheel
    hub.matrix_parent_inverse = wheel.matrix_world.inverted()

# 车顶小天线 / 装饰鳍
parts.append(cyl("fin", 0.03, 0.42, (0, -1.15, 1.72), material=CREAM, verts=8))
parts.append(sphere("fin_tip", 0.09, (0, -1.15, 1.94), TAIL))

# 尾翼（Godot 里若模型已带 spoiler，运行时不再叠一层）
parts.append(rounded_box("spoiler", (1.55, 0.32, 0.055), (0, -1.78, 1.48),
                         bevel=0.02, segs=2, material=BODY))
for sx in (0.48, -0.48):
    parts.append(rounded_box(f"spoiler_leg_{sx}", (0.06, 0.08, 0.32), (sx, -1.78, 1.30),
                             bevel=0.01, segs=1, material=DARK))
# 侧进气口
for sx, tag in ((1, "R"), (-1, "L")):
    parts.append(rounded_box(f"intake_{tag}", (0.08, 0.55, 0.16), (sx * 0.92, 0.35, 0.72),
                             bevel=0.02, segs=1, material=DARK))
# 轮毂辐条
for name, (x, y, z) in list(wheel_pos.items()):
    for k in range(5):
        spoke = cyl(f"spoke_{name}_{k}", 0.035, 0.28, (x * 1.01, y, z),
                    rot=(0, math.radians(90), math.radians(k * 36)), material=CREAM, verts=6)
        spoke.parent = bpy.data.objects[name]
        spoke.matrix_parent_inverse = bpy.data.objects[name].matrix_world.inverted()

# 合并到集合下，保留独立物体（车轮要单独转）
for o in parts:
    o.select_set(False)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT,
    export_format='GLB',
    export_apply=True,
    export_yup=True,
    use_selection=False,
)
print("EXPORTED", OUT, os.path.getsize(OUT), "bytes")
