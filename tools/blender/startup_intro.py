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
CORRIDOR = 0.55  # demi-largeur libre, au bord intérieur des lames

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


def gallery(glass, wide=(K_DEPTH - REST - 0.5, K_DEPTH + 3.0), edges=True,
            wide_clear=1.5):
    """Les rangées de lames ; leurs arêtes s'allument une à une vers le
    fond (de fines baguettes émissives sur les bords verticaux). `wide` :
    les profondeurs où le couloir s'élargit autour du K, de `wide_clear`."""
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
            clear = CORRIDOR
            if wide[0] < y < wide[1]:
                clear = wide_clear
            # Mesuré au bord intérieur de la lame : la caméra louvoie.
            if abs(cx) - width / 2 < clear:
                continue
            height = rnd.uniform(5.0, 7.0)
            bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, y, 0))
            pane = bpy.context.object
            pane.scale = (width, 0.012, height)
            lean = rnd.uniform(-0.25, 0.25) if rnd.random() < 0.15 \
                else rnd.uniform(-0.04, 0.04)
            pane.rotation_euler = (0, lean, rnd.uniform(-0.35, 0.35))
            pane.data.materials.append(glass)
            # Une lame sur deux environ reçoit un éclat sur une arête, à son
            # tour, d'avant en arrière ; il s'éteint ensuite tout à fait :
            # rester allumées, elles faisaient un rideau de traits.
            if rnd.random() > 0.45 or not edges:
                continue
            start = 0.5 + row * 0.2 + rnd.uniform(0, 0.4)
            edge_mat, emit = emission_material(f"arête {row}-{cx:.2f}", 0.0)
            # Plus discrètes près du couloir, en premier plan flou.
            near = min(1.0, (abs(cx) - CORRIDOR) / 1.5)
            peak = 3.5 * (0.3 + 0.7 * near)
            # Au clap, une onde part du K et rallume les arêtes, des plus
            # proches aux plus lointaines.
            wave = CLAP + 0.07 * math.hypot(cx, y - K_DEPTH)
            key(emit.inputs["Strength"],
                [(start, 0.0), (start + 0.2, peak), (start + 0.9, 0.0),
                 (wave, 0.0), (wave + 0.06, peak * 0.7), (wave + 0.8, 0.0)])
            bpy.ops.mesh.primitive_cube_add(size=1)
            edge = bpy.context.object
            edge.parent = pane
            edge.location = (rnd.choice((-0.5, 0.5)), 0, 0)
            edge.scale = (0.006 / width, 1.2, 1.0)
            edge.data.materials.append(edge_mat)


def place(obj, keys):
    """Images clés (secondes, décalage de position, rotation) d'une pièce,
    autour de sa place finale."""
    home = obj.location.copy()
    for seconds, offset, rotation in keys:
        obj.location = home + Vector(offset)
        obj.rotation_euler = rotation
        obj.keyframe_insert("location", frame=frame(seconds))
        obj.keyframe_insert("rotation_euler", frame=frame(seconds))


