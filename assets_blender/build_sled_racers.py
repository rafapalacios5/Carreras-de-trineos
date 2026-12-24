"""
Generador procedural en Blender para "Carreras de Trineos" (estilo Mario Kart).

Crea:
1. Un trineo de carreras base estilizado (chasis aerodinámico, esquís dobles curvos,
   alerón trasero, propulsores turbo gemelos, asiento, volante, faros, barra antivuelco).
2. 6 competidores usando exactamente el mismo chasis de trineo diseñado, variando
   los colores de carrocería/acentos y el piloto (casco/gorra/corona, gafas, bufanda, traje).
3. Exporta los 6 modelos centrados en el origen en formato .glb listos para Flutter 3D
   y guarda la escena completa en assets_blender/carreras_de_trineos.blend.
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
BLEND_OUT = os.path.join(SCRIPT_DIR, "carreras_de_trineos.blend")
GLB_DIR = os.path.join(PROJECT_ROOT, "mobile", "assets", "models")
RENDER_OUT = os.path.join(SCRIPT_DIR, "preview_lineup.png")

os.makedirs(GLB_DIR, exist_ok=True)


RACERS = [
    {
        "id": "mateo_red",
        "filename": "sled_01_mateo_red.glb",
        "collection": "Racer_01_Mateo_Red",
        "name": "Mateo Blitz",
        "body_color": (0.86, 0.08, 0.08, 1.0),
        "accent_color": (0.98, 0.82, 0.12, 1.0),
        "stripe_color": (0.96, 0.96, 0.98, 1.0),
        "suit_color": (0.10, 0.25, 0.78, 1.0),
        "hat_color": (0.88, 0.07, 0.07, 1.0),
        "scarf_color": (0.98, 0.98, 1.0, 1.0),
        "skin_color": (0.95, 0.74, 0.58, 1.0),
        "glow_color": (0.15, 0.75, 1.0, 1.0),
        "headgear": "cap_mustache",
        "slot_x": -7.5,
    },
    {
        "id": "lucas_green",
        "filename": "sled_02_lucas_green.glb",
        "collection": "Racer_02_Lucas_Green",
        "name": "Lucas Drift",
        "body_color": (0.06, 0.62, 0.22, 1.0),
        "accent_color": (0.92, 0.95, 0.98, 1.0),
        "stripe_color": (0.12, 0.85, 0.35, 1.0),
        "suit_color": (0.08, 0.16, 0.45, 1.0),
        "hat_color": (0.06, 0.65, 0.22, 1.0),
        "scarf_color": (0.95, 0.84, 0.15, 1.0),
        "skin_color": (0.94, 0.75, 0.60, 1.0),
        "glow_color": (0.20, 1.0, 0.45, 1.0),
        "headgear": "tall_cap_goggles",
        "slot_x": -4.5,
    },
    {
        "id": "sofia_pink",
        "filename": "sled_03_sofia_pink.glb",
        "collection": "Racer_03_Sofia_Pink",
        "name": "Sofia Frost",
        "body_color": (0.95, 0.32, 0.62, 1.0),
        "accent_color": (0.98, 0.82, 0.18, 1.0),
        "stripe_color": (1.0, 0.92, 0.96, 1.0),
        "suit_color": (0.96, 0.42, 0.68, 1.0),
        "hat_color": (0.98, 0.78, 0.12, 1.0),
        "scarf_color": (1.0, 1.0, 1.0, 1.0),
        "skin_color": (0.97, 0.80, 0.68, 1.0),
        "glow_color": (1.0, 0.45, 0.85, 1.0),
        "headgear": "crown_hair",
        "slot_x": -1.5,
    },
    {
        "id": "tobi_blue",
        "filename": "sled_04_tobi_blue.glb",
        "collection": "Racer_04_Tobi_Blue",
        "name": "Tobi Turbo",
        "body_color": (0.08, 0.38, 0.92, 1.0),
        "accent_color": (0.15, 0.88, 0.96, 1.0),
        "stripe_color": (0.96, 0.98, 1.0, 1.0),
        "suit_color": (0.96, 0.96, 0.98, 1.0),
        "hat_color": (0.98, 0.98, 1.0, 1.0),
        "scarf_color": (0.12, 0.78, 0.95, 1.0),
        "skin_color": (0.92, 0.72, 0.56, 1.0),
        "glow_color": (0.10, 0.85, 1.0, 1.0),
        "headgear": "mushroom_helm",
        "slot_x": 1.5,
    },
    {
        "id": "bruno_yellow",
        "filename": "sled_05_bruno_yellow.glb",
        "collection": "Racer_05_Bruno_Yellow",
        "name": "Bruno Nitro",
        "body_color": (0.96, 0.74, 0.05, 1.0),
        "accent_color": (0.42, 0.12, 0.68, 1.0),
        "stripe_color": (0.12, 0.12, 0.14, 1.0),
        "suit_color": (0.42, 0.12, 0.68, 1.0),
        "hat_color": (0.96, 0.74, 0.05, 1.0),
        "scarf_color": (0.50, 0.12, 0.78, 1.0),
        "skin_color": (0.88, 0.66, 0.48, 1.0),
        "glow_color": (1.0, 0.55, 0.05, 1.0),
        "headgear": "viking_visor",
        "slot_x": 4.5,
    },
    {
        "id": "valeria_purple",
        "filename": "sled_06_valeria_purple.glb",
        "collection": "Racer_06_Valeria_Purple",
        "name": "Valeria Shadow",
        "body_color": (0.38, 0.10, 0.74, 1.0),
        "accent_color": (0.55, 0.96, 0.12, 1.0),
        "stripe_color": (0.14, 0.14, 0.18, 1.0),
        "suit_color": (0.14, 0.12, 0.22, 1.0),
        "hat_color": (0.28, 0.08, 0.56, 1.0),
        "scarf_color": (0.55, 0.96, 0.12, 1.0),
        "skin_color": (0.80, 0.58, 0.44, 1.0),
        "glow_color": (0.65, 1.0, 0.15, 1.0),
        "headgear": "aero_helmet",
        "slot_x": 7.5,
    },
]


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, color, metallic=0.1, roughness=0.35, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emission_strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = emission
    return mat


def link_to_collection(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)


def set_smooth(obj):
    if obj.type == "MESH" and obj.data.polygons:
        for p in obj.data.polygons:
            p.use_smooth = True


def add_bevel(obj, width=0.025, segments=2):
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(32)


def add_mesh_box(name, coll, size, location, rotation=(0, 0, 0), mat=None, bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2)
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    link_to_collection(obj, coll)
    return obj


def add_cylinder(name, coll, radius, depth, location, rotation=(0, 0, 0), vertices=24, mat=None):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth, location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    link_to_collection(obj, coll)
    return obj


def add_sphere(name, coll, radius, location, scale=(1, 1, 1), mat=None, segments=20, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments, ring_count=rings, radius=radius, location=location
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    link_to_collection(obj, coll)
    return obj


def add_cone(name, coll, r1, r2, depth, location, rotation=(0, 0, 0), vertices=20, mat=None):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices, radius1=r1, radius2=r2, depth=depth, location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    set_smooth(obj)
    link_to_collection(obj, coll)
    return obj


def build_curved_ski(name, coll, x_offset, mat_runner, mat_trim):
    """Construye un esquí de trineo con punta frontal curvada hacia arriba."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    link_to_collection(obj, coll)

    bm = bmesh.new()
    # Perfil longitudinal del esquí en (Y = adelante/atrás, Z = altura)
    profile = [
        (-1.15, 0.08),
        (-0.85, 0.04),
        (0.55, 0.04),
        (0.95, 0.09),
        (1.25, 0.24),
        (1.42, 0.44),
    ]
    half_w = 0.09
    thickness = 0.045

    rings = []
    for y, z in profile:
        v0 = bm.verts.new((x_offset - half_w, y, z))
        v1 = bm.verts.new((x_offset + half_w, y, z))
        v2 = bm.verts.new((x_offset + half_w * 0.85, y, z + thickness))
        v3 = bm.verts.new((x_offset - half_w * 0.85, y, z + thickness))
        rings.append((v0, v1, v2, v3))

    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))

    # Tapas trasera y delantera
    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj.data.materials.append(mat_runner)
    add_bevel(obj, width=0.01, segments=2)
    set_smooth(obj)

    # Soportes (struts) que conectan el esquí con el chasis del trineo
    struts = []
    for y_pos in (-0.62, 0.42):
        strut = add_cylinder(
            f"{name}_Strut_{y_pos:.2f}",
            coll,
            radius=0.038,
            depth=0.28,
            location=(x_offset * 0.92, y_pos, 0.20),
            rotation=(0.0, math.radians(-12 if x_offset > 0 else 12), 0.0),
            mat=mat_trim,
        )
        struts.append(strut)

    return [obj] + struts


