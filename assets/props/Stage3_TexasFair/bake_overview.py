"""Bake the five sector exports into one render-only GLB and a static sun depth map.

Run after export_sectors.py with a Python installation that provides NumPy.
Use --shadows-only to rebuild the depth map with the existing tree placements.
"""

import argparse
import os
import re
import struct
import zlib

import numpy as np

from bake_woodland import fill_sites, write_sites
from export_sectors import ROOT, SHARED_LANDMARKS, Sector, source_scene


DIRECTORY = os.path.join(ROOT, "Sectors")
CELL_SIZE = 128.0
SHADOW_ORIGIN = np.array([-960.0, -672.0])
SHADOW_EXTENT = (1920, 1344)
SHADOW_TEXELS_PER_METRE = 4
SHADOW_SIZE = tuple(length * SHADOW_TEXELS_PER_METRE for length in SHADOW_EXTENT)
COVERAGE_DOWNSAMPLE = 2
COVERAGE_SIGMA_METRES = .42
# XZ projection onto the ground along the Stage 3 sun (-52°, -28°, 0°).
SUN_PROJECTION = np.array([0.367, -0.690])
HEIGHT_SCALE = 0.4
TRUNK_SWATCH = np.array([0x63, 0x4A, 0x3C], dtype=np.uint8)
COMPONENTS = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTHS = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}


def read_accessor(model, binary, index):
    accessor = model["accessors"][index]
    view = model["bufferViews"][accessor["bufferView"]]
    dtype = np.dtype(COMPONENTS[accessor["componentType"]])
    columns = WIDTHS[accessor["type"]]
    return np.ndarray(
        (accessor["count"], columns), dtype, buffer=binary,
        offset=view.get("byteOffset", 0) + accessor.get("byteOffset", 0),
        strides=(view.get("byteStride", columns * dtype.itemsize), dtype.itemsize),
    )


def world_vertices(node, vertices):
    points = vertices * np.array(node.get("scale", [1, 1, 1]), dtype=np.float32)
    quaternion = np.array(node.get("rotation", [0, 0, 0, 1]), dtype=np.float32)
    axis, w = quaternion[:3], quaternion[3]
    twice_cross = 2 * np.cross(axis, points)
    return points + w * twice_cross + np.cross(axis, twice_cross) + node.get("translation", [0, 0, 0])


def simplify(points, triangles, step):
    # Weld source seams before simplifying so adjacent swatches share the same
    # silhouette. Leave the swatch itself attached to the original triangle.
    keys = np.rint(points / step).astype(np.int32)
    _, first, mapping = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    welded = mapping[triangles]
    valid = (welded[:, 0] != welded[:, 1]) & (welded[:, 1] != welded[:, 2]) & (welded[:, 2] != welded[:, 0])
    selected = np.flatnonzero(valid)
    _, unique = np.unique(np.sort(welded[selected], axis=1), axis=0, return_index=True)
    selected = selected[np.sort(unique)]
    return points[first][welded[selected]], selected


def scene_geometry(name, include=None, *, full_detail=False):
    model, binary = source_scene(os.path.join(DIRECTORY, name + ".glb"))
    for node in model["nodes"]:
        name = node["name"]
        if include is not None and name not in include:
            continue
        if "mesh" not in node or name.startswith(("Walk_", "Solid_", "Paint", "GrassBlades_", "FairGuest_")):
            continue
        if "Aftermath" in name:
            continue
        landmark = name.startswith(("BigTex", "Refuge", "Livestock", "CottonBowlBowl", "CottonBowlExterior", "MidwayRides"))
        for primitive in model["meshes"][node["mesh"]]["primitives"]:
            attributes = primitive["attributes"]
            if "COLOR_0" not in attributes:
                continue
            points = world_vertices(node, read_accessor(model, binary, attributes["POSITION"]))
            if name == "FoodStreetArch":
                # Match texas_fair_arch.gd without moving the blue arch in the same mesh.
                scene = os.path.join(ROOT, "../../../maps/texas_fair/shared.tscn")
                with open(scene, encoding="utf8") as source:
                    entry = re.search(r"^entrance_z = ([-.\d]+)", source.read(), re.M)
                if entry:
                    points[np.abs(points[:, 2] - 339) < 2, 2] += float(entry[1]) - 339
            triangles = read_accessor(model, binary, primitive["indices"]).reshape(-1, 3)
            if full_detail:
                yield points[triangles], None
                continue
            colors = read_accessor(model, binary, attributes["COLOR_0"])[triangles[:, 0]]
            # Keep trunks and tall, narrow support poles. Their crowns and
            # roofs would otherwise appear detached near a sector boundary.
            timber = (colors[:, :3] == TRUNK_SWATCH).all(axis=1)
            spans = np.ptp(points[triangles], axis=1)
            pole = np.maximum(spans[:, 0], spans[:, 2]) < 0.45
            keep = (timber | pole) & (spans[:, 1] > 1.1)
            faces, selected = simplify(points, triangles[~keep], 0.75 if landmark else 1.6)
            yield faces, colors[~keep][selected]
            if keep.any():
                yield points[triangles[keep]], colors[keep]


