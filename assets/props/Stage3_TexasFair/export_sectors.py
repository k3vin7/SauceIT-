"""Pack the flat Texas Fair exports into independently loadable Godot scenes."""
import base64
import json
import struct
import zlib
import os

ROOT = os.path.dirname(os.path.abspath(__file__))
SOURCE_SECTIONS = ("", "_Dressing", "_SideSpaces", "_Aftermath")
SHARED_LANDMARKS = {"Refuge", "Entrance", "BigTex", "BigTexPlaza", "EntranceFlagSupports",
                    "EntrancePennants", "FoodStreetArch", "FoodStreetLights"}
SHARED = {"ParkHorizon", "ParkGround__Wide", "Walk_ParkGround", "PaintGroundSurface",
          "PaintWalk_CottonBowlBowl"} | SHARED_LANDMARKS
PREFIXES = (
    ("Entrance", "MainGate", "BigTex", "Refuge", "FoodStreet", "EntryLoading"),
    ("Esplanade", "Water", "Exhibit", "WestApproach", "WestPromenade"),
    ("Livestock", "Barn", "Stock"),
    ("Midway",),
    ("CottonBowl", "Stadium"),
)


def region_at(x, z):
    if abs(x) <= 90 and z >= 50:
        return 0
    if x < -62 and z >= -158 and (z > 25 or x < -385):
        return 1
    if x < 0:
        return 2
    return 3 if z > 38 else 4


def is_park_tree(name):
    return name.startswith("ParkGround__") and name != "ParkGround__Wide"


def source_scene(path):
    with open(path, "rb") as stream:
        magic, version, total, header_size, header_type = struct.unpack("<4sIIII", stream.read(20))
        assert (magic, version, header_type) == (b"glTF", 2, 0x4E4F534A)
        model = json.loads(stream.read(header_size))
        length, chunk_type = struct.unpack("<II", stream.read(8))
        assert chunk_type == 0x004E4942 and stream.tell() + length == total
        return model, stream.read(length)


def mesh_region(node, model):
    name = node["name"]
    if name in SHARED or "mesh" not in node:
        return -1
    base = name.split("__")[0]
    if base.startswith(("Solid_", "Walk_", "GrassBlades_", "Ambush")):
        base = base.split("_", 1)[1]
    for region, prefixes in enumerate(PREFIXES):
        if base.startswith(prefixes):
            return region
    if "translation" in node:
        x, _, z = node["translation"]
    else:
        primitives = model["meshes"][node["mesh"]]["primitives"]
        bounds = [model["accessors"][part["attributes"]["POSITION"]] for part in primitives]
        x, z = ((min(a["min"][axis] for a in bounds) + max(a["max"][axis] for a in bounds)) / 2
                for axis in (0, 2))
    return region_at(x, z)


class Sector:
    def __init__(self, name):
        self.name = name
        self.document = {key: [] for key in ("nodes", "meshes", "accessors", "bufferViews", "materials")}
        self.binary = bytearray()

    def include(self, model, binary, nodes):
        assert not model.get("extensionsUsed") and not model.get("images")
        remapped = {key: {} for key in self.document}

        def copy(key, index):
            if index in remapped[key]:
                return remapped[key][index]
            item = model[key][index].copy()
            if key == "bufferViews":
                assert item["buffer"] == 0
                self.binary.extend(b"\0" * (-len(self.binary) % 4))
                offset = item.get("byteOffset", 0)
                item["byteOffset"] = len(self.binary)
                self.binary.extend(binary[offset:offset + item["byteLength"]])
            elif key == "accessors":
                assert "sparse" not in item
                item["bufferView"] = copy("bufferViews", item["bufferView"])
            elif key == "meshes":
                primitives = []
                for part in item["primitives"]:
                    assert not part.get("targets")
                    primitives.append({
                        **part,
                        "indices": copy("accessors", part["indices"]),
                        "material": copy("materials", part["material"]),
                        "attributes": {name: copy("accessors", accessor)
                                       for name, accessor in part["attributes"].items()},
                    })
                item["primitives"] = primitives
            elif key == "nodes":
                assert not item.get("children") and not item.get("skin")
                if "mesh" in item:
                    item["mesh"] = copy("meshes", item["mesh"])
            target = len(self.document[key])
            self.document[key].append(item)
            remapped[key][index] = target
            return target

        for index in nodes:
            copy("nodes", index)

    def write(self, directory, roots=None):
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        document = {
            **self.document,
            "asset": {"version": "2.0"},
            "scene": 0,
            "scenes": [{"name": self.name, "nodes": (
                roots if roots is not None else list(range(len(self.document["nodes"]))))}],
            "buffers": [{"byteLength": len(self.binary)}],
        }
        metadata = json.dumps(document, separators=(",", ":")).encode()
        metadata += b" " * (-len(metadata) % 4)
        with open(os.path.join(directory, self.name + ".glb"), "wb") as output:
            output.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(metadata) + len(self.binary),
                                     len(metadata), 0x4E4F534A))
            output.write(metadata)
            output.write(struct.pack("<II", len(self.binary), 0x004E4942))
            output.write(self.binary)
        print(self.name, len(document["nodes"]), len(self.binary))


def export_meadows(directory):
    os.makedirs(directory, exist_ok=True)
    source = os.path.join(ROOT, "Stage3_TexasFair_meadow.tres")
    with open(source, encoding="utf8") as stream:
        fields = dict(line.strip().split(" = ", 1) for line in stream if line.startswith("metadata/"))
    tuft_count = int(fields["metadata/tuft_count"])
    raw = zlib.decompress(base64.b64decode(json.loads(fields["metadata/sites"])))
    sites = [bytearray() for _ in range(5)]
    counts = [0] * len(sites)
    for index, (x, y, z) in enumerate(struct.iter_unpack("<fff", raw)):
        sector = region_at(x, z)
        if index < tuft_count:
            counts[sector] += 1
        sites[sector].extend(struct.pack("<fff", x, y, z))
    for sector, data in enumerate(sites):
        payload = base64.b64encode(zlib.compress(data, 6)).decode("ascii")
        with open(os.path.join(directory, f"Meadow{sector}.tres"), "w", encoding="utf8", newline="\n") as stream:
            stream.write('[gd_resource type="Resource" format=3]\n\n[resource]\n'
                         f'metadata/tuft_count = {counts[sector]}\n'
                         f'metadata/site_bytes = {len(data)}\n'
                         f'metadata/sites = "{payload}"\n')


def export_sectors():
    sectors = {index: Sector(f"Sector{index}") for index in range(5)}
    sectors[-1] = Sector("Shared")
    guests = set()
    for suffix in SOURCE_SECTIONS:
        model, binary = source_scene(os.path.join(ROOT, f"Stage3_TexasFair{suffix}.glb"))
        groups = {index: [] for index in sectors}
        for index in model["scenes"][model["scene"]]["nodes"]:
            node = model["nodes"][index]
            if is_park_tree(node["name"]):
                continue
            groups[mesh_region(node, model)].append(index)
            if node["name"].startswith("FairGuest_"):
                guests.add(int(node["name"].split("_")[1]))
        for region, nodes in groups.items():
            sectors[region].include(model, binary, nodes)
    assert guests == set(range(1, len(guests) + 1)), "Guest IDs must remain contiguous"
    sectors[-1].document["nodes"].append({"name": "FairGuestSlots", "translation": [0, len(guests), 0]})
    directory = os.path.join(ROOT, "Sectors")
    os.makedirs(directory, exist_ok=True)
    for sector in sectors.values():
        sector.write(directory)
    export_meadows(directory)


if __name__ == "__main__":
    export_sectors()