def build_sled_and_racer(cfg):
    """Construye el trineo base diseñado + piloto personalizado en una colección."""
    coll = bpy.data.collections.new(cfg["collection"])
    bpy.context.scene.collection.children.link(coll)

    rid = cfg["id"]
    m_body = make_material(f"{rid}_Body", cfg["body_color"], metallic=0.25, roughness=0.22)
    m_accent = make_material(f"{rid}_Accent", cfg["accent_color"], metallic=0.35, roughness=0.28)
    m_stripe = make_material(f"{rid}_Stripe", cfg["stripe_color"], metallic=0.1, roughness=0.3)
    m_chrome = make_material(f"{rid}_Chrome", (0.82, 0.85, 0.90, 1.0), metallic=0.88, roughness=0.18)
    m_dark = make_material(f"{rid}_Dark", (0.10, 0.11, 0.14, 1.0), metallic=0.2, roughness=0.55)
    m_seat = make_material(f"{rid}_Seat", (0.16, 0.14, 0.16, 1.0), metallic=0.0, roughness=0.72)
    m_headlight = make_material(
        f"{rid}_Headlight", (1.0, 0.96, 0.80, 1.0), metallic=0.0, roughness=0.15,
        emission=(1.0, 0.94, 0.72, 1.0), emission_strength=3.0
    )
    m_glow = make_material(
        f"{rid}_ThrusterGlow", cfg["glow_color"], metallic=0.0, roughness=0.1,
        emission=cfg["glow_color"], emission_strength=4.5
    )

    # Materiales del piloto
    m_suit = make_material(f"{rid}_Suit", cfg["suit_color"], metallic=0.05, roughness=0.5)
    m_hat = make_material(f"{rid}_Hat", cfg["hat_color"], metallic=0.15, roughness=0.35)
    m_scarf = make_material(f"{rid}_Scarf", cfg["scarf_color"], metallic=0.0, roughness=0.65)
    m_skin = make_material(f"{rid}_Skin", cfg["skin_color"], metallic=0.0, roughness=0.52)
    m_visor = make_material(f"{rid}_Visor", (0.08, 0.10, 0.16, 1.0), metallic=0.85, roughness=0.12)
    m_glove = make_material(f"{rid}_Glove", (0.95, 0.95, 0.97, 1.0), metallic=0.0, roughness=0.45)

    # Root empty para mover o exportar fácilmente
    root = bpy.data.objects.new(f"SledRoot_{rid}", None)
    root.empty_display_type = "ARROWS"
    root.empty_display_size = 0.5
    link_to_collection(root, coll)

    parts = []

    # --- 1. ESQUÍS GEMELOS (runners de nieve) ---
    parts.extend(build_curved_ski(f"{rid}_Ski_L", coll, -0.56, m_chrome, m_dark))
    parts.extend(build_curved_ski(f"{rid}_Ski_R", coll, 0.56, m_chrome, m_dark))

    # --- 2. CHASIS PRINCIPAL DEL TRINEO ---
    parts.append(add_mesh_box(f"{rid}_Chassis_Base", coll, (0.96, 1.75, 0.28), (0, -0.05, 0.38), mat=m_body, bevel=0.06))
    # Nariz aerodinámica frontal
    parts.append(add_mesh_box(
        f"{rid}_Nose_Cowling", coll, (0.76, 0.72, 0.24), (0, 0.92, 0.41),
        rotation=(math.radians(11), 0, 0), mat=m_body, bevel=0.07
    ))
    # Franja central deportiva
    parts.append(add_mesh_box(f"{rid}_Racing_Stripe", coll, (0.22, 1.45, 0.04), (0, 0.45, 0.54), rotation=(math.radians(5), 0, 0), mat=m_stripe, bevel=0.01))
    # Parachoques frontal curvo
    parts.append(add_cylinder(
        f"{rid}_Front_Bumper", coll, radius=0.055, depth=0.92,
        location=(0, 1.24, 0.33), rotation=(0, math.radians(90), 0), mat=m_accent
    ))
    # Laterales (sidepods) estilo kart
    for side, sx in (("L", -0.53), ("R", 0.53)):
        parts.append(add_mesh_box(f"{rid}_Sidepod_{side}", coll, (0.18, 1.10, 0.22), (sx, -0.08, 0.40), mat=m_accent, bevel=0.04))

    # --- 3. CABINA, ASIENTO Y VOLANTE ---
    parts.append(add_mesh_box(f"{rid}_Seat_Base", coll, (0.52, 0.48, 0.12), (0, -0.25, 0.52), mat=m_seat, bevel=0.03))
    parts.append(add_mesh_box(
        f"{rid}_Seat_Back", coll, (0.50, 0.14, 0.52), (0, -0.50, 0.78),
        rotation=(math.radians(-16), 0, 0), mat=m_seat, bevel=0.04
    ))
    # Columna de dirección y volante
    parts.append(add_cylinder(
        f"{rid}_Steering_Col", coll, radius=0.032, depth=0.45,
        location=(0, 0.40, 0.66), rotation=(math.radians(52), 0, 0), mat=m_dark
    ))
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.14, minor_radius=0.025,
        location=(0, 0.24, 0.80), rotation=(math.radians(52), 0, 0)
    )
    wheel = bpy.context.active_object
    wheel.name = f"{rid}_Steering_Wheel"
    wheel.data.materials.append(m_dark)
    set_smooth(wheel)
    link_to_collection(wheel, coll)
    parts.append(wheel)

    # --- 4. PROPULSORES TURBO TRASEROS Y ALERÓN ---
    for side, sx in (("L", -0.26), ("R", 0.26)):
        parts.append(add_cone(
            f"{rid}_Thruster_{side}", coll, r1=0.14, r2=0.10, depth=0.42,
            location=(sx, -0.96, 0.52), rotation=(math.radians(82), 0, 0), mat=m_chrome
        ))
        parts.append(add_cylinder(
            f"{rid}_ThrusterGlow_{side}", coll, radius=0.095, depth=0.06,
            location=(sx, -1.16, 0.49), rotation=(math.radians(82), 0, 0), mat=m_glow
        ))
        # Soportes del alerón
        parts.append(add_mesh_box(
            f"{rid}_SpoilerPylon_{side}", coll, (0.05, 0.16, 0.34), (sx * 1.4, -0.82, 0.68),
            rotation=(math.radians(-18), 0, 0), mat=m_dark, bevel=0.01
        ))
    # Alerón trasero
    parts.append(add_mesh_box(
        f"{rid}_Rear_Spoiler", coll, (1.06, 0.24, 0.06), (0, -0.90, 0.86),
        rotation=(math.radians(14), 0, 0), mat=m_accent, bevel=0.02
    ))

    # --- 5. FAROS DELANTEROS ---
    for side, sx in (("L", -0.28), ("R", 0.28)):
        parts.append(add_sphere(f"{rid}_Headlight_{side}", coll, 0.08, (sx, 1.21, 0.44), scale=(1.0, 0.55, 1.0), mat=m_headlight))

    # --- 6. PILOTO ESTILIZADO (sentado y agarrando el volante) ---
    # Torso
    parts.append(add_sphere(f"{rid}_Pilot_Torso", coll, 0.23, (0, -0.22, 0.78), scale=(1.0, 0.88, 1.15), mat=m_suit))
    # Bufanda ondeando hacia atrás
    parts.append(add_cylinder(f"{rid}_Pilot_ScarfNeck", coll, radius=0.16, depth=0.09, location=(0, -0.20, 0.98), mat=m_scarf))
    parts.append(add_mesh_box(
        f"{rid}_Pilot_ScarfTail", coll, (0.14, 0.42, 0.045), (0.07, -0.44, 0.99),
        rotation=(math.radians(12), math.radians(-8), math.radians(-15)), mat=m_scarf, bevel=0.015
    ))
    # Cabeza (proporción estilizada estilo kart arcade)
    parts.append(add_sphere(f"{rid}_Pilot_Head", coll, 0.22, (0, -0.18, 1.19), scale=(1.0, 1.02, 1.02), mat=m_skin))
    # Ojos
    for side, sx in (("L", -0.075), ("R", 0.075)):
        parts.append(add_sphere(f"{rid}_Pilot_Eye_{side}", coll, 0.032, (sx, 0.01, 1.22), scale=(0.85, 0.5, 1.25), mat=m_dark))
    # Nariz caricaturesca
    parts.append(add_sphere(f"{rid}_Pilot_Nose", coll, 0.048, (0, 0.04, 1.16), scale=(1.1, 1.0, 0.9), mat=m_skin))

    # Brazos y manos en el volante
    for side, sx in (("L", -0.20), ("R", 0.20)):
        parts.append(add_cylinder(
            f"{rid}_Pilot_Arm_{side}", coll, radius=0.055, depth=0.38,
            location=(sx * 0.85, 0.01, 0.84),
            rotation=(math.radians(82), 0, math.radians(-18 if sx > 0 else 18)),
            mat=m_suit,
        ))
        parts.append(add_sphere(f"{rid}_Pilot_Glove_{side}", coll, 0.068, (sx * 0.62, 0.21, 0.82), mat=m_glove))

    # --- 7. ACCESORIO ÚNICO DE CADA PILOTO ---
    hg = cfg["headgear"]
    if hg == "cap_mustache":
        # Gorra clásica roja con visera y bigote
        parts.append(add_sphere(f"{rid}_Cap_Dome", coll, 0.24, (0, -0.19, 1.28), scale=(1.04, 1.12, 0.72), mat=m_hat))
        parts.append(add_cylinder(
            f"{rid}_Cap_Brim", coll, radius=0.20, depth=0.035,
            location=(0, -0.01, 1.29), rotation=(math.radians(12), 0, 0), mat=m_hat
        ))
        parts.append(add_sphere(f"{rid}_Cap_Badge", coll, 0.055, (0, 0.04, 1.35), scale=(1.0, 0.3, 1.0), mat=m_stripe))
        parts.append(add_mesh_box(f"{rid}_Mustache", coll, (0.19, 0.05, 0.045), (0, 0.03, 1.11), mat=m_dark, bevel=0.018))

    elif hg == "tall_cap_goggles":
        # Gorra alta verde + gafas de ventisca
        parts.append(add_sphere(f"{rid}_TallCap_Dome", coll, 0.24, (0, -0.20, 1.32), scale=(1.0, 1.08, 0.92), mat=m_hat))
        parts.append(add_cylinder(
            f"{rid}_TallCap_Brim", coll, radius=0.19, depth=0.035,
            location=(0, -0.01, 1.30), rotation=(math.radians(10), 0, 0), mat=m_hat
        ))
        for side, sx in (("L", -0.08), ("R", 0.08)):
            parts.append(add_cylinder(
                f"{rid}_Goggle_{side}", coll, radius=0.055, depth=0.05,
                location=(sx, 0.03, 1.34), rotation=(math.radians(78), 0, 0), mat=m_visor
            ))

    elif hg == "crown_hair":
        # Melena rubia + corona dorada
        m_hair = make_material(f"{rid}_Hair", (0.98, 0.80, 0.24, 1.0), metallic=0.05, roughness=0.4)
        parts.append(add_sphere(f"{rid}_Hair_Back", coll, 0.25, (0, -0.27, 1.15), scale=(1.05, 0.95, 1.15), mat=m_hair))
        parts.append(add_cylinder(f"{rid}_Crown_Base", coll, radius=0.11, depth=0.10, location=(0, -0.18, 1.43), mat=m_hat))
        for k in range(4):
            ang = k * (math.pi / 2.0)
            parts.append(add_cone(
                f"{rid}_Crown_Tip_{k}", coll, r1=0.035, r2=0.005, depth=0.09,
                location=(math.cos(ang) * 0.08, -0.18 + math.sin(ang) * 0.08, 1.50), mat=m_hat
            ))

    elif hg == "mushroom_helm":
        # Casco abombado estilo champiñón con manchas azules
        parts.append(add_sphere(f"{rid}_Mush_Cap", coll, 0.30, (0, -0.19, 1.33), scale=(1.12, 1.12, 0.82), mat=m_hat))
        for name_s, pos in (
            ("F", (0.0, 0.12, 1.38)),
            ("L", (-0.28, -0.19, 1.36)),
            ("R", (0.28, -0.19, 1.36)),
            ("B", (0.0, -0.49, 1.36)),
        ):
            parts.append(add_sphere(f"{rid}_Mush_Spot_{name_s}", coll, 0.095, pos, mat=m_body))

    elif hg == "viking_visor":
        # Casco amarillo robusto con visera oscura y cuernos laterales
        parts.append(add_sphere(f"{rid}_Viking_Helm", coll, 0.25, (0, -0.19, 1.25), scale=(1.06, 1.06, 0.88), mat=m_hat))
        parts.append(add_mesh_box(f"{rid}_Viking_Visor", coll, (0.30, 0.10, 0.09), (0, 0.02, 1.22), mat=m_visor, bevel=0.02))
        for side, sx in (("L", -0.26), ("R", 0.26)):
            parts.append(add_cone(
                f"{rid}_Horn_{side}", coll, r1=0.055, r2=0.01, depth=0.22,
                location=(sx, -0.18, 1.36), rotation=(0, math.radians(-55 if sx < 0 else 55), 0), mat=m_stripe
            ))

    elif hg == "aero_helmet":
        # Casco integral aerodinámico con visor oscuro y cresta neón
        parts.append(add_sphere(f"{rid}_Aero_Helm", coll, 0.255, (0, -0.19, 1.21), scale=(1.02, 1.12, 1.04), mat=m_hat))
        parts.append(add_sphere(f"{rid}_Aero_Visor", coll, 0.22, (0, -0.07, 1.22), scale=(0.98, 0.85, 0.52), mat=m_visor))
        parts.append(add_mesh_box(
            f"{rid}_Aero_Crest", coll, (0.045, 0.44, 0.14), (0, -0.24, 1.46),
            rotation=(math.radians(-18), 0, 0), mat=m_accent, bevel=0.015
        ))

    # Emparentar todas las piezas al root
    for p in parts:
        p.parent = root

    return root, coll


