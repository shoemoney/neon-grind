#!/usr/bin/env python3
"""Reads what is inside a finished build. Works on a .pck, on a Linux or Windows binary with the pack built in, and on the macOS .zip.
  pck.py list  <build> [n]             the n largest files (default 30), then the total per folder
  pck.py names <build>                 every file in the pack, under the name of the project file it was made from, with its size
  pck.py diff  <old build> <new build> what the new one holds more and less, by folder, then the largest changes file by file
  pck.py check <build> <version> <licensed: 1 or 0>   exit 1 if something is missing that must be there, or there that must not be
  pck.py deep  <build> <game folder it was made from> [engine template]   exit 1 on a private path, a key or a raw source file anywhere in it, packed
         parts opened as well, on a file that comes from nothing git or a bought folder holds, and on 2 GB or more. Needs Python 3.14."""
import collections, hashlib, io, json, os, re, struct, subprocess, sys, zipfile

LICENSED = {"assets/mocap_skate/": "assets/mocap_skate/index.json", "assets/props_skate/": "assets/props_skate/pieces.res",
            "assets/people_bought/": "assets/people_bought/people.json", "assets/sfx_bought/": "assets/sfx_bought/ollie_1.wav"}
PRIVATE = re.compile(rb"/home/[a-z]\w+/|/data/Projects|/tmp/claude|/Users/[a-z]\w+/|\b192\.168\.\d+\.\d+")
# [what to look for, the whole of it]: finding the short piece first is what makes this quick
SECRETS = [(n, re.compile(r)) for n, r in [
    (b"/home/", rb"/home/[a-z]\w+/"), (b"/data/", rb"/data/[A-Za-z][\w.-]{2,}/"), (b"/tmp/", rb"/tmp/(?:claude|ng_)[\w-]*"), (b"/Users/", rb"/Users/[a-z]\w+/"),
    (b"192.168.", rb"192\.168\.\d+\.\d+"), (b".ts.net", rb"\.ts\.net\b"), (b"@shoemoney.com", rb"@shoemoney\.com"),
    (b"sk-", rb"sk-(?:ant|proj|or|svcacct)-[\w-]{16,}|sk-[A-Za-z0-9]{32,}"), (b"sk_", rb"sk_[A-Za-z0-9]{32,}"), (b"github_pat_", rb"github_pat_\w{30,}"),
    *[(b"gh%c_" % c, rb"gh[pousr]_[A-Za-z0-9]{30,}") for c in b"pousr"], (b"r8_", rb"r8_[A-Za-z0-9]{30,}"), (b"hf_", rb"hf_[A-Za-z0-9]{30,}"),
    (b"xai-", rb"xai-[A-Za-z0-9]{30,}"), (b"AIza", rb"AIza[\w-]{35}"), (b"AKIA", rb"AKIA[0-9A-Z]{16}"), (b"pplx-", rb"pplx-[A-Za-z0-9]{30,}"),
    (b"eyJhbGci", rb"eyJhbGci[\w-]{10,}\."), (b"xoxb-", rb"xoxb-[\w-]{20,}"), (b"xoxp-", rb"xoxp-[\w-]{20,}"), (b"PRIVATE KEY", rb"PRIVATE KEY-----")]]
RAW = {b"Kaydara FBX Binary": "FBX", b"; FBX 7": "FBX", b"PXR-USDC": "USD", b"#usda 1": "USD", b"BLENDER-v": "Blender", b"HIERARCHY\nROOT": "BVH"}
RAW_NAMES = (".fbx", ".usd", ".usda", ".usdc", ".usdz", ".bvh", ".blend", ".npz", ".psd", ".flac", ".m4a", ".mov", ".mp4", ".imotion", ".iavatar", ".gltf", ".glb")
FRAME = b"\x28\xb5\x2f\xfd" # a zstd frame: scripts, scenes, pictures and baked shaders are packed with it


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


