"""Deux concepts d'intro, maquettés à partir de la scène de startup_intro.py.

  B, « anamorphose » : des éclats du K et des segments de son contour,
  dispersés en profondeur dans la galerie, ne s'alignent en K que depuis
  un seul point de vue, celui où la caméra arrive.
  A, « projecteurs » : un grand K de verre, invisible dans le noir, que des
  faisceaux de projecteur révèlent en le balayant tour à tour ; au clap,
  tous se braquent sur lui.
  « fusion » : la salle et les projecteurs de A, le K en fragments de B,
  alignés par l'arc de la caméra.

Usage (sans interface) :
  blender --background --factory-startup --python intro_concepts.py -- \\
      --concept anamorphose|projecteurs|fusion|complet|contrejour|v5|v6 --out /chemin/ --size 640x360 \\
      --samples 48 [--frames 30,90]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector, geometry

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import startup_intro as S  # noqa: E402

import colorsys  # noqa: E402

# v5 : rendu en couleur autour d'une teinte de référence ; Kinos fait
# tourner les teintes pour amener la référence sur la dominante du film
# (les écarts d'irisation suivent, les blancs restent blancs).
REF_HUE = 0.55


def colour():
    return concept() in ("v5", "v6")


def tint(offset=0.0, saturation=0.6, value=1.0):
    """Une couleur autour de la teinte de référence (blanc hors v5)."""
    if not colour():
        return (value, value, value, 1)
    r, g, b = colorsys.hsv_to_rgb((REF_HUE + offset) % 1.0, saturation, value)
    return (r, g, b, 1)


ARRIVE = 4.0  # anamorphose : la caméra au point de vue exact
EYE = S.K_DEPTH - S.REST  # profondeur de ce point de vue
OPENED = 0.42


def concept():
    argv = sys.argv
    return argv[argv.index("--concept") + 1] if "--concept" in argv \
        else "anamorphose"


def fcurves_of(owner):
    """Les courbes d'animation d'un objet, d'un réglage de lumière ou d'un
    arbre de nœuds (actions en couches de Blender 4.4 et plus)."""
    data = getattr(owner, "animation_data", None)
    action = data.action if data else None
    if action is None:
        return []
    curves = list(getattr(action, "fcurves", []) or [])
    # Une même action peut animer plusieurs données (l'objet caméra et ses
    # réglages) dans des emplacements distincts : seul celui-ci compte.
    slot = getattr(data, "action_slot", None)
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            bags = [strip.channelbag(slot)] if slot else strip.channelbags
            for bag in bags:
                if bag:
                    curves += list(bag.fcurves)
    return curves


def ease_out(owner, since=0.0):
    """Départ vif, arrivée lente (Curves.easeOut de l'app) sur toutes les
    images clés de `owner` à partir de `since` (s)."""
    for curve in fcurves_of(owner):
        for kp in curve.keyframe_points:
            if kp.co[0] >= S.frame(since) - 0.5:
                # Sinus : la plus proche de Curves.easeOut (le cubique de
                # Blender freine trop tard).
                kp.interpolation = "SINE"
                kp.easing = "EASE_OUT"


def eased(t):
    t = max(0.0, min(1.0, t))
    return 4 * t ** 3 if t < .5 else 1 - (-2 * t + 2) ** 3 / 2


def aim_camera(cam, position, target, roll, at):
    """Pose et oriente la caméra vers `target` (image clé à `at` s)."""
    aim = Vector(target) - Vector(position)
    pitch = math.atan2(aim.z, math.hypot(aim.x, aim.y))
    yaw = -math.atan2(aim.x, aim.y)
    cam.location = position
    cam.rotation_euler = (math.radians(90) + pitch, roll, yaw)
    cam.keyframe_insert("location", frame=S.frame(at))
    cam.keyframe_insert("rotation_euler", frame=S.frame(at))
    cam.data.dof.focus_distance = max(0.5, aim.length)
    cam.data.dof.keyframe_insert("focus_distance", frame=S.frame(at))


def new_camera(scene, fstop):
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    cam.data.lens = 32
    cam.data.dof.use_dof = True
    cam.data.dof.aperture_fstop = fstop
    scene.camera = cam
    scene.render.use_motion_blur = True
    scene.render.motion_blur_shutter = 0.5
    return cam


def clap_keys(obj, axis_index=1):
    """Le clap sur une rotation autour de l'axe de visée : la branche
    s'ouvre vers le haut, prend son élan, accélère jusqu'au choc et
    rebondit à peine."""
    def pose(angle):
        rotation = [0.0, 0.0, 0.0]
        rotation[axis_index] = -angle
        return rotation
    for seconds, angle in [(0, 0), (4.12, 0), (4.40, OPENED),
                           (4.47, OPENED * 1.04), (4.56, OPENED * 0.3),
                           (S.CLAP, 0), (S.CLAP + 0.05, 0.025),
                           (S.CLAP + 0.12, 0)]:
        obj.rotation_euler = pose(angle)
        obj.keyframe_insert("rotation_euler", frame=S.frame(seconds))
    action = obj.animation_data.action
    for fc in getattr(action, "fcurves", []) or []:
        for kp in fc.keyframe_points:
            if S.frame(4.47) <= kp.co[0] <= S.frame(S.CLAP):
                kp.interpolation = "LINEAR"


# --- B : l'anamorphose ------------------------------------------------------

def k_fragments(rnd, shard_mat, line_mat, spread, depth=0.0):
    """Le K en éclats de verre et en tronçons de contour lumineux, chacun
    repoussé à sa profondeur (`spread`) : vus de l'œil, ils forment le K.
    `depth` : l'épaisseur des éclats (à la profondeur du K), 0 pour des
    éclats plats. Rend la liste (objet, profondeur, sorte)."""
    hinge = S.to_scene(S.HINGE)
    built = []
    pieces = [("barre", S.STEM, True, False),
              ("basse", S.sample(S.BOTTOM_LEAF, 5), False, False),
              ("haute", S.sample(S.TOP_LEAF, 5), False, True)]
    for name, polygon, stem, top in pieces:
        for i, tri in enumerate(shards(polygon, rnd, stem)):
            k = rnd.uniform(*spread)
            obj = fragment(f"éclat {name} {i}", [tri], k, shard_mat,
                           hinge if top else None)
            built.append((obj, k, "éclat"))
            if depth:
                # Épaisseur et biseau à l'échelle de la profondeur : l'éclat
                # garde, vu de l'œil, la même allure que les autres.
                solid = obj.modifiers.new("épaisseur", "SOLIDIFY")
                solid.thickness = depth * k
                bevel = obj.modifiers.new("arrondi", "BEVEL")
                bevel.width = depth * 0.15 * k
                bevel.segments = 2
            if top:
                clap_keys(obj)
        outline = [S.to_scene(pt) for pt in
                   (polygon if stem else S.sample(
                       S.TOP_LEAF if top else S.BOTTOM_LEAF, 12))]
        edges = list(zip(outline, outline[1:] + outline[:1]))
        # Le contour en tronçons de quelques segments, chacun à sa
        # profondeur.
        i = 0
        while i < len(edges):
            n = rnd.randint(2, 4)
            chunk = edges[i:i + n]
            i += n
            k = rnd.uniform(*spread)
            obj = fragment(f"contour {name} {i}",
                           [strip(a, b, 0.004) for a, b in chunk],
                           k, line_mat, hinge if top else None)
            built.append((obj, k, "contour"))
            if top:
                clap_keys(obj)
    return built


def projected(point, k):
    """Un point du plan du K, repoussé le long du rayon qui part de l'œil :
    à `k` fois la distance œil-K. Vu de l'œil, il reste au même endroit."""
    x, z = point
    return Vector((x * k, EYE + S.REST * k, z * k))


def fragment(name, polygons, k, material, hinge=None):
    """Un objet fait de polygones du plan du K, repoussés à la profondeur
    `k`. Sur la branche haute, son origine est la charnière (repoussée elle
    aussi) : y tourner autour de l'axe de visée garde l'alignement."""
    origin = projected(hinge, k) if hinge else Vector((0, 0, 0))
    verts, faces = [], []
    for polygon in polygons:
        start = len(verts)
        verts += [projected(p, k) - origin for p in polygon]
        faces.append(list(range(start, len(verts))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = origin
    obj.data.materials.append(material)
    return obj


def shards(polygon, rnd, stem=False):
    """Les éclats d'une pièce du K (triangles, en coordonnées de scène)."""
    pts = [S.to_scene(p) for p in polygon]
    if stem:
        # La barre en bandes, chacune coupée en deux triangles.
        (x0, z0), (x1, _), _, (_, z1) = pts
        bands, out = 6, []
        for i in range(bands):
            a = z0 + (z1 - z0) * i / bands
            b = z0 + (z1 - z0) * (i + 1) / bands
            out += [[(x0, a), (x1, a), (x1, b)], [(x0, a), (x1, b), (x0, b)]]
        return out
    tris = geometry.tessellate_polygon([[Vector((x, z, 0)) for x, z in pts]])
    return [[pts[i] for i in tri] for tri in tris]


def strip(p, q, width):
    """Un fin ruban de p à q, dans le plan du K."""
    dx, dz = q[0] - p[0], q[1] - p[1]
    length = math.hypot(dx, dz) or 1.0
    nx, nz = -dz / length * width / 2, dx / length * width / 2
    return [(p[0] + nx, p[1] + nz), (q[0] + nx, q[1] + nz),
            (q[0] - nx, q[1] - nz), (p[0] - nx, p[1] - nz)]


def anamorphose(scene):
    S.gallery(S.glass_material(), wide=(EYE - 1.2, S.K_DEPTH + 6.0))
    rnd = random.Random(11)

    # Les éclats : du verre sombre, qui s'allume au clap.
    glass = bpy.data.materials.new("éclat")
    glass.use_nodes = True
    p = glass.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.15, 0.15, 0.15, 1)
    p.inputs["Roughness"].default_value = 0.1
    p.inputs["Transmission Weight"].default_value = 0.6
    p.inputs["Thin Film Thickness"].default_value = 380.0
    p.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    S.key(p.inputs["Emission Strength"],
          [(0, 0.0), (3.2, 0.0), (ARRIVE, 0.35), (S.CLAP - 0.01, 0.5),
           (S.CLAP + 0.04, 4.0), (S.CLAP + 0.8, 2.2)])
    # Le contour : des segments lumineux, qui s'allument en approchant.
    line, emit = S.emission_material("contour", 0.0)
    S.key(emit.inputs["Strength"],
          [(0, 0.0), (0.8, 0.0), (2.2, 1.2), (ARRIVE, 3.0),
           (S.CLAP - 0.01, 3.0), (S.CLAP + 0.04, 9.0), (S.CLAP + 0.8, 4.0)])

    k_fragments(rnd, glass, line, spread=(0.35, 3.4))

    roam = S.lights()
    roam.hide_render = True
    S.world(scene)

    # La caméra : elle avance dans la galerie, décalée, en roulant un peu ;
    # les fragments se rapprochent les uns des autres et s'alignent en K
    # quand elle atteint l'œil. Ensuite, plus rien ne bouge que le clap.
    cam = new_camera(scene, fstop=11.0)
    for i in range(0, S.FRAMES + 1, 2):
        s = i / S.FPS
        e = eased(s / ARRIVE)
        free = (1 - e) ** 1.5
        y = 1.0 + (EYE - 1.0) * e
        x = 0.3 * math.sin(s * 1.1 + 0.5) * free
        z = 1.1 * free
        roll = 0.07 * math.sin(s * 0.8 + 1.0) * free
        aim_camera(cam, (x, y, z), (0, S.K_DEPTH, 0), roll, s)


# --- A : les projecteurs ----------------------------------------------------

def smoked_glass(name, glow=None):
    """Un verre fumé, satiné sous un vernis brillant : un faisceau s'étale
    sur ses faces, et ses biseaux en accrochent un reflet net. Il s'allume
    au clap, ou selon `glow` (secondes, force)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.35, 0.35, 0.35, 1)
    p.inputs["Roughness"].default_value = 0.25
    p.inputs["IOR"].default_value = 1.5
    p.inputs["Transmission Weight"].default_value = 0.45
    p.inputs["Coat Weight"].default_value = 1.0
    p.inputs["Coat Roughness"].default_value = 0.02
    p.inputs["Transmission Dispersion Scale"].default_value = 1.0
    p.inputs["Thin Film Thickness"].default_value = 450.0
    p.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    S.key(p.inputs["Emission Strength"],
          glow or [(0, 0.0), (S.CLAP - 0.01, 0.0), (S.CLAP + 0.04, 2.5),
                   (S.CLAP + 0.8, 1.0)])
    return m


def flat_light(name, glow, alpha=None, color=(1, 1, 1, 1)):
    """De la lumière à plat, sans matière : une émission blanche, qui
    apparaît selon `alpha` (secondes, opacité) si donné."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.remove(nodes["Principled BSDF"])
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = color
    S.key(emit.inputs["Strength"], glow)
    shader = emit.outputs[0]
    if alpha:
        clear = nodes.new("ShaderNodeBsdfTransparent")
        mix = nodes.new("ShaderNodeMixShader")
        links.new(clear.outputs[0], mix.inputs[1])
        links.new(emit.outputs[0], mix.inputs[2])
        S.key(mix.inputs["Fac"], alpha)
        shader = mix.outputs[0]
    links.new(shader, nodes["Material Output"].inputs[0])
    return m


def hall(scene):
    """La salle : la galerie au loin, la brume, et quatre projecteurs qui
    balaient le K tour à tour avant de tous se braquer sur lui ; au clap,
    le contre-jour et la lumière du K s'allument enfin."""
    S.gallery(S.glass_material(), wide=(4.0, S.K_DEPTH + 6.0), edges=False)
    roam = S.lights()
    roam.hide_render = True
    S.world(scene)
    scene.world.node_tree.nodes["Principled Volume"].inputs[
        "Density"].default_value = 0.012
    for light in [o for o in scene.objects if o.type == "LIGHT"
                  and o.data.type in ("AREA", "POINT")
                  and abs(o.location.y - S.K_DEPTH) < 1.0]:
        light.data.animation_data_clear()
        for seconds, energy in [(0, 0), (S.CLAP - 0.01, 0),
                                (S.CLAP + 0.05, 160), (S.CLAP + 0.9, 90)]:
            light.data.energy = energy
            light.data.keyframe_insert("energy", frame=S.frame(seconds))

    centre = Vector((0, S.K_DEPTH, 0))
    rigs = [((-2.6, S.K_DEPTH - 1.6, 2.4), 0.5, -1),
            ((2.8, S.K_DEPTH - 0.8, 2.8), 1.3, 1),
            ((-2.2, S.K_DEPTH + 1.8, 3.0), 2.1, 1),
            ((2.0, S.K_DEPTH + 1.2, -2.2), 2.9, -1)]
    for where, start, way in rigs:
        bpy.ops.object.light_add(type="SPOT", location=where)
        spot = bpy.context.object
        spot.data.spot_size = math.radians(14)
        spot.data.spot_blend = 0.35
        # Une source assez large pour que son reflet coure sur les biseaux.
        spot.data.shadow_soft_size = 0.4
        bpy.ops.object.empty_add(location=centre)
        target = bpy.context.object
        track = spot.constraints.new("TRACK_TO")
        track.target = target
        track.track_axis = "TRACK_NEGATIVE_Z"
        track.up_axis = "UP_Y"
        sweep = 1.8
        for seconds, offset in [(0, -way * sweep), (start, -way * sweep),
                                (start + 1.7, way * sweep),
                                (4.0, way * sweep * 0.6), (4.45, 0.0)]:
            target.location = centre + Vector((offset, 0.0, 0.0))
            target.keyframe_insert("location", frame=S.frame(seconds))
        for seconds, energy in [(0, 0), (start - 0.3, 0), (start, 1400),
                                (start + 1.7, 900), (4.4, 1100),
                                (S.CLAP - 0.01, 1100), (S.CLAP + 0.05, 1600),
                                (S.CLAP + 0.9, 1500)]:
            spot.data.energy = energy
            spot.data.keyframe_insert("energy", frame=S.frame(seconds))


def orbit(scene, fstop, drift=0.12):
    """Un lent arc de cercle, de trois quarts à face, qui descend un peu ;
    il finit face au K, exactement à l'œil (EYE) si `drift` est nul."""
    cam = new_camera(scene, fstop=fstop)
    for i in range(0, S.FRAMES + 1, 2):
        s = i / S.FPS
        e = eased(s / S.DOLLY_END)
        angle = math.radians(38) * (1 - e)
        radius = 5.2 + (S.REST - 5.2) * e
        height = 0.6 * (1 - e)
        push = drift * max(0.0, s - S.DOLLY_END) / (S.SECONDS - S.DOLLY_END)
        position = (radius * math.sin(angle),
                    S.K_DEPTH - radius * math.cos(angle) + push, height)
        aim_camera(cam, position, (0, S.K_DEPTH, 0.03), 0.0, s)


def projecteurs(scene):
    """A : un grand K de verre fumé, que seuls les faisceaux révèlent."""
    k = smoked_glass("K de verre")
    pieces = [S.k_piece("barre", S.STEM, k),
              S.k_piece("basse", S.sample(S.BOTTOM_LEAF), k, pivot=S.HINGE),
              S.k_piece("haute", S.sample(S.TOP_LEAF), k, pivot=S.HINGE)]
    for piece in pieces:
        piece.modifiers["épaisseur"].thickness = 0.07
        piece.modifiers["arrondi"].width = 0.012
        piece.modifiers["arrondi"].segments = 4
    clap_keys(pieces[2])
    hall(scene)
    orbit(scene, fstop=5.6)


# Fusion : les fragments rejoignent le plan du K entre ces deux instants.
JOIN = (3.7, 4.15)


def show(obj, since=None, until=None):
    """Visible au rendu à partir de `since`, ou jusqu'à `until` (s)."""
    for seconds, hidden in ([(0, True), (since, False)] if since is not None
                            else [(0, False), (until, True)]):
        obj.hide_render = hidden
        obj.keyframe_insert("hide_render", frame=S.frame(seconds))


def fusion(scene):
    """A et B : la salle et les projecteurs de A ; le K en éclats de verre
    épais et en tronçons de contour, dispersés en profondeur. Les faisceaux
    accrochent ces fragments flottants pendant l'arc de la caméra, et ils
    s'alignent en K quand elle arrive face à lui ; puis le clap."""
    line, emit = S.emission_material("contour", 0.0)
    S.key(emit.inputs["Strength"],
          [(0, 0.0), (0.6, 0.0), (1.6, 0.35), (3.6, 1.4), (S.DOLLY_END, 2.6),
           (S.CLAP - 0.01, 2.6), (S.CLAP + 0.04, 8.0), (S.CLAP + 0.8, 3.5)])
    glass = smoked_glass("verre fumé")
    built = k_fragments(random.Random(11), glass, line, spread=(0.55, 1.9),
                        depth=0.05)
    # Les fragments rejoignent le plan du K en glissant chacun le long de
    # son rayon de vue (immobiles vus de l'œil), puis les éclats cèdent la
    # place au K plein, de même forme : plus aucune jointure. Le contour
    # reste posé sur lui, à peine devant.
    eye = Vector((0, EYE, 0))
    for obj, k, kind in built:
        home, final = obj.location.copy(), (0.97 if kind == "contour"
                                            else 1.0) / k
        for seconds, factor in [(0, 1.0), (JOIN[0], 1.0), (JOIN[1], final)]:
            obj.location = eye + (home - eye) * factor
            obj.scale = (factor,) * 3
            obj.keyframe_insert("location", frame=S.frame(seconds))
            obj.keyframe_insert("scale", frame=S.frame(seconds))
        if kind == "éclat":
            show(obj, until=JOIN[1])
    pieces = [S.k_piece("barre", S.STEM, glass),
              S.k_piece("basse", S.sample(S.BOTTOM_LEAF), glass,
                        pivot=S.HINGE),
              S.k_piece("haute", S.sample(S.TOP_LEAF), glass, pivot=S.HINGE)]
    for piece in pieces:
        piece.modifiers["épaisseur"].thickness = 0.05
        piece.modifiers["arrondi"].width = 0.008
        piece.modifiers["arrondi"].segments = 4
        show(piece, since=JOIN[1])
    clap_keys(pieces[2])
    hall(scene)
    # Profondeur de champ large : les fragments, à toutes les distances,
    # restent lisibles.
    orbit(scene, fstop=9.0, drift=0.0)


# --- La maquette complète ---------------------------------------------------

# Le mot (cf. AppMotion.startupIntroWord) : de la fin de l'assemblage à la
# pose du mot, en secondes de l'intro.
WORD = (0.798 * S.SECONDS, 0.927 * S.SECONDS)
WORD_SLIDE = (0.0, 0.8)
LETTERS = [(.05, .70), (.12, .78), (.19, .86), (.26, .94)]
TRACKING = 48.0  # écart des lettres à leur arrivée (unités du signe)
K_LEFT, WORD_RIGHT = 20.0, 928.88
WORD_SHIFT = ((K_LEFT + WORD_RIGHT) / 2 - 128) * S.UNIT

# Les lettres INOS du logotype (wordmark_letters.dart), même repère que le K.
INOS = [
    'M316.96 26V230H260V26Z',
    # N redessiné sans recoupement : le tracé du logotype se recoupe à la
    # jonction de la diagonale (deux encoches), que le remplissage d'une
    # courbe Blender creuse en trous.
    'M336.96 230V26H395.01L465.11 141.6V26H522.06V230H464.01L393.91 114.4V230Z',
    'M641.19 233.29Q613.39 233.29 590.87 221.1Q568.35 208.92 555.21 185.43Q542.06 161.95 542.06 128.14Q542.06 94.05 555.21 70.5Q568.35 46.95 590.87 34.83Q613.39 22.71 641.19 22.71Q668.98 22.71 691.43 34.83Q713.89 46.95 727.1 70.5Q740.31 94.05 740.31 128.14Q740.31 162.09 727.1 185.57Q713.89 209.05 691.43 221.17Q668.98 233.29 641.19 233.29ZM641.19 184Q654.6 184 663.91 177.36Q673.22 170.72 678.02 158.19Q682.81 145.66 682.81 128.14Q682.81 110.48 678.02 97.88Q673.22 85.28 663.91 78.64Q654.6 72 641.19 72Q627.91 72 618.6 78.64Q609.29 85.28 604.43 97.88Q599.57 110.48 599.57 128.14Q599.57 145.66 604.43 158.19Q609.29 170.72 618.6 177.36Q627.91 184 641.19 184Z',
    'M841.94 233.29Q813.73 233.29 794.15 225.07Q774.57 216.86 764.44 200.91Q754.31 184.96 754.31 162.09H808.12Q808.53 170.31 812.84 176.19Q817.15 182.08 824.75 185.23Q832.35 188.38 842.62 188.38Q851.66 188.38 858.37 186.12Q865.07 183.86 868.84 179.82Q872.6 175.78 872.6 170.44Q872.6 165.51 869.04 161.82Q865.48 158.12 858.09 155.38Q850.7 152.64 839.2 150.45L818.93 146.62Q789.36 141.01 773.75 125.81Q758.14 110.61 758.14 87.88Q758.14 68.44 768.69 53.79Q779.23 39.14 797.99 30.93Q816.74 22.71 841.52 22.71Q866.99 22.71 885.34 30.79Q903.68 38.87 913.81 54.07Q923.95 69.26 924.63 90.62H872.33Q871.37 79.94 863.36 73.78Q855.35 67.62 842.62 67.62Q834.68 67.62 828.52 69.88Q822.36 72.14 818.87 76.04Q815.37 79.94 815.37 85.15Q815.37 90.08 818.52 93.5Q821.67 96.92 828.45 99.45Q835.23 101.99 845.77 103.9L862.2 106.92Q879.72 110.2 892.39 115.27Q905.05 120.33 913.13 127.59Q921.21 134.85 925.04 144.43Q928.88 154.01 928.88 166.2Q928.88 187.56 918.68 202.55Q908.48 217.54 889.03 225.41Q869.59 233.29 841.94 233.29Z',
]


def svg_loops(data, steps=6):
    """Les contours d'un tracé SVG absolu (M, L, H, V, Q, Z), en unités du
    signe."""
    import re
    tokens = re.findall(r"[MLHVQZ]|-?\d*\.?\d+", data)
    loops, loop, cur, i, cmd = [], [], (0.0, 0.0), 0, None
    while i < len(tokens):
        t = tokens[i]
        if t.isalpha():
            cmd = t
            i += 1
            if cmd == "Z":
                loops.append(loop)
                loop = []
            continue
        num = lambda k: float(tokens[i + k])  # noqa: E731
        if cmd == "M":
            if loop:
                loops.append(loop)
            cur = (num(0), num(1))
            loop = [cur]
            i += 2
            cmd = "L"
        elif cmd == "L":
            cur = (num(0), num(1))
            loop.append(cur)
            i += 2
        elif cmd == "H":
            cur = (num(0), cur[1])
            loop.append(cur)
            i += 1
        elif cmd == "V":
            cur = (cur[0], num(0))
            loop.append(cur)
            i += 1
        elif cmd == "Q":
            c, end = (num(0), num(1)), (num(2), num(3))
            for k in range(1, steps + 1):
                u = k / steps
                loop.append(tuple((1 - u) ** 2 * cur[j] + 2 * (1 - u) * u
                                  * c[j] + u * u * end[j] for j in (0, 1)))
            cur = end
            i += 4
    if loop:
        loops.append(loop)
    return [[p for n, p in enumerate(lp) if n == 0 or p != lp[n - 1]]
            for lp in loops]


def letter(name, data, material, flat=False):
    """Une lettre, en relief ou à plat, à la place qu'elle a dans le mot
    posé."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "2D"
    curve.fill_mode = "BOTH"
    curve.extrude = 0.0 if flat else 0.025
    curve.bevel_depth = 0.0 if flat else 0.004
    for loop in svg_loops(data):
        spline = curve.splines.new("POLY")
        spline.points.add(len(loop) - 1)
        for point, p in zip(spline.points, loop):
            x, z = S.to_scene(p)
            point.co = (x, z, 0, 1)
        spline.use_cyclic_u = True
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.rotation_euler = (math.radians(90), 0, 0)
    obj.location = (0, S.K_DEPTH, 0)
    obj.data.materials.append(material)
    return obj


def word_progress(seconds):
    return (seconds - WORD[0]) / (WORD[1] - WORD[0])


def word_time(fraction):
    return WORD[0] + fraction * (WORD[1] - WORD[0])


# L'éclat des lettres posées (au-dessus du seuil du halo).
LETTER_GLOW = 1.8


def word_reveal(slide, flat=False, make=None):
    """Le mot : le K (les objets de `slide`) glisse à gauche pendant que les
    lettres INOS arrivent écartées, se resserrent et s'allument (cf.
    AppMotion.startupIntroWord)."""
    # Le support du mot glisse comme le K : les lettres y sont accrochées
    # (cf. StartupMark._paintWord, qui décale tout le mot avant de placer
    # chaque lettre). Elles naissent donc à droite du K, près du centre, et
    # partent avec lui en se resserrant, au lieu de surgir chacune à sa
    # place finale.
    bpy.ops.object.empty_add(location=(0, 0, 0))
    carrier = bpy.context.object
    carrier.name = "mot"
    for f, out in ((0.0, 0.0), (WORD_SLIDE[1], 1.0)):
        carrier.location = (-WORD_SHIFT * out, 0, 0)
        carrier.keyframe_insert("location", frame=S.frame(word_time(f)))
    ease_out(carrier, WORD[0])
    for obj in slide:
        base = obj.location.copy()
        for f, out in ((0.0, 0.0), (WORD_SLIDE[1], 1.0)):
            obj.location = base - Vector((WORD_SHIFT * out, 0, 0))
            obj.keyframe_insert("location", frame=S.frame(word_time(f)))
        ease_out(obj, WORD[0])
    for i, data in enumerate(INOS):
        start, end = LETTERS[i]
        # Chaque lettre s'allume comme le K : le halo et le flare prennent
        # tout le mot.
        glow = [(0, 0.0), (word_time(start), 0.0),
                (word_time(end), LETTER_GLOW)]
        alpha = [(0, 0.0), (word_time(start), 0.0), (word_time(end), 1.0)]
        if make:
            mat = make(f"lettre {i}", alpha)
        elif flat:
            mat = flat_light(f"lettre {i}", glow, alpha,
                             color=tint(saturation=0.22))
        else:
            mat = smoked_glass(f"lettre {i}", glow=glow)
            S.key(mat.node_tree.nodes["Principled BSDF"].inputs["Alpha"],
                  alpha)
        obj = letter("INOS"[i], data, mat, flat=flat)
        obj.parent = carrier
        base = obj.location.copy()
        for t, f in [(0, 0.0), (word_time(start), 0.0), (word_time(end), 1.0)]:
            obj.location = base + Vector(
                (TRACKING * (i + 1) * (1 - f) * S.UNIT, 0, 0))
            obj.keyframe_insert("location", frame=S.frame(t))
        ease_out(obj, WORD[0])
        ease_out(mat.node_tree, WORD[0])


def complete(scene):
    """La maquette complète : la caméra traverse la galerie, dont les
    arêtes s'allument une à une ; le K, en éclats de verre fumé et en
    tronçons de contour dispersés en profondeur, s'aligne à son arrivée et
    s'éclaire de sa propre lumière ; il devient plein, claque, et sa
    lumière éclate sur les lames ; puis il glisse et KINOS se pose."""
    S.gallery(S.glass_material(), wide=(4.0, S.K_DEPTH + 6.0),
              wide_clear=2.4)
    roam = S.lights()
    S.world(scene)

    line, emit = S.emission_material("contour", 0.0)
    S.key(emit.inputs["Strength"],
          [(0, 0.0), (0.8, 0.0), (2.0, 0.6), (3.6, 1.6), (4.1, 2.6),
           (S.CLAP - 0.01, 2.6), (S.CLAP + 0.04, 8.0), (S.CLAP + 0.8, 3.0),
           (WORD[0], 2.0), (WORD[1], 0.0)])
    glass = smoked_glass("verre fumé")
    built = k_fragments(random.Random(11), glass, line, spread=(0.55, 1.9),
                        depth=0.05)
    eye = Vector((0, EYE, 0))
    for obj, k, kind in built:
        home, final = obj.location.copy(), (0.97 if kind == "contour"
                                            else 1.0) / k
        for seconds, factor in [(0, 1.0), (JOIN[0], 1.0), (JOIN[1], final)]:
            obj.location = eye + (home - eye) * factor
            obj.scale = (factor,) * 3
            obj.keyframe_insert("location", frame=S.frame(seconds))
            obj.keyframe_insert("scale", frame=S.frame(seconds))
        if kind == "éclat":
            show(obj, until=JOIN[1])
    pieces = [S.k_piece("barre", S.STEM, glass),
              S.k_piece("basse", S.sample(S.BOTTOM_LEAF), glass,
                        pivot=S.HINGE),
              S.k_piece("haute", S.sample(S.TOP_LEAF), glass, pivot=S.HINGE)]
    for piece in pieces:
        piece.modifiers["épaisseur"].thickness = 0.05
        piece.modifiers["arrondi"].width = 0.008
        piece.modifiers["arrondi"].segments = 4
        show(piece, since=JOIN[1])
    clap_keys(pieces[2])

    word_reveal([pieces[0], pieces[1], pieces[2]] + [
        o for o, _, kind in built if kind == "contour"])

    # La caméra : elle remonte le couloir en louvoyant et descend comme une
    # grue ; là où la galerie s'ouvre, elle s'écarte en arc puis revient
    # face au K, à l'œil exact, quand il s'aligne.
    cam = new_camera(scene, fstop=9.0)
    for i in range(0, S.FRAMES + 1, 2):
        s = i / S.FPS
        e = eased(s / S.DOLLY_END)
        free = (1 - e) ** 1.5
        u = max(0.0, min(1.0, (s - 1.9) / (S.DOLLY_END - 1.9)))
        y = 1.0 + (EYE - 1.0) * e
        x = 0.28 * math.sin(s * 1.1 + 0.5) * free + \
            1.3 * math.sin(math.pi * u) ** 2 * (1 - u)
        z = 0.9 * free
        roll = 0.06 * math.sin(s * 0.8 + 1.0) * free
        aim_camera(cam, (x, y, z), (0, S.K_DEPTH, 0.0), roll, s)
        roam.location = (x, y + 2.2, 0.6)
        roam.keyframe_insert("location", frame=i + 1)


# --- A + C : le contre-jour et la traversée ---------------------------------

# La traversée arrive à l'œil juste après le clap.
ARRIVAL = S.CLAP + 0.3


def weave(s):
    """La caméra de la traversée à l'instant `s` : elle avance sans jamais
    s'arrêter avant l'arrivée, louvoie d'un interstice à l'autre, monte et
    roule un peu ; elle finit face au K, à l'œil."""
    t = min(1.0, s / ARRIVAL)
    # Une courbe douce (vitesse de pointe 1,5 fois la moyenne, contre 3
    # pour un cubique), mêlée d'un peu d'allure constante : la caméra ne
    # s'arrête pas avant le clap ; elle arrive juste après, puis pousse
    # encore, à peine, jusqu'à la fin.
    progress = 0.6 * t * t * (3 - 2 * t) + 0.4 * t
    free = (1 - progress) ** 1.2
    push = 0.25 * max(0.0, s - ARRIVAL) / (S.SECONDS - ARRIVAL)
    y = 1.2 + (EYE - 1.2) * progress + push
    x = 0.38 * math.sin(1.15 * s + 0.4) * free
    z = 0.4 * math.sin(0.8 * s + 2.0) * free
    roll = 0.05 * math.sin(0.7 * s + 0.6) * free
    return Vector((x, y, z)), roll


def glowing_glass(share=1.0, strength_scale=1.0, sharpness=6.0,
                  pulse=False):
    """v5 : le verre des lames porte une lueur colorée, comme l'intro
    actuelle (cf. startup_liquid.frag, `spread` et `iris`) : des bandes
    larges, plus vives au cœur de la lame, qui ondulent lentement le long
    de sa hauteur ; chaque lame a sa teinte autour de la référence. La
    réfraction du verre reste réelle par-dessus."""
    m = S.glass_material()
    m.name = "verre irisé"
    nodes, links = m.node_tree.nodes, m.node_tree.links
    out = nodes["Material Output"]
    glass = nodes["Principled BSDF"]
    coord = nodes.new("ShaderNodeTexCoord")
    info = nodes.new("ShaderNodeObjectInfo")
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coord.outputs["Generated"], split.inputs[0])
    # Au cœur de la lame, pas sur ses bords : sin(pi x)^2.
    across = nodes.new("ShaderNodeMath")
    across.operation = "MULTIPLY"
    across.inputs[1].default_value = math.pi
    links.new(split.outputs["X"], across.inputs[0])
    sine = nodes.new("ShaderNodeMath")
    sine.operation = "SINE"
    links.new(across.outputs[0], sine.inputs[0])
    core = nodes.new("ShaderNodeMath")
    core.operation = "POWER"
    core.inputs[1].default_value = 2.0
    links.new(sine.outputs[0], core.inputs[0])
    # Des bandes qui ondulent le long de la hauteur (bruit 4D animé).
    wave = nodes.new("ShaderNodeTexNoise")
    wave.noise_dimensions = "4D"
    wave.inputs["Scale"].default_value = 1.6
    S.key(wave.inputs["W"], [(0, 0.0), (S.SECONDS, 1.4)])
    for fc in getattr(getattr(m.node_tree.animation_data, "action", None),
                      "fcurves", []) or []:
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    shift = nodes.new("ShaderNodeVectorMath")
    shift.operation = "ADD"
    links.new(coord.outputs["Generated"], shift.inputs[0])
    links.new(info.outputs["Random"], shift.inputs[1])
    links.new(shift.outputs[0], wave.inputs["Vector"])
    bands = nodes.new("ShaderNodeMath")
    bands.operation = "POWER"
    bands.inputs[1].default_value = sharpness
    links.new(wave.outputs["Fac"], bands.inputs[0])
    level = nodes.new("ShaderNodeMath")
    level.operation = "MULTIPLY"
    links.new(core.outputs[0], level.inputs[0])
    links.new(bands.outputs[0], level.inputs[1])
    strength = nodes.new("ShaderNodeMath")
    strength.operation = "MULTIPLY"
    # Faible : elle s'additionne à travers toutes les lames empilées.
    S.key(strength.inputs[1], [(0, 0.5 * strength_scale),
                               (S.CLAP - 0.01, 0.6 * strength_scale),
                               (S.CLAP + 0.1, 1.0 * strength_scale),
                               (S.SECONDS, 0.6 * strength_scale)])
    if share < 1.0:
        # Une lame sur quelques-unes seulement : des poches de couleur
        # dans le noir, pas un voile.
        chosen = nodes.new("ShaderNodeMath")
        chosen.operation = "LESS_THAN"
        chosen.inputs[1].default_value = share
        links.new(info.outputs["Random"], chosen.inputs[0])
        gate = nodes.new("ShaderNodeMath")
        gate.operation = "MULTIPLY"
        links.new(level.outputs[0], gate.inputs[0])
        links.new(chosen.outputs[0], gate.inputs[1])
        level = gate
    if pulse:
        # Au clap, le verre s'illumine de l'intérieur : un éclat qui part
        # du mot et gagne chaque lame avec un retard selon sa distance,
        # puis retombe un peu au-dessus de son niveau d'avant.
        clock = nodes.new("ShaderNodeValue")
        S.key(clock.outputs[0], [(0, -S.CLAP), (S.SECONDS, S.SECONDS - S.CLAP)])
        for curve in fcurves_of(m.node_tree):
            for kp in curve.keyframe_points:
                kp.interpolation = "LINEAR"
        far = nodes.new("ShaderNodeVectorMath")
        far.operation = "DISTANCE"
        far.inputs[1].default_value = (0, S.K_DEPTH, 0)
        links.new(info.outputs["Location"], far.inputs[0])
        delay = nodes.new("ShaderNodeMath")
        delay.operation = "MULTIPLY_ADD"
        delay.inputs[1].default_value = -0.07
        links.new(far.outputs["Value"], delay.inputs[0])
        links.new(clock.outputs[0], delay.inputs[2])
        since = nodes.new("ShaderNodeMath")
        since.operation = "MAXIMUM"
        since.inputs[1].default_value = 0.0
        links.new(delay.outputs[0], since.inputs[0])
        started = nodes.new("ShaderNodeMath")
        started.operation = "GREATER_THAN"
        started.inputs[1].default_value = 0.0
        links.new(delay.outputs[0], started.inputs[0])
        decay = nodes.new("ShaderNodeMath")
        decay.operation = "MULTIPLY"
        decay.inputs[1].default_value = -2.5
        links.new(since.outputs[0], decay.inputs[0])
        burst = nodes.new("ShaderNodeMath")
        burst.operation = "EXPONENT"
        links.new(decay.outputs[0], burst.inputs[0])
        flash = nodes.new("ShaderNodeMath")
        flash.operation = "MULTIPLY"
        links.new(burst.outputs[0], flash.inputs[0])
        links.new(started.outputs[0], flash.inputs[1])
        # 1 avant ; 1 + 3,5 à l'éclat ; 1,5 ensuite.
        rest = nodes.new("ShaderNodeMath")
        rest.operation = "MULTIPLY_ADD"
        rest.inputs[1].default_value = 0.5
        rest.inputs[2].default_value = 1.0
        links.new(started.outputs[0], rest.inputs[0])
        gain = nodes.new("ShaderNodeMath")
        gain.operation = "MULTIPLY_ADD"
        gain.inputs[1].default_value = 3.0
        links.new(flash.outputs[0], gain.inputs[0])
        links.new(rest.outputs[0], gain.inputs[2])
        lifted = nodes.new("ShaderNodeMath")
        lifted.operation = "MULTIPLY"
        links.new(level.outputs[0], lifted.inputs[0])
        links.new(gain.outputs[0], lifted.inputs[1])
        level = lifted
    links.new(level.outputs[0], strength.inputs[0])
    # La teinte : propre à chaque lame et à chaque bande, autour de la
    # référence.
    hue_mix = nodes.new("ShaderNodeMath")
    hue_mix.operation = "MULTIPLY_ADD"
    hue_mix.inputs[1].default_value = 0.5
    links.new(info.outputs["Random"], hue_mix.inputs[0])
    links.new(wave.outputs["Fac"], hue_mix.inputs[2])
    hue = nodes.new("ShaderNodeMapRange")
    hue.inputs["From Min"].default_value = 0.3
    hue.inputs["From Max"].default_value = 1.2
    hue.inputs["To Min"].default_value = REF_HUE - 0.16
    hue.inputs["To Max"].default_value = REF_HUE + 0.16
    links.new(hue_mix.outputs[0], hue.inputs["Value"])
    hsv = nodes.new("ShaderNodeCombineColor")
    hsv.mode = "HSV"
    hsv.inputs[1].default_value = 0.8
    hsv.inputs[2].default_value = 1.0
    links.new(hue.outputs[0], hsv.inputs[0])
    emit = nodes.new("ShaderNodeEmission")
    links.new(hsv.outputs[0], emit.inputs["Color"])
    links.new(strength.outputs[0], emit.inputs["Strength"])
    add = nodes.new("ShaderNodeAddShader")
    links.new(glass.outputs[0], add.inputs[0])
    links.new(emit.outputs[0], add.inputs[1])
    links.new(add.outputs[0], out.inputs["Surface"])
    return m