def export_single_racer_glb(root, coll, filepath):
    """Exporta solo una colección de competidor centrada en (0,0,0) como GLB."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in coll.objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )


def setup_showcase_stage():
    """Agrega piso de nieve estilizado, iluminación de 3 puntos y cámara."""
    stage = bpy.data.collections.new("Stage_Showcase")
    bpy.context.scene.collection.children.link(stage)

    m_snow = make_material("Snow_Ground", (0.88, 0.93, 0.99, 1.0), metallic=0.0, roughness=0.62)
    bpy.ops.mesh.primitive_plane_add(size=45.0, location=(0, 0, 0.0))
    ground = bpy.context.active_object
    ground.name = "Snow_Floor"
    ground.data.materials.append(m_snow)
    link_to_collection(ground, stage)

    # Luz principal (Sol)
    bpy.ops.object.light_add(type="SUN", location=(6.0, 10.0, 14.0))
    sun = bpy.context.active_object
    sun.name = "Key_Sun"
    sun.data.energy = 3.5
    sun.rotation_euler = Euler((math.radians(48), math.radians(-15), math.radians(150)), "XYZ")
    link_to_collection(sun, stage)

    # Luz de relleno fría
    bpy.ops.object.light_add(type="AREA", location=(-10.0, 8.0, 6.0))
    fill = bpy.context.active_object
    fill.name = "Fill_Ice_Area"
    fill.data.energy = 260.0
    fill.data.size = 6.0
    fill.data.color = (0.72, 0.88, 1.0)
    fill.rotation_euler = Euler((math.radians(65), 0, math.radians(-135)), "XYZ")
    link_to_collection(fill, stage)

    # Luz de contra (Rim)
    bpy.ops.object.light_add(type="AREA", location=(0.0, -9.0, 5.5))
    rim = bpy.context.active_object
    rim.name = "Rim_Backlight"
    rim.data.energy = 320.0
    rim.data.size = 12.0
    rim.data.color = (1.0, 0.95, 0.85)
    rim.rotation_euler = Euler((math.radians(-65), 0, 0), "XYZ")
    link_to_collection(rim, stage)

    # Cámara encuadrando los 6 trineos completos
    bpy.ops.object.camera_add(location=(0.0, 21.5, 6.0))
    cam = bpy.context.active_object
    cam.name = "Showcase_Camera"
    direction = Vector((0.0, 0.0, 0.75)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 35.0
    link_to_collection(cam, stage)
    bpy.context.scene.camera = cam

    # Fondo cielo alpino suave
    world = bpy.data.worlds.new("Alpine_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.58, 0.78, 0.96, 1.0)
        bg.inputs["Strength"].default_value = 0.85


def main():
    clear_scene()
    created = []

    # 1. Construir cada competidor en el origen y exportar su GLB centrado
    for cfg in RACERS:
        root, coll = build_sled_and_racer(cfg)
        glb_path = os.path.join(GLB_DIR, cfg["filename"])
        export_single_racer_glb(root, coll, glb_path)
        print(f"EXPORTED_GLB: {glb_path}")
        created.append((root, cfg))

    # 2. Acomodar los 6 trineos en formación de parrilla para la escena .blend
    for root, cfg in created:
        root.location = (cfg["slot_x"], 0.0, 0.0)
        root.rotation_euler = (0.0, 0.0, math.radians(-18))

    # 3. Iluminación, piso y cámara
    setup_showcase_stage()

    # 4. Guardar archivo .blend
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"SAVED_BLEND: {BLEND_OUT}")


if __name__ == "__main__":
    main()
