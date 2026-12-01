"""生成纽约世界贸易中心（原双塔）。Blender 5.x 无头。

用法: Blender -b -P blender_make_wtc.py
输出: assets/wtc.glb + shots/wtc_preview.png
坐标: 米；+Y 为广场正面；X 为双塔并排方向；Z 向上；原点在广场中心。
真实数据: 塔底 63.4m×63.4m，屋顶 417m，110 层，双塔中心距 76m，北塔天线顶 526m。
"""
import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/wtc.glb")
PREVIEW = os.path.join(ROOT, "shots/wtc_preview.png")

SIDE = 63.4
ROOF = 417.0
GAP = 96.0
N_STRIP = 30


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, rough=0.5, metal=0.0, emission=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission is not None:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    return m


def box(name, size, loc, material=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material:
        o.data.materials.append(material)
    return o


def cyl(name, r, h, loc, material=None, verts=16, r2=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r,
                                    radius2=(r if r2 is None else r2),
                                    depth=h, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def sphere(name, r, loc, material=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=20, ring_count=12)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


clear()
ALUM = mat("Alum", (0.80, 0.81, 0.82), rough=0.18, metal=0.94)
ALUM_D = mat("AlumDark", (0.42, 0.44, 0.48), rough=0.26, metal=0.88)
GLASS = mat("Glass", (0.14, 0.18, 0.24), rough=0.05, metal=0.14,
            emission=(1.0, 0.80, 0.52), strength=2.4)
GLASS_L = mat("GlassLight", (0.55, 0.70, 0.82), rough=0.06, metal=0.1,
              emission=(0.7, 0.86, 1.0), strength=1.6)
CONC = mat("Concrete", (0.56, 0.56, 0.54), rough=0.84)
LOBBY = mat("Lobby", (0.08, 0.10, 0.13), rough=0.1, metal=0.04,
            emission=(1.0, 0.84, 0.58), strength=1.8)
STEEL = mat("Steel", (0.66, 0.67, 0.68), rough=0.22, metal=0.9)
BRONZE = mat("Bronze", (0.66, 0.44, 0.22), rough=0.26, metal=0.94)
CROWN = mat("Crown", (1.0, 0.86, 0.6), rough=0.22,
            emission=(1.0, 0.72, 0.36), strength=4.8)
BEACON = mat("Beacon", (1.0, 0.16, 0.06), rough=0.3,
             emission=(1.0, 0.08, 0.03), strength=8.0)

P = []
D = []


def tower(cx, name, with_antenna):
    """单座塔：玻璃芯 + 四面竖向铝条 + 角柱 + 底部大厅 + 顶部机房。"""
    # 玻璃主体（略微内收，让外面竖条凸出来）
    P.append(box(f"{name}_core", (SIDE - 1.2, SIDE - 1.2, ROOF), (cx, 0, ROOF * 0.5), GLASS))
    # 竖向铝条：每面 N_STRIP 根
    step = SIDE / N_STRIP
    for f in range(4):
        for i in range(N_STRIP):
            off = -SIDE * 0.5 + (i + 0.5) * step
            h = ROOF - 12.0
            z = 12.0 + h * 0.5
            if f == 0:      # +Y 面
                P.append(box(f"{name}_s{f}_{i}", (0.75, 0.5, h), (cx + off, SIDE * 0.5, z), ALUM))
            elif f == 1:    # -Y 面
                P.append(box(f"{name}_s{f}_{i}", (0.75, 0.5, h), (cx + off, -SIDE * 0.5, z), ALUM))
            elif f == 2:    # +X 面
                P.append(box(f"{name}_s{f}_{i}", (0.5, 0.75, h), (cx + SIDE * 0.5, off, z), ALUM))
            else:           # -X 面
                P.append(box(f"{name}_s{f}_{i}", (0.5, 0.75, h), (cx - SIDE * 0.5, off, z), ALUM))
    # 四角柱（更粗）
    for sx in (-1, 1):
        for sy in (-1, 1):
            P.append(box(f"{name}_corner_{sx}_{sy}", (2.2, 2.2, ROOF - 10.0),
                         (cx + sx * SIDE * 0.5, sy * SIDE * 0.5, 10.0 + (ROOF - 10.0) * 0.5), ALUM_D))
    # 底部三层大厅（更通透、柱子更稀）
    P.append(box(f"{name}_lobby", (SIDE + 0.6, SIDE + 0.6, 11.0), (cx, 0, 5.5), LOBBY))
    for f in range(4):
        for i in range(10):
            off = -SIDE * 0.5 + (i + 0.5) * (SIDE / 10.0)
            if f == 0:
                P.append(box(f"{name}_lb{f}_{i}", (1.4, 1.2, 11.0), (cx + off, SIDE * 0.5 + 0.3, 5.5), ALUM_D))
            elif f == 1:
                P.append(box(f"{name}_lb{f}_{i}", (1.4, 1.2, 11.0), (cx + off, -SIDE * 0.5 - 0.3, 5.5), ALUM_D))
            elif f == 2:
                P.append(box(f"{name}_lb{f}_{i}", (1.2, 1.4, 11.0), (cx + SIDE * 0.5 + 0.3, off, 5.5), ALUM_D))
            else:
                P.append(box(f"{name}_lb{f}_{i}", (1.2, 1.4, 11.0), (cx - SIDE * 0.5 - 0.3, off, 5.5), ALUM_D))
    # 顶部机械层 + 女儿墙 + 夜景冠灯
    P.append(box(f"{name}_mech", (SIDE + 1.4, SIDE + 1.4, 9.0), (cx, 0, ROOF - 4.5), ALUM_D))
    P.append(box(f"{name}_mech_louv", (SIDE + 1.0, SIDE + 1.0, 2.2), (cx, 0, ROOF - 1.0), STEEL))
    for face, loc, size in (
        (0, (cx, SIDE * 0.5 + 0.35, ROOF - 6.2), (SIDE - 2.0, 0.45, 1.3)),
        (1, (cx, -SIDE * 0.5 - 0.35, ROOF - 6.2), (SIDE - 2.0, 0.45, 1.3)),
        (2, (cx + SIDE * 0.5 + 0.35, 0, ROOF - 6.2), (0.45, SIDE - 2.0, 1.3)),
        (3, (cx - SIDE * 0.5 - 0.35, 0, ROOF - 6.2), (0.45, SIDE - 2.0, 1.3)),
    ):
        P.append(box(f"{name}_crown_{face}", size, loc, CROWN))
    for sx in (-1, 1):
        for sy in (-1, 1):
            P.append(box(f"{name}_beacon_{sx}_{sy}", (1.6, 1.6, 1.4),
                         (cx + sx * (SIDE * 0.5 - 1.6), sy * (SIDE * 0.5 - 1.6), ROOF + 1.5), BEACON))
    # 楼层腰线：和竖向铝条一起读成窗格。低画质整组隐藏。
    z = 20.0
    bi = 0
    while z < ROOF - 16.0:
        D.append(box(f"{name}_bandY_{bi}", (SIDE + 0.3, 0.55, 1.05), (cx, SIDE * 0.5 + 0.22, z), ALUM))
        D.append(box(f"{name}_bandY2_{bi}", (SIDE + 0.3, 0.55, 1.05), (cx, -SIDE * 0.5 - 0.22, z), ALUM))
        D.append(box(f"{name}_bandX_{bi}", (0.55, SIDE + 0.3, 1.05), (cx + SIDE * 0.5 + 0.22, 0, z), ALUM))
        D.append(box(f"{name}_bandX2_{bi}", (0.55, SIDE + 0.3, 1.05), (cx - SIDE * 0.5 - 0.22, 0, z), ALUM))
        z += 14.8
        bi += 1
    # 天线（只在北塔）
    if with_antenna:
        P.append(cyl(f"{name}_ant_base", 3.0, 10.0, (cx, 0, ROOF + 5.0), STEEL, verts=12, r2=2.0))
        P.append(cyl(f"{name}_ant", 1.8, 88.0, (cx, 0, ROOF + 54.0), STEEL, verts=12, r2=0.5))
        P.append(cyl(f"{name}_ant2", 0.5, 8.0, (cx, 0, ROOF + 102.0), STEEL, verts=8, r2=0.25))
        P.append(sphere(f"{name}_ant_beacon", 1.6, (cx, 0, ROOF + 108.0), BEACON))
        for k in range(4):
            P.append(box(f"{name}_ant_ring_{k}", (5.0 - k * 0.8, 5.0 - k * 0.8, 0.8),
                         (cx, 0, ROOF + 18.0 + k * 22.0), ALUM_D))


# 双塔（北塔 = +Y 侧，带天线）
tower(-GAP * 0.5, "N", True)
tower(GAP * 0.5, "S", False)

# 广场（抬高 1.2m 的平台）
P.append(box("plaza", (230.0, 140.0, 1.2), (0, 10.0, 0.6), CONC))
for k in range(3):
    P.append(box(f"plaza_step_{k}", (150.0 - k * 1.0, 1.6, 0.4),
                 (0, 76.0 + k * 1.6, 0.2 + 0.4 * (2 - k)), CONC))
# 广场中央的青铜球（Koenig Sphere）
P.append(cyl("sphere_base", 7.0, 3.0, (0, 18.0, 2.7), CONC, verts=20))
P.append(sphere("sphere", 4.6, (0, 18.0, 8.8), BRONZE))

# 塔脚下不放假楼，保持开阔

def _join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj


core = _join(P, "Core")
detail = _join(D, "Detail")
print("TRIS core", sum(max(len(p.vertices) - 2, 0) for p in core.data.polygons),
      "detail", sum(max(len(p.vertices) - 2, 0) for p in detail.data.polygons))
bpy.ops.object.select_all(action='DESELECT')

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB',
                          export_apply=True, export_yup=True, use_selection=False)
print("EXPORTED", OUT, os.path.getsize(OUT))
if os.environ.get("SKIP_PREVIEW") == "1":
    raise SystemExit(0)

# 预览
scene = bpy.context.scene
try:
    scene.render.engine = 'BLENDER_EEVEE_NEXT'
except Exception:
    scene.render.engine = 'BLENDER_EEVEE'

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 52
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
cam.location = (470, 720, 250)
tgt = bpy.data.objects.new("T", None)
scene.collection.objects.link(tgt)
tgt.location = (0, 0, 215)
c = cam.constraints.new('TRACK_TO')
c.target = tgt
c.track_axis = 'TRACK_NEGATIVE_Z'
c.up_axis = 'UP_Y'
scene.camera = cam

sd = bpy.data.lights.new("Sun", 'SUN')
sd.energy = 2.8
su = bpy.data.objects.new("Sun", sd)
su.rotation_euler = (math.radians(52), math.radians(8), math.radians(-35))
scene.collection.objects.link(su)

world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.68, 0.85, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
scene.world = world

scene.render.resolution_x = 1000
scene.render.resolution_y = 900
scene.render.filepath = PREVIEW
bpy.ops.render.render(write_still=True)
print("PREVIEW", PREVIEW)
