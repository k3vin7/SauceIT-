"""Bake the Texas Fair ground colors and material weights in world XZ."""
from pathlib import Path
import json
import struct
import zlib

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parent
ORIGIN = (-960, -672)
SIZE = (1920, 1344)
GRASS = {"grass", "grass_dark", "grass_light", "lawn", "lawn_light"}
PAVERS = {"paving", "paving_dark", "paving_light", "maroon"}
SOIL = {"dirt", "dust"}
FLOORS = GRASS | PAVERS | SOIL | {"asphalt"}


def rasterize(objects):
    width, height = SIZE
    depths = np.full((height, width), -.28, dtype=np.float32)
    labels = np.zeros((height, width), dtype=np.uint8)
    names = ["grass", *sorted(FLOORS - {"grass"})]
    material_ids = {name: index for index, name in enumerate(names)}
    sample_x = np.arange(width, dtype=np.float32) + ORIGIN[0] + .5
    sample_z = np.arange(height, dtype=np.float32) + ORIGIN[1] + .5
    for obj in objects:
        if obj.type != "MESH" or obj.name.startswith(("Solid_", "Walk_", "Paint", "GrassBlades_")):
            continue
        mesh = obj.data
        materials = [material_ids.get(slot.name) if slot else None for slot in mesh.materials]
        if not any(value is not None for value in materials):
            continue
        mesh.calc_loop_triangles()
        matrix = obj.matrix_world
        for triangle in mesh.loop_triangles:
            label = materials[triangle.material_index]
            if label is None or triangle.normal.z < .64:
                continue
            vertices = [matrix @ mesh.vertices[index].co for index in triangle.vertices]
            if max(vertex.z for vertex in vertices) > .22 or min(vertex.z for vertex in vertices) < -.04:
                continue
            ax, bx, cx = (vertex.x for vertex in vertices)
            az, bz, cz = (-vertex.y for vertex in vertices)
            left = max(0, int(np.floor(min(ax, bx, cx) - ORIGIN[0])))
            right = min(width, int(np.ceil(max(ax, bx, cx) - ORIGIN[0])))
            top = max(0, int(np.floor(min(az, bz, cz) - ORIGIN[1])))
            bottom = min(height, int(np.ceil(max(az, bz, cz) - ORIGIN[1])))
            denominator = (bz-cz)*(ax-cx) + (cx-bx)*(az-cz)
            if left >= right or top >= bottom or abs(denominator) < 1e-8:
                continue
            x = sample_x[None, left:right] - cx
            z = sample_z[top:bottom, None] - cz
            a = ((bz-cz)*x + (cx-bx)*z) / denominator
            b = ((cz-az)*x + (ax-cx)*z) / denominator
            c = 1-a-b
            y = a*vertices[0].z + b*vertices[1].z + c*vertices[2].z
            cut_depth = depths[top:bottom, left:right]
            hits = (a >= -1e-5) & (b >= -1e-5) & (c >= -1e-5) & (y >= cut_depth)
            cut_depth[hits] = y[hits]
            labels[top:bottom, left:right][hits] = label
    return names, labels, depths


def soften(data):
    data = data.astype(np.float32)
    for _ in range(4):
        x = np.pad(data, ((0, 0), (1, 1), (0, 0)), mode="edge")
        y = (x[:, :-2] + 2*x[:, 1:-1] + x[:, 2:]) * .25
        y = np.pad(y, ((1, 1), (0, 0), (0, 0)), mode="edge")
        data = (y[:-2] + 2*y[1:-1] + y[2:]) * .25
    return data


