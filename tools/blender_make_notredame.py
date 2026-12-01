"""巴黎圣母院：西立面三层、十字平面、飞扶壁与铅顶尖塔。Blender 4.x 无头。

用法: SKIP_PREVIEW=1 blender -b -P tools/blender_make_notredame.py
输出: assets/notredame.glb
坐标: 米。+Y 为西立面朝向（导出后成为 Godot 的 -Z）；X 为南北；Z 向上。
占地与原先一致：立面宽 41m、门面在 Y=0、中殿向 -Y、交叉处约 Y=-85、后殿约 Y=-108。
"""
import bpy
import bmesh
import math
import mathutils
import os

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/notredame.glb")
PREVIEW = os.path.join(ROOT, "shots/nd_preview.png")
TILE = 9.0

P = []
D = []


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _img(name, rgba):
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name, w, h, alpha=False, float_buffer=True)
    img.pixels.foreach_set(np.ascontiguousarray(rgba, dtype=np.float32).ravel())
    img.pack()
    return img


def make_ashlar():
    """暖米白石灰岩：错缝砌块 + 砂浆沟 + 底部积灰。法线把灰缝压进去。"""
    h = w = 512
    # 一块石头大约 1.6m 高、3.2m 宽，远看是砌缝而不是噪点
    ch, sw = 170, 256
    yy, xx = np.mgrid[0:h, 0:w]
    row = yy // ch
    cy = yy % ch
    shift = np.where(row % 2 == 1, sw // 2, 0)
    cx = (xx + shift) % sw
    mortar = (cy < 7) | (cy > ch - 7) | (cx < 6) | (cx > sw - 6)
    rng = np.random.default_rng(11)
    noise = rng.random((h, w)).astype(np.float32)
    stone_id = ((row * 13 + (xx + shift) // sw) % 7).astype(np.float32)
    tint = 0.93 + (stone_id - 3.0) * 0.035
    v = tint + (noise - 0.5) * 0.04
    v = v - 0.04 * (cy.astype(np.float32) / ch)
    col = np.zeros((h, w, 4), np.float32)
    # 暖石灰岩，只略偏灰，灰缝明显但不多
    col[..., 0] = np.where(mortar, 0.55, np.clip(v * 0.98, 0.0, 1.0))
    col[..., 1] = np.where(mortar, 0.50, np.clip(v * 0.92, 0.0, 1.0))
    col[..., 2] = np.where(mortar, 0.42, np.clip(v * 0.80, 0.0, 1.0))
    col[..., 3] = 1.0
    height = np.where(mortar, 0.0, 1.0).astype(np.float32)
    # 石面略拱，灰缝是槽
    edge = np.minimum(np.minimum(cx, sw - cx), np.minimum(cy, ch - cy)).astype(np.float32)
    height = np.where(mortar, 0.0, np.clip(edge / 10.0, 0.0, 1.0))
    hx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    hy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx = -hx * 3.2
    ny = -hy * 3.2
    nz = np.ones_like(height)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nrm = np.zeros_like(col)
    nrm[..., 0] = nx / ln * 0.5 + 0.5
    nrm[..., 1] = ny / ln * 0.5 + 0.5
    nrm[..., 2] = nz / ln * 0.5 + 0.5
    nrm[..., 3] = 1.0
    return _img("Ashlar", col), _img("AshlarN", nrm)


def stone_material(name, alb, nrm, rough=0.78):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.02
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = alb
    t.projection = "FLAT"
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    try:
        tn.image.colorspace_settings.name = "Non-Color"
    except Exception:
        pass
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 0.35
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat(name, color, rough=0.55, metal=0.0, emission=None, strength=0.0):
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


def _link(bm, name, material, detail=False, smooth=False):
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        n = f.normal.normalized()
        for lp in f.loops:
            p = lp.vert.co
            if abs(n.z) >= abs(n.x) and abs(n.z) >= abs(n.y):
                lp[uv].uv = (p.x / TILE, p.y / TILE)
            elif abs(n.x) >= abs(n.y):
                lp[uv].uv = (p.y / TILE, p.z / TILE)
            else:
                lp[uv].uv = (p.x / TILE, p.z / TILE)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if material:
        o.data.materials.append(material)
    (D if detail else P).append(o)
    return o


def uv_world(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv = bm.loops.layers.uv.active
    if uv is None:
        uv = bm.loops.layers.uv.new("UVMap")
    mw = obj.matrix_world
    rot = mw.to_3x3()
    for f in bm.faces:
        n = (rot @ f.normal).normalized()
        for lp in f.loops:
            p = mw @ lp.vert.co
            if abs(n.z) >= 0.6:
                lp[uv].uv = (p.x / TILE, p.y / TILE)
            elif abs(n.x) >= abs(n.y):
                lp[uv].uv = (p.y / TILE, p.z / TILE)
            else:
                lp[uv].uv = (p.x / TILE, p.z / TILE)
    bm.to_mesh(obj.data)
    bm.free()


def box(name, size, loc, material, rot=(0, 0, 0), bevel=0.0, detail=False, smooth=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0.0:
        md = o.modifiers.new("bev", "BEVEL")
        md.width = bevel
        md.segments = 1
        md.limit_method = "ANGLE"
        md.angle_limit = math.radians(40)
        bpy.ops.object.modifier_apply(modifier=md.name)
    if smooth:
        for poly in o.data.polygons:
            poly.use_smooth = True
    uv_world(o)
    if material:
        o.data.materials.append(material)
    (D if detail else P).append(o)
    return o


def cyl(name, r, h, loc, material, rot=(0, 0, 0), verts=12, r2=None, detail=False):
    bpy.ops.mesh.primitive_cone_add(
        vertices=verts, radius1=r, radius2=(r if r2 is None else r2),
        depth=h, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    for poly in o.data.polygons:
        poly.use_smooth = True
    uv_world(o)
    if material:
        o.data.materials.append(material)
    (D if detail else P).append(o)
    return o


def pointed_pts(span, z0, n=14, height=None):
    """尖拱，从左券脚到右券脚。height 为拱顶绝对高度，缺省是等边拱。"""
    w = span
    pts = []
    for i in range(n + 1):
        a = math.pi - (math.pi / 3.0) * (i / n)
        pts.append((w * 0.5 + math.cos(a) * w, z0 + math.sin(a) * w))
    for i in range(1, n + 1):
        a = (math.pi / 3.0) * (1.0 - i / n)
        pts.append((-w * 0.5 + math.cos(a) * w, z0 + math.sin(a) * w))
    if height is None:
        return pts
    apex = z0 + w * math.sin(math.pi / 3.0)
    scale = (height - z0) / max(apex - z0, 0.01)
    return [(x, z0 + (z - z0) * scale) for x, z in pts]


def _tan(pts, i):
    if i == 0:
        dx, dz = pts[1][0] - pts[0][0], pts[1][1] - pts[0][1]
    elif i == len(pts) - 1:
        dx, dz = pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]
    else:
        dx, dz = pts[i + 1][0] - pts[i - 1][0], pts[i + 1][1] - pts[i - 1][1]
    ln = math.hypot(dx, dz) or 1.0
    return dx / ln, dz / ln


def _tube(name, pts, axis_b, sec_n, material, detail=False):
    """沿折线扫矩形管。pts 是 (u, z)，axis_b 给出每个点的第三轴坐标（墙的进深）。
    u 在西立面上是 x，在侧墙上是 y。"""
    bm = bmesh.new()
    stations = []
    for i, (u, z) in enumerate(pts):
        tu, tz = _tan(pts, i)
        nu, nz = -tz, tu
        if nz < 0.0:
            nu, nz = -nu, -nz
        b0, b1 = axis_b(i, u, z)
        ring = []
        for sn, sb in ((-0.5, 0.0), (0.5, 0.0), (0.5, 1.0), (-0.5, 1.0)):
            du = nu * sec_n * sn
            dz = nz * sec_n * sn
            ring.append((u + du, b0 + (b1 - b0) * sb, z + dz))
        stations.append(ring)
    # axis: 0 表示 u 是 x（进深是 y）；1 表示 u 是 y（进深是 x）
    return stations, bm


def _commit_tube(bm, stations, mode, name, material, detail):
    made = []
    for ring in stations:
        vs = []
        for u, b, z in ring:
            if mode == "xz":
                vs.append(bm.verts.new((u, b, z)))
            else:
                vs.append(bm.verts.new((b, u, z)))
        made.append(vs)
    for i in range(len(made) - 1):
        a, b = made[i], made[i + 1]
        for k in range(4):
            nxt = (k + 1) % 4
            bm.faces.new((a[k], a[nxt], b[nxt], b[k]))
    bm.faces.new(list(reversed(made[0])))
    bm.faces.new(made[-1])
    return _link(bm, name, material, detail, smooth=True)


def sweep(name, pts, y0, y1, sec_n, material, detail=False):
    """西立面尖券：pts 为 (x, z)，进深沿 Y。"""
    stations, bm = _tube(name, pts, lambda i, u, z: (y0, y1), sec_n, material, detail)
    return _commit_tube(bm, stations, "xz", name, material, detail)


def sweep_side(name, pts, x0, x1, sec_n, material, detail=False):
    """侧墙尖券：pts 为 (y, z)，进深沿 X。"""
    stations, bm = _tube(name, pts, lambda i, u, z: (x0, x1), sec_n, material, detail)
    return _commit_tube(bm, stations, "yz", name, material, detail)


def arch(name, cx, span, z0, y0, y1, sec_n, material, detail=False, n=12, height=None):
    pts = [(cx + x, z) for x, z in pointed_pts(span, z0, n, height)]
    return sweep(name, pts, y0, y1, sec_n, material, detail)


def arch_side(name, cy, span, z0, x0, x1, sec_n, material, n=8, height=None):
    pts = [(cy + y, z) for y, z in pointed_pts(span, z0, n, height)]
    return sweep_side(name, pts, x0, x1, sec_n, material)


def portal(name, cx, span, apex, material, dark, glow, n_orders=4):
    """多层退进的尖券门：外圈最大最靠前，内圈收进，门楣和门缝透光。"""
    z0 = 0.6
    # 门洞整段退进墙里，白天也是一个深洞
    box(f"{name}_void", (span * 0.78, 3.2, apex * 0.96),
        (cx, -1.7, apex * 0.46), VOID)
    for k in range(n_orders):
        arch(f"{name}_ord_{k}", cx, span + (n_orders - 1 - k) * 0.7,
             z0, 1.55 - k * 0.28, 0.85 - k * 0.28,
             0.62, material, n=14, height=apex - k * 0.25)
    # 门楣（尖拱填板）
    tymp_h = apex * 0.72
    pts = pointed_pts(span * 0.78, apex * 0.42, 8, height=tymp_h)
    bm = bmesh.new()
    seq = [(cx - span * 0.39, apex * 0.40)] + [(cx + x, z) for x, z in pts]
    seq.append((cx + span * 0.39, apex * 0.40))
    front, back = [], []
    for x, z in seq:
        front.append(bm.verts.new((x, -0.05, z)))
        back.append(bm.verts.new((x, -0.4, z)))
    cf = bm.verts.new((cx, -0.05, tymp_h * 0.75))
    cb = bm.verts.new((cx, -0.4, tymp_h * 0.75))
    for i in range(len(front) - 1):
        bm.faces.new((cf, front[i], front[i + 1]))
        bm.faces.new((cb, back[i + 1], back[i]))
        bm.faces.new((front[i], back[i], back[i + 1], front[i + 1]))
    _link(bm, f"{name}_tymp", material, smooth=True)
    # 中柱
    cyl(f"{name}_trumeau", 0.38, apex * 0.40, (cx, -0.2, apex * 0.20),
        material, verts=8)
    # 双扇门 + 门洞暖光（夜里从门里透出来）
    door_w = span * 0.32
    door_h = apex * 0.38
    box(f"{name}_door_l", (door_w, 0.18, door_h),
        (cx - door_w * 0.52, -0.35, door_h * 0.5), dark, bevel=0.04)
    box(f"{name}_door_r", (door_w, 0.18, door_h),
        (cx + door_w * 0.52, -0.35, door_h * 0.5), dark, bevel=0.04)
    box(f"{name}_glow", (span * 0.72, 0.08, door_h * 0.92),
        (cx, -0.55, door_h * 0.48), glow)
    # 门侧束柱
    for s in (-1, 1):
        cyl(f"{name}_col_{s}", 0.42, apex * 0.55,
            (cx + s * (span * 0.5 + 0.85), 0.35, apex * 0.28),
            material, verts=10)
        cyl(f"{name}_cap_{s}", 0.62, 0.42,
            (cx + s * (span * 0.5 + 0.85), 0.4, apex * 0.56),
            material, verts=10, r2=0.4)


def rose(name, x, y, z, radius, normal_axis, glass_cols, stone, spokes=16):
    """玫瑰窗。normal_axis: 'y' 朝西立面，'x' 朝耳堂端墙。"""
    def place(px, py, pz):
        return (px, py, pz)

    if normal_axis == "y":
        rot_disc = (math.radians(90), 0, 0)
        def spoke_loc(a, r):
            return (x + math.cos(a) * r, y, z + math.sin(a) * r)
        def spoke_rot(a):
            return (0, a, 0)
    else:
        rot_disc = (0, math.radians(90), 0)
        sgn = 1.0 if normal_axis == "+x" else -1.0
        def spoke_loc(a, r, sgn=sgn):
            return (x, y + math.cos(a) * r, z + math.sin(a) * r)
        def spoke_rot(a):
            return (0, 0, a)

    # 彩色扇片
    cols = glass_cols
    for i in range(12):
        a0 = math.tau * i / 12.0
        a1 = math.tau * (i + 1) / 12.0
        bm = bmesh.new()
        segs = 3
        inner, outer = [], []
        if normal_axis == "y":
            offset = mathutils.Vector((0.0, -0.12, 0.0))
        elif normal_axis == "+x":
            offset = mathutils.Vector((-0.12, 0.0, 0.0))
        else:
            offset = mathutils.Vector((0.12, 0.0, 0.0))
        for k in range(segs + 1):
            a = a0 + (a1 - a0) * k / segs
            if normal_axis == "y":
                inner.append(bm.verts.new((x + math.cos(a) * radius * 0.18, y, z + math.sin(a) * radius * 0.18)))
                outer.append(bm.verts.new((x + math.cos(a) * radius * 0.92, y + 0.05, z + math.sin(a) * radius * 0.92)))
            else:
                sgn = 1.0 if normal_axis == "+x" else -1.0
                inner.append(bm.verts.new((x, y + math.cos(a) * radius * 0.18, z + math.sin(a) * radius * 0.18)))
                outer.append(bm.verts.new((x + sgn * 0.05, y + math.cos(a) * radius * 0.92, z + math.sin(a) * radius * 0.92)))
        back_i, back_o = [], []
        for v in inner:
            back_i.append(bm.verts.new(v.co + offset))
        for v in outer:
            back_o.append(bm.verts.new(v.co + offset))
        for k in range(segs):
            bm.faces.new((inner[k], outer[k], outer[k + 1], inner[k + 1]))
            bm.faces.new((back_i[k + 1], back_o[k + 1], back_o[k], back_i[k]))
        _link(bm, f"{name}_w{i}", cols[i % len(cols)], smooth=True)
    # 石环与辐条
    if normal_axis == "y":
        bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=0.38,
                                         location=(x, y + 0.12, z), rotation=rot_disc,
                                         major_segments=28, minor_segments=6)
    else:
        sgn = 1.0 if normal_axis == "+x" else -1.0
        bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=0.38,
                                         location=(x + sgn * 0.08, y, z), rotation=rot_disc,
                                         major_segments=28, minor_segments=6)
    o = bpy.context.object
    o.name = f"{name}_ring"
    uv_world(o)
    o.data.materials.append(stone)
    P.append(o)
    for i in range(spokes):
        a = math.tau * i / spokes
        loc = spoke_loc(a, radius * 0.48)
        if normal_axis == "y":
            box(f"{name}_sp_{i}", (0.16, 0.22, radius * 0.86), loc, stone, rot=(0, 0, a))
        else:
            box(f"{name}_sp_{i}", (0.22, 0.16, radius * 0.86), loc, stone, rot=(a, 0, 0))


def fly(name, y, x0, z0, x1, z1, material):
    n = 10
    pts = []
    ctrl = (x0, z1)
    for i in range(n + 1):
        t = i / n
        u = 1.0 - t
        x = u * u * x0 + 2 * u * t * ctrl[0] + t * t * x1
        z = u * u * z0 + 2 * u * t * ctrl[1] + t * t * z1
        pts.append((x, z))
    sweep(name, pts, y - 0.4, y + 0.4, 0.65, material)


def oct_shaft(name, x, y, z0, z1, r0, r1, material, sides=8, detail=False):
    bm = bmesh.new()
    def ring(z, r):
        vs = []
        for i in range(sides):
            a = math.tau * i / sides + math.pi / sides
            vs.append(bm.verts.new((x + math.cos(a) * r, y + math.sin(a) * r, z)))
        return vs
    a = ring(z0, r0)
    b = ring(z1, max(r1, 0.02))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(a)))
    if r1 < 0.08:
        tip = bm.verts.new((x, y, z1 + 0.4))
        for i in range(sides):
            bm.faces.new((b[i], tip, b[(i + 1) % sides]))
    else:
        bm.faces.new(b)
    return _link(bm, name, material, detail, smooth=True)


def pinnacle(name, x, y, z, h, r, material, detail=True):
    cyl(name + "_s", r * 0.55, h * 0.55, (x, y, z + h * 0.25), material, verts=6, detail=detail)
    oct_shaft(name + "_c", x, y, z + h * 0.5, z + h, r * 0.7, 0.02, material, sides=6, detail=detail)


# ---------------- 场景 ----------------
clear()
ALB, NRM = make_ashlar()
STONE = stone_material("Stone", ALB, NRM, 0.8)
STONE_D = stone_material("StoneDark", ALB, NRM, 0.86)
ROOF = mat("Roof", (0.16, 0.18, 0.21), rough=0.38, metal=0.62)
LEAD = mat("Lead", (0.22, 0.24, 0.27), rough=0.32, metal=0.7)
DARK = mat("Door", (0.12, 0.09, 0.07), rough=0.72)
VOID = mat("Void", (0.04, 0.035, 0.03), rough=0.9)
GLOW = mat("PortalGlow", (1.0, 0.72, 0.38), rough=0.4,
           emission=(1.0, 0.62, 0.28), strength=4.0)
GLASSES = [
    mat("GlassR", (0.75, 0.10, 0.12), rough=0.12, emission=(1.0, 0.15, 0.12), strength=3.6),
    mat("GlassB", (0.12, 0.28, 0.78), rough=0.1, emission=(0.25, 0.45, 1.0), strength=3.4),
    mat("GlassY", (0.9, 0.62, 0.12), rough=0.12, emission=(1.0, 0.6, 0.12), strength=3.2),
    mat("GlassG", (0.12, 0.5, 0.28), rough=0.12, emission=(0.2, 0.85, 0.35), strength=3.0),
]
GLASS_B = GLASSES[1]
GOLD = mat("Gold", (0.95, 0.74, 0.28), rough=0.22, metal=1.0,
           emission=(1.0, 0.7, 0.25), strength=1.2)

# 基座台阶（视觉，碰撞仍从地面算），底层用更深的石色
box("plinth", (44.5, 13.0, 1.35), (0, -4.6, 0.68), STONE_D, bevel=0.1)
box("plinth2", (42.2, 11.2, 0.7), (0, -4.2, 1.55), STONE, bevel=0.06)

# ---------------- 西立面主体 ----------------
# 两侧墙从地面一直升到钟楼顶，和立面同一墙厚、同一前表面。
# 中间只到柱廊下沿，两塔之间留空，能看到后面的尖塔。
WALL_Y = -4.4
WALL_D = 8.4          # 前表面 y=-0.2，后表面 y=-8.6
HALF_X = 20.5
INNER = 6.85          # 塔内侧，两塔之间净空 13.7m
TW = HALF_X - INNER   # 13.65
TX = (HALF_X + INNER) * 0.5
box("facade_c", (INNER * 2.0, WALL_D, 39.4), (0.0, WALL_Y, 19.7), STONE, bevel=0.0)
for s in (-1, 1):
    box(f"facade_side_{s}", (TW + 0.08, WALL_D, 70.6),
        (s * TX, WALL_Y, 35.3), STONE, bevel=0.0)
# 层间横带挑出，贴在同一墙面上，不把塔托起来
for z, h in ((19.6, 0.85), (27.6, 0.95), (39.2, 1.05)):
    box(f"cornice_{int(z)}", (42.2, 1.35, h), (0.0, 0.35, z), STONE_D, bevel=0.08)

# 三座门
portal("door_c", 0.0, 9.0, 19.2, STONE, DARK, GLOW, n_orders=5)
portal("door_l", -13.6, 6.0, 14.2, STONE, DARK, GLOW, n_orders=4)
portal("door_r", 13.6, 6.0, 14.2, STONE, DARK, GLOW, n_orders=4)

# 国王廊：挑出的台座，龛后是深槽
box("kings_shelf", (40.6, 2.4, 0.85), (0, 1.05, 20.55), STONE_D, bevel=0.08)
for i in range(26):
    x = -17.2 + i * 1.38
    box(f"niche_void_{i}", (0.7, 0.7, 2.3), (x, 0.15, 22.3), VOID)
    arch(f"niche_{i}", x, 1.05, 21.15, 1.25, 0.55, 0.28, STONE, n=6, height=24.3)
    box(f"king_{i}", (0.42, 0.36, 1.7), (x, 0.85, 22.15), STONE, bevel=0.05, detail=True)
    cyl(f"kingh_{i}", 0.2, 0.4, (x, 0.95, 23.15), STONE, verts=8, detail=True)

# 中层：大玫瑰 + 两侧双尖券，玻璃退在墙里
box("rose_void", (10.2, 1.4, 10.2), (0, -0.4, 33.4), VOID)
rose("wrose", 0, 0.85, 33.4, 5.5, "y", GLASSES, STONE, spokes=16)
for s in (-1, 1):
    for k in (0, 1):
        cx = s * (13.5 + (k - 0.5) * 2.15)
        box(f"lancet_void_{s}_{k}", (1.15, 1.2, 6.4), (cx, -0.5, 31.2), VOID)
        arch(f"lancet_{s}_{k}", cx, 1.55, 28.2, 1.15, 0.35, 0.4, STONE, n=8, height=35.2)
        box(f"lancet_g_{s}_{k}", (0.95, 0.08, 5.6), (cx, -0.15, 31.0), GLASS_B)

# 上层镂空柱廊只开在两塔之间，拱脚落在两侧墙的内侧
box("gal_floor", (INNER * 2.0 + 0.4, 1.15, 0.55), (0.0, 0.15, 40.15), STONE_D, bevel=0.04)
box("gal_lintel", (INNER * 2.0 + 0.4, 1.2, 0.7), (0.0, 0.2, 46.35), STONE_D, bevel=0.04)
for i in range(6):
    x = -5.25 + i * 2.1
    arch(f"gal_{i}", x, 1.65, 41.05, 0.85, 0.05, 0.38, STONE, n=8, height=45.7)
    box(f"gal_col_{i}", (0.48, 0.7, 5.2), (x - 1.05, 0.15, 43.0), STONE, bevel=0.04)
box("gal_col_last", (0.48, 0.7, 5.2), (5.25 + 1.05, 0.15, 43.0), STONE, bevel=0.04)

# ---------------- 钟楼：墙已经从地面升上来，这里只加角柱和尖券窗 ----------------
for s in (-1, 1):
    tx = s * TX
    # 角柱与侧墙共用外角和前表面，从墙根一直到女儿墙
    box(f"pier_out_{s}", (1.35, 1.25, 71.2),
        (s * (HALF_X - 0.42), -0.15, 35.6), STONE_D, bevel=0.04)
    box(f"pier_in_{s}", (1.15, 1.15, 31.2),
        (s * (INNER + 0.35), -0.1, 55.4), STONE_D, bevel=0.04)
    # 西立面两扇细高尖券窗
    for k in (-1, 1):
        wx = tx + k * 2.35
        box(f"bvoid_{s}_{k}", (1.35, 1.8, 13.5), (wx, -1.3, 57.2), VOID)
        arch(f"bellf_{s}_{k}", wx, 1.7, 50.2, 0.55, -0.15, 0.5, STONE, n=10, height=66.2)
        box(f"bellg_{s}_{k}", (0.85, 0.1, 11.5), (wx, -0.35, 56.2), GLASS_B)
    box(f"mull_{s}", (0.42, 0.7, 14.2), (tx, 0.05, 57.0), STONE, bevel=0.04)
    # 外侧高窗落在外墙面上（x=±20.5）
    box(f"bvoidx_{s}", (1.5, 1.35, 13.2), (s * 19.9, WALL_Y, 57.0), VOID)
    arch_side(f"bellx_{s}", WALL_Y, 1.7, 50.2, s * 21.05, s * 19.7, 0.48, STONE, n=8, height=65.5)
    box(f"bellgx_{s}", (0.1, 0.9, 11.2), (s * 20.45, WALL_Y, 56.0), GLASS_B)
    # 平顶与栏杆，盖住同一道侧墙的顶端
    box(f"troof_{s}", (TW + 0.5, WALL_D + 0.6, 0.7), (tx, WALL_Y, 70.7), STONE_D, bevel=0.05)
    box(f"parapet_{s}", (TW - 0.4, 0.42, 1.15), (tx, 0.05, 71.45), STONE, bevel=0.04)
    for i in range(7):
        box(f"bal_{s}_{i}", (0.32, 0.32, 1.15),
            (tx - 5.2 + i * 1.7, 0.2, 72.05), STONE, detail=True)

# ---------------- 中殿 / 侧廊 / 屋顶 ----------------
# 中殿高墙
box("nave", (16.4, 62.0, 32.0), (0, -43.0, 16.2), STONE, bevel=0.12)
# 侧廊较矮
for s in (-1, 1):
    box(f"aisle_{s}", (8.2, 62.0, 16.5), (s * 11.6, -43.0, 8.4), STONE, bevel=0.1)
# 陡坡铅顶（中殿）
rise = 12.5
half = 8.6
slope = math.hypot(half, rise)
ang = math.atan2(rise, half)
for s in (-1, 1):
    box(f"nave_roof_{s}", (slope, 64.0, 0.45),
        (s * half * 0.5, -43.0, 32.0 + rise * 0.5),
        ROOF, rot=(0, -s * ang, 0), bevel=0.02)
box("ridge", (0.7, 64.0, 0.45), (0, -43.0, 44.6), LEAD)
# 侧廊单坡，坡向外侧
for s in (-1, 1):
    box(f"aisle_roof_{s}", (9.2, 62.0, 0.4),
        (s * 11.8, -43.0, 17.2),
        ROOF, rot=(0, -s * math.radians(28), 0))

# 高侧窗 + 飞扶壁，一跨一个
for i, y in enumerate(range(-18, -73, -7)):
    y = float(y)
    for s in (-1, 1):
        box(f"clere_void_{i}_{s}", (1.1, 1.6, 6.2), (s * 8.3, y, 25.4), VOID)
        arch_side(f"clere_{i}_{s}", y, 2.2, 22.4,
                  s * 9.15, s * 8.15, 0.5, STONE, n=8, height=29.6)
        box(f"clereg_{i}_{s}", (0.12, 1.35, 5.4), (s * 8.85, y, 25.2), GLASS_B)
        fly(f"fly1_{i}_{s}", y, s * 19.4, 10.5, s * 9.0, 20.5, STONE_D)
        fly(f"fly2_{i}_{s}", y, s * 19.4, 17.5, s * 8.5, 31.0, STONE_D)
        pinnacle(f"pin_{i}_{s}", s * 19.5, y, 12.5, 9.5, 0.95, STONE, detail=False)
        box(f"aisle_void_{i}_{s}", (0.8, 1.4, 4.2), (s * 15.5, y, 7.6), VOID)
        box(f"aislew_{i}_{s}", (0.1, 1.15, 3.6), (s * 15.85, y, 7.4), GLASS_B)

# ---------------- 耳堂 ----------------
box("transept", (48.0, 18.0, 32.0), (0, -85.0, 16.2), STONE, bevel=0.12)
for s in (-1, 1):
    box(f"troof_{s}", (slope + 6.0, 18.5, 0.45),
        (s * (half + 2.5) * 0.55, -85.0, 33.5),
        ROOF, rot=(0, -s * ang * 0.85, 0))
# 南北玫瑰（端墙在 x=±24）
rose("nrose", 24.15, -85.0, 22.0, 6.2, "+x", GLASSES, STONE, spokes=14)
rose("srose", -24.15, -85.0, 22.0, 6.2, "-x", GLASSES, STONE, spokes=14)
# 耳堂山墙小门
for s in (-1, 1):
    box(f"tdoor_{s}", (0.2, 3.2, 6.0), (s * 24.05, -85.0, 3.2), GLOW)

# ---------------- 唱诗堂与后殿 ----------------
box("choir", (16.0, 16.0, 30.0), (0, -102.0, 15.2), STONE, bevel=0.1)
for s in (-1, 1):
    box(f"choir_roof_{s}", (slope, 16.0, 0.4),
        (s * half * 0.5, -102.0, 31.0),
        ROOF, rot=(0, -s * ang, 0))
# 半圆后殿
cyl("apse", 12.5, 28.0, (0, -112.0, 14.2), STONE, verts=16)
cyl("apse_roof", 13.2, 8.0, (0, -112.0, 30.5), ROOF, verts=16, r2=1.2)
for i in range(5):
    a = math.radians(-70 + i * 35)
    px = math.sin(a) * 14.5
    py = -112.0 - math.cos(a) * 10.5
    cyl(f"chapel_{i}", 3.6, 14.0, (px, py, 7.2), STONE, verts=8)
    cyl(f"chapel_r_{i}", 3.9, 3.2, (px, py, 15.5), ROOF, verts=8, r2=0.3)
    box(f"chapel_w_{i}", (0.15, 1.6, 4.5),
        (px * 1.18, py - math.cos(a) * 1.5, 8.0), GLASS_B)
    pinnacle(f"apin_{i}", px, py, 16.5, 4.0, 0.45, STONE, detail=True)

# ---------------- 交叉处尖塔 ----------------
oct_shaft("spire0", 0, -85, 42.0, 50.0, 4.4, 3.4, LEAD, sides=8)
oct_shaft("spire1", 0, -85, 50.0, 72.0, 3.2, 1.5, LEAD, sides=8)
oct_shaft("spire2", 0, -85, 72.0, 90.0, 1.4, 0.35, LEAD, sides=8)
oct_shaft("spire3", 0, -85, 90.0, 97.5, 0.32, 0.02, LEAD, sides=6)
for i in range(8):
    a = math.tau * i / 8.0 + 0.4
    pinnacle(f"sppin_{i}", math.cos(a) * 4.8, -85 + math.sin(a) * 4.8, 46.0, 5.5, 0.4, STONE, detail=True)
    # 分层小尖，沿塔身
    if i < 4:
        pinnacle(f"spmid_{i}", math.cos(a) * 2.2, -85 + math.sin(a) * 2.2, 62.0, 3.2, 0.25, LEAD, detail=True)
box("cross_v", (0.18, 0.18, 3.2), (0, -85, 99.2), GOLD)
box("cross_h", (1.8, 0.18, 0.18), (0, -85, 99.8), GOLD)

# ---------------- 合并 ----------------
def _join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj


core = _join(P, "Core")
detail = _join(D, "Detail") if D else None


def tris(obj):
    return sum(max(len(p.vertices) - 2, 0) for p in obj.data.polygons)


print("TRIS core", tris(core), "detail", tris(detail) if detail else 0)
bpy.ops.object.select_all(action="DESELECT")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB",
    export_apply=True, export_yup=True, use_selection=False)
print("EXPORTED", OUT, os.path.getsize(OUT))
if os.environ.get("SKIP_PREVIEW") == "1":
    raise SystemExit(0)