def accessor(asset, data, kind, component, bounds=False):
    asset.binary.extend(b"\0" * (-len(asset.binary) % 4))
    blob = np.ascontiguousarray(data).tobytes()
    views = asset.document["bufferViews"]
    view = len(views)
    views.append({"buffer": 0, "byteOffset": len(asset.binary), "byteLength": len(blob)})
    asset.binary.extend(blob)
    entry = {"bufferView": view, "componentType": component, "count": len(data), "type": kind}
    if bounds:
        entry.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
    if component == 5121:
        entry["normalized"] = True
    entries = asset.document["accessors"]
    entries.append(entry)
    return len(entries) - 1


def add_batch(asset, name, faces, colors):
    normals = np.cross(faces[:, 1] - faces[:, 0], faces[:, 2] - faces[:, 0])
    lengths = np.linalg.norm(normals, axis=1)
    valid = lengths > 0.0001
    vertices = faces[valid].reshape(-1, 3).astype("<f4")
    vertex_normals = np.repeat(normals[valid] / lengths[valid, None], 3, axis=0).astype("<f4")
    if not len(vertices):
        return None
    # Reuse vertices on planar faces with the same normal and swatch.
    swatches = colors[valid].repeat(3, axis=0)
    vertex_keys = np.column_stack((vertices, np.round(vertex_normals, 4), swatches))
    _, first, indices = np.unique(vertex_keys, axis=0, return_index=True, return_inverse=True)
    attributes = {
        "POSITION": accessor(asset, vertices[first], "VEC3", 5126, bounds=True),
        "NORMAL": accessor(asset, vertex_normals[first], "VEC3", 5126),
        "COLOR_0": accessor(asset, swatches[first], "VEC4", 5121),
    }
    part = {"attributes": attributes, "indices": accessor(asset, indices.astype("<u4"), "SCALAR", 5125), "material": 0}
    meshes = asset.document["meshes"]
    meshes.append({"name": name, "primitives": [part]})
    nodes = asset.document["nodes"]
    nodes.append({"name": name, "mesh": len(meshes) - 1})
    return len(nodes) - 1


def bake_depth(depth, faces):
    casters = faces[(faces[:, :, 1].max(axis=1) >= 1.5)]
    projected = casters[:, :, [0, 2]] + casters[:, :, 1, None] * SUN_PROJECTION
    projected = (projected - SHADOW_ORIGIN) * SHADOW_TEXELS_PER_METRE - 0.5
    width, height = SHADOW_SIZE
    low = np.maximum(np.ceil(projected.min(axis=1)).astype(int), 0)
    high = np.minimum(np.floor(projected.max(axis=1)).astype(int), (width - 1, height - 1))
    for index in np.flatnonzero((high >= low).all(axis=1)):
        a, b, c = projected[index]
        ab, ac = b - a, c - a
        determinant = ab[0] * ac[1] - ab[1] * ac[0]
        if abs(determinant) <= 0.00001:
            continue
        x0, z0 = low[index]
        x1, z1 = high[index] + 1
        x = np.arange(x0, x1)[None, :] - a[0]
        y0, y1, y2 = casters[index, :, 1]
        # Long roof and stadium triangles can cover millions of texels.
        for row in range(z0, z1, 64):
            end = min(row + 64, z1)
            z = np.arange(row, end)[:, None] - a[1]
            u = (x * ac[1] - z * ac[0]) / determinant
            v = (ab[0] * z - ab[1] * x) / determinant
            result = y0 + u * (y1 - y0) + v * (y2 - y0)
            sample = depth[row:end, x0:x1]
            np.maximum(sample, result, out=sample, where=(u >= 0) & (v >= 0) & (u + v <= 1))


def write_gray_png(path, data, value_scale):
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload))

    with open(path, "wb") as stream:
        stream.write(b"\x89PNG\r\n\x1a\n")
        height, width = data.shape
        stream.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)))
        encoder = zlib.compressobj(9)
        for row in data:
            pixels = np.clip(np.rint(row * value_scale), 0, 255).astype(np.uint8)
            block = encoder.compress(b"\0" + pixels.tobytes())
            if block:
                stream.write(chunk(b"IDAT", block))
        stream.write(chunk(b"IDAT", encoder.flush()))
        stream.write(chunk(b"IEND", b""))


