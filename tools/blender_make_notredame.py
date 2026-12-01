"""生成巴黎圣母院（低模哥特风）。Blender 5.x 无头模式。

用法: Blender -b -P blender_make_notredame.py
输出: assets/notredame.glb + shots/nd_preview.png
坐标: 米; +Y = 西门面朝向 (游戏里会成为 -Z 前方); X = 南北宽; Z = 高。
真实尺寸参考: 长 128m, 立面宽 41m, 双塔高 69m, 尖塔高 96m。
"""
import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/notredame.glb")
PREVIEW = os.path.join(ROOT, "shots/nd_preview.png")

# ---------------- 工具 ----------------

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, rough=0.75, metal=0.0, emission=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission is not None and "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    return m


def box(name, size, loc, material=None, rot=(0, 0, 0), bevel=0.0, segs=2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        md = o.modifiers.new("bev", 'BEVEL')
        md.width = bevel
        md.segments = segs
        md.limit_method = 'ANGLE'
        md.angle_limit = math.radians(30)
        bpy.ops.object.modifier_apply(modifier=md.name)
    if material:
        o.data.materials.append(material)
    return o


def cyl(name, r, h, loc, material=None, rot=(0, 0, 0), verts=24, r2=None):
    bpy.ops.mesh.primitive_cone_add(
        vertices=verts, radius1=r, radius2=(r if r2 is None else r2),
        depth=h, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def torus(name, major, minor, loc, material=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     location=loc, rotation=rot,
                                     major_segments=32, minor_segments=8)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def sphere(name, r, loc, material=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=16, ring_count=10)
    o = bpy.context.object
    o.name = name
    if material:
        o.data.materials.append(material)
    return o


def gable_roof(name, width, depth, eave_z, ridge_z, center_xy, material, overhang=1.0):
    """人字屋顶：两块斜板，屋脊沿 X 方向。"""
    rh = ridge_z - eave_z
    half = depth * 0.5
    slope_len = math.hypot(half, rh) * (1.0 + overhang * 0.02)
    ang = math.atan2(rh, half)
    out = []
    for s in (-1, 1):
        o = box(f"{name}_{'n' if s < 0 else 's'}",
                (width, slope_len, 0.7),
                (center_xy[0], center_xy[1] + s * half * 0.5, eave_z + rh * 0.5),
                material, rot=(math.radians(-s * math.degrees(ang)), 0, 0))
        out.append(o)
    return out


def tri_prism(name, w, h, d, loc, material):
    """三角形截面的三棱柱，尖端朝上，沿 Y 挤出（用作哥特尖拱顶）。"""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    pts = [(-w * 0.5, 0.0, 0.0), (w * 0.5, 0.0, 0.0), (0.0, 0.0, h)]
    front = [bm.verts.new((x, -d * 0.5, z)) for (x, _, z) in pts]
    back = [bm.verts.new((x, d * 0.5, z)) for (x, _, z) in pts]
    bm.faces.new(front[::-1])
    bm.faces.new(back)
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.location = loc
    bpy.context.scene.collection.objects.link(o)
    if material:
        o.data.materials.append(material)
    return o


def pointed(name, w, h, loc, material, thick=0.5):
    """尖拱（哥特窗/门洞）：矩形 + 顶部两段斜板，贴在 +Y 面上。"""
    body_h = h * 0.55
    o1 = box(f"{name}_body", (w, thick, body_h),
             (loc[0], loc[1], loc[2] - h * 0.5 + body_h * 0.5), material)
    o2 = tri_prism(f"{name}_arch", w, h * 0.5, thick,
                   (loc[0], loc[1], loc[2] - h * 0.5 + body_h), material)
    return [o1, o2]


# ---------------- 材质 ----------------
clear()
STONE = mat("Stone", (0.88, 0.80, 0.66), rough=0.55)
STONE_D = mat("StoneDark", (0.60, 0.52, 0.40), rough=0.64)
ROOF = mat("Roof", (0.20, 0.24, 0.30), rough=0.42, metal=0.42)
GLASS = mat("Glass", (0.20, 0.32, 0.62), rough=0.1,
            emission=(0.35, 0.55, 1.0), strength=3.2)
GLASS_W = mat("GlassWarm", (0.70, 0.40, 0.22), rough=0.16,
              emission=(1.0, 0.55, 0.22), strength=2.4)
GOLD = mat("Gold", (0.96, 0.74, 0.28), rough=0.2, metal=1.0,
           emission=(1.0, 0.7, 0.25), strength=1.4)
DOOR = mat("Door", (0.26, 0.20, 0.16), rough=0.72)
BELL = mat("Bell", (0.55, 0.40, 0.20), rough=0.28, metal=0.86)
SEAM = mat("LeadSeam", (0.30, 0.34, 0.40), rough=0.35, metal=0.55)
GLASS_R = mat("GlassRed", (0.72, 0.08, 0.1), rough=0.12,
              emission=(1.0, 0.12, 0.1), strength=4.2)
GLASS_Y = mat("GlassAmber", (0.9, 0.62, 0.12), rough=0.12,
              emission=(1.0, 0.62, 0.12), strength=4.0)
GLASS_G = mat("GlassGreen", (0.12, 0.55, 0.28), rough=0.12,
              emission=(0.15, 0.85, 0.35), strength=3.6)
GLASS_B = mat("GlassBlue", (0.12, 0.28, 0.72), rough=0.1,
              emission=(0.25, 0.45, 1.0), strength=3.8)

P = []

# ---------------- 西立面（正门） ----------------
FACADE_W = 41.0
FACADE_D = 9.0
FACADE_H = 45.0
P.append(box("facade", (FACADE_W, FACADE_D, FACADE_H), (0, -FACADE_D * 0.5, FACADE_H * 0.5), STONE))

# 立面竖扶壁
for x in (-19.6, -10.4, 10.4, 19.6):
    P.append(box(f"facade_butt_{x}", (2.2, 1.8, FACADE_H), (x, 0.6, FACADE_H * 0.5), STONE_D))

# 三座门洞（中央大、两侧小）
def portal(name, w, h, cx, base_z, wall_mat, door_mat):
    """石质门廊：凸出的门套 + 深色大门 + 门楣浮雕带 + 尖拱顶。"""
    out = []
    ph = h * 0.78                       # 门廊直墙高度，上面用尖山墙封顶
    # 门廊做成"门框"：两根侧柱 + 过梁，中间留空才能看到里面的门
    for sx in (-1, 1):
        out.append(box(f"{name}_jamb_{sx}", (1.8, 3.6, ph),
                       (cx + sx * (w * 0.5 + 0.9), 1.5, base_z + ph * 0.5), wall_mat))
    out.append(box(f"{name}_lintel", (w + 3.6, 3.6, 1.2),
                   (cx, 1.5, base_z + ph - 0.6), wall_mat))
    # 退到立面里的木门
    out.append(box(f"{name}_door", (w * 0.62, 0.6, ph * 0.62),
                   (cx, 0.55, base_z + ph * 0.31), door_mat))
    # 门楣浮雕带
    out.append(box(f"{name}_tymp", (w * 0.70, 0.5, ph * 0.16),
                   (cx, 0.62, base_z + ph * 0.70), STONE_D))
    # 尖山墙：从门廊两侧顶角升到正中顶点
    dh = h - ph
    hw = (w + 3.0) * 0.5
    ang = math.degrees(math.atan2(dh, hw))
    seg = math.hypot(hw, dh) * 1.06
    for s in (-1, 1):
        out.append(box(f"{name}_arch_{s}", (seg, 2.3, 1.6),
                       (cx + s * hw * 0.5, 1.0, base_z + ph + dh * 0.5), wall_mat,
                       rot=(0, s * math.radians(ang), 0)))
    return out

P += portal("portal_c", 10.0, 19.0, 0.0, 0.0, STONE, DOOR)
P += portal("portal_l", 6.0, 14.0, -15.0, 0.0, STONE, DOOR)
P += portal("portal_r", 6.0, 14.0, 15.0, 0.0, STONE, DOOR)

# 君王廊（一排小壁龛）
for i in range(28):
    x = -18.0 + i * 1.33
    # 壁龛（凹进的石槽）
    P.append(box(f"kings_niche_{i}", (1.02, 0.9, 3.6), (x, 0.55, 24.7), STONE_D))
    # 君王雕像：基座 + 身体 + 头
    P.append(box(f"kings_base_{i}", (0.78, 1.0, 0.3), (x, 1.0, 23.1), STONE))
    P.append(box(f"kings_body_{i}", (0.52, 0.72, 1.9), (x, 1.05, 24.2), STONE))
    P.append(sphere(f"kings_head_{i}", 0.23, (x, 1.1, 25.5), STONE))
    # 龛顶华盖
    P.append(box(f"kings_canopy_{i}", (1.08, 1.0, 0.28), (x, 0.95, 26.9), STONE))

# 玫瑰窗
P.append(cyl("rose_glass", 5.2, 0.5, (0, 0.72, 33.0), GLASS, rot=(math.radians(90), 0, 0), verts=32))
P.append(torus("rose_ring", 5.4, 0.45, (0, 0.85, 33.0), STONE, rot=(math.radians(90), 0, 0)))
for i in range(12):
    a = math.radians(i * 30)
    P.append(box(f"rose_spoke_{i}", (0.35, 0.5, 10.4),
                 (0, 0.95, 33.0), STONE, rot=(0, a, 0)))
P.append(cyl("rose_hub", 1.1, 0.6, (0, 0.95, 33.0), STONE, rot=(math.radians(90), 0, 0), verts=16))

# 大画廊（立面顶部的通透柱廊）
P.append(box("gallery_base", (FACADE_W + 1.0, FACADE_D + 1.0, 1.2), (0, -FACADE_D * 0.5, 46.0), STONE_D))
for i in range(26):
    x = -19.0 + i * 1.52
    P.append(box(f"gal_col_{i}", (0.7, 0.7, 4.2), (x, 0.4, 48.6), STONE))
P.append(box("gallery_cap", (FACADE_W + 1.0, FACADE_D + 1.0, 1.0), (0, -FACADE_D * 0.5, 50.9), STONE_D))

# 立面横向檐口（门洞上方 + 君王廊上方）
P.append(box("cornice_low", (FACADE_W + 1.2, 1.6, 0.8), (0, 0.9, 20.5), STONE_D))
P.append(box("cornice_mid", (FACADE_W + 1.2, 1.6, 0.8), (0, 0.9, 27.6), STONE_D))
P.append(box("cornice_high", (FACADE_W + 1.2, 1.6, 1.0), (0, 0.9, 42.0), STONE_D))

# ---------------- 双塔 ----------------
for s in (-1, 1):
    x = s * 13.5
    ty = -FACADE_D * 0.5 + 1.5
    # 塔身（实体部分到 58m，上面做开放钟室）
    P.append(box(f"tower_{s}", (13.4, 13.0, 12.5), (x, ty, 51.75), STONE))
    # 塔侧壁柱（只做两条竖向线条，不遮挡两侧门洞）
    for ex in (-6.9, 6.9):
        P.append(box(f"facade_pil_{s}_{ex}", (1.7, 1.8, 45.0), (x + ex, 1.2, 22.5), STONE_D))
    # 开放钟室：四角石柱 + 大钟 + 顶圈栏杆
    for cx in (-1, 1):
        for cy in (-1, 1):
            P.append(box(f"belfry_col_{s}_{cx}_{cy}", (3.8, 3.8, 8.0),
                         (x + cx * 4.8, ty + cy * 4.8, 62.0), STONE))
            P.append(box(f"belfry_pin_{s}_{cx}_{cy}", (2.6, 2.6, 2.4),
                         (x + cx * 4.8, ty + cy * 4.8, 67.0), STONE_D))
    # 钟室四面过梁（把开口压成拱形轮廓）
    for k in (-1, 1):
        P.append(box(f"belfry_lint_x_{s}_{k}", (13.4, 1.0, 1.1), (x, ty + k * 6.2, 65.4), STONE))
        P.append(box(f"belfry_lint_y_{s}_{k}", (1.0, 13.4, 1.1), (x + k * 6.2, ty, 65.4), STONE))
    P.append(cyl(f"bell_{s}", 2.4, 3.4, (x, ty, 61.4), BELL, verts=16, r2=1.3))
    P.append(box(f"bell_yoke_{s}", (8.8, 0.55, 0.55), (x, ty, 63.5), STONE_D))
    P.append(box(f"bell_yoke2_{s}", (0.55, 8.8, 0.55), (x, ty, 63.5), STONE_D))
    for k in (-1, 1):
        P.append(box(f"tpar_x_{s}_{k}", (13.4, 0.9, 0.8), (x, ty + k * 6.2, 66.4), STONE_D))
        P.append(box(f"tpar_y_{s}_{k}", (0.9, 13.4, 0.8), (x + k * 6.2, ty, 66.4), STONE_D))
    # 钟楼开口（竖向尖窗，不是圆洞）
    for cy in (-1, 1):
        P.append(box(f"belfry_{s}_{cy}", (0.6, 3.4, 9.0),
                     (x + s * 6.6, -FACADE_D * 0.5 + cy * 3.4, 55.0), DOOR))
        P.append(box(f"belfry_top_{s}_{cy}", (0.6, 2.4, 1.6),
                     (x + s * 6.6, -FACADE_D * 0.5 + cy * 3.4, 60.2), DOOR))
    # 塔身尖窗
    for k in range(3):
        P.append(box(f"tower_lancet_{s}_{k}", (1.1, 0.5, 6.0),
                     (x - 3.4 + k * 3.4, 0.75, 55.0), DOOR))

# ---------------- 中殿 ----------------
NAVE_W = 30.0
NAVE_Y0 = -FACADE_D
NAVE_Y1 = -78.0
NAVE_LEN = abs(NAVE_Y1 - NAVE_Y0)
NAVE_CY = (NAVE_Y0 + NAVE_Y1) * 0.5
P.append(box("nave", (NAVE_W, NAVE_LEN, 33.0), (0, NAVE_CY, 16.5), STONE))
P += gable_roof("nave_roof", NAVE_W + 1.5, NAVE_LEN, 33.0, 43.0, (0, NAVE_CY), ROOF)
# 铅皮分缝：坡面上每隔 2.3m 一条凸起铅条
for i in range(30):
    sy = NAVE_Y0 - 4.0 - i * 2.3
    if sy < NAVE_Y1 + 2.0:
        break
    for sg in (-1, 1):
        P.append(box(f"seam_{i}_{sg}", (18.9, 0.22, 0.22), (sg * 7.87, sy, 38.0), SEAM,
                     rot=(0, sg * math.radians(32.4), 0)))

# 中殿高窗 + 扶壁
for i in range(7):
    y = NAVE_Y0 - 6.0 - i * 9.5
    for s in (-1, 1):
        # 高窗：彩色玻璃（深底 + 四条彩格 + 石窗棂）
        gx = s * 15.25
        P.append(box(f"nave_win_{i}_{s}", (0.45, 3.0, 8.0), (gx, y, 26.0), GLASS_B))
        panes = [GLASS_R, GLASS_Y, GLASS_G, GLASS_R]
        for k in range(4):
            P.append(box(f"nave_pane_{i}_{s}_{k}", (0.5, 0.62, 7.0),
                         (gx + s * 0.09, y - 1.5 + (k + 0.5) * 0.75, 26.0), panes[k]))
        P.append(box(f"nave_mull_{i}_{s}", (0.55, 0.18, 7.2), (gx + s * 0.12, y, 26.0), STONE_D))
        # 下侧廊窗（较小，单色）
        P.append(box(f"aisle_win_{i}_{s}", (0.45, 2.6, 4.6), (s * 15.25, y, 10.0), GLASS_B))
        # 扶壁墩
        P.append(box(f"pier_{i}_{s}", (2.6, 2.6, 26.0), (s * 19.5, y, 13.0), STONE_D))
        # 飞扶壁斜撑：从外侧扶壁墩顶斜插到中殿高窗下沿
        P.append(box(f"flyer_{i}_{s}", (9.6, 1.6, 1.3), (s * 17.2, y, 30.2), STONE_D,
                     rot=(0, -s * math.radians(122.7), 0)))
        # 下方再加一条小拱，形成双层飞扶壁
        P.append(box(f"flyer2_{i}_{s}", (7.4, 1.3, 1.1), (s * 17.4, y, 21.0), STONE_D,
                     rot=(0, -s * math.radians(122.7), 0)))
        P.append(cyl(f"pinnacle_{i}_{s}", 1.1, 4.5, (s * 19.5, y, 28.2), STONE_D, verts=6))

# ---------------- 横厅（袖廊） ----------------
TRAN_Y = -85.0
TRAN_W = 48.0
P.append(box("transept", (TRAN_W, 20.0, 33.0), (0, TRAN_Y, 16.5), STONE))
P += gable_roof("transept_roof", TRAN_W + 1.0, 20.0, 33.0, 43.0, (0, TRAN_Y), ROOF, overhang=0)
for s in (-1, 1):
    P.append(cyl(f"transept_rose_{s}", 6.4, 0.5, (s * 23.4, TRAN_Y, 24.5), GLASS_B,
                 rot=(0, math.radians(90), 0), verts=32))
    P.append(torus(f"transept_rose_ring_{s}", 6.6, 0.4, (s * 23.6, TRAN_Y, 24.5), STONE,
                   rot=(0, math.radians(90), 0)))
    P.append(torus(f"transept_rose_ring2_{s}", 4.4, 0.24, (s * 23.7, TRAN_Y, 24.5), STONE,
                   rot=(0, math.radians(90), 0)))
    for k in range(16):
        a = math.radians(k * 22.5)
        P.append(box(f"trose_spoke_{s}_{k}", (0.26, 0.4, 6.3),
                     (s * 23.75, TRAN_Y, 24.5), STONE, rot=(math.radians(90), 0, a)))
    P.append(cyl(f"trose_hub_{s}", 1.2, 0.55, (s * 23.75, TRAN_Y, 24.5), STONE,
                 rot=(0, math.radians(90), 0), verts=16))

# ---------------- 尖塔 ----------------
P.append(cyl("spire_base", 4.6, 6.0, (0, TRAN_Y, 45.0), STONE, verts=8))
P.append(cyl("spire", 4.2, 46.0, (0, TRAN_Y, 71.0), ROOF, verts=8, r2=0.35))
for i in range(8):
    a = math.radians(i * 45)
    rx = math.cos(a) * 2.6
    ry = TRAN_Y + math.sin(a) * 2.6
    P.append(box(f"spire_rib_{i}", (0.6, 0.6, 34.0), (rx, ry, 66.0), STONE_D))
    P.append(cyl(f"spire_pin_{i}", 0.75, 3.2, (rx * 1.6, TRAN_Y + (ry - TRAN_Y) * 1.6, 50.5),
                 STONE_D, verts=6))
P.append(sphere("spire_cross", 0.9, (0, TRAN_Y, 95.0), GOLD))
P.append(box("spire_cross_v", (0.25, 0.25, 4.0), (0, TRAN_Y, 97.0), GOLD))
P.append(box("spire_cross_h", (2.2, 0.25, 0.25), (0, TRAN_Y, 97.6), GOLD))

# ---------------- 后殿 ----------------
P.append(cyl("apse", 15.0, 30.0, (0, -100.0, 15.0), STONE, verts=24))
P.append(cyl("apse_roof", 16.0, 10.0, (0, -100.0, 34.0), ROOF, verts=24, r2=1.0))
for i in range(7):
    a = math.radians(-70 + i * 23)
    px = math.sin(a) * 17.5
    py = -100.0 - math.cos(a) * 17.5
    P.append(box(f"apse_butt_{i}", (1.8, 1.8, 22.0), (px, py, 11.0), STONE_D,
                 rot=(0, 0, -a)))
    P.append(cyl(f"apse_pin_{i}", 1.0, 3.4, (px, py, 24.0), STONE_D, verts=6))

# ---------------- 屋顶小尖饰 ----------------
for i in range(14):
    y = NAVE_Y0 - 4.0 - i * 5.2
    P.append(cyl(f"crest_{i}", 0.5, 2.0, (0, y, 43.6), STONE_D, verts=6))

# ================ 细节加强 ================

def portal_frame(name, w, h, loc, material, t=1.1):
    """门洞石质门框：两根侧柱 + 顶部 Λ 形拱券，凸出墙面形成进深。"""
    x, y, z = loc
    body_h = h * 0.55
    jam_h = body_h + h * 0.42
    out = []
    for s in (-1, 1):
        out.append(box(f"{name}_jamb_{s}", (t, 1.4, jam_h),
                       (x + s * (w * 0.5 + t * 0.5), y, z - h * 0.5 + jam_h * 0.5), material))
    a = math.degrees(math.atan2(h * 0.45, w * 0.5))
    seg = math.hypot(w * 0.5, h * 0.45) * 1.12
    for s in (-1, 1):
        out.append(box(f"{name}_arch_{s}", (seg, 1.4, t),
                       (x + s * w * 0.25, y, z - h * 0.5 + body_h + h * 0.225), material,
                       rot=(0, s * math.radians(a), 0)))
    return out

# （门套已并入 portal() 门廊）

# 玫瑰窗：外圈 + 24 根花瓣窗棂（原来的 12 根太稀）
P.append(torus("rose_ring2", 3.6, 0.3, (0, 1.0, 33.0), STONE, rot=(math.radians(90), 0, 0)))
for i in range(24):
    a = math.radians(i * 15)
    r0 = 1.6
    r1 = 5.0
    cx = math.cos(a) * (r0 + r1) * 0.5
    cz = 33.0 + math.sin(a) * (r0 + r1) * 0.5
    P.append(box(f"rose_petal_{i}", (0.22, 0.4, r1 - r0),
                 (cx, 1.0, cz), STONE, rot=(0, a, 0)))

# 双塔：每面两扇钟窗 + 角部扶壁 + 石像鬼
for s in (-1, 1):
    x = s * 13.5
    for cy in (-1, 1):
        for k in (-1, 1):
            P.append(box(f"bel2_{s}_{cy}_{k}", (0.55, 1.5, 8.0),
                         (x + s * 6.6, -FACADE_D * 0.5 + 1.5 + cy * 3.4 + k * 0.0, 54.0), DOOR))
        # 百叶横条
        for j in range(6):
            P.append(box(f"louvre_{s}_{cy}_{j}", (0.7, 3.2, 0.25),
                         (x + s * 6.6, -FACADE_D * 0.5 + 1.5 + cy * 3.4, 50.5 + j * 1.5), STONE_D))
    # 四角扶壁
    for cx in (-1, 1):
        for cy in (-1, 1):
            P.append(box(f"tcorner_{s}_{cx}_{cy}", (1.6, 1.6, 19.0),
                         (x + cx * 6.0, -FACADE_D * 0.5 + 1.5 + cy * 6.0, 55.0), STONE_D))
            # 石像鬼：朝外的细锥
            P.append(cyl(f"garg_{s}_{cx}_{cy}", 0.42, 2.2,
                         (x + cx * 6.0, -FACADE_D * 0.5 + 1.5 + cy * 6.0 + cy * 1.4, 63.5),
                         STONE_D, rot=(math.radians(-90 * cy), 0, 0), verts=6))

# 尖塔底座尖饰群（四组，每组三根）
for g in range(4):
    ga = math.radians(g * 90 + 45)
    for k in (-1, 0, 1):
        a2 = ga + k * math.radians(13)
        px = math.cos(a2) * 5.6
        py = TRAN_Y + math.sin(a2) * 5.6
        P.append(cyl(f"sp_pin_{g}_{k}", 0.55, 5.0, (px, py, 47.5), STONE_D, verts=6))

# 尖塔边缘小卷叶饰（crockets）
for i in range(9):
    z = 52.0 + i * 4.6
    r = 4.2 * (1.0 - (z - 48.0) / 46.0) + 0.4
    for k in range(4):
        a = math.radians(k * 90 + 30)
        P.append(box(f"crocket_{i}_{k}", (0.5, 0.9, 0.5),
                     (math.cos(a) * r, TRAN_Y + math.sin(a) * r, z), STONE_D,
                     rot=(0, a, 0)))

# 横厅两端山墙 + 门洞
for s in (-1, 1):
    x = s * 24.0
    seg = 12.0
    for k in (-1, 1):
        P.append(box(f"tgable_{s}_{k}", (1.0, seg, 1.2),
                     (x, TRAN_Y + k * seg * 0.25, 35.0), STONE,
                     rot=(math.radians(-k * 38), 0, 0)))
    P += pointed(f"tportal_{s}", 6.0, 11.0, (x + s * 0.4, TRAN_Y, 5.5), DOOR, thick=0.7)

# 后殿放射小礼拜堂（半圆小间 + 锥顶）
for i in range(5):
    a = math.radians(-64 + i * 32)
    px = math.sin(a) * 16.8
    py = -100.0 - math.cos(a) * 16.8
    P.append(cyl(f"chapel_{i}", 5.0, 12.0, (px, py, 6.0), STONE, verts=12))
    P.append(cyl(f"chapel_roof_{i}", 5.4, 4.0, (px, py, 14.0), ROOF, verts=12, r2=0.5))



# 墙脚基座（让立面"落地"）
P.append(box("plinth_f", (FACADE_W + 1.6, 1.8, 1.4), (0, 0.7, 0.7), STONE_D))
for sx in (-1, 1):
    P.append(box(f"plinth_side_{sx}", (1.6, 10.0, 1.4), (sx * (FACADE_W * 0.5), -4.5, 0.7), STONE_D))

# 三座门洞两侧的圣像壁龛（每侧 2 个）
for nm, cx, w in (("c", 0.0, 13.0), ("l", -15.0, 6.0), ("r", 15.0, 6.0)):
    for sx in (-1, 1):
        for k in range(2):
            nx = cx + sx * (w * 0.5 + 1.6 + k * 1.5)
            if abs(nx) > 19.0:
                continue
            P.append(box(f"niche_{nm}_{sx}_{k}", (1.1, 0.5, 4.2), (nx, 0.25, 6.0), STONE_D))
            P.append(box(f"niche_body_{nm}_{sx}_{k}", (0.6, 0.7, 2.4), (nx, 0.72, 5.4), STONE))
            P.append(sphere(f"niche_head_{nm}_{sx}_{k}", 0.26, (nx, 0.8, 6.9), STONE))
            P.append(box(f"niche_canopy_{nm}_{sx}_{k}", (1.3, 0.8, 0.3), (nx, 0.6, 8.2), STONE))

# ================ 细节第三轮 ================

# 1) 门洞前的三级台阶
for nm, w, cx in (("c", 10.0, 0.0), ("l", 6.0, -15.0), ("r", 6.0, 15.0)):
    for k in range(3):
        P.append(box(f"step_{nm}_{k}", (w + 5.0 - k * 0.7, 1.4, 0.34),
                     (cx, 3.0 + k * 0.9, 0.17 + (2 - k) * 0.34), STONE_D))

# 2) 门扇细节：门缝 + 三道铁艺门钉带 + 门环
def door_detail(nm, cx, w, h):
    P.append(box(f"dseam_{nm}", (0.12, 0.8, h * 0.94), (cx, 0.5, h * 0.47), STONE_D))
    for k in range(3):
        P.append(box(f"dband_{nm}_{k}", (w, 0.8, 0.16),
                     (cx, 0.5, h * (0.18 + k * 0.26)), BELL))
    P.append(cyl(f"dring_{nm}", 0.42, 0.16, (cx, 0.35, h * 0.42), BELL,
                 rot=(math.radians(90), 0, 0), verts=10))
    # 门顶的尖拱（哥特门不是方角）
    P.append(tri_prism(f"darch_{nm}", w * 0.78, w * 0.34, 0.7, (cx, 0.5, h * 0.97), DOOR))
    P.append(tri_prism(f"darch2_{nm}", w * 0.96, w * 0.40, 0.5, (cx, 0.35, h * 0.95), STONE_D))

door_detail("c", 0.0, 13.0 * 0.62, 19.0 * 0.78 * 0.62)
door_detail("l", -15.0, 6.0 * 0.62, 14.0 * 0.78 * 0.62)
door_detail("r", 15.0, 6.0 * 0.62, 14.0 * 0.78 * 0.62)

# 3) 大画廊栏杆上的怪兽雕像（圣母院著名的奇美拉）
for i in range(20):
    x = -19.0 + i * 2.0
    P.append(box(f"chim_{i}", (0.55, 0.8, 1.2), (x, 1.35, 45.1), STONE_D))
    P.append(sphere(f"chim_head_{i}", 0.26, (x, 1.45, 46.0), STONE_D))
    P.append(box(f"chim_ear_{i}", (0.7, 0.25, 0.3), (x, 1.5, 46.3), STONE_D))

# 4) 尖塔底座十二使徒像（四组各三尊）
for g in range(4):
    gbase = math.radians(g * 90 + 45)
    for k in range(3):
        a = gbase + math.radians(-15 + k * 15)
        px = math.cos(a) * 7.0
        py = TRAN_Y + math.sin(a) * 7.0
        P.append(box(f"apos_{g}_{k}", (0.9, 0.9, 2.8), (px, py, 48.6), STONE))
        P.append(sphere(f"apos_h_{g}_{k}", 0.32, (px, py, 50.3), STONE))
        P.append(box(f"apos_base_{g}_{k}", (1.2, 1.2, 0.4), (px, py, 47.1), STONE_D))

# 5) 后殿高窗（彩色玻璃）
for i in range(5):
    a = math.radians(-58 + i * 29)
    px = math.sin(a) * 15.2
    py = -100.0 - math.cos(a) * 15.2
    P.append(box(f"apse_win_{i}", (1.1, 3.4, 10.0), (px, py, 18.0), GLASS_B))
    for k in range(3):
        off = (k - 1) * 1.1
        P.append(box(f"apse_pane_{i}_{k}", (1.2, 0.9, 8.2),
                     (px * 1.015 + off * math.cos(a), py * 1.015 - off * math.sin(a), 18.0),
                     [GLASS_R, GLASS_Y, GLASS_G][k]))

# 6) 屋脊花饰（每根脊饰加两片侧叶）
for i in range(14):
    sy = NAVE_Y0 - 4.0 - i * 5.2
    for k in (-1, 1):
        P.append(box(f"ridge_leaf_{i}_{k}", (0.9, 0.28, 0.75),
                     (k * 0.55, sy, 43.9), STONE_D, rot=(0, 0, k * math.radians(28))))

# 7) 扶壁尖顶加卷叶饰
for i in range(7):
    y = NAVE_Y0 - 6.0 - i * 9.5
    for sg in (-1, 1):
        for k in (-1, 1):
            P.append(box(f"pin_leaf_{i}_{sg}_{k}", (0.7, 0.7, 0.4),
                         (sg * 19.5 + k * 0.7, y, 29.4), STONE_D))

# 玫瑰窗彩玻圆饼（夜里透光）+ 檐口齿饰
_jewels = [GLASS_R, GLASS_Y, GLASS_G, GLASS_B]
for i in range(18):
    a = math.radians(i * 20.0 + 8.0)
    P.append(cyl(f"rose_jewel_{i}", 0.78, 0.32,
                 (math.cos(a) * 3.55, 1.22, 33.0 + math.sin(a) * 3.55),
                 _jewels[i % 4], rot=(math.radians(90), 0, 0), verts=8))
for i in range(34):
    x = -17.6 + i * 1.06
    P.append(box(f"dentil_{i}", (0.42, 0.5, 0.4), (x, 1.28, 41.4), STONE_D))
# 尖塔中段一道金箍，夜里能被辉光勾出来
P.append(cyl("spire_band", 2.4, 0.55, (0, TRAN_Y, 78.0), GOLD, verts=8))

# ---------------- 合并：主体 / 可卸细节（雕像、卷叶、齿饰） ----------------
DETAIL_PREFIX = ("kings_", "chim_", "apos_", "crocket_", "niche_", "rose_petal_",
                 "garg_", "pin_leaf_", "ridge_leaf_", "sp_pin_", "dentil_", "seam_")
core_objs = []
detail_objs = []
for o in list(bpy.data.objects):
    if o.type != 'MESH':
        continue
    if o.name.startswith(DETAIL_PREFIX):
        detail_objs.append(o)
    else:
        core_objs.append(o)


def _join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj


core = _join(core_objs, "Core")
detail = _join(detail_objs, "Detail")
print("TRIS core", sum(max(len(p.vertices) - 2, 0) for p in core.data.polygons),
      "detail", sum(max(len(p.vertices) - 2, 0) for p in detail.data.polygons))
bpy.ops.object.select_all(action='DESELECT')

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB',
                          export_apply=True, export_yup=True, use_selection=False)
print("EXPORTED", OUT, os.path.getsize(OUT))
if os.environ.get("SKIP_PREVIEW") == "1":
    raise SystemExit(0)

# ---------------- 预览渲染 ----------------
scene = bpy.context.scene
try:
    scene.render.engine = 'BLENDER_EEVEE_NEXT'
except Exception:
    scene.render.engine = 'BLENDER_EEVEE'

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 42
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
cam.location = (175, 205, 105)
target = bpy.data.objects.new("Target", None)
scene.collection.objects.link(target)
target.location = (0, -58, 38)
c = cam.constraints.new('TRACK_TO')
c.target = target
c.track_axis = 'TRACK_NEGATIVE_Z'
c.up_axis = 'UP_Y'
scene.camera = cam

sun_data = bpy.data.lights.new("Sun", 'SUN')
sun_data.energy = 2.6
sun = bpy.data.objects.new("Sun", sun_data)
sun.rotation_euler = (math.radians(55), math.radians(10), math.radians(-40))
scene.collection.objects.link(sun)

world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.75, 0.9, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
scene.world = world

scene.render.resolution_x = 1100
scene.render.resolution_y = 800
scene.render.filepath = PREVIEW
bpy.ops.render.render(write_still=True)
print("PREVIEW", PREVIEW)
