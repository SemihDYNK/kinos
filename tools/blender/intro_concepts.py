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
      --concept anamorphose|projecteurs|fusion --out /chemin/ --size 640x360 \\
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

ARRIVE = 4.0  # anamorphose : la caméra au point de vue exact
EYE = S.K_DEPTH - S.REST  # profondeur de ce point de vue
OPENED = 0.42


def concept():
    argv = sys.argv
    return argv[argv.index("--concept") + 1] if "--concept" in argv \
        else "anamorphose"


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

def smoked_glass(name):
    """Un verre fumé, satiné sous un vernis brillant : un faisceau s'étale
    sur ses faces, et ses biseaux en accrochent un reflet net. Il s'allume
    au clap."""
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
          [(0, 0.0), (S.CLAP - 0.01, 0.0), (S.CLAP + 0.04, 2.5),
           (S.CLAP + 0.8, 1.0)])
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


def main():
    out, frames, size = S.args()
    scene = S.reset()
    if concept() == "projecteurs":
        projecteurs(scene)
    elif concept() == "fusion":
        fusion(scene)
    else:
        anamorphose(scene)
    S.compositor(scene)
    S.render_settings(scene, size, out)
    S.render(scene, out, frames)


if __name__ == "__main__":
    main()