def sources(path):
    """-> {project file: bytes it takes in the pack}: imported and remapped files count for the file they were made from"""
    f, at, _ = open_pack(path)
    files = entries(f, at)
    owner = {}
    for name, (off, size) in files.items():
        if name.endswith((".import", ".remap")):
            f.seek(off)
            for target in re.findall(rb'res://([^"\n]+)"', f.read(size)):
                owner.setdefault(target.decode(), name.rsplit(".", 1)[0])
    out = collections.Counter()
    for name, (_, size) in files.items():
        base = name.rsplit(".", 1)[0] if name.endswith((".import", ".remap")) else name
        base = owner.get(base, base)
        if base.startswith(".godot/") and "shader" in base:
            base = "(baked shaders)/" + base.split("/", 2)[-1]
        out[base] += size
    return out


def names(path):
    for name, size in sorted(sources(path).items()):
        print(f"{size:>10}  {name}")


def diff(old, new):
    a, b = sources(old), sources(new)
    def folder(n):
        p = n.split("/")
        return "/".join(p[:2]) if p[0] == "assets" and len(p) > 2 else p[0] if len(p) > 1 else "(top)"
    groups = collections.defaultdict(lambda: [0, 0])
    for side, files in enumerate((a, b)):
        for n, size in files.items():
            groups[folder(n)][side] += size
    print(f"{'folder':32}{'old MB':>9}{'new MB':>9}{'change':>9}")
    for k, (x, y) in sorted(groups.items(), key=lambda kv: kv[1][0] - kv[1][1]):
        print(f"{k:32}{x / 1e6:9.1f}{y / 1e6:9.1f}{(y - x) / 1e6:+9.1f}")
    print(f"{'all':32}{sum(a.values()) / 1e6:9.1f}{sum(b.values()) / 1e6:9.1f}{(sum(b.values()) - sum(a.values())) / 1e6:+9.1f}")
    for title, rows in (("new", [(b[n], n) for n in b.keys() - a.keys()]), ("gone", [(a[n], n) for n in a.keys() - b.keys()]),
                        ("grown or shrunk", [(b[n] - a[n], n) for n in a.keys() & b.keys() if b[n] != a[n]])):
        print(f"\n{title}: {len(rows)} files, {sum(s for s, _ in rows) / 1e6:+.1f} MB")
        for size, n in sorted(rows, key=lambda r: -abs(r[0]))[:40]:
            print(f"{size / 1e6:+9.2f}  {n}")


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
        if licensed and not any(proof + end in files for end in ("", ".remap", ".import")):
            bad.append(f"{folder} is missing: this build would fall back to the public pieces")
        if not licensed and inside:
            bad.append(f"PUBLIC build holds licensed files: {inside[:3]}")
        loose = [n for n in outside if folder.split("/")[1] in n]
        if loose:
            bad.append(f"licensed files lie loose next to the game: {loose[:3]}")
    cast = files.get("assets/people_bought/people.json")
    if licensed and cast:
        f.seek(cast[0])
        for who in json.loads(f.read(cast[1])):
            if f"assets/people_bought/{who}.scn" not in files and f"assets/people_bought/{who}.scn.remap" not in files:
                bad.append(f"{who} is named in people.json but the body is not inside")
    for name in files:
        if name.startswith("assets/sfx_bought/table"):
            bad.append(f"{name}: the notes on the bought recordings do not belong in a release")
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


def secrets(raw):
    out = set()
    for needle, whole in SECRETS:
        at = raw.find(needle)
        while at >= 0:
            hit = whole.match(raw, at)
            if hit:
                out.add(hit[0])
            at = raw.find(needle, at + 1)
    return out


def opened(raw, depth=0):
    """-> the bytes, then everything packed inside them"""
    from compression import zstd
    yield raw
    if raw[:4] == b"RSCC": # Godot's packed scenes: many frames that only make sense in one piece
        _, block, total = struct.unpack("<3I", raw[4:16])
        n = (total + block - 1) // block if total % block else total // block + 1 # there is always a last, shorter one
        sizes = struct.unpack(f"<{n}I", raw[16:16 + 4 * n])
        at, whole = 16 + 4 * n, []
        for size in sizes:
            whole.append(zstd.decompress(raw[at:at + size]) if size else b"")
            at += size
        whole = b"".join(whole)
        if len(whole) < total:
            raise ValueError(f"unpacked {len(whole)} of {total} bytes")
        yield from opened(whole[:total], depth + 1)
        return
    at = raw.find(FRAME)
    while at >= 0 and depth < 4:
        step = 4
        try:
            d = zstd.ZstdDecompressor()
            part = d.decompress(memoryview(raw)[at:])
            if d.eof:
                step = len(raw) - at - len(d.unused_data)
                yield from opened(part, depth + 1)
        except zstd.ZstdError:
            pass # four bytes that only look like one
        at = raw.find(FRAME, at + step)


