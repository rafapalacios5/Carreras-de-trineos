"""
Animación 3D en Blender para "Carreras de Trineos".

Carga los 6 competidores ya diseñados en `carreras_de_trineos.blend`,
construye una pista nevada 3D cerrada con curvas, bordillos, arco de meta y pinos,
anima a los 6 trineos corriendo durante 240 frames (30 fps, loop continuo)
con inclinación en curvas, rebote sobre nieve y cámara persecución animada.
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BASE_BLEND = os.path.join(SCRIPT_DIR, "carreras_de_trineos.blend")
ANIM_BLEND = os.path.join(SCRIPT_DIR, "carreras_de_trineos_animado.blend")
ANIM_PREVIEW = os.path.join(SCRIPT_DIR, "preview_race_animation.png")

FRAME_START = 1
FRAME_END = 240
FPS = 30

RACER_ROOTS = [
    ("SledRoot_mateo_red", -2.2, 0.00, 1.0),
    ("SledRoot_lucas_green", 2.2, 0.03, 1.0),
    ("SledRoot_sofia_pink", -1.1, 0.06, 1.0),
    ("SledRoot_tobi_blue", 1.1, 0.09, 1.0),
    ("SledRoot_bruno_yellow", -2.5, 0.12, 1.0),
    ("SledRoot_valeria_purple", 2.5, 0.15, 1.0),
]


def track_point(u: float) -> Vector:
    """Curva cerrada 3D de circuito estilo Mario Kart (u en [0, 1))."""
    a = u * math.pi * 2.0
    x = 34.0 * math.cos(a) + 7.5 * math.sin(2.0 * a)
    y = 24.0 * math.sin(a) + 5.0 * math.cos(3.0 * a)
    z = 1.6 * math.sin(2.0 * a) + 0.8 * math.cos(3.0 * a) + 1.8
    return Vector((x, y, z))


def track_frame(u: float):
    """Devuelve (posición, tangente unitaria, vector lateral derecho, curvatura)."""
    eps = 0.001
    p0 = track_point((u - eps) % 1.0)
    p1 = track_point(u % 1.0)
    p2 = track_point((u + eps) % 1.0)
    fwd = (p2 - p0).normalized()
    up = Vector((0.0, 0.0, 1.0))
    right = fwd.cross(up).normalized()
    # Curvatura aproximada con signo para inclinar (banking) el trineo en curvas
    t1 = (p1 - p0).normalized()
    t2 = (p2 - p1).normalized()
    cross_z = t1.cross(t2).z
    return p1, fwd, right, cross_z


def make_mat(name, color, roughness=0.45, metallic=0.05):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def build_track_geometry(coll):
    """Construye la cinta 3D de la pista nevada, bordillos, arco de meta y pinos."""
    m_road = make_mat("Track_IceRoad", (0.58, 0.78, 0.94, 1.0), roughness=0.25)
    m_curb_r = make_mat("Track_CurbRed", (0.86, 0.12, 0.14, 1.0), roughness=0.4)
    m_curb_w = make_mat("Track_CurbWhite", (0.96, 0.98, 1.0, 1.0), roughness=0.4)
    m_pine = make_mat("Track_Pine", (0.08, 0.36, 0.18, 1.0), roughness=0.7)
    m_trunk = make_mat("Track_Trunk", (0.28, 0.16, 0.08, 1.0), roughness=0.8)
    m_arch = make_mat("Track_ArchGold", (0.96, 0.72, 0.10, 1.0), roughness=0.3, metallic=0.4)

    segments = 160
    road_half = 4.6
    curb_half = 5.4

    mesh = bpy.data.meshes.new("Snow_RaceTrack_Mesh")
    obj = bpy.data.objects.new("Snow_RaceTrack", mesh)
    coll.objects.link(obj)
    obj.data.materials.append(m_road)
    obj.data.materials.append(m_curb_r)
    obj.data.materials.append(m_curb_w)

    bm = bmesh.new()
    rings = []
    for i in range(segments):
        u = i / segments
        p, _, right, _ = track_frame(u)
        z_off = Vector((0, 0, -0.05))
        v_cl = bm.verts.new(p - right * curb_half + z_off)
        v_rl = bm.verts.new(p - right * road_half + z_off)
        v_rr = bm.verts.new(p + right * road_half + z_off)
        v_cr = bm.verts.new(p + right * curb_half + z_off)
        rings.append((v_cl, v_rl, v_rr, v_cr))

    for i in range(segments):
        r0 = rings[i]
        r1 = rings[(i + 1) % segments]
        curb_mat_idx = 1 if (i % 2 == 0) else 2
        # Bordillo izquierdo
        f_l = bm.faces.new((r0[0], r0[1], r1[1], r1[0]))
        f_l.material_index = curb_mat_idx
        # Calzada central
        f_c = bm.faces.new((r0[1], r0[2], r1[2], r1[1]))
        f_c.material_index = 0
        # Bordillo derecho
        f_r = bm.faces.new((r0[2], r0[3], r1[3], r1[2]))
        f_r.material_index = curb_mat_idx

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    # Arco de meta en u = 0.0
    p0, fwd0, right0, _ = track_frame(0.0)
    yaw0 = math.atan2(fwd0.y, fwd0.x) - math.pi / 2.0
    for side in (-1.0, 1.0):
        pillar_pos = p0 + right0 * (side * 5.6) + Vector((0, 0, 2.8))
        bpy.ops.mesh.primitive_cylinder_add(radius=0.35, depth=5.6, location=pillar_pos)
        pil = bpy.context.active_object
        pil.name = f"Finish_Pillar_{'L' if side < 0 else 'R'}"
        pil.data.materials.append(m_curb_r)
        for c in list(pil.users_collection):
            c.objects.unlink(pil)
        coll.objects.link(pil)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=p0 + Vector((0, 0, 5.5)))
    banner = bpy.context.active_object
    banner.name = "Finish_Banner"
    banner.scale = (11.8, 0.65, 1.05)
    banner.rotation_euler = Euler((0, 0, yaw0), "XYZ")
    banner.data.materials.append(m_arch)
    for c in list(banner.users_collection):
        c.objects.unlink(banner)
    coll.objects.link(banner)

    # Pinos nevados decorativos a ambos lados de la pista
    for i in range(0, segments, 6):
        u = i / segments
        p, _, right, _ = track_frame(u)
        for side in (-1.0, 1.0):
            dist = 8.2 + ((i * 7) % 5) * 1.1
            base = p + right * (side * dist)
            base.z = max(0.0, base.z - 0.6)
            bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=1.2, location=base + Vector((0, 0, 0.6)))
            tr = bpy.context.active_object
            tr.name = f"Pine_Trunk_{i}_{int(side)}"
            tr.data.materials.append(m_trunk)
            for c in list(tr.users_collection):
                c.objects.unlink(tr)
            coll.objects.link(tr)

            bpy.ops.mesh.primitive_cone_add(radius1=1.45, radius2=0.08, depth=3.8, location=base + Vector((0, 0, 2.8)))
            co = bpy.context.active_object
            co.name = f"Pine_Top_{i}_{int(side)}"
            co.data.materials.append(m_pine)
            for c in list(co.users_collection):
                c.objects.unlink(co)
            coll.objects.link(co)


def animate_racers_and_camera():
    scene = bpy.context.scene
    scene.frame_start = FRAME_START
    scene.frame_end = FRAME_END
    scene.render.fps = FPS

    # Agrandar el piso de nieve para cubrir todo el circuito
    floor = bpy.data.objects.get("Snow_Floor")
    if floor:
        floor.scale = (3.5, 3.5, 1.0)
        floor.location = (0.0, 0.0, -0.2)

    # Animar los 6 trineos cada 4 frames para suavidad Bezier y loop perfecto
    step = 4
    frames = list(range(FRAME_START, FRAME_END + 1, step))
    if frames[-1] != FRAME_END:
        frames.append(FRAME_END)

    for idx, (root_name, base_lane, phase_offset, laps) in enumerate(RACER_ROOTS):
        root = bpy.data.objects.get(root_name)
        if not root:
            print(f"MISSING_ROOT: {root_name}")
            continue
        root.rotation_mode = "XYZ"

        for f in frames:
            t = (f - FRAME_START) / float(FRAME_END - FRAME_START)
            # Pequeña onda sinusoidal de adelantamiento para hacer la carrera dinámica
            overtake = 0.018 * math.sin(t * math.pi * 4.0 + idx * 1.1)
            u = (phase_offset + t * laps + overtake) % 1.0

            p, fwd, right, curv = track_frame(u)
            lane = base_lane + 0.7 * math.sin(t * math.pi * 6.0 + idx * 0.9)
            bounce = 0.045 * abs(math.sin(t * math.pi * 24.0 + idx))

            pos = p + right * lane + Vector((0.0, 0.0, bounce))
            # Nuestros trineos miran hacia +Y en espacio local
            yaw = math.atan2(fwd.y, fwd.x) - math.pi / 2.0
            pitch = math.asin(max(-0.5, min(0.5, fwd.z)))
            bank = max(-0.28, min(0.28, -curv * 6.5))

            root.location = pos
            root.rotation_euler = Euler((pitch, bank, yaw), "XYZ")
            root.keyframe_insert(data_path="location", frame=f)
            root.keyframe_insert(data_path="rotation_euler", frame=f)

    # Animar cámara persecución detrás del pelotón de 6 trineos
    cam = bpy.data.objects.get("Showcase_Camera")
    if cam:
        cam.data.lens = 30.0
        for f in frames:
            t = (f - FRAME_START) / float(FRAME_END - FRAME_START)
            u_target = (0.065 + t) % 1.0
            u_cam = (u_target - 0.055) % 1.0
            p_cam, _, right_cam, _ = track_frame(u_cam)
            p_tgt, _, _, _ = track_frame(u_target)

            cam_pos = p_cam + right_cam * (2.5 * math.sin(t * math.pi * 2.0)) + Vector((0.0, 0.0, 5.2))
            look_at = p_tgt + Vector((0.0, 0.0, 1.0))

            cam.location = cam_pos
            cam.rotation_euler = (look_at - cam_pos).to_track_quat("-Z", "Y").to_euler()
            cam.keyframe_insert(data_path="location", frame=f)
            cam.keyframe_insert(data_path="rotation_euler", frame=f)

    scene.frame_set(1)


def main():
    bpy.ops.wm.open_mainfile(filepath=BASE_BLEND)

    track_coll = bpy.data.collections.new("Race_Track_3D")
    bpy.context.scene.collection.children.link(track_coll)

    build_track_geometry(track_coll)
    animate_racers_and_camera()

    bpy.ops.wm.save_as_mainfile(filepath=ANIM_BLEND)
    print(f"SAVED_ANIMATED_BLEND: {ANIM_BLEND}")


if __name__ == "__main__":
    main()