def crossing_gallery(glass, frosted):
    """Des rangées de lames en travers du chemin : à chacune, un interstice
    s'ouvre là où la caméra la franchit (elles passent tout près de
    l'objectif). Devant le K, la dernière rangée s'écarte pour le laisser
    voir. Quelques arêtes sont déjà allumées à la première image, les
    autres s'allument à leur tour ; au clap, l'onde les rallume."""
    rnd = random.Random(5)
    crossing = {}
    for i in range(0, S.FRAMES + 1):
        position, _ = weave(i / S.FPS)
        crossing[round(position.y, 2)] = position
    def camera_at(y):
        return crossing[min(crossing, key=lambda k: abs(k - y))]
    for row in range(S.ROWS):
        y = S.ROW_FIRST + row * S.ROW_GAP
        cam = camera_at(y)
        reveal = EYE - 0.3 < y < S.K_DEPTH + 0.6
        x = -6.0
        while x < 6.0:
            width = rnd.uniform(0.45, 1.0)
            cx = x + width / 2
            x += width + rnd.uniform(0.04, 0.25)
            lean = rnd.uniform(-0.22, 0.22) if rnd.random() < 0.2 \
                else rnd.uniform(-0.04, 0.04)
            yaw = rnd.uniform(-0.3, 0.3)
            half = width / 2 * math.cos(yaw) + abs(math.sin(lean)) * 1.2
            if reveal and abs(cx) - half < 1.5:
                continue
            # L'interstice de la caméra (avec une marge pour l'objectif).
            if y > EYE + 0.2 and not reveal:
                pass
            elif abs(cx - cam.x) < half + 0.3:
                continue
            height = rnd.uniform(5.0, 7.0)
            bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, y, 0))
            pane = bpy.context.object
            pane.scale = (width, 0.012, height)
            pane.rotation_euler = (0, lean, yaw)
            # Près du K, un verre dépoli : un verre clair y renvoyait des
            # copies nettes du K, qui se lisaient comme des doublons.
            pane.data.materials.append(
                frosted if abs(y - S.K_DEPTH) < 2.6 else glass)
            if rnd.random() > 0.3:
                continue
            # Une arête sur trois environ : allumée dès le début pour les
            # premières, à son tour pour les autres ; l'onde du clap.
            # Dès la première image, une part des arêtes brille déjà (plus
            # en v5 : pas de passage noir).
            start = rnd.uniform(-1.0, 0.2) \
                if rnd.random() < (0.45 if colour() else 0.25) \
                else 0.3 + row * 0.25 + rnd.uniform(0, 0.5)
            mat, emit = S.emission_material(f"arête {row}-{cx:.2f}", 0.0)
            emit.inputs["Color"].default_value = tint(
                rnd.uniform(-0.1, 0.1), saturation=0.5)
            near = min(1.0, abs(cx - cam.x) / 1.5)
            peak = 1.5 * (0.35 + 0.65 * near)
            wave = S.CLAP + 0.07 * math.hypot(cx, y - S.K_DEPTH)
            # Après l'onde, les arêtes proches du mot gardent sa lumière,
            # d'autant plus qu'elles en sont près.
            halo = max(0.0, 1 - math.hypot(cx, y - S.K_DEPTH) / 3.5)
            keys = [(max(0.0, start), 0.0 if start > 0 else peak * 0.6),
                    (max(0.0, start) + 0.2, peak),
                    (max(0.0, start) + 1.2, 0.0),
                    (wave, 0.0), (wave + 0.08, peak * 0.6),
                    (wave + 0.7, peak * 0.35 * halo),
                    (WORD[1], peak * 0.5 * halo)]
            S.key(emit.inputs["Strength"], keys)
            bpy.ops.mesh.primitive_cube_add(size=1)
            edge = bpy.context.object
            edge.parent = pane
            edge.location = (rnd.choice((-0.5, 0.5)), 0, 0)
            # Plus large et moins vive : une lueur, pas un fil blanc.
            edge.scale = (0.014 / width, 1.2, 1.0)
            edge.data.materials.append(mat)