def deep(path, game, template):
    bad, notes = [], collections.Counter()
    if os.path.getsize(path) >= 2 ** 31:
        bad.append(f"{os.path.getsize(path) / 1e9:.2f} GB: GitHub takes files below 2 GB")
    f, at, outside = open_pack(path)
    files = entries(f, at)
    # where may a file come from: what git holds, and the bought folders
    here = set(subprocess.run(["git", "-C", game, "ls-files", "."], check=True, capture_output=True, text=True).stdout.split("\n"))
    for folder in LICENSED:
        for top, _, names in os.walk(os.path.join(game, folder)):
            here |= {os.path.relpath(os.path.join(top, n), game) for n in names}
    by_sum = {hashlib.md5(("res://" + n).encode()).hexdigest(): n for n in here}
    own = {"project.binary", ".godot/global_script_class_cache.cfg", ".godot/uid_cache.bin", ".godot/extension_list.cfg"}
    raw_bytes = seen = 0
    for name, (off, size) in sorted(files.items()):
        base = re.sub(r"\.(remap|import|gdc)$", lambda m: ".gd" if m[1] == "gdc" else "", name)
        key = re.search(r"-([0-9a-f]{32})[.-]|export-([0-9a-f]{32})-", name)
        source = base if base in here else by_sum.get((key[1] or key[2]) if key else "")
        if not source and name.startswith(".godot/") and "shader" in name:
            source = "baked shaders"
        if not source and name not in own:
            bad.append(f"{name} comes from no file of the project")
        if name.lower().endswith(RAW_NAMES):
            bad.append(f"raw source file {name}")
        f.seek(off)
        raw = f.read(size)
        raw_bytes += size
        try:
            for part in opened(raw):
                seen += len(part)
                for hit in secrets(part):
                    bad.append(f"{name}: {hit[:24].decode(errors='replace')}...")
                for mark, kind in RAW.items():
                    if mark in part:
                        bad.append(f"{name}: a raw {kind} file inside")
        except (ValueError, struct.error) as e:
            bad.append(f"{name}: could not be opened ({e})")
        notes[os.path.splitext(name)[1]] += 1
    # the program round the pack: whatever the engine's own template holds as well is not ours
    ours = set()
    if zipfile.is_zipfile(path) and path.endswith(".zip"):
        z = zipfile.ZipFile(path)
        for n in z.namelist():
            if not n.endswith(".pck"):
                ours |= {(n, h) for h in secrets(z.read(n))}
                if n.lower().endswith(RAW_NAMES):
                    bad.append(f"raw source file {n} next to the pack")
    else:
        f.seek(0)
        ours |= {("program", h) for h in secrets(f.read(at))}
    known = b""
    if template:
        if zipfile.is_zipfile(template):
            z = zipfile.ZipFile(template)
            known = b"".join(z.read(n) for n in z.namelist() if "/MacOS/" in n)
        else:
            known = open(template, "rb").read()
    bad += [f"{n}: {h[:24].decode(errors='replace')}..." for n, h in sorted(ours) if h not in known]
    for b in bad[:30]:
        print("  BAD", b)
    print(f"  {len(files)} files, {raw_bytes / 1e6:.0f} MB, {seen / 1e6:.0f} MB with everything unpacked: " + (f"{len(bad)} problems" if bad else "no private path, no key, no raw file, every file has its source"))
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "list":
        listing(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 30)
    elif len(sys.argv) == 3 and sys.argv[1] == "names":
        names(sys.argv[2])
    elif len(sys.argv) == 4 and sys.argv[1] == "diff":
        diff(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 5 and sys.argv[1] == "check":
        sys.exit(check(sys.argv[2], sys.argv[3], sys.argv[4] == "1"))
    elif len(sys.argv) in (4, 5) and sys.argv[1] == "deep":
        sys.exit(deep(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) == 5 else ""))
    else:
        sys.exit(__doc__)