def signature():
    """Le K se construit, pièce par pièce, lentement, comme une enseigne de
    studio : la barre monte de l'ombre, les deux branches pivotent depuis
    la profondeur et se posent ; puis la branche du haut s'ouvre, prend son
    élan et claque."""
    k_mat = bpy.data.materials.new("K")
    k_mat.use_nodes = True
    p = k_mat.node_tree.nodes["Principled BSDF"]
    # Du verre sombre, qui s'allume de l'intérieur.
    p.inputs["Base Color"].default_value = (0.12, 0.12, 0.12, 1)
    p.inputs["Roughness"].default_value = 0.12
    p.inputs["Transmission Weight"].default_value = 0.5
    p.inputs["Coat Weight"].default_value = 1.0
    p.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    key(p.inputs["Emission Strength"],
        [(0, 0.0), (2.6, 0.0), (3.6, 0.5), (4.1, 1.2), (CLAP - 0.01, 1.4),
         (CLAP + 0.04, 4.0), (CLAP + 0.7, 2.4)])
    stem = k_piece("barre", STEM, k_mat)
    bottom = k_piece("branche basse", sample(BOTTOM_LEAF), k_mat, pivot=HINGE)
    top = k_piece("branche haute", sample(TOP_LEAF), k_mat, pivot=HINGE)
    zero = (0, 0, 0)
    # La barre monte de sous le cadre, basculée, et se redresse.
    place(stem, [(2.3, (0, 0.3, -0.75), (math.radians(55), 0, 0)),
                 (3.4, zero, zero)])
    # Les branches arrivent de la profondeur en pivotant sur la tranche.
    place(bottom, [(2.7, (0.45, 1.4, -0.15), (0, 0, math.radians(80))),
                   (3.75, zero, zero)])
    # Celle du haut se pose, s'ouvre (le K prend son élan), et claque :
    # elle accélère jusqu'au choc, puis rebondit à peine.
    opened = 0.42
    place(top, [(3.0, (0.45, 1.4, 0.15), (0, 0, math.radians(-80))),
                (4.0, zero, zero),
                (4.12, zero, zero),
                (4.40, zero, (0, -opened, 0)),
                (4.47, zero, (0, -opened * 1.04, 0)),
                (4.56, zero, (0, -opened * 0.3, 0)),
                (CLAP, zero, zero),
                (CLAP + 0.05, zero, (0, -0.025, 0)),
                (CLAP + 0.12, zero, zero)])
    # La chute du clap en accélération franche, sans ralenti à l'impact.
    action = top.animation_data.action
    for fc in getattr(action, "fcurves", []) or []:
        for kp in fc.keyframe_points:
            if frame(4.47) <= kp.co[0] <= frame(CLAP):
                kp.interpolation = "LINEAR"


def lights():
    """Derrière le K, une lumière puissante (ses rayons dans la brume) ; une
    lumière douce qui avance avec la caméra sur les lames."""
    bpy.ops.object.light_add(type="AREA", location=(0, K_DEPTH + 0.7, 0))
    back = bpy.context.object
    # Tournée vers la caméra : un contre-jour, pas un projecteur vers le fond.
    back.rotation_euler = (math.radians(-90), 0, 0)
    back.data.size = 0.5
    back.data.energy = 0
    back.visible_camera = False
    # Ni son reflet dans les lames (un éclat à côté du K).
    back.visible_glossy = False
    for seconds, energy in [(0, 0), (LIT_FROM, 0), (LIT_FROM + LIT_TIME, 90),
                            (CLAP - 0.01, 90), (CLAP + 0.05, 130),
                            (CLAP + 0.8, 100)]:
        back.data.energy = energy
        back.data.keyframe_insert("energy", frame=frame(seconds))
    # La brillance du K : une lumière à sa place, dont le reflet court
    # dans toutes les lames ; au clap, elle les embrase.
    bpy.ops.object.light_add(type="POINT", location=(0, K_DEPTH - 0.25, 0))
    glow = bpy.context.object
    glow.data.shadow_soft_size = 0.12
    glow.visible_camera = False
    # Elle se reflète dans le verre sans emplir la brume (une boule grise).
    glow.visible_volume_scatter = False
    for seconds, energy in [(0, 0), (2.6, 0), (3.6, 25), (4.1, 60),
                            (CLAP - 0.01, 70), (CLAP + 0.04, 260),
                            (CLAP + 0.9, 110)]:
        glow.data.energy = energy
        glow.data.keyframe_insert("energy", frame=frame(seconds))
    bpy.ops.object.light_add(type="POINT", location=(0, 0, 0.6))
    roam = bpy.context.object
    roam.data.energy = 90
    roam.data.shadow_soft_size = 1.5
    # Elle éclaire le verre sans s'y refléter : son reflet, une grosse
    # sphère, faisait des disques gris dans chaque lame.
    roam.visible_glossy = False
    roam.visible_transmission = False
    # Deux lumières rasantes, hautes sur les côtés : le verre a quelque
    # chose à refléter.
    for x in (-4.5, 4.5):
        bpy.ops.object.light_add(type="AREA", location=(x, K_DEPTH * 0.5, 3.5))
        rim = bpy.context.object
        rim.data.shape = "RECTANGLE"
        rim.data.size, rim.data.size_y = 0.4, 14.0
        rim.data.energy = 260
        rim.rotation_euler = (0, math.radians(-150 if x < 0 else 150), 0)
    return roam