def glass_environment(scene):
    """Ce que le verre reflète : un ciel sombre avec une bande claire et
    irrégulière à hauteur d'horizon, vu seulement dans les reflets (la
    caméra et la brume n'en voient rien). Les lames, inclinées chacune à
    sa façon, en font glisser des lueurs sur leurs faces quand on passe."""
    tree = scene.world.node_tree
    nodes, links = tree.nodes, tree.links
    out = nodes["World Output"]
    black = nodes["Background"]
    path = nodes.new("ShaderNodeLightPath")
    coord = nodes.new("ShaderNodeTexCoord")
    split = nodes.new("ShaderNodeSeparateXYZ")
    height = nodes.new("ShaderNodeMath")
    height.operation = "ABSOLUTE"
    band = nodes.new("ShaderNodeMath")
    band.operation = "SUBTRACT"
    band.inputs[0].default_value = 1.0
    sharp = nodes.new("ShaderNodeMath")
    sharp.operation = "POWER"
    sharp.inputs[1].default_value = 4.0 if colour() else 8.0
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.5
    patchy = nodes.new("ShaderNodeMath")
    patchy.operation = "MULTIPLY"
    level = nodes.new("ShaderNodeMath")
    level.operation = "MULTIPLY"
    level.inputs[1].default_value = 3.0 if colour() else 1.0
    sky = nodes.new("ShaderNodeBackground")
    if colour():
        # Des bandes de couleur, la teinte variant autour de la référence
        # (les irisations de l'intro actuelle).
        hue_noise = nodes.new("ShaderNodeTexNoise")
        hue_noise.inputs["Scale"].default_value = 1.3
        spread = nodes.new("ShaderNodeMapRange")
        spread.inputs["To Min"].default_value = REF_HUE - 0.16
        spread.inputs["To Max"].default_value = REF_HUE + 0.16
        hsv = nodes.new("ShaderNodeCombineColor")
        hsv.mode = "HSV"
        hsv.inputs[1].default_value = 0.9
        hsv.inputs[2].default_value = 1.0
        links.new(coord.outputs["Generated"], hue_noise.inputs["Vector"])
        links.new(hue_noise.outputs["Fac"], spread.inputs["Value"])
        links.new(spread.outputs[0], hsv.inputs[0])
        links.new(hsv.outputs[0], sky.inputs["Color"])
    mix = nodes.new("ShaderNodeMixShader")
    links.new(coord.outputs["Generated"], split.inputs[0])
    links.new(split.outputs["Z"], height.inputs[0])
    links.new(height.outputs[0], band.inputs[1])
    links.new(band.outputs[0], sharp.inputs[0])
    links.new(coord.outputs["Generated"], noise.inputs["Vector"])
    links.new(sharp.outputs[0], patchy.inputs[0])
    links.new(noise.outputs["Fac"], patchy.inputs[1])
    links.new(patchy.outputs[0], level.inputs[0])
    links.new(level.outputs[0], sky.inputs["Strength"])
    links.new(path.outputs["Is Glossy Ray"], mix.inputs["Fac"])
    links.new(black.outputs[0], mix.inputs[1])
    links.new(sky.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], out.inputs["Surface"])


