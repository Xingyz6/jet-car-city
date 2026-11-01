"""东方明珠广播电视塔（低模 v2：三斜撑腿版）。Blender 5.x 无头。

用法: Blender -b -P blender_make_oriental.py
输出: assets/oriental.glb + shots/oriental_preview.png
坐标: 米；Z 向上；原点在塔基中心。总高 468m。
"""
import bpy
import math
import os

ROOT = os.path.expanduser("~/游戏/jet-car-city")
OUT = os.path.join(ROOT, "assets/oriental.glb")
PREVIEW = os.path.join(ROOT, "shots/oriental_preview.png")


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, rough=0.45, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def cyl(name, r, h, loc, material=None, verts=24, r2=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r,
                                    radius2=(r if r2 is None else r2),
                                    depth=h, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def box(name, size, loc, material=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material:
        o.data.materials.append(material)
    return o


def sphere(name, r, loc, material=None, seg=28, ring_c=18):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=ring_c)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def ring(name, major, minor, z, material):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     location=(0, 0, z),
                                     major_segments=36, minor_segments=8)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


clear()
STEEL = mat("Steel", (0.66, 0.68, 0.71), rough=0.32, metal=0.5)
STEEL_D = mat("SteelDark", (0.50, 0.53, 0.57), rough=0.4, metal=0.5)
PEARL = mat("Pearl", (0.68, 0.67, 0.66), rough=0.3, metal=0.3)
PEARL_D = mat("PearlDark", (0.55, 0.54, 0.54), rough=0.35, metal=0.3)
BASE = mat("Base", (0.66, 0.65, 0.62), rough=0.85)
GLASS = mat("Glass", (0.22, 0.26, 0.30), rough=0.15)

P = []

# ---------------- 塔基 ----------------
P.append(cyl("podium", 46.0, 4.0, (0, 0, 2.0), BASE, verts=40))
P.append(cyl("podium2", 40.0, 4.0, (0, 0, 6.0), BASE, verts=40))
P.append(cyl("lobby", 19.0, 12.0, (0, 0, 9.0), BASE, verts=36))
for i in range(14):
    a = math.radians(i * (360.0 / 14))
    P.append(box(f"lob_col_{i}", (2.0, 2.0, 14.0),
                 (math.cos(a) * 24.5, math.sin(a) * 24.5, 11.0), STEEL_D))

# ---------------- 三根斜撑腿 ----------------
R_BASE = 32.0
R_TOP = 12.0
Y_BASE = 6.0
Y_TOP = 58.0
LEG_ANGLES = [90.0, 210.0, 330.0]

dz = Y_TOP - Y_BASE
dr = R_BASE - R_TOP
leg_len = math.hypot(dz, dr)
tilt = math.atan2(dr, dz)
rmid = (R_BASE + R_TOP) * 0.5
zmid = (Y_BASE + Y_TOP) * 0.5

for i, ang in enumerate(LEG_ANGLES):
    th = math.radians(ang)
    px = math.cos(th) * rmid
    py = math.sin(th) * rmid
    P.append(cyl(f"leg_{i}", 4.9, leg_len, (px, py, zmid), STEEL,
                 verts=18, r2=4.1, rot=(0, -tilt, th)))
    P.append(cyl(f"leg_foot_{i}", 6.0, 6.0,
                 (math.cos(th) * R_BASE, math.sin(th) * R_BASE, 9.0), STEEL_D, verts=18))

# 连系桁架
for zk, rk in ((20.0, 26.6), (36.0, 20.5), (48.0, 15.8)):
    P.append(ring(f"brace_{int(zk)}", rk, 0.75, zk, STEEL_D))

# 腿间斜撑
for i in range(3):
    a1 = math.radians(LEG_ANGLES[i])
    a2 = math.radians(LEG_ANGLES[(i + 1) % 3])
    for (z1, r1, z2, r2) in ((20.0, 26.6, 36.0, 20.5), (36.0, 20.5, 48.0, 15.8)):
        p1 = (math.cos(a1) * r1, math.sin(a1) * r1, z1)
        p2 = (math.cos(a2) * r2, math.sin(a2) * r2, z2)
        mx = (p1[0] + p2[0]) * 0.5
        my = (p1[1] + p2[1]) * 0.5
        mz = (p1[2] + p2[2]) * 0.5
        dx = p2[0] - p1[0]
        dy = p2[1] - p1[1]
        dzz = p2[2] - p1[2]
        ln = math.sqrt(dx * dx + dy * dy + dzz * dzz)
        yaw = math.atan2(dy, dx)
        pitch = math.atan2(math.hypot(dx, dy), dzz)
        P.append(box(f"diag_{i}_{int(z1)}_{int(z2)}", (0.9, 0.9, ln), (mx, my, mz),
                     STEEL_D, rot=(pitch, 0, yaw)))

# ---------------- 下球体 ----------------
LOW_Y = 62.0
LOW_R = 28.0
P.append(sphere("low_sphere", LOW_R, (0, 0, LOW_Y), PEARL, seg=36, ring_c=24))
for dy in (-14.0, 0.0, 14.0):
    rr = math.sqrt(max(LOW_R * LOW_R - dy * dy, 1.0))
    P.append(ring(f"low_band_{int(dy)}", rr + 0.15, 0.28, LOW_Y + dy, STEEL_D))
for dy in (-8.0, 8.0):
    rr = math.sqrt(max(LOW_R * LOW_R - dy * dy, 1.0))
    P.append(ring(f"low_win_{int(dy)}", rr + 0.1, 0.55, LOW_Y + dy, GLASS))
