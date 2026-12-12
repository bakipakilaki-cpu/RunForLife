"""Builds every RunForLife I character and weapon as a rigged .glb.

Run with Blender (it ships numpy):
  Blender -b --factory-startup -P tools/build_characters.py -- <out_dir> [names|all] [preview_dir]

People and monsters start from the Blender Foundation's realistic human base
meshes (CC0, assets/source/human-base-meshes). The script finds the joints,
builds a named humanoid skeleton, skins the body with bone-heat weights, then
dresses it (clothes are grown from the body surface so they fit), adds hair,
beards and brows, and for monsters re-poses and reshapes the anatomy (hunched
spines, stretched limbs, gaunt bodies, torn-open jaws, skull faces).
"""
import bpy
import bmesh
import math
import os
import random
import sys
from math import cos, exp, radians, sin

import numpy as np
from mathutils import Matrix, Vector
from mathutils import noise as mn

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0]) if argv else os.path.join(ROOT, "assets", "characters")
ONLY = set(argv[1].split(",")) if len(argv) > 1 and argv[1] not in ("", "all") else None
PREVIEW = os.path.abspath(argv[2]) if len(argv) > 2 else None
os.makedirs(OUT, exist_ok=True)
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)


# ----------------------------------------------------------------- helpers
def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def g2(a, b):
    return exp(-(a * a + b * b))


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def new_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def material(name, color, rough=0.7, metal=0.0, emit=None, strength=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF") if nt else None
    if bsdf is None and nt is not None:
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(bsdf.outputs[0], out.inputs[0])
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*srgb(color), 1)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if emit:
            bsdf.inputs["Emission Color"].default_value = (*srgb(emit), 1)
            bsdf.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = (*srgb(emit or color), 1)
    m.roughness = rough
    m.metallic = metal
    return m


def use_vcol(m, attr="Col"):
    """Multiplies the material's base color by the mesh's vertex color (hair shadow on the skin)."""
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF") if nt else None
    if bsdf is None or nt.nodes.get("vcol"):
        return m
    a = nt.nodes.new("ShaderNodeVertexColor")
    a.name = "vcol"
    a.layer_name = attr
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
    nt.links.new(a.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return m


def mesh_obj(name, bm, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = link(bpy.data.objects.new(name, me))
    smooth(ob)
    return ob


def smooth(ob):
    me = ob.data
    if hasattr(me, "shade_smooth"):
        me.shade_smooth()
    else:
        for p in me.polygons:
            p.use_smooth = True


def apply_all(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)


def skin_obj(name, nodes, edges, root, mat, subdiv=2):
    keys = list(nodes.keys())
    idx = {k: i for i, k in enumerate(keys)}
    bm = bmesh.new()
    sk = bm.verts.layers.skin.verify()
    vs = [bm.verts.new(nodes[k][0]) for k in keys]
    for a, b in edges:
        bm.edges.new((vs[idx[a]], vs[idx[b]]))
    for k, i in idx.items():
        vs[i][sk].radius = (nodes[k][1], nodes[k][2])
        vs[i][sk].use_root = (k == root)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    m = ob.modifiers.new("Skin", "SKIN")
    m.use_smooth_shade = True
    m.branch_smoothing = 0.6
    s = ob.modifiers.new("Sub", "SUBSURF")
    s.levels = subdiv
    s.render_levels = subdiv
    apply_all(ob)
    ob.data.materials.append(mat)
    smooth(ob)
    return ob


def verts_np(ob):
    me = ob.data
    a = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def normals_np(ob):
    me = ob.data
    a = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("normal", a)
    return a.reshape(-1, 3)


def set_verts(ob, co):
    ob.data.vertices.foreach_set("co", co.reshape(-1).astype(np.float32))
    ob.data.update()


def noise_field(co, freq, octaves=3, seed=0.0):
    off = Vector((seed * 13.1, seed * 7.7, seed * 3.3))
    return np.array([mn.fractal(Vector(p) * freq + off, 0.6, 2.0, octaves) for p in co])


def displace(ob, amp, freq, mask=None, octaves=3, seed=0.0):
    co = verts_np(ob)
    nr = normals_np(ob)
    n = noise_field(co, freq, octaves, seed)
    m = mask(co) if mask is not None else 1.0
    co = co + nr * (n * amp * m)[:, None]
    set_verts(ob, co)


def push(ob, fn):
    """fn(co, normals) -> displacement along normal per vertex (np array)."""
    co = verts_np(ob)
    nr = normals_np(ob)
    d = fn(co, nr)
    set_verts(ob, co + nr * d[:, None])


def box_uv(ob, scale=2.0):
    me = ob.data
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    co = verts_np(ob)
    loops_v = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", loops_v)
    out = np.zeros((len(me.loops), 2))
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            c = co[loops_v[li]]
            if ax == 0:
                out[li] = (c[1], c[2])
            elif ax == 1:
                out[li] = (c[0], c[2])
            else:
                out[li] = (c[0], c[1])
    uv.data.foreach_set("uv", (out * scale).reshape(-1).astype(np.float32))


def seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab[None, :]), axis=1)


def skin_to(ob, arm_ob, bones, sigma=0.03, force=None, blend=None, exclude=()):
    """Distance-based smooth skinning to bone segments.
    force: bone name every vertex goes to.
    blend: (bone, fn(co)->0..1) mixes a fraction of each vertex into one bone."""
    co = verts_np(ob)
    names = [b[0] for b in bones]
    groups = {n: ob.vertex_groups.new(name=n) for n in names}
    W = np.zeros((len(co), len(names)))
    if force:
        W[:, names.index(force)] = 1.0
    else:
        D = np.stack([seg_dist(co, np.array(b[1]), np.array(b[2])) if b[0] not in exclude
                      else np.full(len(co), 1e3) for b in bones], axis=1)
        dmin = D.min(axis=1, keepdims=True)
        W = np.exp(-(D - dmin) / sigma)
        # keep the 3 strongest
        order = np.argsort(-W, axis=1)
        mask = np.zeros_like(W, dtype=bool)
        rows = np.arange(len(co))[:, None]
        mask[rows, order[:, :3]] = True
        W = np.where(mask & (W > 0.03), W, 0.0)
        W /= W.sum(axis=1, keepdims=True)
    if blend:
        bname, fn = blend
        f = np.clip(fn(co), 0, 1)
        W *= (1 - f)[:, None]
        W[:, names.index(bname)] += f
    q = np.round(W * 64) / 64
    for j, n in enumerate(names):
        col = q[:, j]
        for level in np.unique(col):
            if level <= 0:
                continue
            ids = np.nonzero(col == level)[0].tolist()
            groups[n].add(ids, float(level), "REPLACE")
    ob.parent = arm_ob
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_ob


def make_armature(bones):
    arm = bpy.data.armatures.new("Armature")
    ao = link(bpy.data.objects.new("Armature", arm))
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, par in bones:
        eb = arm.edit_bones.new(name)
        eb.head = h
        eb.tail = t
        eb.roll = 0.0
        if par:
            eb.parent = arm.edit_bones[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    return ao


def check_skinned(objs):
    for o in objs:
        if o.type == "MESH" and o.parent is not None and o.parent.type == "ARMATURE":
            if not any(m.type == "ARMATURE" for m in o.modifiers) or not o.vertex_groups:
                print("  WARNING unskinned:", o.name)


def export(name, objs):
    check_skinned(objs)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    try:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_vertex_color="ACTIVE")
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True)
    print("exported", path)