def world(scene):
    w = bpy.data.worlds.new("noir")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0, 0, 0, 1)
    vol = w.node_tree.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Density"].default_value = 0.006
    w.node_tree.links.new(vol.outputs[0],
                          w.node_tree.nodes["World Output"].inputs["Volume"])
    scene.world = w


def camera(scene, roam):
    """Un travelling qui louvoie entre les lames, roule un peu, monte du
    bas comme une grue, et vise toujours vers le K ; il finit en lente
    poussée."""
    bpy.ops.object.camera_add(location=(0, 0, 0))
    cam = bpy.context.object
    cam.data.lens = 32
    cam.data.dof.use_dof = True
    cam.data.dof.aperture_fstop = 4.5
    scene.camera = cam
    end = K_DEPTH - REST
    for i in range(0, FRAMES + 1, 2):
        s = i / FPS
        t = min(1, s / DOLLY_END)
        e = 4 * t ** 3 if t < .5 else 1 - (-2 * t + 2) ** 3 / 2
        free = (1 - e) ** 1.3
        # Après l'arrivée, elle avance encore, à peine.
        y = end * e + 0.35 * max(0.0, s - DOLLY_END) / (SECONDS - DOLLY_END)
        x = 0.32 * math.sin(s * 1.25 + 0.4) * free
        z = -0.45 * free
        roll = 0.08 * math.sin(s * 0.8 + 1.0) * free
        aim = Vector((x * 0.3, K_DEPTH, 0.04)) - Vector((x, y, z))
        pitch = math.atan2(aim.z, math.hypot(aim.x, aim.y))
        yaw = -math.atan2(aim.x, aim.y)
        cam.location = (x, y, z)
        cam.rotation_euler = (math.radians(90) + pitch, roll, yaw)
        cam.keyframe_insert("location", frame=i + 1)
        cam.keyframe_insert("rotation_euler", frame=i + 1)
        cam.data.dof.focus_distance = max(0.5, aim.length)
        cam.data.dof.keyframe_insert("focus_distance", frame=i + 1)
        roam.location = (x, y + 2.2, 0.6)
        roam.keyframe_insert("location", frame=i + 1)
    # Le flou de mouvement : le clap et le louvoiement se lisent.
    scene.render.use_motion_blur = True
    scene.render.motion_blur_shutter = 0.5
    return cam


def compositor(scene, flare=True, rays=False, rays_size=0.55):
    """Le reflet d'objectif, posé sur toute l'image (lames comprises) : un
    halo, un trait anamorphique horizontal et des reflets fantômes, qui
    éclatent au clap."""
    tree = bpy.data.node_groups.new("objectif", "CompositorNodeTree")
    tree.interface.new_socket("Image", in_out="OUTPUT",
                              socket_type="NodeSocketColor")
    nodes, links = tree.nodes, tree.links
    source = nodes.new("CompositorNodeRLayers")
    out = nodes.new("NodeGroupOutput")

    def glare(kind, threshold, strength_keys, **extra):
        node = nodes.new("CompositorNodeGlare")
        node.inputs["Type"].default_value = kind
        node.inputs["Threshold"].default_value = threshold
        for name, value in extra.items():
            node.inputs[name].default_value = value
        key(node.inputs["Strength"], strength_keys)
        return node

    bloom = glare("Bloom", 1.2, [(0, 0.3), (CLAP - 0.01, 0.3),
                                 (CLAP + 0.05, 0.4), (CLAP + 1.0, 0.3)],
                  Size=0.45)
    streak = glare("Streaks", 2.0, [(0, 0.0), (3.6, 0.1),
                                    (CLAP - 0.01, 0.12), (CLAP + 0.04, 0.5),
                                    (CLAP + 1.2, 0.15)],
                   Streaks=2, **{"Streaks Angle": 0.0, "Fade": 0.8})
    ghosts = glare("Ghosts", 3.0, [(0, 0.0), (CLAP - 0.01, 0.0),
                                   (CLAP + 0.04, 0.3), (CLAP + 1.0, 0.05)])
    links.new(source.outputs["Image"], bloom.inputs["Image"])
    if flare:
        links.new(bloom.outputs[0], streak.inputs["Image"])
        links.new(streak.outputs[0], ghosts.inputs["Image"])
        links.new(ghosts.outputs[0], out.inputs[0])
    elif rays:
        # Le halo, et les rayons qui partent des lettres dans la brume
        # (comme dans l'intro actuelle) : au clap, puis sur le mot.
        k = float(rays)  # True : 1
        beams = glare("Sun Beams", 1.4, [(0, 0.0), (CLAP - 0.01, 0.0),
                                         (CLAP + 0.05, 0.55 * k),
                                         (CLAP + 0.8, 0.2 * k),
                                         (5.7, 0.3 * k)],
                      Size=rays_size)
        links.new(bloom.outputs[0], beams.inputs["Image"])
        links.new(beams.outputs[0], out.inputs[0])
    else:
        # Le halo seul, sans trait ni reflets fantômes.
        links.new(bloom.outputs[0], out.inputs[0])
    scene.compositing_node_group = tree
    scene.render.use_compositing = True


