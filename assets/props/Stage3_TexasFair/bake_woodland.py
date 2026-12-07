"""Recover the authored park-tree positions and fill gaps in existing planting."""
import math
import os
import random
import struct
import zlib
from collections import defaultdict

import numpy as np

from export_sectors import ROOT, is_park_tree, source_scene


TRUNK = (99, 74, 60)
TILE_SIZE = 120.0
REGIONS = ((318, 37, 813, 423), (-685, -150, -315, 325),
           (-540, -476, -66, -149), (235, -457, 657, -146))
# Candidate pockets outside the mission's access lanes.
MIDWAY_PLANTERS = (
    (359, 185), (356, 218), (370, 266), (403, 176), (465, 193), (480, 223),
    (516, 200), (531, 156), (520, 252), (529, 278), (551, 264), (563, 170),
    (579, 192), (588, 214), (569, 307), (577, 325), (626, 241), (633, 266),
    (651, 313), (666, 297), (671, 265), (680, 218), (692, 193), (708, 262),
    (611, 130), (642, 125), (664, 110), (680, 95), (686, 366), (572, 381),
)

# Fill open parkland to the perimeter, then close the thinner skyline behind
# the rides with a second pass on the west/south sightlines from the plaza.
PARK_INFILL = ((-901, -614, 900, 575, 18, 11.0),
              (320, 350, 900, 568, 13, 8.5),
              (215, 164, 347, 402, 13, 8.5))


def png_pixels(path):
    with open(path, "rb") as stream:
        raw = stream.read()
    width, height, bits, kind = struct.unpack_from(">IIBB", raw, 16)
    assert bits == 8 and kind == 6
    offset = 8
    blocks = []
    while offset < len(raw):
        size, tag = struct.unpack_from(">I4s", raw, offset)
        if tag == b"IDAT":
            blocks.append(raw[offset + 8:offset + 8 + size])
        offset += size + 12
    rows = np.frombuffer(zlib.decompress(b"".join(blocks)), dtype=np.uint8).reshape(height, width * 4 + 1)
    assert not rows[:, 0].any(), "Regenerate the unfiltered fair ground raster"
    return rows[:, 1:].reshape(height, width, 4)


def authored_sites(read):
    model, binary = source_scene(os.path.join(ROOT, "Stage3_TexasFair.glb"))
    roots = []
    for node in model["nodes"]:
        if not is_park_tree(node["name"]):
            continue
        for part in model["meshes"][node["mesh"]]["primitives"]:
            attr = part["attributes"]
            vertices = read(model, binary, attr["POSITION"])
            colors = read(model, binary, attr["COLOR_0"])
            selected = (vertices[:, 1] < 0.0) & np.all(colors[:, :3] == TRUNK, axis=1)
            roots.append(vertices[selected][:, [0, 2]])
    points = np.unique(np.round(np.concatenate(roots), 4), axis=0)
    tree_sites = []
    while len(points):
        group = np.sum((points - points[0])**2, axis=1) < 3.75**2
        ring = points[group]
        points = points[~group]
        # Some tilted rings straddle ground level. Fit the partial arc.
        local = ring - ring[0]
        center = np.linalg.lstsq(2 * local, np.sum(local**2, axis=1), rcond=None)[0]
        radius = float(np.median(np.linalg.norm(local - center, axis=1)))
        assert len(ring) >= 4 and .25 < radius < 1.5, (ring, radius)
        x, z = ring[0] + center
        tree_sites.append((round(float(x), 2), round(float(z), 2), round(radius / .066, 2)))
    return tree_sites


