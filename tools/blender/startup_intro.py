"""L'intro de démarrage de Kinos, construite et rendue par Blender.

Une galerie de lames de verre que la caméra traverse en travelling ; leurs
arêtes s'allument une à une vers le fond, où le K, rétroéclairé, projette
ses rayons dans la brume, puis claque. Rendue en blanc neutre : Kinos la
teinte à l'affichage avec la dominante du film.

Usage (sans interface) :
  blender --background --factory-startup --python startup_intro.py -- \
      --out /chemin/sortie --frames 20,70,110,140 --size 640x360
  (sans --frames : toute l'animation)
"""

import math
import random
import sys

import bpy
from mathutils import Vector

FPS = 30
SECONDS = 6.2
FRAMES = round(FPS * SECONDS)


def frame(seconds):
    return 1 + round(seconds * FPS)


# La scène (secondes), alignée sur l'intro de Kinos.
DOLLY_END = 4.4
LIT_FROM, LIT_TIME = 2.7, 1.0
CLAP = 4.6
K_DEPTH = 12.0  # profondeur du K
REST = 3.4  # distance finale caméra-K
ROWS, ROW_FIRST, ROW_GAP = 11, 1.6, 1.45
CORRIDOR = 0.55

# La signature (repère du signe, 256 unités, y vers le bas).
STEM = [(20, 26), (80, 26), (80, 230), (20, 230)]
TOP_LEAF = [("M", (80, 123)), ("C", (118, 80), (124, 15), (198, 15)),
            ("L", (239, 15)), ("L", (168, 95)),
            ("C", (145, 123), (113, 123), (80, 123))]
BOTTOM_LEAF = [("M", (80, 133)), ("C", (118, 176), (124, 241), (198, 241)),
               ("L", (239, 241)), ("L", (168, 161)),
               ("C", (145, 133), (113, 133), (80, 133))]
HINGE = (80, 123)
K_HEIGHT = 0.5  # hauteur du K dans la scène
UNIT = K_HEIGHT / 204.0


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out, frames, size = "/tmp/kinos_intro/", None, (1280, 720)
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1].rstrip("/") + "/"
        elif a == "--frames":
            frames = [int(f) for f in argv[i + 1].split(",")]
        elif a == "--size":
            w, h = argv[i + 1].split("x")
            size = (int(w), int(h))
    return out, frames, size


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 1, FRAMES
    return scene


def sample(path, steps=18):
    """Polygone d'un tracé (M, L, C) en unités du signe."""
    points, cur = [], None
    for seg in path:
        kind = seg[0]
        if kind in ("M", "L"):
            cur = seg[1]
            points.append(cur)
        else:
            p0, (c1, c2, p3) = cur, seg[1:]
            for s in range(1, steps + 1):
                t = s / steps
                u = 1 - t
                points.append(tuple(
                    u * u * u * p0[k] + 3 * u * u * t * c1[k] +
                    3 * u * t * t * c2[k] + t * t * t * p3[k] for k in (0, 1)))
            cur = p3
    if points[0] == points[-1]:
        points.pop()
    return points


def to_scene(p):
    """Du signe (y vers le bas, centré sur 128) au plan du K (x, z)."""
    return ((p[0] - 128) * UNIT, (128 - p[1]) * UNIT)


def k_piece(name, polygon, material, pivot=None):
    """Une pièce du K, extrudée, face à la caméra (plan XZ)."""
    pivot = pivot or (128, 128)
    px, pz = to_scene(pivot)
    verts = [(x - px, 0.0, z - pz) for x, z in map(to_scene, polygon)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], [list(range(len(verts)))])
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = (px, K_DEPTH, pz)
    solid = obj.modifiers.new("épaisseur", "SOLIDIFY")
    solid.thickness = 0.03
    bevel = obj.modifiers.new("arrondi", "BEVEL")
    bevel.width = 0.003
    bevel.segments = 3
    obj.data.materials.append(material)
    return obj


def glass_material():
    m = bpy.data.materials.new("verre")
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (1, 1, 1, 1)
    p.inputs["Roughness"].default_value = 0.04
    p.inputs["IOR"].default_value = 1.47
    p.inputs["Transmission Weight"].default_value = 1.0
    p.inputs["Transmission Dispersion Scale"].default_value = 0.6
    p.inputs["Thin Film Thickness"].default_value = 420.0
    p.inputs["Thin Film IOR"].default_value = 1.5
    m.surface_render_method = "BLENDED" if hasattr(m, "surface_render_method") else None
    return m