def halo_card():
    """Le halo du mot dans les lames : une lueur ovale, dégradée jusqu'à
    rien, derrière le mot. La caméra ne la voit pas ; seules les lames la
    reflètent, d'autant plus qu'elles sont proches."""
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, S.K_DEPTH + 0.8, 0))
    card = bpy.context.object
    card.rotation_euler = (math.radians(90), 0, 0)
    card.scale = (6.0, 2.6, 1)
    card.visible_camera = False
    card.visible_shadow = False
    card.visible_volume_scatter = False
    # Ni vue à travers le verre (éteinte, elle y bouchait la vue).
    card.visible_transmission = False
    m = bpy.data.materials.new("halo")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.remove(nodes["Principled BSDF"])
    coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Location"].default_value = (-1, -1, 0)
    mapping.inputs["Scale"].default_value = (2, 2, 1)
    gradient = nodes.new("ShaderNodeTexGradient")
    gradient.gradient_type = "SPHERICAL"
    soft = nodes.new("ShaderNodeMath")
    soft.operation = "POWER"
    soft.inputs[1].default_value = 2.0
    level = nodes.new("ShaderNodeMath")
    level.operation = "MULTIPLY"
    S.key(level.inputs[1], [(0, 0.0), (S.CLAP - 0.01, 0.0),
                            (S.CLAP + 0.05, 2.5), (S.CLAP + 0.9, 1.2),
                            (WORD[1], 2.0)])
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = tint(saturation=0.75)
    links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    links.new(mapping.outputs[0], gradient.inputs["Vector"])
    links.new(gradient.outputs["Fac"], soft.inputs[0])
    links.new(soft.outputs[0], level.inputs[0])
    links.new(level.outputs[0], emit.inputs["Strength"])
    links.new(emit.outputs[0], nodes["Material Output"].inputs[0])
    card.data.materials.append(m)