def preview(name, height):
    if not PREVIEW:
        return
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    sc.render.resolution_x = 700
    sc.render.resolution_y = 900
    cam_data = bpy.data.cameras.new("cam")
    cam = link(bpy.data.objects.new("cam", cam_data))
    sc.camera = cam
    target = Vector((0, 0, height * 0.5))
    for tag, loc, ortho in (("front", Vector((0, -10, height * 0.5)), True),
                            ("side", Vector((10, 0, height * 0.5)), True),
                            ("persp", Vector((-1.6, -3.2, height * 0.75)), False)):
        cam.location = loc
        cam.rotation_euler = (target - loc).to_track_quat("-Z", "Y").to_euler()
        cam_data.type = "ORTHO" if ortho else "PERSP"
        cam_data.ortho_scale = height * 1.12
        cam_data.lens = 50
        if not ortho:
            cam.location = target + (loc - target).normalized() * height * 2.3
        sc.render.filepath = os.path.join(PREVIEW, f"{name}_{tag}.png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


# ----------------------------------------------------------------- clothing helpers
def skirt(name, top_c, top_rx, top_ry, bot_z, bot_rx, bot_ry, mat, slit=0.0, tatter=0.0, seed=0, rings=10, seg=48):
    bm = bmesh.new()
    rnd = random.Random(seed)
    rows = []
    for r in range(rings + 1):
        t = r / rings
        z = top_c.z + (bot_z - top_c.z) * t
        rx = top_rx + (bot_rx - top_rx) * (t ** 0.8)
        ry = top_ry + (bot_ry - top_ry) * (t ** 0.8)
        row = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            fold = 1 + 0.06 * t * sin(a * 7 + seed) + 0.03 * t * sin(a * 13)
            dz = 0.0
            if tatter and r == rings:
                dz = -rnd.random() * tatter
            row.append(bm.verts.new((top_c.x + cos(a) * rx * fold, top_c.y + sin(a) * ry * fold, z + dz)))
        rows.append(row)
    for r in range(rings):
        t = (r + 0.5) / rings
        for i in range(seg):
            a = 2 * math.pi * (i + 0.5) / seg
            if slit and t > 1 - slit and abs(a - 1.5 * math.pi) < 0.22:
                continue
            j = (i + 1) % seg
            bm.faces.new((rows[r][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = mesh_obj(name, bm, [mat])
    sol = ob.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.008
    sub = ob.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    apply_all(ob)
    smooth(ob)
    return ob


def cape(name, top_y, top_z, bot_z, width, mat, seed=0, back_y_bot=None, cols=16, rows=18):
    bm = bmesh.new()
    grid = []
    back_y_bot = top_y + 0.10 if back_y_bot is None else back_y_bot
    for r in range(rows + 1):
        t = r / rows
        z = top_z + (bot_z - top_z) * t
        row = []
        for c in range(cols + 1):
            u = c / cols * 2 - 1
            w = width * (0.75 + 0.45 * t)
            x = u * w * 0.5
            y = top_y + (back_y_bot - top_y) * t + 0.03 * t * sin(u * 9 + seed) + (1 - t) * 0.06 * (u * u)
            zz = z - (0.05 * mn.noise(Vector((u * 2, seed, 0))) + 0.03) * (1.0 if r == rows else 0) * 2
            row.append(bm.verts.new((x, y, zz)))
        grid.append(row)
    for r in range(rows):
        for c in range(cols):
            bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
    ob = mesh_obj(name, bm, [mat])
    sol = ob.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.012
    sub = ob.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    apply_all(ob)
    smooth(ob)
    return ob


def ring(name, center, rx, ry, thick, mat, height=None, seg=40):
    bm = bmesh.new()
    h = height or thick * 2
    rows = []
    for zi, (dz, grow) in enumerate(((-h / 2, 0.0), (-h / 2, thick), (h / 2, thick), (h / 2, 0.0))):
        row = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            row.append(bm.verts.new((center.x + cos(a) * (rx + grow), center.y + sin(a) * (ry + grow), center.z + dz)))
        rows.append(row)
    for r in range(4):
        r2 = (r + 1) % 4
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rows[r][i], rows[r][j], rows[r2][j], rows[r2][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj(name, bm, [mat])


def box(name, center, size, mat, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Translation(center) @ (rot or Matrix.Identity(4)) @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    ob = mesh_obj(name, bm, [mat])
    bev = ob.modifiers.new("Bev", "BEVEL")
    bev.width = min(size) * 0.2
    bev.segments = 2
    apply_all(ob)
    smooth(ob)
    return ob


def ribs(amount, center_z, z_span, front=True):
    def fn(co, nr):
        z = co[:, 2]
        band = np.clip(1 - np.abs(z - center_z) / z_span, 0, 1)
        side = np.clip(np.abs(co[:, 0]) / 0.06, 0, 1)
        r = np.maximum(0, np.sin((z - center_z) * 2 * math.pi / 0.042)) ** 2
        f = np.where(co[:, 1] < 0.03, 1.0, 0.5) if front else 1.0
        return amount * r * band * side * f
    return fn


def spine_bumps(amount, z0, z1):
    def fn(co, nr):
        z = co[:, 2]
        band = ((z > z0) & (z < z1)).astype(float)
        back = np.clip((co[:, 1] - 0.06) / 0.05, 0, 1) * np.clip(1 - np.abs(co[:, 0]) / 0.025, 0, 1)
        r = np.maximum(0, np.sin(z * 2 * math.pi / 0.035)) ** 2
        return amount * r * band * back
    return fn


# ----------------------------------------------------------------- realistic bodies
BUNDLE = os.path.join(ROOT, "assets", "source", "human-base-meshes", "human-base-meshes-bundle-v1.4.1", "human_base_meshes_bundle.blend")
BODY = {"male": "GEO-body_male_realistic", "female": "GEO-body_female_realistic"}


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def load_objects(names):
    with bpy.data.libraries.load(BUNDLE, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in names]
    out = {}
    for o in dst.objects:
        if o is not None:
            link(o)
            out[o.name] = o
    bpy.context.view_layer.update()
    return out


def base_body(kind, level, height, mat):
    bname = BODY[kind]
    objs = load_objects([bname, bname + ".eye.L", bname + ".eye.R"])
    body = objs[bname]
    for m in body.modifiers:
        if m.type == "MULTIRES":
            m.levels = level
            m.sculpt_levels = level
            m.render_levels = level
    for d in list(body.animation_data.drivers) if body.animation_data else []:
        body.driver_remove(d.data_path, d.array_index)
    bpy.context.view_layer.update()
    eyes = []
    for side in ("L", "R"):
        e = objs[bname + ".eye." + side]
        mw = e.matrix_world.copy()
        if e.animation_data:
            for d in list(e.animation_data.drivers):
                e.driver_remove(d.data_path, d.array_index)
        e.modifiers.clear()
        e.parent = None
        e.data.transform(body.matrix_world.inverted() @ mw)
        e.matrix_world = Matrix.Identity(4)
        eyes.append(e)
    apply_all(body)
    body.matrix_world = Matrix.Identity(4)
    co = verts_np(body)
    zmin = co[:, 2].min()
    s = height / (co[:, 2].max() - zmin)
    T = Matrix.Scale(s, 4) @ Matrix.Translation((0, 0, -zmin))
    body.data.transform(T)
    for e in eyes:
        e.data.transform(T)
    E0 = Vector(np.concatenate([verts_np(e) for e in eyes]).mean(axis=0))
    co = verts_np(body)
    target = np.array(E0 + Vector((0.0, -0.0287, -0.0715)) * (height / 1.69))
    cand = np.nonzero(np.abs(co[:, 0]) < 0.004)[0]
    body["mouth_vi"] = int(cand[np.argmin(np.linalg.norm(co[cand] - target, axis=1))])
    body.name = "body"
    body.data.materials.clear()
    body.data.materials.append(mat)
    smooth(body)
    return body, eyes


def eye_center(eyes):
    pts = np.concatenate([verts_np(e) for e in eyes])
    return Vector(pts.mean(axis=0))


def find_joints(co, H):
    J = {}

    def sl(z0, z1, side=0, xmax=None):
        m = (co[:, 2] >= z0) & (co[:, 2] <= z1)
        if side:
            m &= co[:, 0] * side > 0.004
        if xmax is not None:
            m &= np.abs(co[:, 0]) <= xmax
        return co[m]

    def spine_pt(z, back):
        s = sl(z - 0.008 * H, z + 0.008 * H, xmax=0.085 * H)
        c = s.mean(axis=0)
        return Vector((0.0, c[1] * (1 - back) + s[:, 1].max() * back, z))

    def limb_center(p, d, slab=0.008 * H, rad=0.05 * H):
        P = np.array(p)
        D = np.array(d)
        rel = co - P
        t = rel @ D
        perp = rel - np.outer(t, D)
        m = (np.abs(t) < slab) & (np.linalg.norm(perp, axis=1) < rad)
        return Vector(co[m].mean(axis=0)) if m.sum() > 6 else Vector(p)

    J["hips"] = spine_pt(0.565 * H, 0.30)
    J["spine"] = spine_pt(0.640 * H, 0.40)
    J["chest"] = spine_pt(0.725 * H, 0.40)
    J["neck"] = spine_pt(0.815 * H, 0.35)
    J["head"] = spine_pt(0.868 * H, 0.55)
    J["top"] = Vector((0.0, J["head"].y, co[:, 2].max()))
    for s, L in ((1, "L"), (-1, "R")):
        pel = sl(0.50 * H, 0.53 * H, side=s, xmax=0.095 * H)
        J["hip_" + L] = Vector((s * 0.052 * H, pel[:, 1].mean(), 0.525 * H))
        k = sl(0.278 * H, 0.292 * H, side=s, xmax=0.15 * H).mean(axis=0)
        J["knee_" + L] = Vector((k[0], k[1], 0.285 * H))
        a = sl(0.052 * H, 0.066 * H, side=s, xmax=0.15 * H).mean(axis=0)
        J["ankle_" + L] = Vector((a[0], a[1] + 0.004 * H, 0.046 * H))
        foot = co[(co[:, 2] < 0.035 * H) & (co[:, 0] * s > 0)]
        toe = Vector(foot[np.argmin(foot[:, 1])])
        heel = Vector(foot[np.argmax(foot[:, 1])])
        ball = heel.lerp(toe, 0.72)
        J["ball_" + L] = Vector((ball.x, ball.y, 0.02 * H))
        J["toe_" + L] = Vector((toe.x, toe.y, 0.014 * H))
        shs = sl(0.795 * H, 0.81 * H, side=s)
        xm = np.abs(shs[:, 0]).max()
        outer = shs[np.abs(shs[:, 0]) > xm - 0.04 * H]
        sh = Vector((s * (xm - 0.027 * H), outer[:, 1].mean(), 0.80 * H))
        cand = co[(co[:, 0] * s > 0.15 * H) & (co[:, 2] < 0.70 * H) & (co[:, 2] > 0.36 * H)]
        dd = np.linalg.norm(cand - np.array(sh), axis=1)
        tip = Vector(cand[np.argmax(dd)])
        dv = (tip - sh).normalized()
        La = (tip - sh).length
        el = limb_center(sh + dv * 0.423 * La, dv)
        wr = limb_center(sh + dv * 0.757 * La, dv)
        J["clav_" + L] = Vector((s * 0.022 * H, J["chest"].y - 0.004 * H, 0.805 * H))
        J["shoulder_" + L] = sh
        J["elbow_" + L] = el
        J["wrist_" + L] = wr
        J["knuckle_" + L] = wr.lerp(tip, 0.47)
        J["tip_" + L] = tip
    return J


def rig_bones(J):
    B = [("hips", J["hips"], J["spine"], None), ("spine", J["spine"], J["chest"], "hips"),
         ("chest", J["chest"], J["neck"], "spine"), ("neck", J["neck"], J["head"], "chest"),
         ("head", J["head"], J["top"], "neck")]
    for L in ("L", "R"):
        B += [("clavicle_" + L, J["clav_" + L], J["shoulder_" + L], "chest"),
              ("upperarm_" + L, J["shoulder_" + L], J["elbow_" + L], "clavicle_" + L),
              ("forearm_" + L, J["elbow_" + L], J["wrist_" + L], "upperarm_" + L),
              ("hand_" + L, J["wrist_" + L], J["knuckle_" + L], "forearm_" + L),
              ("fingers_" + L, J["knuckle_" + L], J["tip_" + L], "hand_" + L),
              ("thigh_" + L, J["hip_" + L], J["knee_" + L], "hips"),
              ("shin_" + L, J["knee_" + L], J["ankle_" + L], "thigh_" + L),
              ("foot_" + L, J["ankle_" + L], J["ball_" + L], "shin_" + L),
              ("toe_" + L, J["ball_" + L], J["toe_" + L], "foot_" + L)]
    return B


def make_rig(bones):
    arm = bpy.data.armatures.new("Armature")
    ao = link(bpy.data.objects.new("Armature", arm))
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, par in bones:
        eb = arm.edit_bones.new(name)
        eb.head = h
        eb.tail = t
        eb.roll = 0.0
        eb.inherit_scale = "NONE"
        if par:
            pe = arm.edit_bones[par]
            eb.parent = pe
            eb.use_connect = (pe.tail - eb.head).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    return ao


def bone_names(arm):
    return [b.name for b in arm.data.bones]


def bone_segs(arm):
    return {b.name: (np.array(b.head_local), np.array(b.tail_local)) for b in arm.data.bones}


def weights_np(ob, names):
    idx = {vg.index: names.index(vg.name) for vg in ob.vertex_groups if vg.name in names}
    W = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for g in v.groups:
            j = idx.get(g.group)
            if j is not None:
                W[v.index, j] = g.weight
    return W


def set_weights(ob, names, W):
    for vg in list(ob.vertex_groups):
        ob.vertex_groups.remove(vg)
    groups = [ob.vertex_groups.new(name=n) for n in names]
    q = np.round(W * 64) / 64
    for j, g in enumerate(groups):
        col = q[:, j]
        for level in np.unique(col):
            if level <= 0:
                continue
            g.add(np.nonzero(col == level)[0].tolist(), float(level), "REPLACE")


def distance_weights(co, arm, sigma=0.022):
    names = bone_names(arm)
    segs = bone_segs(arm)
    D = np.stack([seg_dist(co, *segs[n]) for n in names], axis=1)
    side = np.array([1 if n.endswith("_L") else -1 if n.endswith("_R") else 0 for n in names])
    wrong = (side[None, :] * np.sign(co[:, 0])[:, None] < 0) & (np.abs(co[:, 0])[:, None] > 0.03)
    D = np.where(wrong, D + 10, D)
    dmin = D.min(axis=1, keepdims=True)
    W = np.exp(-(D - dmin) / sigma)
    order = np.argsort(-W, axis=1)
    keep = np.zeros_like(W, dtype=bool)
    keep[np.arange(len(co))[:, None], order[:, :3]] = True
    W = np.where(keep & (W > 0.04), W, 0.0)
    return W / W.sum(axis=1, keepdims=True)


def attach(ob, arm):
    ob.parent = arm
    for m in list(ob.modifiers):
        if m.type == "ARMATURE":
            ob.modifiers.remove(m)
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm


def auto_weights(body, arm):
    """Bone-heat weights, with distance weights for anything heat leaves empty."""
    names = bone_names(arm)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    except Exception as e:
        print("heat failed", e)
    W = weights_np(body, names)
    tot = W.sum(axis=1)
    co = verts_np(body)
    Wd = distance_weights(co, arm)
    bad = tot < 0.5
    print(f"  heat weights: {bad.sum()} of {len(co)} vertices fell back to distance weights")
    W = np.where(bad[:, None], Wd, W / np.maximum(tot, 1e-6)[:, None])
    # hands and lower legs only listen to their own limb (heat can leak from a hand into the thigh beside it)
    chains = {}
    for L in ("L", "R"):
        for b in ("clavicle_", "upperarm_", "forearm_", "hand_", "fingers_"):
            chains[b + L] = "arm" + L
        for b in ("thigh_", "shin_", "foot_", "toe_"):
            chains[b + L] = "leg" + L
    chain_of = np.array([chains.get(n, "torso") for n in names])
    dd = names_np = np.array(names)
    dom_d = np.array(names)[Wd.argmax(axis=1)]
    vchain = np.array([chains.get(n, "torso") for n in dom_d])
    root_ok = np.isin(np.array(names), ["clavicle_L", "clavicle_R", "upperarm_L", "upperarm_R", "thigh_L", "thigh_R"])
    allowed = (chain_of[None, :] == vchain[:, None]) | (chain_of[None, :] == "torso")
    allowed |= (vchain[:, None] == "torso") & root_ok[None, :]
    foreign = ~allowed
    W = np.where(foreign, 0.0, W)
    empty = W.sum(axis=1) < 1e-4
    W = np.where(empty[:, None], Wd, W)
    # never let one leg or arm pull on the other
    side = np.array([1 if n.endswith("_L") else -1 if n.endswith("_R") else 0 for n in names])
    wrong = (side[None, :] * np.sign(co[:, 0])[:, None] < 0) & (np.abs(co[:, 0])[:, None] > 0.04)
    W = np.where(wrong, 0.0, W)
    W /= np.maximum(W.sum(axis=1, keepdims=True), 1e-6)
    set_weights(body, names, W)
    attach(body, arm)
    return W


def transfer_weights(ob, body, arm, blend=None, force=None):
    names = bone_names(arm)
    co = verts_np(ob)
    if force:
        W = np.zeros((len(co), len(names)))
        W[:, names.index(force)] = 1.0
    else:
        from mathutils.kdtree import KDTree
        bco = verts_np(body)
        BW = weights_np(body, names)
        kd = KDTree(len(bco))
        for i, p in enumerate(bco):
            kd.insert(p, i)
        kd.balance()
        W = np.zeros((len(co), len(names)))
        for i, p in enumerate(co):
            hits = kd.find_n(p, 4)
            ws = np.array([1.0 / (h[2] + 1e-4) for h in hits])
            for (pos, j, d), w in zip(hits, ws / ws.sum()):
                W[i] += BW[j] * w
    if blend:
        bname, fn = blend
        f = np.clip(fn(co), 0, 1)
        W *= (1 - f)[:, None]
        W[:, names.index(bname)] += f
    W /= np.maximum(W.sum(axis=1, keepdims=True), 1e-6)
    set_weights(ob, names, W)
    attach(ob, arm)


def pose_world(arm, name, axis, angle):
    pb = arm.pose.bones[name]
    head = arm.data.bones[name].head_local if False else pb.head.copy()
    M = pb.matrix.copy()
    R = Matrix.Translation(head) @ Matrix.Rotation(angle, 4, Vector(axis).normalized()) @ Matrix.Translation(-head)
    pb.matrix = R @ M
    bpy.context.view_layer.update()


def pose_scale(arm, name, sx, sy, sz):
    pb = arm.pose.bones[name]
    pb.scale = (sx, sy, sz)
    bpy.context.view_layer.update()


def bake_rest(arm, meshes):
    """Makes the current pose the new rest pose, deforming the meshes into it."""
    bpy.context.view_layer.update()
    for o in meshes:
        dg = bpy.context.evaluated_depsgraph_get()
        ev = o.evaluated_get(dg)
        me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
        old = o.data
        o.modifiers.clear()
        o.data = me
        bpy.data.meshes.remove(old)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in meshes:
        attach(o, arm)


def scale_rig(arm, meshes, s):
    T = Matrix.Scale(s, 4)
    for o in meshes:
        o.data.transform(T)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        eb.head = eb.head * s
        eb.tail = eb.tail * s
    bpy.ops.object.mode_set(mode="OBJECT")


def dominant(ob, arm):
    names = bone_names(arm)
    W = weights_np(ob, names)
    dom = W.argmax(axis=1)
    segs = bone_segs(arm)
    co = verts_np(ob)
    H = np.array([segs[names[i]][0] for i in dom])
    T = np.array([segs[names[i]][1] for i in dom])
    ab = T - H
    t = np.clip(np.einsum("ij,ij->i", co - H, ab) / np.maximum(np.einsum("ij,ij->i", ab, ab), 1e-9), 0, 1)
    return names, dom, t, H + ab * t[:, None]


def reshape(ob, arm, factor_fn):
    """Moves vertices toward/away from their bone's axis. factor_fn(bone_name_array, t, co) -> factor."""
    names, dom, t, axis = dominant(ob, arm)
    co = verts_np(ob)
    nm = np.array(names)[dom]
    f = factor_fn(nm, t, co)
    set_verts(ob, axis + (co - axis) * f[:, None])


def mesh_edges(ob):
    e = np.empty(len(ob.data.edges) * 2, dtype=np.int64)
    ob.data.edges.foreach_get("vertices", e)
    return e.reshape(-1, 2)


def laplace(co, edges, iters, lam=0.5):
    n = len(co)
    deg_ = np.bincount(edges.ravel(), minlength=n).astype(float)
    deg_[deg_ == 0] = 1
    for _ in range(iters):
        acc = np.zeros_like(co)
        np.add.at(acc, edges[:, 0], co[edges[:, 1]])
        np.add.at(acc, edges[:, 1], co[edges[:, 0]])
        co = co + lam * (acc / deg_[:, None] - co)
    return co


_BVH = {}


def body_bvh(body):
    from mathutils.bvhtree import BVHTree
    key = (body.name, len(body.data.vertices), len(body.data.polygons))
    if key not in _BVH:
        co = verts_np(body)
        polys = [tuple(p.vertices) for p in body.data.polygons]
        _BVH.clear()
        _BVH[key] = BVHTree.FromPolygons([Vector(c) for c in co], polys)
    return _BVH[key]


def outside(body, pts, th, skip=None):
    """Pushes points so each sits at least th outside the body surface."""
    bvh = body_bvh(body)
    out = pts.copy()
    for i, p in enumerate(pts):
        if skip is not None and skip[i]:
            continue
        hit = bvh.find_nearest(Vector(p))
        if hit[0] is None:
            continue
        loc, nrm = hit[0], hit[1]
        d = (Vector(p) - loc).dot(nrm)
        if d < th[i]:
            out[i] = np.array(loc + nrm * th[i])
    return out


def region_copy(src, name, keep, thick, mat, noise_amp=0.0, noise_freq=12.0, solid=0.004, seed=0, uv=3.0, smooth_iters=0, free_below=None):
    """New mesh from the faces of src whose vertices are all in `keep`, pushed out along normals.
    Weights travel with the copy, so the piece follows the body."""
    ob = src.copy()
    ob.data = src.data.copy()
    ob.name = name
    link(ob)
    ob.modifiers.clear()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    dead = [f for f in bm.faces if not all(keep[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    co = verts_np(ob)
    nr = normals_np(ob)
    th = thick(co) if callable(thick) else np.full(len(co), thick)
    if noise_amp:
        th = th + np.abs(noise_field(co, noise_freq, 3, seed)) * noise_amp
    if smooth_iters:
        sm = laplace(co, mesh_edges(ob), smooth_iters)
        out = np.einsum("ij,ij->i", sm - co, nr)
        sm = sm + nr * np.maximum(th - out, 0.0)[:, None]
    else:
        sm = co + nr * th[:, None]
    set_verts(ob, outside(src, sm, th, None if free_below is None else co[:, 2] < free_below))
    if solid:
        sol = ob.modifiers.new("Sol", "SOLIDIFY")
        sol.thickness = solid
        sol.offset = -1
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        old = ob.data
        ob.modifiers.clear()
        ob.data = me
        bpy.data.meshes.remove(old)
    smooth(ob)
    box_uv(ob, uv)
    if src.parent is not None and src.parent.type == "ARMATURE":
        attach(ob, src.parent)
    return ob


def cull(body, hidden):
    """Deletes body faces that are fully covered (hidden[v] True for all their vertices)."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    dead = [f for f in bm.faces if all(hidden[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()


class Regions:
    """Per-vertex body regions measured along the bones (t = 0 at a bone's head, 1 at its tail)."""

    def __init__(self, body, arm):
        names, dom, t, _ = dominant(body, arm)
        self.bone = np.array(names)[dom]
        self.t = t
        self.co = verts_np(body)

    def on(self, *bones, t0=0.0, t1=1.0):
        m = np.zeros(len(self.co), dtype=bool)
        for b in bones:
            m |= (self.bone == b) & (self.t >= t0) & (self.t <= t1)
        return m

    def both(self, base, t0=0.0, t1=1.0):
        return self.on(base + "_L", base + "_R", t0=t0, t1=t1)


def remake_eyes(eyes):
    """Replaces the base eyes with smooth high-resolution spheres so the iris and pupil are round."""
    for e in eyes:
        co = verts_np(e)
        c = co.mean(axis=0)
        r = float(np.linalg.norm(co - c, axis=1).max())
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=32, radius=r)
        rot = Matrix.Rotation(math.pi / 2, 4, "X")
        bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ rot, verts=bm.verts)
        bm.to_mesh(e.data)
        bm.free()
        smooth(e)
        vg = e.vertex_groups.get("head")
        if vg is not None:
            vg.add(list(range(len(e.data.vertices))), 1.0, "REPLACE")


def shade_skin(body, masks):
    """Vertex colors that darken the skin under hair and beard (hides the hairline edge)."""
    co = verts_np(body)
    dark = np.zeros(len(co))
    for fn, amount in masks:
        dark = np.maximum(dark, np.clip(fn(co), 0, 1) * amount)
    me = body.data
    attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    v = 1.0 - dark
    cols = np.stack([v, v * 0.97, v * 0.95, np.ones_like(v)], axis=1).astype(np.float32)
    attr.data.foreach_set("color", cols.ravel())
    me.color_attributes.active_color = attr
    for m in me.materials:
        if m and m.name.startswith("skin"):
            use_vcol(m)


def eye_mats(eyes, M, glow=False):
    remake_eyes(eyes)
    for e in eyes:
        e.data.materials.clear()
        if glow:
            e.data.materials.append(M["eye_glow"])
            continue
        for m in (M["eye"], M["iris"], M["pupil"]):
            e.data.materials.append(m)
        c = Vector(verts_np(e).mean(axis=0))
        for f in e.data.polygons:
            d = (Vector(f.center) - c).normalized()
            ang = d.angle(Vector((0, -1, 0)))
            f.material_index = 2 if ang < 0.2 else 1 if ang < 0.48 else 0
        smooth(e)


def head_frame(E):
    """Masks in meters relative to the eye center E (x right, y back, z up)."""
    def rel(co):
        return co[:, 0] - E.x, co[:, 1] - E.y, co[:, 2] - E.z
    return rel


def hair_mask(E, front=0.058, back=-0.075, fuzz=0.006, ear_gap=True, seed=0):
    rel = head_frame(E)

    def fn(co):
        x, y, z = rel(co)
        line = front + (back - front) * smoothstep(0.03, 0.13, y)
        jitter = noise_field(co, 90, 2, seed) * 0.004
        m = smoothstep(line - fuzz, line + fuzz, z + jitter)
        if ear_gap:
            ear = (np.abs(x) > 0.055) & (y > 0.03) & (y < 0.125) & (z < 0.025) & (z > -0.07)
            m = np.where(ear, 0.0, m)
        m = np.where(z < -0.11, 0.0, m)
        return m
    return fn


def beard_mask(E, seed=0):
    rel = head_frame(E)

    def fn(co):
        x, y, z = rel(co)
        m = smoothstep(-0.030, -0.045, z) * smoothstep(0.095, 0.07, y) * smoothstep(-0.19, -0.165, z)
        cheek = (smoothstep(0.03, 0.045, np.abs(x)) * smoothstep(-0.012, -0.03, z) * smoothstep(0.10, 0.08, y)
                 * smoothstep(-0.19, -0.165, z) * smoothstep(0.095, 0.08, np.abs(x)))
        m = np.maximum(m, cheek)
        lips = (np.abs(x) < 0.027) & (z < -0.062) & (z > -0.088) & (y < 0.0)
        m = np.where(lips, 0.0, m)
        jitter = noise_field(co, 70, 2, seed) * 0.15
        return np.clip(m + jitter * m, 0, 1)
    return fn


def brow_mask(E):
    rel = head_frame(E)

    def fn(co):
        x, y, z = rel(co)
        ax = np.abs(x)
        zc = 0.016 + 0.005 * (1 - ((ax - 0.033) / 0.024) ** 2)
        m = smoothstep(0.004, 0.0015, np.abs(z - zc)) * smoothstep(0.009, 0.014, ax) * smoothstep(0.06, 0.05, ax) * (y < 0.02)
        return m
    return fn


def add_hair(body, name, mask_fn, thick, clump, mat, freq=55, seed=0, min_off=0.0008):
    co = verts_np(body)
    m = mask_fn(co)
    keep = m > 0.04

    def th(c):
        mm = mask_fn(c)
        return min_off + mm * thick
    piece = region_copy(body, name, keep, th, mat, noise_amp=0.0, solid=0.0, uv=8)
    co2 = verts_np(piece)
    nr = normals_np(piece)
    mm = mask_fn(co2)
    n = np.maximum(0, noise_field(co2, freq, 3, seed))
    set_verts(piece, co2 + nr * (n * clump * mm)[:, None])
    return piece


_HAIRTEX = {}


def hair_texture():
    """Alpha texture of ~48 thin tapered strands, used on hair cards (like game hair)."""
    have = bpy.data.images.get("hair_strands")
    if have is not None:
        return have
    W, Hh = 128, 512
    rng = np.random.default_rng(7)
    rgb = np.zeros((Hh, W))
    alpha = np.zeros((Hh, W))
    v = np.linspace(0, 1, Hh)[:, None]
    xs = np.arange(W)[None, :]
    for i in range(48):
        x0 = rng.uniform(4, W - 4)
        amp = rng.uniform(0.5, 3.0)
        ph = rng.uniform(0, 6.28)
        L = rng.uniform(0.7, 1.0)
        wid = rng.uniform(0.7, 1.5)
        shade = rng.uniform(0.55, 1.0)
        cx = x0 + amp * np.sin(v * rng.uniform(4, 10) + ph) + (v ** 2) * rng.uniform(-6, 6)
        a = np.exp(-((xs - cx) / wid) ** 2) * (v < L) * np.clip((L - v) / 0.25, 0, 1) ** 0.7
        alpha = np.maximum(alpha, a)
        rgb = np.where(a > 0.3, np.maximum(rgb, shade * (0.75 + 0.25 * (1 - v))), rgb)
    rgb = np.clip(rgb + (1 - alpha) * 0.6, 0, 1)
    px = np.zeros((Hh, W, 4), dtype=np.float32)
    px[..., 0] = px[..., 1] = px[..., 2] = rgb
    px[..., 3] = np.clip(alpha * 1.4, 0, 1)
    img = bpy.data.images.new("hair_strands", W, Hh, alpha=True)
    img.pixels.foreach_set(px.ravel())
    path = os.path.join(OUT, "hair_strands.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img.pack()
    _HAIRTEX["img"] = img
    return img


def hair_card_mat(m):
    """Turns a plain hair material into an alpha-tested strand-texture material."""
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None or nt.nodes.get("strands"):
        return m
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.name = "strands"
    tex.image = hair_texture()
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[6].default_value = bsdf.inputs["Base Color"].default_value
    nt.links.new(tex.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    for attr, val in (("surface_render_method", "DITHERED"), ("blend_method", "HASHED")):
        try:
            setattr(m, attr, val)
        except Exception:
            pass
    try:
        m.use_backface_culling = False
    except Exception:
        pass
    return m


def surface_strands(body, arm, name, mask_fn, count, length, width, mat, flow, lift=0.35, seed=0, segs=3, droop=0.3, curl=0.0, card=True):
    """Thousands of thin tapered strands rooted on the masked skin: real-looking hair, beard and fur."""
    rng = np.random.default_rng(seed)
    me = body.data
    co = verts_np(body)
    nr = normals_np(body)
    vm = np.clip(mask_fn(co), 0, 1)
    names = bone_names(arm)
    BW = weights_np(body, names)
    tri = []
    for p in me.polygons:
        vs = p.vertices
        if max(vm[v] for v in vs) < 0.1:
            continue
        for k in range(1, len(vs) - 1):
            tri.append((vs[0], vs[k], vs[k + 1]))
    if not tri:
        return None
    tri = np.array(tri)
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1) * vm[tri].mean(axis=1)
    cdf = np.cumsum(area)
    pick = np.searchsorted(cdf, rng.random(count) * cdf[-1])
    r1 = np.sqrt(rng.random(count))
    r2 = rng.random(count)
    w0, w1, w2 = 1 - r1, r1 * (1 - r2), r1 * r2
    T = tri[pick]
    P = co[T[:, 0]] * w0[:, None] + co[T[:, 1]] * w1[:, None] + co[T[:, 2]] * w2[:, None]
    N = nr[T[:, 0]] * w0[:, None] + nr[T[:, 1]] * w1[:, None] + nr[T[:, 2]] * w2[:, None]
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    M = vm[T[:, 0]] * w0 + vm[T[:, 1]] * w1 + vm[T[:, 2]] * w2
    Wt = BW[T[:, 0]] * w0[:, None] + BW[T[:, 1]] * w1[:, None] + BW[T[:, 2]] * w2[:, None]
    D = flow(P, N)
    D = D - N * np.einsum("ij,ij->i", D, N)[:, None]
    D += rng.normal(0, 0.25, D.shape)
    D = D - N * np.einsum("ij,ij->i", D, N)[:, None]
    D /= np.maximum(np.linalg.norm(D, axis=1, keepdims=True), 1e-6)
    Dir = D * cos(lift) + N * sin(lift)
    L = length * rng.uniform(0.65, 1.25, count) * (0.35 + 0.65 * np.sqrt(M))
    S = np.cross(N, Dir)
    S /= np.maximum(np.linalg.norm(S, axis=1, keepdims=True), 1e-6)
    verts, faces, wts, uvs = [], [], [], []
    g = np.array([0, 0, -1.0])
    bend = rng.normal(0, curl, (count, 3)) if curl else np.zeros((count, 3))
    u0 = rng.integers(0, 4, count) * 0.25
    for i in range(count):
        base = len(verts)
        for j in range(segs + 1):
            t = j / segs
            pt = P[i] + N[i] * 0.0004 + Dir[i] * L[i] * t + g * (droop * L[i] * t * t) + bend[i] * L[i] * t * t
            hw = width * 0.5 * ((1.0 - 0.25 * t) if card else (1.0 - 0.85 * t))
            verts.append(pt - S[i] * hw)
            verts.append(pt + S[i] * hw)
            wts.append(Wt[i])
            wts.append(Wt[i])
            uvs.append((u0[i], t))
            uvs.append((u0[i] + 0.25, t))
            if j:
                k = base + (j - 1) * 2
                faces.append((k, k + 1, k + 3, k + 2))
    me2 = bpy.data.meshes.new(name)
    me2.from_pydata([tuple(v) for v in verts], [], faces)
    if card:
        hair_card_mat(mat)
    me2.materials.append(mat)
    ob = link(bpy.data.objects.new(name, me2))
    smooth(ob)
    uvl = me2.uv_layers.new(name="UVMap")
    lv = np.empty(len(me2.loops), dtype=np.int64)
    me2.loops.foreach_get("vertex_index", lv)
    UV = np.array(uvs, dtype=np.float32)[lv]
    uvl.data.foreach_set("uv", UV.ravel())
    W = np.array(wts)
    W /= np.maximum(W.sum(axis=1, keepdims=True), 1e-6)
    set_weights(ob, names, W)
    attach(ob, arm)
    return ob


def flow_scalp(crown):
    def f(P, N):
        return P - np.array(crown)
    return f


def flow_down(P, N):
    return np.tile(np.array([0, 0, -1.0]), (len(P), 1))


def flow_brow(P, N):
    return np.stack([np.sign(P[:, 0]), np.zeros(len(P)), np.full(len(P), 0.25)], axis=1)


def boot(body, arm, J, L, mat, name):
    """A real boot shape (shaft, heel, toe box, flat sole) instead of a sock over bare toes."""
    co = verts_np(body)
    knee, ankle, ball, toe = J["knee_" + L], J["ankle_" + L], J["ball_" + L], J["toe_" + L]
    top = knee.lerp(ankle, 0.52)

    def radius_at(p, d):
        rel = co - np.array(p)
        t = rel @ np.array(d)
        perp = rel - np.outer(t, np.array(d))
        dist = np.linalg.norm(perp, axis=1)
        m = (np.abs(t) < 0.01) & (dist < 0.09)
        return float(np.percentile(dist[m], 90)) if m.sum() > 5 else 0.05
    d = (ankle - top).normalized()
    nodes = {
        "top": [top, radius_at(top, d) + 0.014, radius_at(top, d) + 0.014],
        "mid": [top.lerp(ankle, 0.5), radius_at(top.lerp(ankle, 0.5), d) + 0.013, radius_at(top.lerp(ankle, 0.5), d) + 0.013],
        "ankle": [ankle, radius_at(ankle, d) + 0.016, radius_at(ankle, d) + 0.016],
        "heel": [Vector((ankle.x, ankle.y + 0.045, 0.045)), 0.045, 0.045],
        "ball": [Vector((ball.x, ball.y, 0.04)), 0.052, 0.052],
        "toe": [Vector((toe.x, toe.y + 0.015, 0.035)), 0.038, 0.038],
    }
    ob = skin_obj(name, nodes, [("top", "mid"), ("mid", "ankle"), ("ankle", "heel"), ("ankle", "ball"), ("ball", "toe")], "top", mat)
    bco = verts_np(ob)
    low = bco[:, 2] < ankle.z + 0.02
    bco[low, 2] = np.maximum(bco[low, 2] * 0.85, 0.0)
    bco[:, 2] = np.maximum(bco[:, 2], 0.0)
    set_verts(ob, bco)
    displace(ob, 0.0015, 30, seed=hash(name) % 100)
    box_uv(ob, 4)
    transfer_weights(ob, body, arm)
    return ob


def boot_foot(body, arm, J, L, mat, name, H):
    """Leather boot foot: a rounded last around the foot, flat sole, toe box. Hides the toes."""
    co = verts_np(body)
    sgn = 1 if L == "L" else -1
    f = co[(co[:, 2] < 0.075 * H) & (co[:, 0] * sgn > 0.02)]
    x0, x1 = f[:, 0].min(), f[:, 0].max()
    y0, y1 = f[:, 1].min(), f[:, 1].max()
    top = J["ankle_" + L].z + 0.012
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=7, use_grid_fill=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    me.materials.append(material("sole", "#15110e", 0.8))
    ob = link(bpy.data.objects.new(name, me))
    c = verts_np(ob)
    sph = c / np.linalg.norm(c, axis=1, keepdims=True)
    c = c * 0.45 + sph * 0.55 * np.sqrt(3) * 0.75
    c /= np.abs(c).max(axis=0)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hx, hy = (x1 - x0) / 2 + 0.011, (y1 - y0) / 2 + 0.012
    out = np.empty_like(c)
    out[:, 0] = cx + c[:, 0] * hx
    out[:, 1] = cy + c[:, 1] * hy
    tz = (c[:, 2] + 1) / 2
    toe = smoothstep(0.2, -0.9, c[:, 1])
    out[:, 2] = tz * top * (1 - 0.55 * toe)
    out[:, 0] = cx + c[:, 0] * hx * (1 - 0.18 * toe)
    out[:, 2] = np.where(c[:, 2] < -0.6, -0.003, out[:, 2])
    set_verts(ob, out)
    for p in me.polygons:
        p.material_index = 1 if p.center.z < 0.016 else 0
    displace(ob, 0.0012, 30, seed=3)
    smooth(ob)
    box_uv(ob, 4)
    transfer_weights(ob, body, arm)
    return ob


def folds(ob, amp, freq=90.0, axis=2, seed=0):
    """Horizontal cloth folds: bunched creases along an axis, pushed out along the normals."""
    co = verts_np(ob)
    n = noise_field(co, 9, 2, seed)
    w = np.sin(co[:, axis] * freq + n * 5.0)
    d = np.maximum(w, 0) ** 2 * amp
    set_verts(ob, co + normals_np(ob) * d[:, None])


def face_push(body, E, fn):
    """fn(x, y, z) -> (dx, dy, dz) arrays in head space (meters)."""
    co = verts_np(body)
    x, y, z = co[:, 0] - E.x, co[:, 1] - E.y, co[:, 2] - E.z
    dx, dy, dz = fn(x, y, z)
    co[:, 0] += dx
    co[:, 1] += dy
    co[:, 2] += dz
    set_verts(body, co)


def gauss(*terms):
    s = 0
    for v, w in terms:
        s = s + (v / w) ** 2
    return np.exp(-s)


def open_jaw(body, E, angle, M, stretch_mat_index=1):
    """Rotates the lower face down around the jaw hinge and paints the torn-open mouth dark."""
    me = body.data
    co = verts_np(body)
    x, y, z = co[:, 0] - E.x, co[:, 1] - E.y, co[:, 2] - E.z
    hinge = np.array([0.0, 0.075, -0.035])
    below = smoothstep(-0.068, -0.078, z) * smoothstep(0.085, 0.06, y) * smoothstep(0.075, 0.055, np.abs(x)) * smoothstep(-0.20, -0.17, z)
    a = angle * below
    py, pz = y - hinge[1], z - hinge[2]
    ny = py * np.cos(a) + pz * np.sin(a)
    nz = -py * np.sin(a) + pz * np.cos(a)
    areas0 = np.array([p.area for p in me.polygons])
    co[:, 1] = ny + hinge[1] + E.y
    co[:, 2] = nz + hinge[2] + E.z
    set_verts(body, co)
    areas1 = np.array([p.area for p in me.polygons])
    if len(me.materials) < 2:
        me.materials.append(M["mouth"])
    for p, a0, a1 in zip(me.polygons, areas0, areas1):
        c = Vector(p.center) - E
        if a1 > a0 * 2.2 and abs(c.x) < 0.06 and c.y < 0.06 and -0.14 < c.z < -0.04:
            p.material_index = stretch_mat_index


def tint_vcol(body, amount, color):
    """Multiplies the body's vertex colors toward `color` by `amount` (0..1 per vertex)."""
    me = body.data
    attr = me.color_attributes.get("Col")
    n = len(me.vertices)
    if attr is None:
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        cur = np.ones((n, 4), dtype=np.float32)
    else:
        cur = np.empty(n * 4, dtype=np.float32)
        attr.data.foreach_get("color", cur)
        cur = cur.reshape(n, 4)
    tgt = np.array([*color, 1.0], dtype=np.float32)
    a = amount[:, None].astype(np.float32)
    cur = cur * (1 - a) + cur * tgt * a
    attr.data.foreach_set("color", cur.ravel())
    me.color_attributes.active_color = attr
    for m in me.materials:
        if m:
            use_vcol(m)


def head_frame_m(arm):
    """3x3 matrix whose columns are the head's right, back and up directions."""
    hb = arm.data.bones["head"]
    u = (hb.tail_local - hb.head_local).normalized()
    r = Vector((1, 0, 0))
    r = (r - u * r.dot(u)).normalized()
    fwd = r.cross(u)
    return Matrix((r, -fwd, u)).transposed()


def find_mouth(body, E):
    return Vector(verts_np(body)[body["mouth_vi"]])


def open_mouth(body, arm, mouth, gap, M):
    """Drops the jaw smoothly (no tearing) in the head's own frame, lifts the upper lip, darkens the stretched lips."""
    me = body.data
    F = np.array(head_frame_m(arm))
    areas0 = np.array([p.area for p in me.polygons])
    co = verts_np(body)
    loc = (co - np.array(mouth)) @ F
    x, y, z = loc[:, 0], loc[:, 1], loc[:, 2]
    face = smoothstep(0.075, 0.05, np.abs(x)) * smoothstep(0.10, 0.07, y)
    below = smoothstep(0.001, -0.004, z) * smoothstep(-0.16, -0.10, z)
    above = smoothstep(-0.001, 0.004, z) * gauss((x, 0.03), (z, 0.022)) * smoothstep(0.05, 0.02, y)
    d = np.zeros_like(loc)
    d[:, 2] = -gap * below * face + gap * 0.22 * above
    d[:, 1] = gap * 0.25 * below * face
    set_verts(body, co + d @ F.T)
    areas1 = np.array([p.area for p in me.polygons])
    Fm = Matrix(F.tolist())
    # smooth dark-red stain where the lips stretched (vertex colors, no hard material edges)
    ratio = np.zeros(len(co))
    cnt = np.zeros(len(co))
    for p, a0, a1 in zip(me.polygons, areas0, areas1):
        r = a1 / max(a0, 1e-12)
        for v in p.vertices:
            ratio[v] += r
            cnt[v] += 1
    ratio /= np.maximum(cnt, 1)
    near = smoothstep(0.06, 0.035, np.abs(x)) * smoothstep(gap + 0.02, gap, np.abs(z + gap * 0.5)) * smoothstep(0.05, 0.03, y)
    dark = np.clip(smoothstep(1.15, 2.2, ratio) * near + smoothstep(gap * 0.6 + 0.004, 0.0, np.abs(z + gap * 0.5)) * near * 0.6, 0, 1)
    tint_vcol(body, dark, (0.16, 0.035, 0.03))
    mb = bmesh.new()
    bmesh.ops.create_uvsphere(mb, u_segments=16, v_segments=10, radius=1.0)
    bmesh.ops.transform(mb, matrix=Matrix.Translation((0, 0.022, -gap * 0.5)) @ Matrix.Diagonal((0.024, 0.016, gap * 0.55 + 0.005, 1)), verts=mb.verts)
    maw = mesh_obj("maw", mb, [M["mouth"]])
    maw.data.transform(Matrix.Translation(mouth) @ Fm.to_4x4())
    return maw


def teeth_row(name, E, mat, width, z_top, z_bot, front_y, count=11, length=(0.008, 0.016), seed=0):
    rnd = random.Random(seed)
    tb = bmesh.new()
    for row, z, sgn in ((0, z_top, -1), (1, z_bot, 1)):
        for i in range(count):
            t = (i / (count - 1)) * 2 - 1
            x = t * width
            y = front_y + (t * t) * 0.03
            L = rnd.uniform(*length)
            r = bmesh.ops.create_cone(tb, cap_ends=True, segments=6, radius1=0.0032, radius2=0.0004, depth=L)
            m = Matrix.Translation(E + Vector((x, y, z + sgn * L * 0.5)))
            if sgn < 0:
                m = m @ Matrix.Rotation(math.pi, 4, "X")
            bmesh.ops.transform(tb, matrix=m, verts=r["verts"])
    return mesh_obj(name, tb, [mat])


def body_rig(kind, height, level, M):
    body, eyes = base_body(kind, level, height, M["skin"])
    J = find_joints(verts_np(body), height)
    arm = make_rig(rig_bones(J))
    auto_weights(body, arm)
    for e in eyes:
        transfer_weights(e, body, arm, force="head")
    return body, eyes, arm, J
# ----------------------------------------------------------------- materials & previews
def mats_common():
    return dict(
        eye=material("eye_white", "#d9d2c6", 0.08),
        iris=material("iris_brown", "#4a2f1d", 0.1),
        pupil=material("pupil", "#050505", 0.05),
        teeth=material("teeth", "#b8ab8a", 0.35),
        mouth=material("mouth_dark", "#1a0707", 0.5),
    )


def preview_eevee(name, height, E=None):
    if not PREVIEW:
        return
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = 800
    sc.render.resolution_y = 1000
    if not sc.world:
        sc.world = bpy.data.worlds.new("w")
    cd = bpy.data.cameras.new("pcam")
    cam = link(bpy.data.objects.new("pcam", cd))
    sc.camera = cam
    lights = []
    for nm, loc, e in (("key", (1.6, -2.6, height * 0.9), 300.0 * height), ("rim", (-2.2, 2.2, height * 0.85), 260.0 * height),
                       ("fill", (-2.2, -2.0, height * 0.5), 80.0 * height)):
        ld = bpy.data.lights.new(nm, "POINT")
        ld.energy = e
        lo = link(bpy.data.objects.new(nm, ld))
        lo.location = loc
        lights.append(lo)
    shots = [("full", Vector((0, 0, height * 0.5)), Vector((0.35, -1, 0.12)), height * 2.1, 50)]
    if E is not None:
        shots.append(("face", E + Vector((0, 0.03, -0.02)), Vector((0.45, -1, 0.05)), 0.75 * max(1.0, height / 1.9), 85))
    for tag, t, d, dist, lens in shots:
        cam.location = t + d.normalized() * dist
        cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.lens = lens
        sc.render.filepath = os.path.join(PREVIEW, f"{name}_{tag}.png")
        bpy.ops.render.render(write_still=True)
    for o in lights + [cam]:
        bpy.data.objects.remove(o)


def torso_ellipse(co, z, band=0.01):
    s = co[(np.abs(co[:, 2] - z) < band) & (np.abs(co[:, 0]) < 0.25)]
    return float(s[:, 1].mean()), float(np.abs(s[:, 0]).max()), float((s[:, 1].max() - s[:, 1].min()) / 2), float(s[:, 1].max())


def drop_to_floor(arm, meshes):
    zmin = min(verts_np(o)[:, 2].min() for o in meshes)
    if abs(zmin) < 1e-4:
        return
    T = Matrix.Translation((0, 0, -zmin))
    for o in meshes:
        o.data.transform(T)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        eb.head.z -= zmin
        eb.tail.z -= zmin
    bpy.ops.object.mode_set(mode="OBJECT")


def deg(a):
    return radians(a)


def ship(name, arm, objs, height, E=None):
    objs = [o for o in objs if o is not None]
    preview_eevee(name, height, E)
    export(name, [arm] + objs)


# ----------------------------------------------------------------- heroes
def dress_common(body, arm, J, H, M, shirt_mat, pants_mat, boots_mat, sleeve_t, shirt_thick=0.007, pants_thick=0.009, seed=0, shirt_smooth=8):
    R = Regions(body, arm)
    z = R.co[:, 2]
    belt_z = 0.585 * H
    shirt = (R.on("spine", "chest", "clavicle_L", "clavicle_R", "upperarm_L", "upperarm_R")
             | R.on("neck", t1=0.30) | R.both("forearm", t1=sleeve_t) | (R.on("hips") & (z > belt_z - 0.05)))
    pants = (R.on("hips") & (z < belt_z + 0.03)) | R.both("thigh") | R.both("shin", t1=0.82)
    boots = R.both("shin", t0=0.50) | (R.both("foot", t1=0.25) & (z > J["ankle_L"].z - 0.01))
    pieces = []
    pieces.append(region_copy(body, body.name + "_shirt", shirt, shirt_thick, shirt_mat, noise_amp=0.004, noise_freq=9, seed=seed + 1, smooth_iters=shirt_smooth))
    pieces.append(region_copy(body, body.name + "_pants", pants, pants_thick, pants_mat, noise_amp=0.004, noise_freq=8, seed=seed + 2, smooth_iters=10))

    bt = region_copy(body, body.name + "_boots", boots, 0.011, boots_mat, noise_amp=0.002, noise_freq=25, seed=seed + 3, smooth_iters=12)
    folds(bt, 0.004, freq=110, seed=seed + 4)
    pieces.append(bt)
    for L in ("L", "R"):
        pieces.append(boot_foot(body, arm, J, L, boots_mat, body.name + "_bootfoot" + L, H))
    folds(pieces[0], 0.003, freq=70, seed=seed + 5)
    folds(pieces[1], 0.005, freq=55, seed=seed + 6)
    hidden = ((R.on("spine", "chest", "clavicle_L", "clavicle_R", "upperarm_L", "upperarm_R", "hips")
               | R.both("forearm", t1=max(0.0, sleeve_t - 0.12)) | R.both("thigh") | R.both("shin") | R.both("foot") | R.both("toe"))
              & (z < J["neck"].z - 0.025 * H))
    return pieces, hidden, belt_z, R


def belt_for(name, body, z, mat, buckle_mat=None, extra=0.012, height=0.045, co=None):
    yc, rx, ry, _ = torso_ellipse(verts_np(body) if co is None else co, z)
    objs = [ring(name, Vector((0, yc, z)), rx + extra, ry + extra, 0.008, mat, height=height)]
    if buckle_mat:
        objs.append(box(name + "_buckle", Vector((0, yc - ry - extra - 0.008, z)), (0.055, 0.012, 0.045), buckle_mat))
    return objs


def build_vuk():
    new_scene()
    H = 1.90
    M = mats_common()
    M.update(skin=material("skin_vuk", "#a27b60", 0.5), hair=material("hair_dark", "#17120f", 0.7), iris=material("iris_gray", "#5a6b72", 0.1))
    body, eyes, arm, J = body_rig("male", H, 1, M)
    reshape(body, arm, lambda nm, t, co: np.where(np.isin(nm, ["head", "neck", "hand_L", "hand_R", "fingers_L", "fingers_R"]), 1.0, 1.07))
    E = eye_center(eyes)
    linen = material("linen", "#5a5046", 0.85)
    leather = material("leather", "#4a3626", 0.6)
    boots = material("leather_dark", "#2a1f18", 0.55)
    cloak = material("cloak", "#2c2621", 0.9)
    fur = material("fur", "#3d3229", 0.95)
    brass = material("brass", "#8a6a33", 0.35, 0.9)
    pieces, hidden, belt_z, R = dress_common(body, arm, J, H, M, linen, cloak, boots, sleeve_t=0.42, seed=10)
    z = R.co[:, 2]
    vest = (R.on("spine", "chest") | (R.on("hips") & (z > belt_z - 0.03))) & (z < J["neck"].z - 0.03)
    pieces.append(region_copy(body, "vuk_vest", vest, 0.022, leather, noise_amp=0.003, noise_freq=14, seed=12, smooth_iters=40))
    mantle = (R.on("clavicle_L", "clavicle_R") | R.both("upperarm", t1=0.22) | (R.on("chest") & (z > J["neck"].z - 0.11)) | R.on("neck", t1=0.25))
    m = region_copy(body, "vuk_mantle", mantle, 0.03, fur, noise_amp=0.012, noise_freq=18, solid=0.0, uv=4, smooth_iters=6)
    pieces.append(m)
    mco = verts_np(body)
    mantle_f = mantle.astype(float)
    pieces.append(surface_strands(m, arm, "vuk_fur", lambda c: np.ones(len(c)), 7000, 0.06, 0.014, material("fur_cards", "#3d3229", 0.95), flow_down, lift=0.45, seed=5, droop=0.4, curl=0.3))
    yc, rx, ry, yback = torso_ellipse(R.co, J["neck"].z - 0.06)
    cp = cape("vuk_cape", yback + 0.05, J["neck"].z - 0.02, J["knee_L"].z + 0.05, 0.46, cloak, seed=2, back_y_bot=yback + 0.20)
    transfer_weights(cp, body, arm, blend=("chest", lambda c: smoothstep(1.05, 1.45, c[:, 2])))
    pieces.append(cp)
    for o in belt_for("vuk_belt", body, belt_z, boots, brass):
        transfer_weights(o, body, arm, blend=("hips", lambda c: np.ones(len(c))))
        pieces.append(o)
    pouch = box("vuk_pouch", Vector((0.13, yc - 0.04, belt_z - 0.07)), (0.07, 0.045, 0.09), leather)
    transfer_weights(pouch, body, arm, force="hips")
    pieces.append(pouch)
    hm = hair_mask(E, front=0.066, back=-0.08, seed=1)
    bm_ = beard_mask(E, seed=2)
    crown = Vector((0, E.y + 0.035, verts_np(body)[:, 2].max() - 0.012))
    pieces.append(surface_strands(body, arm, "vuk_hairstrands", hm, 9000, 0.016, 0.006, M["hair"], flow_scalp(crown), lift=0.08, seed=11, droop=0.15, curl=0.25))
    pieces.append(surface_strands(body, arm, "vuk_beardstrands", bm_, 9000, 0.020, 0.006, M["hair"], flow_down, lift=0.22, seed=12, droop=0.2, curl=0.35))
    pieces.append(surface_strands(body, arm, "vuk_brows", brow_mask(E), 400, 0.010, 0.004, M["hair"], flow_brow, lift=0.1, seed=13, droop=0.0))
    shade_skin(body, [(hair_mask(E, front=0.062, back=-0.084, fuzz=0.012, seed=1), 0.85), (beard_mask(E, seed=2), 0.8), (brow_mask(E), 0.6)])
    cull(body, hidden)
    eye_mats(eyes, M)
    ship("vuk", arm, [body] + eyes + pieces, H, E)


def build_stefan():
    new_scene()
    H = 1.84
    M = mats_common()
    M.update(skin=material("skin_stefan", "#b08a70", 0.5), hair=material("hair_dark", "#17120f", 0.7))
    body, eyes, arm, J = body_rig("male", H, 1, M)
    E = eye_center(eyes)
    coat = material("wool_coat", "#283338", 0.9)
    pants_m = material("pants_dark", "#1e2124", 0.85)
    boots = material("leather_dark", "#2a1f18", 0.55)
    leather = material("leather", "#4a3626", 0.6)
    glove = material("glove", "#1f1813", 0.55)
    stubble = material("stubble", "#2a211b", 0.8)
    pieces, hidden, belt_z, R = dress_common(body, arm, J, H, M, coat, pants_m, boots, sleeve_t=0.93, shirt_thick=0.013, seed=20)
    z = R.co[:, 2]
    collar = R.on("neck", t1=0.55) | (R.on("chest") & (z > J["neck"].z - 0.05))
    pieces.append(region_copy(body, "stefan_collar", collar, 0.022, coat, noise_amp=0.003, noise_freq=10, seed=21, smooth_iters=12))
    gloves = R.both("hand") | R.both("fingers") | R.both("forearm", t0=0.86)
    pieces.append(region_copy(body, "stefan_gloves", gloves, 0.0028, glove, noise_amp=0.0008, noise_freq=40, seed=22, solid=0.002))
    yc, rx, ry, yback = torso_ellipse(R.co, belt_z)
    sk = skirt("stefan_coattail", Vector((0, yc, belt_z + 0.02)), rx + 0.018, ry + 0.018, J["knee_L"].z - 0.04,
               rx + 0.14, ry + 0.12, coat, slit=0.8, seed=3)
    transfer_weights(sk, body, arm, blend=("hips", lambda c: 0.35 + 0.65 * smoothstep(belt_z - 0.25, belt_z, c[:, 2])))
    pieces.append(sk)
    for o in belt_for("stefan_belt", body, belt_z, leather, material("brass", "#8a6a33", 0.35, 0.9)):
        transfer_weights(o, body, arm, force="hips")
        pieces.append(o)
    hm = hair_mask(E, front=0.06, back=-0.075, seed=4)
    pieces.append(add_hair(body, "stefan_hair", lambda c: np.clip(hm(c) * 1.6 - 0.6, 0, 1), 0.004, 0.003, M["hair"], freq=45, seed=4))
    crown = Vector((0, E.y + 0.035, verts_np(body)[:, 2].max() - 0.012))
    pieces.append(surface_strands(body, arm, "stefan_hairstrands", hm, 9000, 0.04, 0.007, M["hair"], flow_scalp(crown), lift=0.12, seed=14, droop=0.4, curl=0.2))
    pieces.append(surface_strands(body, arm, "stefan_brows", brow_mask(E), 400, 0.009, 0.004, M["hair"], flow_brow, lift=0.1, seed=16, droop=0.0))
    hidden |= R.both("hand") | R.both("fingers")
    shade_skin(body, [(hair_mask(E, front=0.056, back=-0.08, fuzz=0.012, seed=4), 0.75), (beard_mask(E, seed=5), 0.22), (brow_mask(E), 0.6)])
    cull(body, hidden)
    eye_mats(eyes, M)
    ship("stefan", arm, [body] + eyes + pieces, H, E)


def build_luka():
    new_scene()
    H0 = 1.80
    M = mats_common()
    M.update(skin=material("skin_luka", "#b98f73", 0.5), hair=material("hair_brown", "#3b2a1c", 0.75), iris=material("iris_brown", "#4a2f1d", 0.1))
    body, eyes, arm, J = body_rig("male", H0, 1, M)
    E = eye_center(eyes)

    # a younger face: shorter lower face, narrower jaw, smaller nose
    def young(x, y, z):
        low = smoothstep(-0.02, -0.06, z) * smoothstep(0.11, 0.07, y) * smoothstep(-0.2, -0.16, z)
        dz = low * (-z - 0.02) * 0.16
        dx = -x * 0.10 * low
        nose = gauss((x, 0.012), (z + 0.035, 0.025)) * smoothstep(-0.05, -0.08, y)
        dy = nose * 0.005
        return dx, dy, dz
    face_push(body, E, young)
    # soften adult features (brow ridge, cheek folds, jaw line)
    co = verts_np(body)
    rel = co - np.array(E)
    face = smoothstep(0.16, 0.09, np.linalg.norm(rel * np.array([1.0, 0.7, 0.8]), axis=1))
    sm = laplace(co, mesh_edges(body), 10)
    set_verts(body, co + (sm - co) * face[:, None])
    for e in eyes:
        c = Vector(verts_np(e).mean(axis=0))
        e.data.transform(Matrix.Translation(c) @ Matrix.Scale(1.08, 4) @ Matrix.Translation(-c))
    # child proportions: bigger head, slimmer limbs
    pose_scale(arm, "head", 1.22, 1.22, 1.22)
    pose_scale(arm, "neck", 0.92, 0.85, 0.92)
    bake_rest(arm, [body] + eyes)
    reshape(body, arm, lambda nm, t, co: np.where(np.isin(nm, ["head"]), 1.0, np.where(starts(nm, ("fing",)) | starts(nm, ("hand",)), 0.92,
        np.where(np.isin(nm, ["spine", "chest", "hips"]), 0.8, 0.84))))
    H = 1.42
    co = verts_np(body)
    s = H / (co[:, 2].max() - co[:, 2].min())
    scale_rig(arm, [body] + eyes, s)
    J = {k: v * s for k, v in J.items()}
    E = eye_center(eyes)
    # a boy has no adult muscle definition: smooth the chest, belly, back and shoulders
    R0 = Regions(body, arm)
    w = R0.on("spine", "chest", "hips", "clavicle_L", "clavicle_R").astype(float)
    for b_ in ("upperarm_L", "upperarm_R"):
        m = R0.bone == b_
        w[m] = np.clip(1.0 - R0.t[m] / 0.45, 0.0, 1.0)
    m = R0.bone == "neck"
    w[m] = np.clip(1.0 - R0.t[m] / 0.6, 0.0, 1.0) * 0.6
    co = verts_np(body)
    sm = laplace(co, mesh_edges(body), 30)
    set_verts(body, co + (sm - co) * (w * 0.9)[:, None])
    tunic = material("tunic", "#5a4632", 0.9)
    scarf_m = material("scarf", "#6e2f25", 0.9)
    pants_m = material("pants_brown", "#3a332c", 0.85)
    boots = material("leather_dark", "#2a1f18", 0.55)
    leather = material("leather", "#4a3626", 0.6)
    pieces, hidden, belt_z, R = dress_common(body, arm, J, H, M, tunic, pants_m, boots, sleeve_t=0.6, shirt_thick=0.009, pants_thick=0.006, seed=30, shirt_smooth=60)
    # a child's hands hang at belt height: measure the waist on the torso only, not around the arms
    tor = R.co[R.on("spine", "chest", "hips", "neck", "clavicle_L", "clavicle_R")]
    yc, rx, ry, yback = torso_ellipse(tor, belt_z)
    sk = skirt("luka_tunictail", Vector((0, yc, belt_z + 0.01)), rx + 0.008, ry + 0.008, J["hip_L"].z - 0.07, rx + 0.016, ry + 0.014, tunic, seed=4, rings=5)
    transfer_weights(sk, body, arm, blend=("hips", lambda c: np.full(len(c), 0.55)))
    pieces.append(sk)
    nz = J["neck"].z + 0.01
    yc2, rx2, ry2, _ = torso_ellipse(tor, nz, band=0.008)
    sc_ring = ring("luka_scarf", Vector((0, yc2, nz - 0.01)), rx2 + 0.006, ry2 + 0.008, 0.012, scarf_m, height=0.035)
    displace(sc_ring, 0.003, 30, seed=12)
    transfer_weights(sc_ring, body, arm, force="neck")
    pieces.append(sc_ring)
    tail = cape("luka_scarftail", yc2 + ry2 + 0.02, nz - 0.02, nz - 0.26, 0.07, scarf_m, seed=5, back_y_bot=yc2 + ry2 + 0.09, cols=4, rows=6)
    transfer_weights(tail, body, arm, force="chest")
    pieces.append(tail)
    for o in belt_for("luka_belt", body, belt_z, leather, co=tor, extra=0.008):
        transfer_weights(o, body, arm, force="hips")
        pieces.append(o)
    pouch = box("luka_pouch", Vector((-0.09, yc - 0.06, belt_z - 0.06)), (0.05, 0.03, 0.06), leather)
    transfer_weights(pouch, body, arm, force="hips")
    pieces.append(pouch)
    hm = hair_mask(E, front=0.05, back=-0.07, fuzz=0.008, seed=7)
    pieces.append(add_hair(body, "luka_hair", lambda c: np.clip(hm(c) * 1.6 - 0.6, 0, 1), 0.006, 0.006, M["hair"], freq=40, seed=7))
    crown = Vector((0, E.y + 0.04, verts_np(body)[:, 2].max() - 0.012))
    pieces.append(surface_strands(body, arm, "luka_hairstrands", hm, 10000, 0.038, 0.007, M["hair"], flow_scalp(crown), lift=0.1, seed=17, droop=0.65, curl=0.3))
    pieces.append(surface_strands(body, arm, "luka_brows", brow_mask(E), 300, 0.008, 0.0035, M["hair"], flow_brow, lift=0.1, seed=18, droop=0.0))
    shade_skin(body, [(hair_mask(E, front=0.046, back=-0.075, fuzz=0.012, seed=7), 0.7), (brow_mask(E), 0.5)])
    cull(body, hidden)
    eye_mats(eyes, M)
    ship("luka", arm, [body] + eyes + pieces, H, E)


# ----------------------------------------------------------------- monsters
def starts(nm, prefixes):
    nm = nm.astype(str)
    out = np.zeros(len(nm), dtype=bool)
    for p in prefixes:
        out |= np.char.startswith(nm, p)
    return out


def gaunt(body, arm, torso=0.80, limbs=0.72, head=1.0):
    def f(nm, t, co):
        out = np.full(len(nm), torso)
        limb = starts(nm, ("upper", "fore", "thigh", "shin"))
        out = np.where(limb, limbs, out)
        out = np.where(np.isin(nm, ["head"]), head, out)
        out = np.where(np.isin(nm, ["hand_L", "hand_R", "fingers_L", "fingers_R", "foot_L", "foot_R", "toe_L", "toe_R"]), 0.85, out)
        return out
    reshape(body, arm, f)


def monster_face(body, eyes, E, M, jaw=0.4, sunk=0.012, sockets=0.008, glow=True, void=False, teeth=True, name="m", arm=None):
    def fn(x, y, z):
        cheeks = gauss((np.abs(x) - 0.045, 0.018), (z + 0.045, 0.02)) * (y < 0.04)
        sock = gauss((np.abs(x) - 0.032, 0.016), (z - 0.002, 0.012)) * (y < 0.0)
        dx = -np.sign(x) * cheeks * sunk
        dy = cheeks * sunk * 0.6 + sock * sockets
        return dx, dy, np.zeros_like(x)
    face_push(body, E, fn)
    extra = []
    if jaw:
        mouth = find_mouth(body, E)
        gap = jaw * 0.06
        maw = open_mouth(body, arm, mouth, gap, M)
        maw.name = name + "_maw"
        extra.append(maw)
        if teeth:
            t = teeth_row(name + "_teeth", Vector((0, 0, 0)), M["teeth"], 0.019, 0.001, -gap + 0.003, 0.004, count=12, length=(0.008, 0.018), seed=3)
            t.data.transform(Matrix.Translation(mouth) @ head_frame_m(arm).to_4x4())
            extra.append(t)
    for e in eyes:
        e.data.transform(Matrix.Translation((0, sockets * 0.8, 0)))
    if void:
        for e in eyes:
            e.data.materials.clear()
            e.data.materials.append(M["void"])
    else:
        eye_mats(eyes, M, glow=glow)
    return extra


def build_ghoul():
    new_scene()
    H = 1.86
    M = mats_common()
    M.update(skin=material("ghoul_skin", "#8a8f7c", 0.6), eye_glow=material("eye_glow_amber", "#ffcf7a", 0.3, emit="#ffbe5c", strength=6.0))
    body, eyes, arm, J = body_rig("male", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "upperarm_" + L, 1, 1.22, 1)
        pose_scale(arm, "forearm_" + L, 1, 1.28, 1)
        pose_scale(arm, "fingers_" + L, 0.9, 1.7, 0.9)
    pose_world(arm, "spine", (1, 0, 0), deg(14))
    pose_world(arm, "chest", (1, 0, 0), deg(18))
    pose_world(arm, "neck", (1, 0, 0), deg(22))
    pose_world(arm, "head", (1, 0, 0), deg(-38))
    for L, s in (("L", 1), ("R", -1)):
        pose_world(arm, "upperarm_" + L, (1, 0, 0), deg(-18))
        pose_world(arm, "forearm_" + L, (1, 0, 0), deg(-14))
        pose_world(arm, "thigh_" + L, (1, 0, 0), deg(-16))
        pose_world(arm, "shin_" + L, (1, 0, 0), deg(26))
        pose_world(arm, "foot_" + L, (1, 0, 0), deg(-10))
    bake_rest(arm, [body] + eyes)
    drop_to_floor(arm, [body] + eyes)
    gaunt(body, arm, 0.80, 0.70)
    push(body, ribs(0.006, J["chest"].z - 0.02, 0.16))
    push(body, spine_bumps(0.007, J["hips"].z - 0.1, J["neck"].z))
    displace(body, 0.005, 12, octaves=4, seed=13)
    E = eye_center(eyes)
    extra = monster_face(body, eyes, E, M, arm=arm, jaw=0.42, sunk=0.014, sockets=0.01, glow=True, name="ghoul")
    for o in extra:
        transfer_weights(o, body, arm, force="head")
    rag = material("rag", "#3b342a", 0.95)
    co = verts_np(body)
    hz = J["hip_L"].z
    yc, rx, ry, _ = torso_ellipse(co, hz + 0.06)
    sk = skirt("ghoul_rag", Vector((0, yc, hz + 0.06)), rx + 0.012, ry + 0.012, hz - 0.33, rx + 0.07, ry + 0.07, rag, tatter=0.14, seed=6, rings=6)
    displace(sk, 0.01, 12, seed=15)
    transfer_weights(sk, body, arm, blend=("hips", lambda c: np.full(len(c), 0.45)))
    claw = material("claw", "#2b261c", 0.35)
    cb = bmesh.new()
    for L in ("L", "R"):
        b = arm.data.bones["fingers_" + L]
        tip = b.tail_local
        d = (b.tail_local - b.head_local).normalized()
        for off in (-0.022, -0.007, 0.008, 0.022):
            r = bmesh.ops.create_cone(cb, cap_ends=True, segments=6, radius1=0.005, radius2=0.0004, depth=0.05)
            rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
            bmesh.ops.transform(cb, matrix=Matrix.Translation(tip + Vector((0, off, 0)) + d * 0.01) @ rot, verts=r["verts"])
    claws = mesh_obj("ghoul_claws", cb, [claw])
    transfer_weights(claws, body, arm)
    ship("ghoul", arm, [body] + eyes + extra + [sk, claws], H, E)


def build_crawler():
    """Eyeless, long-limbed thing. Built standing like the others; the game bends it onto all fours."""
    new_scene()
    H = 1.8
    M = mats_common()
    M.update(skin=material("crawler_skin", "#9a9488", 0.5), void=material("void", "#000000", 1.0))
    body, eyes, arm, J = body_rig("male", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "upperarm_" + L, 1, 1.28, 1)
        pose_scale(arm, "forearm_" + L, 1, 1.35, 1)
        pose_scale(arm, "fingers_" + L, 0.9, 1.7, 0.9)
        pose_scale(arm, "shin_" + L, 1, 1.12, 1)
    pose_scale(arm, "neck", 0.85, 1.4, 0.85)
    pose_world(arm, "chest", (1, 0, 0), deg(8))
    bake_rest(arm, [body] + eyes)
    drop_to_floor(arm, [body] + eyes)
    gaunt(body, arm, 0.74, 0.62)
    push(body, ribs(0.007, J["chest"].z - 0.02, 0.17))
    push(body, spine_bumps(0.009, J["hips"].z - 0.1, J["neck"].z + 0.05))
    displace(body, 0.006, 14, octaves=4, seed=16)
    E = eye_center(eyes)
    extra = monster_face(body, eyes, E, M, arm=arm, jaw=0.55, sunk=0.018, sockets=0.02, glow=False, void=True, teeth=True, name="crawler")
    for o in extra:
        transfer_weights(o, body, arm, force="head")
    claw = material("claw", "#2b261c", 0.35)
    cb = bmesh.new()
    for L in ("L", "R"):
        b = arm.data.bones["fingers_" + L]
        tip = b.tail_local
        d = (b.tail_local - b.head_local).normalized()
        for off in (-0.02, -0.006, 0.008, 0.02):
            r = bmesh.ops.create_cone(cb, cap_ends=True, segments=6, radius1=0.0045, radius2=0.0004, depth=0.06)
            rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
            bmesh.ops.transform(cb, matrix=Matrix.Translation(tip + Vector((0, off, 0)) + d * 0.012) @ rot, verts=r["verts"])
    claws = mesh_obj("crawler_claws", cb, [claw])
    transfer_weights(claws, body, arm)
    co = verts_np(body)
    ship("crawler", arm, [body] + eyes + extra + [claws], float(co[:, 2].max()), E)


def hooded(name, body, arm, J, H, M, robe_mat, skull_scale=1.0, tatter=0.3, floor=True, legs=True):
    """Robed, hooded figure with a real skull for a face. Returns the pieces."""
    R = Regions(body, arm)
    z = R.co[:, 2]
    pieces = []
    upper = R.on("spine", "chest", "clavicle_L", "clavicle_R", "upperarm_L", "upperarm_R", "hips") | R.both("forearm", t1=0.7) | R.on("neck", t1=0.4)
    pieces.append(region_copy(body, name + "_upper", upper, 0.03, robe_mat, noise_amp=0.012, noise_freq=6, seed=31, smooth_iters=25))
    co = R.co
    yc, rx, ry, _ = torso_ellipse(co, J["spine"].z)
    sk = skirt(name + "_robe", Vector((0, yc, J["spine"].z)), rx + 0.035, ry + 0.035, 0.02 if floor else J["knee_L"].z,
               rx + 0.2 * H / 1.8, ry + 0.18 * H / 1.8, robe_mat, tatter=tatter, seed=10, rings=14)
    displace(sk, 0.02, 6, seed=20)
    transfer_weights(sk, body, arm, blend=("hips", lambda c: np.full(len(c), 0.6)))
    pieces.append(sk)
    # skull replaces the head
    hb = arm.data.bones["head"]
    head_mask = R.on("head") | R.on("neck", t0=0.6)
    sk_objs = load_objects(["Skull - Realistic"])
    skull = sk_objs["Skull - Realistic"]
    for m in skull.modifiers:
        if m.type == "MULTIRES":
            m.levels = 0
    apply_all(skull)
    sc = verts_np(skull)
    c = (sc.max(axis=0) + sc.min(axis=0)) / 2
    hc = hb.head_local.lerp(hb.tail_local, 0.42)
    s = skull_scale * ((hb.tail_local - hb.head_local).length / 0.23)
    skull.matrix_world = Matrix.Identity(4)
    skull.data.transform(Matrix.Translation(hc) @ Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(c)))
    skull.name = name + "_skull"
    skull.data.materials.clear()
    skull.data.materials.append(material("bone", "#b9ae96", 0.55))
    smooth(skull)
    transfer_weights(skull, body, arm, force="head")
    pieces.append(skull)
    for side in (1, -1):
        eb = bmesh.new()
        bmesh.ops.create_uvsphere(eb, u_segments=12, v_segments=8, radius=0.008 * s)
        sv = verts_np(skull)
        front = sv[:, 1].min()
        bmesh.ops.transform(eb, matrix=Matrix.Translation(hc + Vector((side * 0.031 * s, front - hc.y + 0.03 * s, 0.018 * s))), verts=eb.verts)
        e = mesh_obj(name + f"_eye{side}", eb, [M["eye_glow"]])
        transfer_weights(e, body, arm, force="head")
        pieces.append(e)
    hb_ = bmesh.new()
    bmesh.ops.create_uvsphere(hb_, u_segments=28, v_segments=18, radius=1.0)
    dead = [f for f in hb_.faces if f.calc_center_median().y < -0.42 and -0.78 < f.calc_center_median().z < 0.62]
    bmesh.ops.delete(hb_, geom=dead, context="FACES")
    hood = mesh_obj(name + "_hood", hb_, [robe_mat])
    hco = verts_np(hood)
    xn, yn, zn = hco[:, 0], hco[:, 1], hco[:, 2]
    drop = np.maximum(-zn - 0.35, 0)
    peak = np.maximum(zn - 0.55, 0) * np.maximum(yn, 0)
    out = np.empty_like(hco)
    out[:, 0] = hc.x + xn * 0.135 * s * (1 + drop * 1.1)
    out[:, 1] = hc.y + 0.015 * s + yn * 0.15 * s * (1 + drop * 0.5) + peak * 0.12 * s
    out[:, 2] = hc.z + 0.02 * s + zn * 0.16 * s - drop * 0.22 * s + peak * 0.05 * s
    set_verts(hood, out)
    sol = hood.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.012 * s
    apply_all(hood)
    smooth(hood)
    displace(hood, 0.006, 10, seed=33)
    box_uv(hood, 3)
    transfer_weights(hood, body, arm, force="head")
    pieces.append(hood)
    hidden = (upper | head_mask | R.both("thigh") | R.both("shin") | R.both("foot") | R.both("toe")) & ~R.both("forearm", t0=0.55)
    if not legs:
        hidden |= R.both("thigh") | R.both("shin") | R.both("foot") | R.both("toe")
    return pieces, hidden


def build_shade():
    new_scene()
    H = 1.75
    M = mats_common()
    M.update(skin=material("shade_skin", "#4b4d50", 0.55), eye_glow=material("eye_glow_cyan", "#bff4ff", 0.3, emit="#7fd6e8", strength=8.0))
    body, eyes, arm, J = body_rig("male", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "forearm_" + L, 1, 1.2, 1)
        pose_scale(arm, "fingers_" + L, 0.85, 1.7, 0.85)
        pose_world(arm, "upperarm_" + L, (1, 0, 0), deg(-30))
        pose_world(arm, "forearm_" + L, (1, 0, 0), deg(-25))
    pose_world(arm, "chest", (1, 0, 0), deg(10))
    bake_rest(arm, [body] + eyes)
    gaunt(body, arm, 0.75, 0.6)
    robe = material("shade_cloth", "#0b0d10", 0.95)
    pieces, hidden = hooded("shade", body, arm, J, H, M, robe, skull_scale=1.0, tatter=0.45, floor=True, legs=False)
    cull(body, hidden)
    for e in eyes:
        bpy.data.objects.remove(e)
    ship("shade", arm, [body] + pieces, H, None)


def build_warden():
    new_scene()
    H = 2.6
    M = mats_common()
    M.update(skin=material("warden_skin", "#6f6a60", 0.55), eye_glow=material("eye_glow_cyan", "#bff4ff", 0.3, emit="#7fd6e8", strength=10.0))
    body, eyes, arm, J = body_rig("male", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "fingers_" + L, 0.85, 1.5, 0.85)
        pose_world(arm, "upperarm_" + L, (1, 0, 0), deg(-12))
    pose_world(arm, "chest", (1, 0, 0), deg(6))
    bake_rest(arm, [body] + eyes)
    gaunt(body, arm, 0.85, 0.62)
    robe = material("warden_robe", "#15171a", 0.9)
    pieces, hidden = hooded("warden", body, arm, J, H, M, robe, skull_scale=1.0, tatter=0.12, floor=True)
    trim = material("warden_trim", "#3d3a33", 0.7, 0.3)
    yc, rx, ry, _ = torso_ellipse(verts_np(body), J["chest"].z + 0.05 * H / 1.8, band=0.02)
    ch = ring("warden_chain", Vector((0, yc - 0.02, J["chest"].z + 0.05)), rx + 0.06, ry + 0.07, 0.01, trim, height=0.02)
    transfer_weights(ch, body, arm, force="chest")
    pieces.append(ch)
    cull(body, hidden)
    for e in eyes:
        bpy.data.objects.remove(e)
    ship("warden", arm, [body] + pieces, H, None)


def build_foreman():
    new_scene()
    H = 2.15
    M = mats_common()
    M.update(skin=material("foreman_skin", "#6d6a58", 0.6), eye_glow=material("eye_glow_amber", "#ffcf7a", 0.3, emit="#ffbe5c", strength=6.0))
    body, eyes, arm, J = body_rig("male", H, 1, M)
    pose_world(arm, "spine", (1, 0, 0), deg(12))
    pose_world(arm, "chest", (1, 0, 0), deg(16))
    pose_world(arm, "neck", (1, 0, 0), deg(10))
    pose_world(arm, "head", (1, 0, 0), deg(-26))
    for L in ("L", "R"):
        pose_scale(arm, "forearm_" + L, 1.0, 1.12, 1.0)
        pose_world(arm, "upperarm_" + L, (1, 0, 0), deg(-12))
        pose_world(arm, "thigh_" + L, (1, 0, 0), deg(-10))
        pose_world(arm, "shin_" + L, (1, 0, 0), deg(16))
    bake_rest(arm, [body] + eyes)
    drop_to_floor(arm, [body] + eyes)

    def bulk(nm, t, co):
        out = np.full(len(nm), 1.32)
        out = np.where(starts(nm, ("upper", "fore")), 1.5, out)
        out = np.where(starts(nm, ("thigh", "shin")), 1.3, out)
        out = np.where(np.isin(nm, ["head"]), 1.08, out)
        out = np.where(starts(nm, ("hand", "fing")), 1.35, out)
        return out
    reshape(body, arm, bulk)
    displace(body, 0.012, 7, octaves=4, seed=21)
    displace(body, 0.003, 35, octaves=2, seed=22)
    E = eye_center(eyes)
    extra = monster_face(body, eyes, E, M, arm=arm, jaw=0.3, sunk=0.008, sockets=0.012, glow=True, name="foreman")
    for o in extra:
        transfer_weights(o, body, arm, force="head")
    shirt_m = material("rag", "#3b342a", 0.95)
    pants_m = material("pants_brown", "#3a332c", 0.85)
    boots = material("leather_dark", "#2a1f18", 0.55)
    Jn = {b.name: b for b in arm.data.bones}
    J2 = dict(J)
    J2["neck"] = Jn["neck"].head_local
    pieces, hidden, belt_z, R = dress_common(body, arm, J2, H, M, shirt_m, pants_m, boots, sleeve_t=0.0, shirt_thick=0.012, pants_thick=0.014, seed=40)
    shirt = pieces[0]
    co = verts_np(shirt)
    holes = noise_field(co, 7, 2, 9) > 0.32
    set_verts(shirt, co - normals_np(shirt) * (holes * 0.03)[:, None])
    metal = material("helmet_metal", "#4b4a45", 0.45, 0.7)
    lamp = material("lamp_glow", "#ffe2a8", 0.2, emit="#ffc977", strength=14.0)
    hb = Jn["head"]
    hcen = hb.head_local.lerp(hb.tail_local, 0.62)
    hl = (hb.tail_local - hb.head_local).length
    bmh = bmesh.new()
    bmesh.ops.create_uvsphere(bmh, u_segments=32, v_segments=16, radius=1.0)
    bmesh.ops.delete(bmh, geom=[v for v in bmh.verts if v.co.z < -0.1], context="VERTS")
    bmesh.ops.transform(bmh, matrix=Matrix.Translation(hcen) @ Matrix.Diagonal((0.50 * hl, 0.58 * hl, 0.48 * hl, 1)), verts=bmh.verts)
    helmet = mesh_obj("foreman_helmet", bmh, [metal])
    sol = helmet.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.01
    apply_all(helmet)
    brim = ring("foreman_brim", hcen - Vector((0, 0, 0.04 * hl)), 0.52 * hl, 0.60 * hl, 0.03, metal, height=0.012)
    lb = bmesh.new()
    bmesh.ops.create_cone(lb, cap_ends=True, segments=16, radius1=0.032, radius2=0.032, depth=0.05)
    bmesh.ops.transform(lb, matrix=Matrix.Translation(hcen + Vector((0, -0.58 * hl, 0.12 * hl))) @ Matrix.Rotation(radians(90), 4, "X"), verts=lb.verts)
    lampo = mesh_obj("foreman_lamp", lb, [lamp])
    for o in (helmet, brim, lampo):
        box_uv(o, 4)
        transfer_weights(o, body, arm, force="head")
    cull(body, hidden)
    ship("foreman", arm, [body] + eyes + extra + pieces + [helmet, brim, lampo], H, E)


def build_weeper():
    new_scene()
    H = 2.2
    M = mats_common()
    M.update(skin=material("weeper_skin", "#c9c4b8", 0.45), hair=material("hair_black", "#0b0a0a", 0.6), void=material("void", "#000000", 1.0))
    body, eyes, arm, J = body_rig("female", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "upperarm_" + L, 1, 1.35, 1)
        pose_scale(arm, "forearm_" + L, 1, 1.45, 1)
        pose_scale(arm, "fingers_" + L, 0.85, 2.0, 0.85)
        pose_world(arm, "upperarm_" + L, (1, 0, 0), deg(-10))
    pose_scale(arm, "neck", 0.9, 1.55, 0.9)
    pose_world(arm, "chest", (1, 0, 0), deg(10))
    pose_world(arm, "neck", (1, 0, 0), deg(14))
    pose_world(arm, "head", (0, 1, 0), deg(18))
    pose_world(arm, "head", (1, 0, 0), deg(-12))
    bake_rest(arm, [body] + eyes)
    drop_to_floor(arm, [body] + eyes)
    gaunt(body, arm, 0.78, 0.66)
    displace(body, 0.005, 10, octaves=4, seed=25)
    hb = arm.data.bones["head"]
    E = eye_center(eyes)
    extra = monster_face(body, eyes, E, M, arm=arm, jaw=0.7, sunk=0.014, sockets=0.016, glow=False, void=True, teeth=False, name="weeper")
    R = Regions(body, arm)
    dress_m = material("dress", "#4f4b44", 0.95)
    z = R.co[:, 2]
    top = R.on("spine", "chest", "hips") | R.on("clavicle_L", "clavicle_R") | R.both("upperarm", t1=0.25)
    pieces = [region_copy(body, "weeper_bodice", top, 0.014, dress_m, noise_amp=0.006, noise_freq=8, seed=26, smooth_iters=30)]
    yc, rx, ry, _ = torso_ellipse(R.co, J["spine"].z * 1.0)
    sk = skirt("weeper_dress", Vector((0, yc, J["spine"].z)), rx + 0.02, ry + 0.02, 0.0, rx + 0.22, ry + 0.2, dress_m, tatter=0.35, seed=12, rings=16)
    displace(sk, 0.02, 6, seed=26)
    transfer_weights(sk, body, arm, blend=("hips", lambda c: np.full(len(c), 0.55)))
    pieces.append(sk)
    hair = long_hair("weeper", hb.head_local.lerp(hb.tail_local, 0.45), (hb.tail_local - hb.head_local).length / 0.23 * 0.98, M, count=180, length=0.8)
    transfer_weights(hair, body, arm, blend=("head", lambda c: smoothstep(E.z - 0.3, E.z + 0.05, c[:, 2])))
    pieces.append(hair)
    tear = material("tear", "#0c0606", 0.3)
    tb = bmesh.new()
    for s in (1, -1):
        prev = None
        for j in range(9):
            t = j / 8
            p = E + Vector((s * (0.031 - 0.004 * t), -0.094 + 0.012 * t, -0.01 - 0.10 * t))
            a = tb.verts.new(p - Vector((0.003, 0, 0)))
            b = tb.verts.new(p + Vector((0.003, 0, 0)))
            if prev:
                tb.faces.new((prev[0], prev[1], b, a))
            prev = (a, b)
    tears = mesh_obj("weeper_tears", tb, [tear])
    transfer_weights(tears, body, arm, force="head")
    pieces.append(tears)
    hidden = (R.on("spine", "chest", "hips") | R.both("thigh") | R.both("shin") | R.both("foot") | R.both("toe")) & (z < J["neck"].z - 0.04)
    cull(body, hidden)
    ship("weeper", arm, [body] + eyes + extra + pieces, float(verts_np(body)[:, 2].max()), E)
# ----------------------------------------------------------------- small creatures (procedural)
def finish(name, objs, arm, bones, head_objs=(), height=1.0):
    for o in objs:
        box_uv(o, 2.0)
        skin_to(o, arm, bones)
    for o in head_objs:
        box_uv(o, 6.0)
        skin_to(o, arm, bones, force="head")
    ship(name, arm, list(objs) + list(head_objs), height, None)


def long_hair(prefix, center, scale, M, count=140, length=0.95, seed=3):
    rnd = random.Random(seed)
    w, d, h = 0.075, 0.098, 0.12
    bm = bmesh.new()
    for i in range(count):
        a = rnd.uniform(0, 2 * math.pi)
        el = rnd.uniform(0.15, 1.0)
        x, y = cos(a) * (1 - el * 0.6), sin(a) * (1 - el * 0.6)
        root = Vector((x * w * 1.05, y * d * 1.05, h * (0.25 + el * 0.75)))
        L = length * rnd.uniform(0.7, 1.1)
        out = Vector((x, y, 0)).normalized() if (x or y) else Vector((0, 1, 0))
        prev = None
        side = Vector((-out.y, out.x, 0)) * 0.011
        segs = 10
        for j in range(segs + 1):
            t = j / segs
            p = root + Vector((0, 0, -L * t)) + out * (0.012 + 0.05 * t * t) + Vector((mn.noise(Vector((i, t * 3, 0))) * 0.03 * t, mn.noise(Vector((t * 3, i, 0))) * 0.03 * t, 0))
            wv = 1.0 - 0.7 * t
            va = bm.verts.new(p - side * wv)
            vb = bm.verts.new(p + side * wv)
            if prev:
                bm.faces.new((prev[0], prev[1], vb, va))
            prev = (va, vb)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ Matrix.Scale(scale, 4), verts=bm.verts)
    ob = mesh_obj(prefix + "_longhair", bm, [M["hair"]])
    box_uv(ob, 6)
    return ob


def build_drip():
    """Small black, wet, tar-dripping crawler born from the Weeper's tears."""
    new_scene()
    H = 1.15
    M = mats_common()
    M.update(skin=material("drip_skin", "#0e0e11", 0.12), void=material("void", "#000000", 1.0))
    body, eyes, arm, J = body_rig("male", H, 0, M)
    for L in ("L", "R"):
        pose_scale(arm, "upperarm_" + L, 1, 1.25, 1)
        pose_scale(arm, "forearm_" + L, 1, 1.3, 1)
        pose_scale(arm, "fingers_" + L, 0.9, 1.8, 0.9)
    pose_scale(arm, "head", 1.12, 1.12, 1.12)
    bake_rest(arm, [body] + eyes)
    drop_to_floor(arm, [body] + eyes)
    gaunt(body, arm, 0.70, 0.58)
    displace(body, 0.004, 12, octaves=4, seed=40)
    E = eye_center(eyes)
    extra = monster_face(body, eyes, E, M, arm=arm, jaw=0.5, sunk=0.01, sockets=0.012, glow=False, void=True, teeth=True, name="drip")
    for o in extra:
        transfer_weights(o, body, arm, force="head")
    tar = material("drip_tar", "#060607", 0.05)
    drips = surface_strands(body, arm, "drip_drips", lambda c: np.clip(noise_field(c, 7, 2, 3) * 2.5, 0, 1), 1400, 0.045, 0.005, tar,
                            flow_down, lift=0.0, seed=41, droop=1.2, segs=4, card=False)
    co = verts_np(body)
    ship("drip", arm, [body] + eyes + extra + [drips], float(co[:, 2].max()), E)


# ----------------------------------------------------------------- weapons & props
def lathe(name, profile, mat, seg=24, axis_z=True):
    """profile: list of (radius, z). Revolves around Z."""
    bm = bmesh.new()
    rows = []
    for r, z in profile:
        row = [bm.verts.new((cos(2 * math.pi * i / seg) * r, sin(2 * math.pi * i / seg) * r, z)) for i in range(seg)]
        rows.append(row)
    for a in range(len(rows) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((rows[a][i], rows[a][j], rows[a + 1][j], rows[a + 1][i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_obj(name, bm, [mat])


def build_mace():
    new_scene()
    wood = material("wood", "#4b3624", 0.75)
    grip = material("grip_leather", "#2a1d14", 0.6)
    iron = material("mace_metal", "#5a5853", 0.4, 0.85)
    shaft = lathe("mace_shaft", [(0.018, -0.18), (0.017, 0.0), (0.016, 0.55), (0.02, 0.58)], wood)
    g = lathe("mace_grip", [(0.021, -0.16), (0.021, 0.12)], grip)
    pommel = lathe("mace_pommel", [(0.0, -0.215), (0.028, -0.20), (0.03, -0.18), (0.0, -0.17)], iron)
    core = lathe("mace_core", [(0.0, 0.55), (0.045, 0.58), (0.055, 0.66), (0.045, 0.74), (0.012, 0.80), (0.0, 0.84)], iron)
    fb = bmesh.new()
    for i in range(7):
        a = 2 * math.pi * i / 7
        r = bmesh.ops.create_cube(fb, size=1.0)
        m = Matrix.Rotation(a, 4, "Z") @ Matrix.Translation(Vector((0.07, 0, 0.665))) @ Matrix.Diagonal((0.07, 0.012, 0.15, 1))
        bmesh.ops.transform(fb, matrix=m, verts=r["verts"])
    flanges = mesh_obj("mace_flanges", fb, [iron])
    bev = flanges.modifiers.new("Bev", "BEVEL")
    bev.width = 0.004
    bev.segments = 2
    apply_all(flanges)
    objs = [shaft, g, pommel, core, flanges]
    for o in objs:
        box_uv(o, 6)
    export("mace", objs)


def build_sword():
    new_scene()
    blade = material("sword_blade", "#cfeef5", 0.15, 0.6, emit="#7fd6e8", strength=4.0)
    steel = material("sword_metal", "#5d6164", 0.35, 0.9)
    grip = material("grip_leather", "#2a1d14", 0.6)
    bm = bmesh.new()
    # diamond-section blade with a fuller, tapering to a point
    prof = []
    L = 0.92
    for i in range(13):
        t = i / 12
        w = 0.026 * (1 - t ** 3) + 0.002
        th = 0.0045 * (1 - t ** 2) + 0.0008
        prof.append((w, th, 0.10 + t * L))
    rows = []
    for w, th, z in prof:
        rows.append([bm.verts.new((w, 0, z)), bm.verts.new((w * 0.35, th, z)), bm.verts.new((0, th * 0.55, z)),
                     bm.verts.new((-w * 0.35, th, z)), bm.verts.new((-w, 0, z)), bm.verts.new((-w * 0.35, -th, z)),
                     bm.verts.new((0, -th * 0.55, z)), bm.verts.new((w * 0.35, -th, z))])
    for a in range(len(rows) - 1):
        for i in range(8):
            j = (i + 1) % 8
            bm.faces.new((rows[a][i], rows[a][j], rows[a + 1][j], rows[a + 1][i]))
    tip = bm.verts.new((0, 0, 0.10 + L + 0.03))
    for i in range(8):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % 8], tip))
    bm.faces.new(rows[0][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bl = mesh_obj("sword_blade", bm, [blade])
    guard = box("sword_guard", Vector((0, 0, 0.09)), (0.20, 0.03, 0.022), steel)
    g = lathe("sword_grip", [(0.016, -0.11), (0.018, -0.02), (0.016, 0.08)], grip)
    pommel = lathe("sword_pommel", [(0.0, -0.15), (0.024, -0.14), (0.026, -0.125), (0.018, -0.11), (0.0, -0.105)], steel)
    objs = [bl, guard, g, pommel]
    for o in objs:
        box_uv(o, 6)
    export("sword", objs)


def build_sling():
    new_scene()
    wood = material("wood", "#4b3624", 0.75)
    band = material("leather", "#4a3626", 0.6)
    nodes = {"h": [Vector((0, 0, -0.08)), 0.012, 0.012], "y": [Vector((0, 0, 0.05)), 0.013, 0.013],
             "a": [Vector((0.035, 0, 0.12)), 0.009, 0.009], "b": [Vector((-0.035, 0, 0.12)), 0.009, 0.009]}
    fork = skin_obj("sling_fork", nodes, [("h", "y"), ("y", "a"), ("y", "b")], "h", wood, subdiv=1)
    bm = bmesh.new()
    pts = [Vector((0.035, 0, 0.12)), Vector((0.02, 0.05, 0.11)), Vector((0, 0.07, 0.105)), Vector((-0.02, 0.05, 0.11)), Vector((-0.035, 0, 0.12))]
    prev = None
    for pnt in pts:
        a = bm.verts.new(pnt + Vector((0, 0, 0.005)))
        b = bm.verts.new(pnt - Vector((0, 0, 0.005)))
        if prev:
            bm.faces.new((prev[0], prev[1], b, a))
        prev = (a, b)
    bando = mesh_obj("sling_band", bm, [band])
    for o in (fork, bando):
        box_uv(o, 6)
    export("sling", [fork, bando])


def build_pickaxe():
    new_scene()
    wood = material("wood", "#4b3624", 0.75)
    iron = material("mace_metal", "#5a5853", 0.4, 0.85)
    shaft = lathe("pick_shaft", [(0.03, -0.5), (0.028, 0.0), (0.026, 0.9)], wood)
    nodes = {"c": [Vector((0, 0, 0.92)), 0.05, 0.04], "a": [Vector((0.25, 0, 0.88)), 0.03, 0.02], "at": [Vector((0.5, 0, 0.78)), 0.006, 0.006],
             "b": [Vector((-0.22, 0, 0.9)), 0.035, 0.025], "bt": [Vector((-0.38, 0, 0.86)), 0.02, 0.006]}
    head = skin_obj("pick_head", nodes, [("c", "a"), ("a", "at"), ("c", "b"), ("b", "bt")], "c", iron, subdiv=2)
    for o in (shaft, head):
        box_uv(o, 4)
    export("pickaxe", [shaft, head])


def build_bones():
    """Bone Hollow props: a real skull plus long bones and a rib cage, each its own mesh."""
    new_scene()
    bone = material("bone", "#b9ae96", 0.55)
    objs = load_objects(["Skull - Realistic"])
    sk = objs["Skull - Realistic"]
    for m in sk.modifiers:
        if m.type == "MULTIRES":
            m.levels = 1
    apply_all(sk)
    c = verts_np(sk)
    ctr = (c.max(axis=0) + c.min(axis=0)) / 2
    s = 0.21 / (c[:, 2].max() - c[:, 2].min())
    sk.matrix_world = Matrix.Identity(4)
    sk.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(ctr)))
    sk.data.transform(Matrix.Translation((0, 0, -verts_np(sk)[:, 2].min())))
    sk.name = "skull"
    sk.data.materials.clear()
    sk.data.materials.append(bone)
    smooth(sk)
    femur = lathe("femur", [(0.0, 0.0), (0.03, 0.01), (0.034, 0.03), (0.02, 0.06), (0.014, 0.12), (0.013, 0.3), (0.016, 0.38),
                            (0.03, 0.41), (0.032, 0.43), (0.0, 0.45)], bone, seg=12)
    displace(femur, 0.002, 30, seed=2)
    rb = bmesh.new()
    for i in range(8):
        z = 0.05 + i * 0.045
        w = 0.15 - abs(i - 3.5) * 0.012
        for sgn in (1, -1):
            pts = [Vector((sgn * w * sin(t * math.pi * 0.95), -0.11 * cos(t * math.pi * 0.95) + 0.02, z - 0.03 * t)) for t in np.linspace(0, 1, 10)]
            prev = None
            for p in pts:
                ring_ = bmesh.ops.create_circle(rb, cap_ends=False, radius=0.006, segments=6)["verts"]
                for v in ring_:
                    v.co = Vector((v.co.x, 0, v.co.y)) + p if False else v.co + p
                prev = ring_
    spine = bmesh.ops.create_cone(rb, cap_ends=True, segments=8, radius1=0.016, radius2=0.012, depth=0.42)
    bmesh.ops.translate(rb, verts=spine["verts"], vec=(0, 0.09, 0.21))
    ribs_ = mesh_obj("ribcage", rb, [bone])
    for o in (femur, ribs_):
        box_uv(o, 4)
        smooth(o)
    femur.location = (0.3, 0, 0)
    ribs_.location = (0.7, 0, 0)
    export("bones", [sk, femur, ribs_])


BUILDERS = {
    "stefan": build_stefan, "luka": build_luka, "ghoul": build_ghoul, "crawler": build_crawler,
    "shade": build_shade, "warden": build_warden, "foreman": build_foreman, "weeper": build_weeper, "drip": build_drip,
    "mace": build_mace, "sword": build_sword, "sling": build_sling, "pickaxe": build_pickaxe, "bones": build_bones,
}

for name, fn in BUILDERS.items():
    if ONLY and name not in ONLY:
        continue
    print("== building", name)
    fn()
print("ALL DONE")