for i in range(5):
    a = math.radians(i * 72 + 18)
    P.append(sphere(f"low_small_{i}", 6.5,
                    (math.cos(a) * 14.0, math.sin(a) * 14.0, 34.0), PEARL_D, seg=18, ring_c=12))

# ---------------- 中段塔身 ----------------
P.append(cyl("shaft_low", 3.8, 30.0, (0, 0, 105.0), STEEL, verts=16))
P.append(cyl("shaft", 3.2, 130.0, (0, 0, 185.0), STEEL, verts=16))
# 竖向肋（骨架感）
for i in range(12):
    a = math.radians(i * 30)
    P.append(box(f"shaft_rib_{i}", (0.85, 0.85, 130.0),
                 (math.cos(a) * 4.1, math.sin(a) * 4.1, 185.0), STEEL))
# 环箍（每 20m 一道）
for k in range(10):
    P.append(ring(f"shaft_ring_{k}", 4.15, 0.22, 94.0 + k * 16.0, STEEL_D))

# ---------------- 上球体 ----------------
UP_Y = 263.0
UP_R = 20.5
# 下方过渡颈（从塔身放大到球体）
P.append(cyl("up_neck", 7.0, 22.0, (0, 0, UP_Y - UP_R - 8.0), STEEL, verts=20, r2=10.0))
P.append(sphere("up_sphere", UP_R, (0, 0, UP_Y), PEARL, seg=36, ring_c=24))
for dy in (-12.0, 0.0, 12.0):
    rr = math.sqrt(max(UP_R * UP_R - dy * dy, 1.0))
    P.append(ring(f"up_band_{int(dy)}", rr + 0.15, 0.25, UP_Y + dy, STEEL_D))
for dy in (-7.0, 7.0):
    rr = math.sqrt(max(UP_R * UP_R - dy * dy, 1.0))
    P.append(ring(f"up_win_{int(dy)}", rr + 0.1, 0.5, UP_Y + dy, GLASS))

# 上球体到太空舱之间的桁架桅杆
MAST_BOTTOM = UP_Y + UP_R + 2.0
P.append(cyl("mast_core", 4.0, 46.0, (0, 0, MAST_BOTTOM + 23.0), STEEL, verts=14))
for i in range(6):
    a = math.radians(i * 60)
    P.append(box(f"mast_rib_{i}", (0.8, 0.8, 46.0),
                 (math.cos(a) * 5.0, math.sin(a) * 5.0, MAST_BOTTOM + 23.0), STEEL))
for k in range(4):
    P.append(ring(f"mast_ring_{k}", 5.2, 0.3, MAST_BOTTOM + 6.0 + k * 12.0, STEEL_D))

# ---------------- 太空舱 ----------------
SPACE_Y = 332.0
P.append(sphere("space", 11.5, (0, 0, SPACE_Y), PEARL, seg=26, ring_c=18))
P.append(ring("space_ring", 11.7, 0.35, SPACE_Y, GLASS))
P.append(cyl("space_base", 8.5, 10.0, (0, 0, SPACE_Y - 14.0), STEEL, verts=18, r2=5.0))

# ---------------- 天线 ----------------
P.append(cyl("ant1", 3.2, 26.0, (0, 0, SPACE_Y + 22.0), STEEL_D, verts=12, r2=2.0))
P.append(cyl("ant2", 1.5, 34.0, (0, 0, SPACE_Y + 56.0), STEEL_D, verts=12, r2=0.7))
P.append(cyl("ant3", 0.7, 26.0, (0, 0, SPACE_Y + 86.0), STEEL_D, verts=8, r2=0.2))
for k in range(3):
    P.append(ring(f"ant_ring_{k}", 2.2 - k * 0.6, 0.22, SPACE_Y + 30.0 + k * 22.0, STEEL))

# ---------------- 合并导转 ----------------
for o in bpy.data.objects:
    o.select_set(True)
bpy.context.view_layer.objects.active = P[0]
bpy.ops.object.join()
bpy.context.object.name = "OrientalPearl"
bpy.ops.object.select_all(action='DESELECT')

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB',
                          export_apply=True, export_yup=True, use_selection=False)
print("EXPORTED", OUT, os.path.getsize(OUT))

# ---------------- 预览 ----------------
bpy.ops.mesh.primitive_plane_add(size=1000, location=(0, 0, 0))
gp = bpy.context.object
gp.data.materials.append(mat("Ground", (0.42, 0.44, 0.40), rough=0.9))

scene = bpy.context.scene
try:
    scene.render.engine = 'BLENDER_EEVEE_NEXT'
except Exception:
    scene.render.engine = 'BLENDER_EEVEE'

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 32
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
cam.location = (420, 620, 240)
tgt = bpy.data.objects.new("T", None)
scene.collection.objects.link(tgt)
tgt.location = (0, 0, 230)
c = cam.constraints.new('TRACK_TO')
c.target = tgt
c.track_axis = 'TRACK_NEGATIVE_Z'
c.up_axis = 'UP_Y'
scene.camera = cam

sd = bpy.data.lights.new("Sun", 'SUN')
sd.energy = 3.6
su = bpy.data.objects.new("Sun", sd)
su.rotation_euler = (math.radians(48), math.radians(12), math.radians(-45))
scene.collection.objects.link(su)

world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.66, 0.85, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.25
scene.world = world

scene.render.resolution_x = 850
scene.render.resolution_y = 1000
scene.render.filepath = PREVIEW
bpy.ops.render.render(write_still=True)
print("PREVIEW", PREVIEW)