def contrejour(scene):
    """A + C : on traverse des rangées de lames de verre ; au fond, le halo
    de Kinos est là dès la première image, ses rayons dans la brume, et
    grandit à l'approche. Le K, d'abord vu à travers les lames et dans
    leurs reflets, est un verre sombre et épais découpé par sa propre
    lumière ; il ne s'allume de l'intérieur qu'au clap. Puis KINOS."""
    frosted = S.glass_material()
    frosted.name = "verre dépoli"
    frosted.node_tree.nodes["Principled BSDF"].inputs[
        "Roughness"].default_value = 0.35
    crossing_gallery(glowing_glass() if colour() else S.glass_material(),
                     frosted)
    roam = S.lights()
    S.world(scene)
    glass_environment(scene)
    # Les deux longues lumières latérales se reflétaient en barres fixes
    # en haut de l'image : l'environnement du verre les remplace.
    for light in scene.objects:
        if light.type == "LIGHT" and light.data.type == "AREA" and \
                light.data.size_y > 10:
            light.hide_render = True
    # Le halo dès le début : le contre-jour et la lumière du K montent
    # avec l'approche, puis éclatent au clap.
    for light in [o for o in scene.objects if o.type == "LIGHT"
                  and o.data.type in ("AREA", "POINT")
                  and abs(o.location.y - S.K_DEPTH) < 1.0]:
        light.data.animation_data_clear()
        back = light.data.type == "AREA"
        light.data.color = tint(saturation=0.7)[:3]
        keys = ([(0, 160), (2.5, 260), (4.2, 380), (S.CLAP - 0.01, 380),
                 (S.CLAP + 0.05, 520), (S.CLAP + 0.9, 380), (WORD[1], 520)]
                if back else
                [(0, 4), (2.5, 12), (4.2, 30), (S.CLAP - 0.01, 30),
                 (S.CLAP + 0.04, 260), (S.CLAP + 0.9, 110)])
        for seconds, energy in keys:
            light.data.energy = energy
            light.data.keyframe_insert("energy", frame=S.frame(seconds))
        if back:
            # Un halo large et doux, reculé : une source petite et vive
            # juste derrière le K dessinait des formes claires dans ses
            # encoches. Après le clap, il s'étire sur tout le mot.
            light.location.y = S.K_DEPTH + 2.2
            light.data.shape = "RECTANGLE"
            for seconds, (sx, sy) in [(0, (2.2, 2.2)), (WORD[0], (2.2, 2.2)),
                                      (WORD[1], (4.6, 1.6))]:
                light.data.size, light.data.size_y = sx, sy
                light.data.keyframe_insert("size", frame=S.frame(seconds))
                light.data.keyframe_insert("size_y", frame=S.frame(seconds))
            # Sa forme, vue à travers une lame ou reflétée, faisait un
            # rectangle (cf. halo_card).
            light.visible_transmission = False
    # La lumière du K éclaire sans se refléter (son reflet faisait un
    # éclat net, ou des disques) : les lames reflètent le K lumineux
    # lui-même.
    for light in scene.objects:
        if light.type == "LIGHT" and light.data.type == "POINT" and \
                abs(light.location.y - S.K_DEPTH) < 1.0:
            light.visible_glossy = False
            light.visible_transmission = False
    # La lumière qui suit la caméra éclairait le K de face : à peine
    # présente, elle laisse le K en silhouette.
    roam.data.energy = 20

    # Le K et le mot : de la lumière à plat, comme la marque de l'app. Le
    # relief, le vernis et le flare en faisaient un logo de générique
    # télé ; toute la matière reste dans les lames. Comme dans l'intro
    # actuelle, le K s'éclaire en retenue pendant l'approche, puis prend
    # toute sa brillance au clap.
    # Invisible tant qu'il ne s'éclaire pas : éteint, il faisait une
    # découpe noire sur le halo.
    light = flat_light("K", [(0, 0.0), (1.6, 0.0), (3.8, 0.55),
                             (S.CLAP - 0.01, 0.65), (S.CLAP + 0.04, 3.0),
                             (S.CLAP + 0.8, LETTER_GLOW)],
                       alpha=[(0, 0.0), (1.6, 0.0), (2.8, 1.0)],
                       color=tint(saturation=0.22))
    pieces = [S.k_piece("barre", S.STEM, light),
              S.k_piece("basse", S.sample(S.BOTTOM_LEAF), light,
                        pivot=S.HINGE),
              S.k_piece("haute", S.sample(S.TOP_LEAF), light, pivot=S.HINGE)]
    for piece in pieces:
        for modifier in list(piece.modifiers):
            piece.modifiers.remove(modifier)
    clap_keys(pieces[2])
    word_reveal(pieces, flat=True)
    halo_card()

    cam = new_camera(scene, fstop=5.6)
    for i in range(0, S.FRAMES + 1, 2):
        s = i / S.FPS
        position, roll = weave(s)
        aim_camera(cam, position, (0, S.K_DEPTH, 0.0), roll, s)
        roam.location = position + Vector((0, 2.0, 0.6))
        roam.keyframe_insert("location", frame=i + 1)