def emission_material(name, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes = m.node_tree.nodes
    nodes.remove(nodes["Principled BSDF"])
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (1, 1, 1, 1)
    emit.inputs["Strength"].default_value = strength
    m.node_tree.links.new(emit.outputs[0], nodes["Material Output"].inputs[0])
    return m, emit


def key(socket, values):
    """Images clés (secondes, valeur) sur une entrée de nœud."""
    for seconds, value in values:
        socket.default_value = value
        socket.keyframe_insert("default_value", frame=frame(seconds))


def gallery(glass):
    """Les rangées de lames ; leurs arêtes s'allument une à une vers le
    fond (de fines baguettes émissives sur les bords verticaux)."""
    rnd = random.Random(7)
    for row in range(ROWS):
        y = ROW_FIRST + row * ROW_GAP
        x = -6.0
        while x < 6.0:
            width = rnd.uniform(0.45, 1.0)
            cx = x + width / 2
            x += width + rnd.uniform(0.05, 0.35)
            # Le couloir de la caméra ; devant le K, un dégagement plus
            # large ; derrière lui, la galerie continue.
            clear = CORRIDOR + 0.2
            if K_DEPTH - REST - 0.5 < y < K_DEPTH + 0.6:
                clear = 1.5
            if abs(cx) < clear:
                continue
            height = rnd.uniform(5.0, 7.0)
            bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, y, 0))
            pane = bpy.context.object
            pane.scale = (width, 0.012, height)
            lean = rnd.uniform(-0.45, 0.45) if rnd.random() < 0.3 \
                else rnd.uniform(-0.05, 0.05)
            pane.rotation_euler = (0, lean, rnd.uniform(-0.35, 0.35))
            pane.data.materials.append(glass)
            # Les arêtes : allumées à leur tour, d'avant en arrière.
            start = 0.7 + row * 0.42 + rnd.uniform(0, 0.5)
            edge_mat, emit = emission_material(f"arête {row}-{cx:.2f}", 0.0)
            key(emit.inputs["Strength"],
                [(start, 0.0), (start + 0.25, 9.0), (start + 1.2, 2.2)])
            for side in (-0.5, 0.5):
                bpy.ops.mesh.primitive_cube_add(size=1)
                edge = bpy.context.object
                edge.parent = pane
                edge.location = (side, 0, 0)
                edge.scale = (0.012 / width, 1.2, 1.0)
                edge.data.materials.append(edge_mat)


def signature():
    """Le K : trois pièces de verre émissif ; la branche du haut claque."""
    k_mat = bpy.data.materials.new("K")
    k_mat.use_nodes = True
    p = k_mat.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.9, 0.9, 0.9, 1)
    p.inputs["Roughness"].default_value = 0.2
    p.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    clap_t = CLAP
    key(p.inputs["Emission Strength"],
        [(0, 0.0), (LIT_FROM, 0.0), (LIT_FROM + LIT_TIME, 2.0),
         (clap_t - 0.01, 2.0), (clap_t + 0.05, 7.0), (clap_t + 0.6, 4.0)])
    k_piece("barre", STEM, k_mat)
    top = k_piece("branche haute", sample(TOP_LEAF), k_mat, pivot=HINGE)
    k_piece("branche basse", sample(BOTTOM_LEAF), k_mat, pivot=HINGE)
    # Le clap : la branche s'ouvre, prend son élan, se referme.
    for seconds, angle in [(4.30, 0.0), (4.52, -0.32), (4.56, -0.39),
                           (CLAP, 0.0)]:
        top.rotation_euler = (0, -angle, 0)
        top.keyframe_insert("rotation_euler", frame=frame(seconds))