def render_settings(scene, size, out):
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    # AgX : les hautes lumières s'adoucissent au lieu de saturer en blanc.
    scene.view_settings.view_transform = "AgX"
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
    # Le GPU (HIP sur Radeon) s'il est là, sinon le processeur.
    prefs = bpy.context.preferences.addons["cycles"].preferences
    scene.cycles.device = "CPU"
    for kind in ("HIP", "OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        gpus = [d for d in prefs.devices if d.type == kind]
        if gpus:
            for d in prefs.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    scene.cycles.max_bounces = 12
    scene.cycles.transmission_bounces = 12
    scene.cycles.volume_bounces = 1
    if "--fast" in sys.argv:
        # Rendu rapide : la scène gardée en mémoire d'une image à l'autre
        # (sinon reconstruite à chaque fois), l'échantillonnage arrêté plus
        # tôt là où l'image est déjà propre (le noir, majoritaire), moins de
        # rebonds que l'œil n'en distingue, une brume échantillonnée moins
        # finement, et le débruitage sur le GPU.
        scene.render.use_persistent_data = True
        c = scene.cycles
        c.use_adaptive_sampling = True
        c.adaptive_threshold = 0.03
        c.max_bounces = 8
        c.transmission_bounces = 8
        c.glossy_bounces = 4
        c.diffuse_bounces = 2
        c.volume_step_rate = 2.0
        c.denoising_use_gpu = True
    if "--sharp" in sys.argv:
        # Plus net : un filtre de pixel plus étroit (1,5 px par défaut
        # adoucit tout) et le débruitage le plus soigneux, qui garde les
        # arêtes fines au lieu de les lisser.
        c = scene.cycles
        c.filter_width = 0.75
        c.denoising_prefilter = "ACCURATE"
        if hasattr(c, "denoising_quality"):
            c.denoising_quality = "HIGH"


def main():
    out, frames, size = args()
    scene = reset()
    glass = glass_material()
    gallery(glass)
    signature()
    roam = lights()
    world(scene)
    camera(scene, roam)
    compositor(scene)
    render_settings(scene, size, out)
    render(scene, out, frames)


def render(scene, out, frames):
    """Cycles si --samples est donné, sinon EEVEE ; les images demandées
    ou toute l'animation."""
    if "--samples" in sys.argv:
        use_cycles(scene, int(sys.argv[sys.argv.index("--samples") + 1]))
    if frames:
        for f in frames:
            scene.frame_set(f)
            scene.render.filepath = f"{out}{f:04d}.png"
            bpy.ops.render.render(write_still=True)
    else:
        bpy.ops.render.render(animation=True)


if __name__ == "__main__":
    main()