# --- v6 : l'IMAX -------------------------------------------------------------

# La caméra s'arrête plus loin : le mot tient un tiers de l'écran, dans le
# noir, comme dans l'intro actuelle.
EYE6 = S.K_DEPTH - 5.2


def weave6(s):
    """La traversée de la v6 : comme `weave`, jusqu'à l'œil plus lointain."""
    t = min(1.0, s / ARRIVAL)
    progress = 0.6 * t * t * (3 - 2 * t) + 0.4 * t
    free = (1 - progress) ** 1.2
    push = 0.3 * max(0.0, s - ARRIVAL) / (S.SECONDS - ARRIVAL)
    y = 0.4 + (EYE6 - 0.4) * progress + push
    x = 0.38 * math.sin(1.15 * s + 0.4) * free
    z = 0.4 * math.sin(0.8 * s + 2.0) * free
    roll = 0.05 * math.sin(0.7 * s + 0.6) * free
    return Vector((x, y, z)), roll


def imax_glass(name, alpha=None, glow=None):
    """Le verre des lettres : épais, dépoli, teinté ; la lumière de derrière
    le traverse et l'illumine de l'intérieur."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = tint(saturation=0.45)
    p.inputs["Roughness"].default_value = 0.22
    p.inputs["IOR"].default_value = 1.45
    # Assez dense pour faire de l'ombre dans la brume (les rayons sont
    # dessinés par ces ombres), éclairé de l'intérieur comme un néon.
    p.inputs["Transmission Weight"].default_value = 0.35
    p.inputs["Coat Weight"].default_value = 0.6
    p.inputs["Coat Roughness"].default_value = 0.03
    p.inputs["Emission Color"].default_value = tint(saturation=0.55)
    S.key(p.inputs["Emission Strength"], glow or [
        (0, 0.0), (1.6, 0.0), (3.8, 0.5), (S.CLAP - 0.01, 0.6),
        (S.CLAP + 0.04, 3.0), (S.CLAP + 0.8, 1.6)])
    if alpha:
        S.key(p.inputs["Alpha"], alpha)
    return m


def v6_gallery(glass, frosted):
    """Les rangées que la caméra franchit (un interstice à chaque fois),
    puis, entre l'œil et le mot, des lames sur les côtés du cadre final :
    les rayons du halo les traversent. Derrière le mot, la galerie
    continue, dégagée en son centre."""
    rnd = random.Random(9)
    path = {}
    for i in range(0, S.FRAMES + 1):
        position, _ = weave6(i / S.FPS)
        path[round(position.y, 2)] = position

    def camera_at(y):
        return path[min(path, key=lambda k: abs(k - y))]

    rows = ([("traversée", 1.0 + 1.1 * i) for i in range(5)] +
            [("côté", EYE6 + 0.9 + 1.2 * i) for i in range(4)] +
            [("fond", S.K_DEPTH + 1.6 + 1.4 * i) for i in range(3)])
    for kind, y in rows:
        cam = camera_at(y)
        depth = y - EYE6
        x = -7.0
        while x < 7.0:
            width = rnd.uniform(0.45, 1.0)
            cx = x + width / 2
            x += width + rnd.uniform(0.05, 0.3)
            lean = rnd.uniform(-0.2, 0.2) if rnd.random() < 0.2 \
                else rnd.uniform(-0.04, 0.04)
            yaw = rnd.uniform(-0.3, 0.3)
            half = width / 2 * math.cos(yaw) + abs(math.sin(lean)) * 1.2
            inner = abs(cx) - half
            if kind == "traversée":
                if abs(cx - cam.x) < half + 0.3:
                    continue
            else:
                # Hors du mot (et de sa marge) vu de l'œil ; inutile
                # au-delà du bord du cadre.
                ratio = inner / depth
                if ratio < (0.3 if kind == "côté" else 0.26) or \
                        (kind == "côté" and ratio > 0.8):
                    continue
            # Toutes dépassent du cadre, même penchées.
            height = 14.0
            bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, y, 0))
            pane = bpy.context.object
            pane.scale = (width, 0.012, height)
            pane.rotation_euler = (0, lean, yaw)
            # Les lames de côté sont dépolies : les rayons du halo les
            # illuminent en les traversant.
            pane.data.materials.append(frosted if kind == "côté" else glass)
            # Autour du mot, chaque lame a son arête : l'onde du clap les
            # allume toutes.
            if rnd.random() > (0.3 if kind == "traversée" else 1.0):
                continue
            start = rnd.uniform(-1.0, 0.2) if rnd.random() < 0.4 \
                else 0.3 + y * 0.2 + rnd.uniform(0, 0.5)
            mat, emit = S.emission_material(f"arête {kind}-{y:.1f}-{cx:.2f}",
                                            0.0)
            emit.inputs["Color"].default_value = tint(
                rnd.uniform(-0.1, 0.1), saturation=0.5)
            peak = 1.5 * (0.35 + 0.65 * min(1.0, abs(cx - cam.x) / 1.5))
            wave = S.CLAP + 0.07 * math.hypot(cx, y - S.K_DEPTH)
            halo = max(0.0, 1 - math.hypot(cx, y - S.K_DEPTH) / 4.5)
            S.key(emit.inputs["Strength"],
                  [(max(0.0, start), 0.0 if start > 0 else peak * 0.6),
                   (max(0.0, start) + 0.2, peak),
                   (max(0.0, start) + 1.2, 0.0),
                   (wave, 0.0), (wave + 0.08, peak * 0.75),
                   (wave + 0.7, peak * max(0.18, 0.35 * halo)),
                   (WORD[1], peak * max(0.22, 0.4 * halo))])
            bpy.ops.mesh.primitive_cube_add(size=1)
            edge = bpy.context.object
            edge.parent = pane
            edge.location = (rnd.choice((-0.5, 0.5)), 0, 0)
            edge.scale = (0.014 / width, 1.2, 1.0)
            edge.data.materials.append(mat)

    # Deux lames placées à la main, une de chaque côté, à mi-chemin entre
    # l'œil et le mot : elles encadrent KINOS sans le toucher, et captent
    # l'éclat du clap.
    for side in (-1, 1):
        y = EYE6 + 2.3
        width = 0.75
        cx = side * (0.36 * (y - EYE6) + width / 2)
        bpy.ops.mesh.primitive_cube_add(size=1, location=(cx, y, 0))
        pane = bpy.context.object
        pane.scale = (width, 0.012, 14.0)
        pane.rotation_euler = (0, 0.02 * side, -0.22 * side)
        pane.data.materials.append(frosted)
        mat, emit = S.emission_material(f"arête cadre {side}", 0.0)
        emit.inputs["Color"].default_value = tint(saturation=0.5)
        wave = S.CLAP + 0.07 * math.hypot(cx, y - S.K_DEPTH)
        S.key(emit.inputs["Strength"],
              [(0, 0.0), (wave, 0.0), (wave + 0.08, 1.2), (wave + 0.7, 0.4),
               (WORD[1], 0.5)])
        bpy.ops.mesh.primitive_cube_add(size=1)
        edge = bpy.context.object
        edge.parent = pane
        edge.location = (-0.5 * side, 0, 0)
        edge.scale = (0.014 / width, 1.2, 1.0)
        edge.data.materials.append(mat)


def dusty_haze():
    """La brume, seulement autour du mot et devant lui (le reste reste
    noir) ; sa densité varie, en poussière : les rayons y prennent de la
    matière."""
    # Seulement les derniers mètres devant le mot : la caméra n'est pas
    # dans la brume (un voile gris sur toute l'image).
    near, far = S.K_DEPTH - 2.5, S.K_DEPTH + 1.6
    bpy.ops.mesh.primitive_cube_add(size=1,
                                    location=(0, (near + far) / 2, 0))
    box = bpy.context.object
    box.scale = (12.0, far - near, 5.5)
    m = bpy.data.materials.new("brume")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.remove(nodes["Principled BSDF"])
    volume = nodes.new("ShaderNodeVolumePrincipled")
    coord = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.5
    noise.inputs["Detail"].default_value = 6.0
    ramp = nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.35
    ramp.inputs["From Max"].default_value = 0.75
    ramp.inputs["To Min"].default_value = 0.0
    ramp.inputs["To Max"].default_value = 0.05
    links.new(coord.outputs["Object"], noise.inputs["Vector"])
    links.new(noise.outputs["Fac"], ramp.inputs["Value"])
    links.new(ramp.outputs[0], volume.inputs["Density"])
    links.new(volume.outputs[0], nodes["Material Output"].inputs["Volume"])
    box.data.materials.append(m)


def dust():
    """La poussière : de fines particules dans la brume, qui dérivent
    lentement et ne scintillent que là où un faisceau les traverse
    (matière translucide, éclairée par derrière)."""
    import bmesh
    rnd = random.Random(21)
    mesh = bpy.data.meshes.new("poussière")
    bm = bmesh.new()
    for _ in range(450):
        c = Vector((rnd.uniform(-3.8, 3.8),
                    rnd.uniform(S.K_DEPTH - 2.6, S.K_DEPTH + 0.4),
                    rnd.uniform(-1.7, 1.7)))
        r = rnd.uniform(0.001, 0.0025)
        corners = [bm.verts.new(c + Vector(v) * r) for v in
                   ((1, 1, 1), (1, -1, -1), (-1, 1, -1), (-1, -1, 1))]
        for a, b, d in ((0, 1, 2), (0, 3, 1), (0, 2, 3), (1, 3, 2)):
            bm.faces.new((corners[a], corners[b], corners[d]))
    bm.to_mesh(mesh)
    bm.free()
    cloud = bpy.data.objects.new("poussière", mesh)
    bpy.context.collection.objects.link(cloud)
    m = bpy.data.materials.new("poussière")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.remove(nodes["Principled BSDF"])
    glow = nodes.new("ShaderNodeBsdfTranslucent")
    glow.inputs["Color"].default_value = tint(saturation=0.25, value=0.45)
    links.new(glow.outputs[0], nodes["Material Output"].inputs[0])
    cloud.data.materials.append(m)
    cloud.visible_shadow = False
    for seconds, drift in ((0, (0, 0, 0)), (S.SECONDS, (0.12, -0.05, 0.22))):
        cloud.location = drift
        cloud.keyframe_insert("location", frame=S.frame(seconds))
    for curve in fcurves_of(cloud):
        for kp in curve.keyframe_points:
            kp.interpolation = "LINEAR"


def imax(scene):
    """v6 : la traversée de la galerie, dans le noir, entre des poches de
    couleur ; au fond, le K de verre épais s'illumine de la lumière qui le
    traverse, claque, puis KINOS se forme, en verre lui aussi, et la
    lumière qui passe à travers le mot jette ses rayons dans la brume et
    sur les lames de côté."""
    frosted = S.glass_material()
    frosted.name = "verre dépoli"
    frosted.node_tree.nodes["Principled BSDF"].inputs[
        "Roughness"].default_value = 0.4
    v6_gallery(glowing_glass(share=0.35, strength_scale=1.6, sharpness=8.0,
                             pulse=True), frosted)
    roam = S.lights()
    S.world(scene)
    scene.world.node_tree.nodes["Principled Volume"].inputs[
        "Density"].default_value = 0.0015
    dusty_haze()
    for light in list(scene.objects):
        if light.type != "LIGHT":
            continue
        if light.data.type == "AREA" and light.data.size_y > 10:
            light.hide_render = True  # les longues lumières latérales
        elif abs(light.location.y - S.K_DEPTH) < 1.0:
            light.data.animation_data_clear()
            light.data.color = tint(saturation=0.6)[:3]
            light.visible_glossy = False
            light.visible_transmission = False
            if light.data.type == "AREA":
                # Derrière le mot, une source large et orientée vers la
                # caméra : la lumière traverse les lettres et part en
                # faisceaux.
                # Une source presque ponctuelle, juste derrière le mot :
                # les ombres des lettres découpent des faisceaux nets dans
                # la brume. Elle suit le centre du mot (le K glisse).
                light.location = (0, S.K_DEPTH + 0.7, 0)
                # Une ligne horizontale fine : les faisceaux s'ouvrent en
                # éventail vers les côtés, jusqu'aux lames latérales.
                light.data.shape = "RECTANGLE"
                light.data.size, light.data.size_y = 1.6, 0.05
                light.data.spread = math.radians(170)
                keys = [(0, 0), (1.8, 10), (4.2, 45), (S.CLAP - 0.01, 45),
                        (S.CLAP + 0.05, 320), (S.CLAP + 0.7, 160),
                        (WORD[1], 260)]
            else:
                keys = [(0, 0), (2.0, 4), (4.2, 14), (S.CLAP - 0.01, 14),
                        (S.CLAP + 0.04, 120), (S.CLAP + 0.9, 50)]
            for seconds, energy in keys:
                light.data.energy = energy
                light.data.keyframe_insert("energy", frame=S.frame(seconds))
            ease_out(light.data, S.CLAP + 0.05)
    roam.data.energy = 15
    dust()

    k_glass = imax_glass("K de verre")
    pieces = [S.k_piece("barre", S.STEM, k_glass),
              S.k_piece("basse", S.sample(S.BOTTOM_LEAF), k_glass,
                        pivot=S.HINGE),
              S.k_piece("haute", S.sample(S.TOP_LEAF), k_glass,
                        pivot=S.HINGE)]
    for piece in pieces:
        piece.modifiers["épaisseur"].thickness = 0.05
        # Centrée sur le plan du mot, comme l'épaisseur des lettres : le K
        # reculait, les lettres avançaient, et le mot paraissait décalé.
        piece.modifiers["épaisseur"].offset = 0.0
        piece.modifiers["arrondi"].width = 0.008
        piece.modifiers["arrondi"].segments = 3
    clap_keys(pieces[2])

    def letter_glass(name, alpha):
        # Chaque lettre s'allume avec sa propre arrivée (elles
        # s'allumaient toutes ensemble, en décalage avec leur mouvement).
        (_, _), (start, _), (end, _) = alpha
        return imax_glass(name, alpha=alpha, glow=[
            (0, 0.0), (start, 0.0), (end, 1.6)])
    word_reveal(pieces, make=letter_glass)
    for obj in bpy.data.objects:
        if obj.type == "CURVE" and obj.name in "INOS":
            obj.data.extrude = 0.025
            obj.data.bevel_depth = 0.004

    cam = new_camera(scene, fstop=5.6)
    for i in range(0, S.FRAMES + 1, 2):
        s = i / S.FPS
        position, roll = weave6(s)
        aim_camera(cam, position, (0, S.K_DEPTH, 0.0), roll, s)
        roam.location = position + Vector((0, 2.0, 0.6))
        roam.keyframe_insert("location", frame=i + 1)


# --- La boucle d'attente -------------------------------------------------------

# Quatre secondes qui reviennent exactement à leur départ, lui-même la
# première image de l'intro : Kinos la joue en boucle tant qu'il charge,
# puis enchaîne l'intro au tour suivant, sans couture.
LOOP_SECONDS = 4.0


def freeze_at(frame_number):
    """Fige toute l'animation de la scène à l'image donnée : chaque valeur
    animée garde sa valeur à cet instant, et ses images clés disparaissent."""
    owners = []
    for collection in (bpy.data.objects, bpy.data.lights, bpy.data.cameras,
                       bpy.data.node_groups):
        owners += list(collection)
    owners += [m.node_tree for m in bpy.data.materials if m.node_tree]
    owners += [w.node_tree for w in bpy.data.worlds if w.node_tree]
    for owner in owners:
        values = [(c.data_path, c.array_index, c.evaluate(frame_number))
                  for c in fcurves_of(owner)]
        if not values:
            continue
        owner.animation_data_clear()
        for path, index, value in values:
            holder, _, attr = path.rpartition(".")
            target = owner.path_resolve(holder) if holder else owner
            current = getattr(target, attr)
            if hasattr(current, "__len__") and not isinstance(current, str):
                current[index] = value
            else:
                setattr(target, attr, type(current)(value)
                        if isinstance(current, (bool, int)) else value)


def make_loop(scene, at_frame=1):
    """Une boucle d'attente : l'intro figée à l'image `at_frame` (la
    première : la boucle du début ; la dernière : celle de la fin, sur le
    mot posé), animée de mouvements qui reviennent tous à leur point de
    départ au bout de LOOP_SECONDS (des sinus d'un nombre entier de
    tours)."""
    freeze_at(at_frame)
    frames = round(LOOP_SECONDS * S.FPS)
    rnd = random.Random(33)
    step = 4

    def turn(f):
        return 2 * math.pi * (f - 1) / frames

    def animate(obj, path, base, offset):
        for f in range(1, frames + 2, step):
            setattr(obj, path, base + offset(turn(f)))
            obj.keyframe_insert(path, frame=f)

    # La caméra respire sur place.
    cam = scene.camera
    animate(cam, "location", cam.location.copy(),
            lambda a: Vector((0.025 * math.sin(a), 0.03 * math.sin(a),
                              0.018 * math.sin(2 * a))))
    for obj in scene.objects:
        material = obj.active_material
        name = material.name if material else ""
        if obj.type == "MESH" and name.startswith(("verre", "verre irisé",
                                                   "verre dépoli")):
            # Chaque lame oscille à peine, à son rythme (1 ou 2 tours).
            k, amp = rnd.choice((1, 2)), rnd.uniform(-0.012, 0.012)
            animate(obj, "rotation_euler", Vector(obj.rotation_euler),
                    lambda a, k=k, amp=amp: Vector((0, amp * math.sin(k * a),
                                                    0.5 * amp * math.sin(a))))
        elif name == "poussière":
            animate(obj, "location", obj.location.copy(),
                    lambda a: Vector((0.04 * math.sin(a), 0,
                                      0.05 * math.sin(a) * math.cos(a))))
    # Les bandes de couleur ondulent dans le verre, puis reviennent.
    for material in bpy.data.materials:
        if not material.node_tree:
            continue
        for node in material.node_tree.nodes:
            if node.type == "TEX_NOISE" and node.noise_dimensions == "4D":
                socket = node.inputs["W"]
                base = socket.default_value
                for f in range(1, frames + 2, step):
                    socket.default_value = base + 0.12 * math.sin(turn(f))
                    socket.keyframe_insert("default_value", frame=f)
        if material.name.startswith("arête"):
            emit = material.node_tree.nodes.get("Emission")
            if emit and emit.inputs["Strength"].default_value > 0:
                socket = emit.inputs["Strength"]
                base, k = socket.default_value, rnd.choice((1, 2, 3))
                for f in range(1, frames + 2, step):
                    socket.default_value = base * (1 + 0.3 * math.sin(k * turn(f)))
                    socket.keyframe_insert("default_value", frame=f)
    scene.frame_start, scene.frame_end = 1, frames


# L'éblouissement qui ouvre sur l'accueil, à la suite de la dernière image.
DAZZLE_SECONDS = 1.5


def make_dazzle(scene):
    """L'éblouissement : à partir de la dernière image de l'intro, la
    caméra continue d'avancer, en accélérant, vers le mot ; la lumière
    derrière lui, ses rayons dans la brume et le halo s'intensifient ; une
    exposition qui monte achève de remplir l'image d'un blanc teinté, que
    Kinos fond ensuite vers l'accueil."""
    freeze_at(S.FRAMES)
    frames = round(DAZZLE_SECONDS * S.FPS)
    step = 3

    def at(f):
        return (f - 1) / frames

    def ramp(f):
        return at(f) ** 2

    def animate_value(owner, path, values):
        for f in range(1, frames + 2, step):
            setattr(owner, path, values(f))
            owner.keyframe_insert(path, frame=f)

    # La caméra : même allure qu'à la fin de l'intro (0,23 m/s), puis
    # elle accélère vers le mot.
    cam = scene.camera
    base = cam.location.copy()
    for f in range(1, frames + 2, step):
        t = at(f) * DAZZLE_SECONDS
        cam.location = base + Vector((0, 0.23 * t + 0.35 * t * t, 0))
        cam.keyframe_insert("location", frame=f)
    # Les lumières du mot.
    for light in [o for o in scene.objects if o.type == "LIGHT"
                  and abs(o.location.y - S.K_DEPTH) < 1.5]:
        energy = light.data.energy
        animate_value(light.data, "energy",
                      lambda f, e=energy: e * (1 + 7 * ramp(f)))
    # Les lettres, plus lumineuses.
    for material in bpy.data.materials:
        if not material.node_tree:
            continue
        bsdf = material.node_tree.nodes.get("Principled BSDF")
        if material.name.startswith(("K de verre", "lettre")) and bsdf:
            socket = bsdf.inputs["Emission Strength"]
            value = socket.default_value
            for f in range(1, frames + 2, step):
                socket.default_value = value + 6 * ramp(f)
                socket.keyframe_insert("default_value", frame=f)
    # La brume s'épaissit un peu : les rayons gagnent tout le cadre.
    for material in bpy.data.materials:
        if material.name == "brume" and material.node_tree:
            for node in material.node_tree.nodes:
                if node.type == "MAP_RANGE":
                    socket = node.inputs["To Max"]
                    value = socket.default_value
                    for f in range(1, frames + 2, step):
                        socket.default_value = value * (1 + 1.5 * at(f))
                        socket.keyframe_insert("default_value", frame=f)
    # Le halo et les rayons de l'objectif.
    tree = scene.compositing_node_group
    if tree:
        for node in tree.nodes:
            if node.type == "GLARE":
                socket = node.inputs["Strength"]
                value = socket.default_value
                for f in range(1, frames + 2, step):
                    socket.default_value = value + 0.8 * ramp(f)
                    socket.keyframe_insert("default_value", frame=f)
    # L'exposition achève de remplir l'image de lumière.
    view = scene.view_settings
    for f in range(1, frames + 2, step):
        view.exposure = 4.5 * at(f) ** 3
        view.keyframe_insert("exposure", frame=f)
    scene.frame_start, scene.frame_end = 1, frames