def refuge_approaches():
    """Rasterize the flat connections from the four shelter doors."""
    layout = json.loads((ROOT/"RefugeApproaches.json").read_text(encoding="utf-8"))
    radius = layout["width"] / 2
    width, height = SIZE
    footprint = np.zeros((height, width), dtype=bool)
    for route in layout["paths"]:
        for (ax, az), (bx, bz) in zip(route, route[1:]):
            dx, dz = bx - ax, bz - az
            left = max(0, int(np.floor(min(ax, bx) - ORIGIN[0] - radius)))
            right = min(width, int(np.ceil(max(ax, bx) - ORIGIN[0] + radius)))
            top = max(0, int(np.floor(min(az, bz) - ORIGIN[1] - radius)))
            bottom = min(height, int(np.ceil(max(az, bz) - ORIGIN[1] + radius)))
            x = np.arange(left, right)[None, :] + ORIGIN[0] + .5 - ax
            z = np.arange(top, bottom)[:, None] + ORIGIN[1] + .5 - az
            t = np.clip((x*dx + z*dz)/(dx*dx + dz*dz), 0, 1)
            footprint[top:bottom, left:right] |= (x-t*dx)**2 + (z-t*dz)**2 <= radius**2
    return footprint


EDGE_POINTS = ((1, 0), (2, 1), (1, 2), (0, 1))
EDGE_PAIRS = {
    1: ((0, 3),), 2: ((0, 1),), 3: ((1, 3),), 4: ((1, 2),),
    5: ((0, 3), (1, 2)), 6: ((0, 2),), 7: ((2, 3),), 8: ((2, 3),),
    9: ((0, 2),), 10: ((0, 1), (2, 3)), 11: ((1, 2),),
    12: ((1, 3),), 13: ((0, 1),), 14: ((0, 3),),
}


def simplify_line(points, tolerance=.29):
    if len(points) < 3:
        return points
    start, end = points[0], points[-1]
    dx, dz = end[0] - start[0], end[1] - start[1]
    span = dx*dx + dz*dz
    distances = []
    for x, z in points[1:-1]:
        rx, rz = x-start[0], z-start[1]
        t = min(1, max(0, (rx*dx + rz*dz)/span)) if span else 0
        distances.append((rx - t*dx)**2 + (rz - t*dz)**2)
    pivot = max(range(len(distances)), key=distances.__getitem__)
    if distances[pivot] <= tolerance*tolerance:
        return [start, end]
    split = pivot + 1
    return simplify_line(points[:split + 1], tolerance)[:-1] + simplify_line(points[split:], tolerance)


def curb_lines(grass, depths):
    # Trace the half-coverage contour of the same grass samples read by the
    # shader. Use doubled grid coordinates to keep all graph keys exact.
    cells = (grass[:-1, :-1].astype(np.uint8) + 2*grass[:-1, 1:]
             + 4*grass[1:, 1:] + 8*grass[1:, :-1])
    links = {}
    for z, x in np.argwhere((cells != 0) & (cells != 15)):
        for first, second in EDGE_PAIRS[int(cells[z, x])]:
            a, b = [(int(x)*2 + EDGE_POINTS[e][0], int(z)*2 + EDGE_POINTS[e][1])
                    for e in (first, second)]
            links.setdefault(a, []).append(b)
            links.setdefault(b, []).append(a)
    lines = []
    while links:
        start = next(iter(links))
        point = start
        run = []
        while point in links:
            run.append(point)
            neighbor = links[point].pop()
            links[neighbor].remove(point)
            if not links[point]:
                del links[point]
            if not links[neighbor]:
                del links[neighbor]
            point = neighbor
        run.append(point)
        if len(run) < 7:
            continue
        points = [(ORIGIN[0] + (x+1)*.5, ORIGIN[1] + (z+1)*.5) for x, z in run]
        # The painted playing field has a flush turf edge.
        if all(369 <= x <= 515 and -344 <= z <= -254 for x, z in points):
            continue
        line = []
        for x, z in simplify_line(points):
            gx, gz = int(x - ORIGIN[0]), int(z - ORIGIN[1])
            top = float(depths[max(0,gz-1):gz+1, max(0,gx-1):gx+1].max())
            line.extend((x, round(max(0, top), 3), z))
        lines.append(line)
    return lines