def fill_sites(read, midway_faces):
    weights = png_pixels(os.path.join(ROOT, "Stage3_TexasFair_ground_weights.png"))
    original = authored_sites(read)
    occupied = np.array([(x, z) for x, z, _ in original], dtype=np.float32)
    rng = random.Random(17149)
    additions = []
    planters = []

    def separated(x, z, metres):
        return not (np.sum((occupied - (x, z))**2, axis=1) < metres**2).any() \
            and all((a-x)**2 + (b-z)**2 >= metres**2 for a, b, _ in additions + planters)

    props = midway_faces[(midway_faces[:, :, 1].max(axis=1) > .24)
                         & (midway_faces[:, :, 1].min(axis=1) < 2.6)][:, :, [0, 2]]
    low, high = props.min(axis=1), props.max(axis=1)

    def clear_of_props(x, z, radius):
        nearest = np.maximum(low - (x, z), (x, z) - high)
        return not (np.linalg.norm(np.maximum(nearest, 0), axis=1) < radius).any()

    for x, z in MIDWAY_PLANTERS:
        tile = weights[z + 670:z + 675, x + 958:x + 963]
        if (tile[:, :, 2] > 127).any() or not separated(x, z, 13) or not clear_of_props(x, z, 2.7):
            continue
        planters.append((x, z, round(rng.uniform(5.8, 8.3), 2)))
    for left, top, right, bottom in REGIONS:
        step = 19 if left == 318 else 27
        for a in range(left, right, step):
            for b in range(top, bottom, step):
                x, z = a + rng.randrange(2, step - 2), b + rng.randrange(2, step - 2)
                tile = weights[z + 669:z + 676, x + 957:x + 964]
                if (tile[:, :, 2] < 128).any() or (tile[:, :, 3] < 178).any():
                    continue
                if not separated(x, z, 16 if left == 318 else 20):
                    continue
                if left == 318 and not clear_of_props(x, z, 2.9):
                    continue
                additions.append((x, z, round(rng.uniform(5.3, 9.8), 2)))
    infill = fill_park(weights, original + additions + planters, clear_of_props)
    sites = []
    for source, planter in ((original, 0), (additions, 0), (planters, 1), (infill, 0)):
        for x, z, height in source:
            variant = (math.floor(x / TILE_SIZE) + math.floor(z / TILE_SIZE)) % 2
            sites.append((x, z, height, round(rng.uniform(-math.pi, math.pi), 4),
                          variant, planter))
    print(f"Fair woodland: {len(original)} recovered, {len(additions)} verge trees, "
          f"{len(planters)} plaza planters, {len(infill)} park infill trees")
    return sites


def fill_park(weights, existing, clear_of_props):
    rng = random.Random(74119)
    buckets = defaultdict(list)
    trees = []
    cell = 12
    for x, z, _ in existing:
        buckets[x // cell, z // cell].append((x, z))
    for left, top, right, bottom, step, separation in PARK_INFILL:
        for a in range(left, right - step, step):
            for b in range(top, bottom - step, step):
                x, z = a + rng.randrange(2, step - 1), b + rng.randrange(2, step - 1)
                # Keep the field, livestock pens and the west utility yard
                # open even where their authored surface is turf.
                if (369 <= x <= 515 and -344 <= z <= -254
                        or -365 <= x <= -133 and -476 <= z <= -280
                        or -668 <= x <= -489 and -165 <= z <= -66):
                    continue
                tile = weights[z + 668:z + 676, x + 956:x + 964]
                if (tile[:, :, 2] < 128).any() or (tile[:, :, 3] < 175).any():
                    continue
                bx, bz = x // cell, z // cell
                nearby = (p for dx in (-1, 0, 1) for dz in (-1, 0, 1)
                          for p in buckets.get((bx + dx, bz + dz), ()))
                if any((x - u)**2 + (z - v)**2 < separation**2 for u, v in nearby):
                    continue
                if 215 <= x <= 813 and 31 <= z <= 423 and not clear_of_props(x, z, 4.5):
                    continue
                bushes = rng.random()
                height = rng.uniform(5.1, 10.7) if bushes > .27 else rng.uniform(3.8, 6.7)
                trees.append((x, z, round(height, 2)))
                buckets[bx, bz].append((x, z))
    return trees


def write_sites(path, sites):
    values = ",\n".join(", ".join(f"{value:.6g}" for value in site) for site in sites)
    with open(path, "w", encoding="utf8", newline="\n") as output:
        output.write('[gd_resource type="Resource" format=3]\n\n[resource]\n'
                     f'metadata/sites = PackedFloat32Array(\n{values}\n)\n')