# La plongée dans le O, à la suite de la dernière image de l'intro.
DIVE_SECONDS = 2.0
# Le creux du O, dans le repère du signe (cf. INOS) : centre et bords.
O_CENTRE = (641.19, 128.0)
O_COUNTER = [(599.57, 128.0), (682.81, 128.0), (641.19, 72.0),
             (641.19, 184.0)]


def o_world(point):
    """Un point du O dans la scène, mot posé (glissé de WORD_SHIFT)."""
    x, z = S.to_scene(point)
    return Vector((x - WORD_SHIFT, S.K_DEPTH, z))


def make_dive(scene, out):
    """La plongée : à partir de la dernière image de l'intro, la caméra
    garde son allure (0,23 m/s), s'aligne en douceur sur l'axe du O, puis
    accélère et passe à travers la lettre. Le creux du O s'allume dans la
    teinte du film, une lumière dans la lettre fait briller son biseau.
    Exporte aussi, image par image, la place du creux du O à l'écran
    (o_track.json) : Kinos y montre l'accueil."""
    import json
    from bpy_extras.object_utils import world_to_camera_view

    freeze_at(S.FRAMES)
    frames = round(DIVE_SECONDS * S.FPS)
    cam = scene.camera
    start = cam.location.copy()
    centre = o_world(O_CENTRE)
    end_y = S.K_DEPTH + 0.6

    def smooth(x):
        x = max(0.0, min(1.0, x))
        return x * x * (3 - 2 * x)

    # Avance : l'allure de la fin de l'intro, puis une accélération (un
    # cube : douce au départ, franche à l'arrivée).
    speed = 0.23
    span = end_y - start.y - speed * DIVE_SECONDS
    for f in range(1, frames + 2):
        t = (f - 1) / frames
        y = start.y + speed * DIVE_SECONDS * t + span * t ** 3
        align = smooth(t / 0.55)
        x = start.x + (centre.x - start.x) * align
        z = start.z + (centre.z - start.z) * align
        # Le regard passe du centre du mot à l'axe du O.
        look = Vector((x, max(y + 1.0, S.K_DEPTH), z)) if y > S.K_DEPTH - 0.4 \
            else Vector((centre.x * align, S.K_DEPTH, 0.0))
        aim_camera(cam, (x, y, z), look, 0.0, (f - 1) / S.FPS)

    # Le creux du O s'allume : un disque lumineux juste derrière la lettre,
    # et une lumière dans la lettre pour son biseau.
    rx = abs(o_world(O_COUNTER[1]).x - o_world(O_COUNTER[0]).x) / 2
    rz = abs(o_world(O_COUNTER[3]).z - o_world(O_COUNTER[2]).z) / 2
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=1.0, fill_type="NGON",
                                      location=(centre.x, S.K_DEPTH + 0.03, 0))
    disk = bpy.context.object
    disk.rotation_euler = (math.radians(90), 0, 0)
    disk.scale = (rx * 1.02, rz * 1.02, 1)
    mat, emit = S.emission_material("creux du O", 0.0)
    emit.inputs["Color"].default_value = tint(saturation=0.5)
    S.key(emit.inputs["Strength"], [(0, 0.0), (0.4, 0.0), (1.3, 2.2),
                                    (DIVE_SECONDS, 3.0)])
    disk.data.materials.append(mat)
    bpy.ops.object.light_add(type="POINT", location=(centre.x, S.K_DEPTH, 0))
    rim = bpy.context.object
    rim.data.shadow_soft_size = 0.05
    rim.data.color = tint(saturation=0.4)[:3]
    for seconds, energy in [(0, 0), (0.5, 0), (1.4, 6), (DIVE_SECONDS, 10)]:
        rim.data.energy = energy
        rim.data.keyframe_insert("energy", frame=S.frame(seconds))

    # La place du creux du O à l'écran, image par image (repère de l'image :
    # 0 à 1, y vers le bas) ; `null` une fois la caméra passée.
    track = []
    for f in range(1, frames + 1):
        scene.frame_set(f)
        if cam.location.y > S.K_DEPTH - 0.02:
            track.append(None)
            continue
        pts = [world_to_camera_view(scene, cam, o_world(p)) for p in O_COUNTER]
        xs = [p.x for p in pts]
        ys = [1 - p.y for p in pts]
        track.append([round((min(xs) + max(xs)) / 2, 5),
                      round((min(ys) + max(ys)) / 2, 5),
                      round((max(xs) - min(xs)) / 2, 5),
                      round((max(ys) - min(ys)) / 2, 5)])
    import os
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "o_track.json"), "w") as file:
        json.dump({"fps": S.FPS, "frames": track}, file)
    scene.frame_start, scene.frame_end = 1, frames