def ground_shadow_coverage(depth):
    """Compare each sub-sample against the ground before filtering the edge."""
    step = COVERAGE_DOWNSAMPLE
    coverage = np.zeros((depth.shape[0] // step, depth.shape[1] // step), dtype=np.float32)
    for z in range(step):
        for x in range(step):
            weight = np.clip((depth[z::step, x::step] - .72) / .70, 0, 1)
            coverage += weight * weight * (3 - 2 * weight) / (step * step)
    sigma = COVERAGE_SIGMA_METRES * SHADOW_TEXELS_PER_METRE / step
    radius = int(np.ceil(3 * sigma))
    offsets = np.arange(-radius, radius + 1)
    kernel = np.exp(-.5 * (offsets / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (0, 1):
        grid = np.moveaxis(coverage, axis, 0)
        padded = np.pad(grid, ((radius, radius), (0, 0)), mode="edge")
        grid.fill(0)
        for index, weight in enumerate(kernel):
            grid += weight * padded[index:index + len(grid)]
    return coverage


def bake_woodland_depth(depth, sites):
    path = os.path.join(ROOT, "Woodland", "Stage3_FairWoodland.glb")
    model, binary = source_scene(path)
    templates = {}
    for node in model["nodes"]:
        name = node["name"]
        if not name.endswith("LOD1"):
            continue
        part = model["meshes"][node["mesh"]]["primitives"][0]
        vertices = read_accessor(model, binary, part["attributes"]["POSITION"])
        indices = read_accessor(model, binary, part["indices"]).reshape(-1, 3)
        templates[int(name[8])] = vertices[indices]
    for x, z, height, yaw, variant, planter in sites:
        c, s = np.cos(yaw), np.sin(yaw)
        basis = np.array(((c, 0, -s), (0, 1, 0), (s, 0, c)), dtype=np.float32)
        width = 1.0 + .14 * np.sin(yaw * 3)
        size = (height * width, height, height * width)
        faces = ((templates[variant] * size) @ basis) + (x, .17 * planter, z)
        bake_depth(depth, faces)


FESTIVAL_ASSET = os.path.join(ROOT, "MidwayFestival", "Stage3_MidwayFestival")
WOODLAND_SITES = os.path.join(DIRECTORY, "FairWoodland.tres")


def bake_shadows(sites):
    depth = np.zeros(SHADOW_SIZE[::-1], dtype=np.float32)
    sources = [("Shared", SHARED_LANDMARKS), (FESTIVAL_ASSET, None)]
    sources.extend((f"Sector{sector}", None) for sector in range(5))
    for name, include in sources:
        for faces, _ in scene_geometry(name, include, full_detail=True):
            bake_depth(depth, faces)
        print(f"Sun depth: {os.path.basename(name)}", flush=True)
    bake_woodland_depth(depth, sites)
    write_gray_png(os.path.join(DIRECTORY, "FairSunDepth.png"), depth, 1 / HEIGHT_SCALE)
    coverage = ground_shadow_coverage(depth)
    write_gray_png(os.path.join(DIRECTORY, "FairSunCoverage.png"), coverage, 255)
    print(f"Sun depth: {SHADOW_SIZE[0]} × {SHADOW_SIZE[1]}", flush=True)
    print(f"Ground sun coverage: {coverage.shape[1]} × {coverage.shape[0]}", flush=True)


def bake():
    asset = Sector("FairOverview")
    asset.document["materials"].append({"name": "FairOverviewPalette"})
    festival_geometry = list(scene_geometry(FESTIVAL_ASSET))
    roots = []
    for sector in range(5):
        parts = list(scene_geometry(f"Sector{sector}"))
        faces = np.concatenate([part[0] for part in parts])
        colors = np.concatenate([part[1] for part in parts])
        if sector == 3:
            midway_faces = np.concatenate([faces] + [part[0] for part in festival_geometry])
            sites = fill_sites(read_accessor, midway_faces)
            write_sites(WOODLAND_SITES, sites)
        cells = np.floor(faces.mean(axis=1)[:, [0, 2]] / CELL_SIZE).astype(np.int32)
        regions, mapping = np.unique(cells, axis=0, return_inverse=True)
        children = []
        for index, (x, z) in enumerate(regions):
            selected = mapping == index
            child = add_batch(asset, f"District{sector}Cell{x:+d}_{z:+d}", faces[selected], colors[selected])
            if child is not None:
                children.append(child)
        roots.append(len(asset.document["nodes"]))
        asset.document["nodes"].append({"name": f"District{sector}", "children": children})
        print(f"District {sector}: {len(faces):,} faces in {len(children)} batches", flush=True)
    asset.write(DIRECTORY, roots)
    bake_shadows(sites)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shadows-only", action="store_true")
    if parser.parse_args().shadows_only:
        with open(WOODLAND_SITES, encoding="utf8") as source:
            values = source.read().split("PackedFloat32Array(", 1)[1].rsplit(")", 1)[0]
        sites = np.fromstring(values, sep=",").reshape(-1, 6)
        bake_shadows((x, z, height, yaw, int(variant), planter)
                     for x, z, height, yaw, variant, planter in sites)
    else:
        bake()