def curb_clearance(lines):
    # Alpha carries the distance to the same centerlines used for the curb
    # mesh. A nonzero floor keeps importers from color-filling RGB channels.
    limit = 1.8
    width, height = SIZE
    distances = np.full((height, width), limit * limit, dtype=np.float32)
    for line in lines:
        points = list(zip(line[::3], line[2::3]))
        for (ax, az), (bx, bz) in zip(points, points[1:]):
            dx, dz = bx - ax, bz - az
            length = dx*dx + dz*dz
            if not length:
                continue
            left = max(0, int(np.floor(min(ax, bx) - ORIGIN[0] - limit)))
            right = min(width, int(np.ceil(max(ax, bx) - ORIGIN[0] + limit)))
            top = max(0, int(np.floor(min(az, bz) - ORIGIN[1] - limit)))
            bottom = min(height, int(np.ceil(max(az, bz) - ORIGIN[1] + limit)))
            x = np.arange(left, right, dtype=np.float32)[None, :] + ORIGIN[0] + .5 - ax
            z = np.arange(top, bottom, dtype=np.float32)[:, None] + ORIGIN[1] + .5 - az
            t = np.clip((x*dx + z*dz)/length, 0, 1)
            target = distances[top:bottom, left:right]
            np.minimum(target, (x-t*dx)**2 + (z-t*dz)**2, out=target)
    return np.rint(24 + np.sqrt(distances) * (231 / limit)).astype(np.uint8)


def write_png(path, data):
    def chunk(tag, payload):
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload)))
    height, width, channels = data.shape
    color_type = 6 if channels == 4 else 2
    pixels = b"".join(b"\0" + row.tobytes() for row in data)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"
                     + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(pixels, 6)) + chunk(b"IEND", b""))


def export_ground_blend(objects, palette, output_dir=ROOT):
    names, labels, depths = rasterize(objects)
    found = {names[index] for index in np.unique(labels)}
    assert len(found) > 1, "The bake must contain more than the background material"
    colors = np.array([[int(palette[name][i:i+2], 16) for i in (0, 2, 4)] for name in names], dtype=np.uint8)
    is_grass = np.array([name in GRASS for name in names])
    approach = refuge_approaches()
    cleared = approach & is_grass[labels]
    labels[cleared] = names.index("paving")
    grass = is_grass[labels]
    hard = ~grass
    weights = np.array([[255 * (name in PAVERS), 255 * (name in SOIL), 0]
                        for name in names], dtype=np.uint8)[labels]
    # Exclude turf from the blur so hard surfaces can keep their local color
    # all the way to the curb. Blue is the unblurred turf coverage.
    coverage = np.maximum(soften(hard[:, :, None]), .0001)
    ground_colors = np.clip(np.rint(soften(colors[labels] * hard[:, :, None]) / coverage), 0, 255)
    ground_weights = np.clip(np.rint(soften(weights) / coverage), 0, 255).astype(np.uint8)
    ground_weights[:, :, 2] = grass * 255
    lines = curb_lines(grass, depths)
    clearance = curb_clearance(lines)
    # Keep original wind meshes from growing back through the newly paved footprint.
    clearance[cleared] = 24
    write_png(output_dir/"Stage3_TexasFair_ground_color.png", ground_colors.astype(np.uint8))
    write_png(output_dir/"Stage3_TexasFair_ground_weights.png", np.dstack((ground_weights, clearance)))
    serialized = ",\n".join("PackedVector3Array(" + ", ".join(str(value) for value in line) + ")"
                                 for line in lines)
    (output_dir/"Stage3_TexasFair_curbs.tres").write_text(
        '[gd_resource type="Resource" format=3]\n\n[resource]\nmetadata/paths = [\n'
        + serialized + "\n]\n", encoding="utf-8")
    print(f"Texas Fair ground blend: {SIZE[0]} by {SIZE[1]}, {len(found)} swatches, {len(lines)} curb paths")


if __name__ == "__main__":
    import runpy
    palette = runpy.run_path(str(ROOT/"Stage3_TexasFair_build.py"))["PALETTE"]
    export_ground_blend(bpy.context.scene.objects, palette)