# La lame qui ouvre sur l'accueil, à la suite de la dernière image de
# l'intro.
BLADE_SECONDS = 1.8
BLADE_DISTANCE = 2.0  # devant la caméra (m)
BLADE_SHARE = 0.24  # largeur de la lame, part de la largeur du cadre
BLADE_LEAN = math.radians(14)  # inclinaison dans le cadre
BLADE_YAW = 0.2  # tournée sur son axe : elle accroche la lumière
# Bombée (section en ellipse) : une lentille cylindrique, qui serre le mot
# vu à travers elle ; une plaque plate ne déformait presque rien.
BLADE_THICKNESS = 0.07


def make_blade(scene, out):
    """La lame : à partir de la dernière image de l'intro, la caméra garde
    son allure (0,23 m/s) et une lame de verre bombée, inclinée, entre par
    la gauche et traverse le cadre devant elle ; ses arêtes s'allument
    dans la teinte. Exporte aussi, image par image, ses deux arêtes à
    l'écran (blade_track.json) : Kinos montre l'accueil derrière l'arête
    arrière."""
    import json
    import os
    from bpy_extras.object_utils import world_to_camera_view

    freeze_at(S.FRAMES)
    frames = round(BLADE_SECONDS * S.FPS)
    cam = scene.camera

    # La caméra continue d'avancer, sans à-coup ; le diaphragme se ferme
    # un peu : la lame, proche, reste assez nette pour que l'accueil
    # suive son arête.
    start = cam.location.copy()
    for f in (1, frames + 1):
        t = (f - 1) / S.FPS
        cam.location = start + Vector((0, 0.23 * t, 0))
        cam.keyframe_insert("location", frame=f)
    for c in fcurves_of(cam):
        for point in c.keyframe_points:
            point.interpolation = "LINEAR"
    fstop = cam.data.dof.aperture_fstop
    for seconds, value in [(0, fstop), (0.5, 11.0)]:
        cam.data.dof.aperture_fstop = value
        cam.data.dof.keyframe_insert("aperture_fstop", frame=S.frame(seconds))

    # Le cadre à la distance de la lame (repère de la caméra : elle
    # regarde vers -z).
    corners = cam.data.view_frame(scene=scene)
    half_w = max(c.x for c in corners) * BLADE_DISTANCE / -corners[0].z
    half_h = max(c.y for c in corners) * BLADE_DISTANCE / -corners[0].z
    width = 2 * half_w * BLADE_SHARE
    height = 3 * half_h

    bpy.ops.mesh.primitive_cylinder_add(vertices=128, radius=0.5, depth=1,
                                        rotation=(math.radians(90), 0, 0))
    blade = bpy.context.object
    bpy.ops.object.transform_apply(rotation=True)
    bpy.ops.object.shade_smooth()
    blade.name = "lame"
    blade.parent = cam
    blade.scale = (width, height, BLADE_THICKNESS)
    blade.rotation_euler = (0, BLADE_YAW, BLADE_LEAN)
    blade.data.materials.append(S.glass_material())

    # Ses arêtes : l'avant franche, l'arrière fine.
    strips = []
    for side, strip, peak in [(1, 0.003, 1.4), (-1, 0.0015, 0.7)]:
        mat, emit = S.emission_material(f"arête lame {side}", 0.0)
        emit.inputs["Color"].default_value = tint(saturation=0.5)
        S.key(emit.inputs["Strength"], [(0, peak * 0.4), (0.3, peak),
                                        (BLADE_SECONDS, peak)])
        bpy.ops.mesh.primitive_cube_add(size=1)
        edge = bpy.context.object
        edge.parent = blade
        edge.location = (side * (0.5 + strip / width / 2), 0, 0)
        edge.scale = (strip / width, 1.0, 0.15)
        edge.data.materials.append(mat)
        strips.append(strip)

    # La traversée : de hors champ à gauche à hors champ à droite, en
    # accélérant puis en ralentissant.
    reach = half_w + width / 2 * math.cos(BLADE_YAW) + \
        half_h * math.tan(BLADE_LEAN) + 0.1
    for f in range(1, frames + 2):
        t = (f - 1) / frames
        eased_t = 4 * t ** 3 if t < 0.5 else 1 - (-2 * t + 2) ** 3 / 2
        blade.location = (-reach + 2 * reach * eased_t, 0, -BLADE_DISTANCE)
        blade.keyframe_insert("location", frame=f)

    # Les arêtes à l'écran, image par image (repère de l'image : 0 à 1, y
    # vers le bas) : [haut x, haut y, bas x, bas y] de l'arête arrière
    # (bord extérieur de sa baguette), puis de l'arête avant.
    def edge_line(x):
        line = []
        for y in (0.5, -0.5):
            p = world_to_camera_view(scene, cam,
                                     blade.matrix_world @ Vector((x, y, 0)))
            line += [round(p.x, 5), round(1 - p.y, 5)]
        return line

    track = []
    for f in range(1, frames + 1):
        scene.frame_set(f)
        track.append(edge_line(-0.5 - strips[1] / width) +
                     edge_line(0.5 + strips[0] / width))
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "blade_track.json"), "w") as file:
        json.dump({"fps": S.FPS, "frames": track}, file)
    scene.frame_start, scene.frame_end = 1, frames


def main():
    out, frames, size = S.args()
    if "--fps" in sys.argv:
        # 60 images/s : le glissement des lettres saccade à 30.
        S.FPS = int(sys.argv[sys.argv.index("--fps") + 1])
        S.FRAMES = round(S.FPS * S.SECONDS)
    scene = S.reset()
    if concept() == "projecteurs":
        projecteurs(scene)
    elif concept() == "fusion":
        fusion(scene)
    elif concept() == "complet":
        complete(scene)
    elif concept() in ("contrejour", "v5"):
        contrejour(scene)
    elif concept() == "v6":
        imax(scene)
    else:
        anamorphose(scene)
    S.compositor(scene, flare=concept() not in ("contrejour", "v5", "v6"),
                 rays={"v5": 1.0, "v6": 0.55}.get(concept(), False),
                 rays_size=0.85 if concept() == "v6" else 0.55)
    if concept() == "v6":
        ease_out(scene.compositing_node_group, S.CLAP + 0.05)
    S.render_settings(scene, size, out)
    if "--loop" in sys.argv:
        make_loop(scene)
    elif "--tail" in sys.argv:
        make_loop(scene, at_frame=S.FRAMES)
    elif "--dazzle" in sys.argv:
        make_dazzle(scene)
    elif "--dive" in sys.argv:
        make_dive(scene, out)
    elif "--blade" in sys.argv:
        make_blade(scene, out)
    S.render(scene, out, frames)


if __name__ == "__main__":
    main()
