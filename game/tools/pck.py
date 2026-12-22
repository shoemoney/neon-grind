#!/usr/bin/env python3
"""Reads what is inside a finished build. Works on a .pck, on a Linux or Windows binary with the pack built in, and on the macOS .zip.
  pck.py list  <build> [n]             the n largest files (default 30), then the total per folder
  pck.py check <build> <version> <licensed: 1 or 0>   exit 1 if something is missing that must be there, or there that must not be"""
import collections, io, re, struct, sys, zipfile

LICENSED = {"assets/mocap_skate/": "assets/mocap_skate/index.json", "assets/props_skate/": "assets/props_skate/pieces.res",
            "assets/people_bought/": "assets/people_bought/people.json"}
PRIVATE = re.compile(rb"/home/[a-z]\w+/|/data/Projects|/tmp/claude|/Users/[a-z]\w+/|\b192\.168\.\d+\.\d+")


def open_pack(path):
    """-> (file, start of the pack, other file names in the archive)"""
    if zipfile.is_zipfile(path) and path.endswith(".zip"):
        z = zipfile.ZipFile(path)
        names = z.namelist()
        packs = [n for n in names if n.endswith(".pck")]
        if len(packs) != 1:
            sys.exit(f"{path}: expected one .pck inside, found {packs}")
        return io.BytesIO(z.read(packs[0])), 0, names
    f = open(path, "rb")
    if f.read(4) == b"GDPC":
        return f, 0, []
    f.seek(-12, 2)
    end = f.tell()
    size, magic = struct.unpack("<Q4s", f.read(12))
    if magic != b"GDPC":
        sys.exit(f"{path}: no game data inside")
    return f, end - size, []


def entries(f, at):
    f.seek(at)
    magic, fmt, *_ver, flags, base = struct.unpack("<4s5IQ", f.read(32))
    if magic != b"GDPC" or fmt not in (2, 3, 4):
        sys.exit(f"unknown pack format {fmt}")
    if flags & 1:
        sys.exit("the pack is encrypted")
    if flags & 2:
        base += at
    if fmt >= 3:
        f.seek(at + struct.unpack("<Q", f.read(8))[0])
    else:
        f.seek(64, 1)
    out = {}
    for _ in range(struct.unpack("<I", f.read(4))[0]):
        n = struct.unpack("<I", f.read(4))[0]
        name = f.read(n).rstrip(b"\0").decode().removeprefix("res://")
        off, size = struct.unpack("<QQ", f.read(16))
        f.seek(20, 1)
        out[name] = (base + off, size)
    return out


def listing(path, n):
    files = entries(*open_pack(path)[:2])
    for name, (_, size) in sorted(files.items(), key=lambda kv: -kv[1][1])[:n]:
        print(f"{size / 1e6:8.2f} MB  {re.sub(r'-[0-9a-f]{32}', '', name)}")
    kinds = collections.Counter()
    for name, (_, size) in files.items():
        kinds[name.rsplit(".", 1)[-1] if "." in name else "?"] += size
    print(f"\n{len(files)} files, {sum(s for _, s in files.values()) / 1e6:.1f} MB:  " + "  ".join(f"{k} {v / 1e6:.1f}" for k, v in kinds.most_common(12)))


def check(path, version, licensed):
    f, at, outside = open_pack(path)
    files = entries(f, at)
    bad = []
    settings = files.get("project.binary")
    if not settings:
        bad.append("project.binary is missing")
    else:
        f.seek(settings[0])
        raw = f.read(settings[1])
        key = raw.find(b"application/config/version")
        if version.encode() not in raw[key:key + 64]:
            bad.append(f"the game inside does not call itself {version}")
    for need in ("main.tscn.remap", "assets/models/hero.glb.import"):
        if need not in files:
            bad.append(f"{need} is missing")
    for folder, proof in LICENSED.items():
        inside = [n for n in files if n.startswith(folder)]
        if licensed and proof not in files and proof + ".remap" not in files:
            bad.append(f"{folder} is missing: this build would fall back to the public pieces")
        if not licensed and inside:
            bad.append(f"PUBLIC build holds licensed files: {inside[:3]}")
        loose = [n for n in outside if folder.split("/")[1] in n]
        if loose:
            bad.append(f"licensed files lie loose next to the game: {loose[:3]}")
    for name in files:
        if name.startswith(("tests/", "tools/")) or name.endswith((".fbx", ".bvh", ".npz", ".blend")):
            bad.append(f"{name} does not belong in a release")
    for name, (off, size) in files.items():
        f.seek(off)
        hit = PRIVATE.search(f.read(size))
        if hit:
            bad.append(f"private path in {name}: {hit[0].decode()}")
    for b in bad[:20]:
        print("  BAD", b)
    print(f"  {len(files)} files inside, version {version}, licensed files {'in' if licensed else 'left out'}" if not bad else f"  {len(bad)} problems")
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "list":
        listing(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 30)
    elif len(sys.argv) == 5 and sys.argv[1] == "check":
        sys.exit(check(sys.argv[2], sys.argv[3], sys.argv[4] == "1"))
    else:
        sys.exit(__doc__)