def lights():
    """Derrière le K, une lumière puissante (ses rayons dans la brume) ; une
    lumière douce qui avance avec la caméra sur les lames."""
    bpy.ops.object.light_add(type="AREA", location=(0, K_DEPTH + 0.7, 0))
    back = bpy.context.object
    back.rotation_euler = (math.radians(90), 0, 0)
    back.data.size = 0.5
    back.data.energy = 0
    for seconds, energy in [(0, 0), (LIT_FROM, 0), (LIT_FROM + LIT_TIME, 250),
                            (CLAP - 0.01, 250), (CLAP + 0.05, 900),
                            (CLAP + 0.8, 520)]:
        back.data.energy = energy
        back.data.keyframe_insert("energy", frame=frame(seconds))
    bpy.ops.object.light_add(type="POINT", location=(0, 0, 0.6))
    roam = bpy.context.object
    roam.data.energy = 90
    roam.data.shadow_soft_size = 1.5
    # Deux lumières rasantes, hautes sur les côtés : le verre a quelque
    # chose à refléter.
    for x in (-4.5, 4.5):
        bpy.ops.object.light_add(type="AREA", location=(x, K_DEPTH * 0.5, 3.5))
        rim = bpy.context.object
        rim.data.shape = "RECTANGLE"
        rim.data.size, rim.data.size_y = 0.4, 14.0
        rim.data.energy = 260
        rim.rotation_euler = (0, math.radians(-150 if x < 0 else 150), 0)
    # Au fond de la galerie, un mur très sombre et dégradé, que les lames
    # réfractent.
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, K_DEPTH + 4, 0))
    wall = bpy.context.object
    wall.scale = (30, 1, 14)
    wall.rotation_euler = (math.radians(90), 0, 0)
    mat, emit = emission_material("fond", 0.06)
    nodes = mat.node_tree.nodes
    grad = nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "SPHERICAL"
    coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Location"].default_value = (0.5, 0.5, 0)
    mapping.inputs["Scale"].default_value = (2, 2, 1)
    links = mat.node_tree.links
    links.new(coord.outputs["UV"], mapping.inputs["Vector"])
    links.new(mapping.outputs[0], grad.inputs["Vector"])
    links.new(grad.outputs["Fac"], emit.inputs["Strength"])
    wall.data.materials.append(mat)
    return roam


def world(scene):
    w = bpy.data.worlds.new("noir")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0, 0, 0, 1)
    vol = w.node_tree.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Density"].default_value = 0.012
    w.node_tree.links.new(vol.outputs[0],
                          w.node_tree.nodes["World Output"].inputs["Volume"])
    scene.world = w


def camera(scene, roam):
    bpy.ops.object.camera_add(location=(0, 0, 0))
    cam = bpy.context.object
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.lens = 32
    cam.data.dof.use_dof = True
    cam.data.dof.aperture_fstop = 2.2
    scene.camera = cam
    end = K_DEPTH - REST
    for i in range(0, frame(DOLLY_END) + 1, 2):
        t = min(1, (i / FPS) / DOLLY_END)
        e = 4 * t ** 3 if t < .5 else 1 - (-2 * t + 2) ** 3 / 2
        y = end * e
        side = 0.35 * math.sin((i / FPS) * 0.55) * (1 - e)
        cam.location = (side, y, 0)
        cam.keyframe_insert("location", frame=i + 1)
        cam.data.dof.focus_distance = max(0.5, K_DEPTH - y)
        cam.data.dof.keyframe_insert("focus_distance", frame=i + 1)
        roam.location = (side, y + 2.2, 0.6)
        roam.keyframe_insert("location", frame=i + 1)
    return cam


def render_settings(scene, size, out):
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    e = scene.eevee
    for attr, value in [("taa_render_samples", 48), ("volumetric_end", 30.0),
                        ("volumetric_tile_size", "4"),
                        ("use_raytracing", True)]:
        if hasattr(e, attr):
            setattr(e, attr, value)
    scene.render.filepath = out
    scene.render.image_settings.file_format = "PNG"


def use_cycles(scene, samples):
    import addon_utils
    addon_utils.enable("cycles", default_set=True)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.device = "CPU"
    scene.cycles.max_bounces = 12
    scene.cycles.transmission_bounces = 12
    scene.cycles.volume_bounces = 1


def main():
    out, frames, size = args()
    scene = reset()
    glass = glass_material()
    gallery(glass)
    signature()
    roam = lights()
    world(scene)
    camera(scene, roam)
    render_settings(scene, size, out)
    if "--samples" in sys.argv:
        use_cycles(scene, int(sys.argv[sys.argv.index("--samples") + 1]))
    if frames:
        for f in frames:
            scene.frame_set(f)
            scene.render.filepath = f"{out}{f:04d}.png"
            bpy.ops.render.render(write_still=True)
    else:
        bpy.ops.render.render(animation=True)


main()
