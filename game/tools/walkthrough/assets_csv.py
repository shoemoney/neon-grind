#!/usr/bin/env python3
"""assets_csv.py OUT.csv   One row for every file in the bought skate packs: what it is, whether the game uses it, where, why.

    LICENSED_DIR=/folder/with/the/packs tools/walkthrough/assets_csv.py ../docs/notes/cook/neon-grind/assets.csv

LICENSED_DIR holds reallusion-skateboard/ and reallusion-skatepark/, each with raw/, the ZIP as bought and what we packed.
What is used is read from the game: player/rider_visual.gd names the clips, tools/parks_props.py and world/parks/portable.gd
the props. PARKS_CSV (file,used or rejected,where in the game,reason) overrides rows of the park pack. Files in a ZIP are "archive.zip!path".
Exits 1 if git tracks any of the packs' files.
"""
import csv, hashlib, json, os, re, subprocess, sys, zipfile
from pathlib import Path

GAME = Path(__file__).resolve().parents[2]
SRC = Path(os.environ.get("LICENSED_DIR", ""))
BOARD, PARK = "reallusion-skateboard", "reallusion-skatepark"
PICS = "docs/images/v11/"

# clip -> (where it plays, picture). Checked against the code below: an id the rider never asks for is not "used".
WHERE = {
    "ollie": ("Every plain ollie and every landing", "ollie.jpg"), "kickflip": ("Kickflip. Also the Hardflip, with half a board turn added, and the Diamond Drop, with a full one", "kickflip.jpg"), "tre_flip": ("Tre Flip", "treflip.jpg"),
    "nollie_heel": ("Heelflip, played backwards", ""), "shove": ("360 Shove-It, with an extra half turn of the board", ""),
    "bs_flip": ("Kickflip while spinning", ""), "bs_180": ("Spins without a flip", ""), "fs_5050": ("50-50 grind", "grind.jpg"),
    "fs_boardslide": ("Boardslide", ""), "manual_loop": ("Manual", "manual.jpg"), "nose_manual_loop": ("Nose Manual", ""),
    "push_loop": ("Pushing", "steer.jpg"),
    "bigspin": ("Bigspin and FS Bigspin: shove-it while spinning", ""), "bigflip": ("Big Flip: tre flip while spinning backside", ""),
    "boneless": ("Boneless: hold ollie and back, tap flip, let go", ""), "no_comply": ("No Comply: hold ollie, tap flip, let go", ""),
    "half_cab_flip": ("Halfcab Flip: kickflip in switch while spinning", ""), "fakie_flip": ("Fakie Flip: kickflip in switch", ""),
    "fakie_tre": ("Fakie Tre Flip: tre flip in switch", ""), "fs_shove": ("FS Pop Shove-It: tap to the front side, then back and flip", ""),
    "cruise_loop": ("Long rolling with no input: comes and goes over the game's own stance", ""), "stand_loop": ("Standing still for a while, both feet on the board", ""),
    "mount": ("Getting on after a respawn or at the start of a mission", ""), "dismount": ("Getting off after a mission is won", ""),
    "tic_tac": ("Turning on the spot below 2.6 m/s", ""),
}
WHY_NOT = {
    "frankenstein": "Ten seconds long, he stands still for most of it, and the board ends 44 degrees off his line: it cannot be done while rolling.",
}
LOOP_OF = {"cruise_loop": "cruise", "stand_loop": "stand"}
SOURCE_OF_LOOP = {"cruise": "cruise_loop", "stand": "stand_loop", "manual": "manual_loop", "nose_manual": "nose_manual_loop", "push": "push_loop"}
PROPS = {  # folder -> (piece, where, picture)
    "a-frame": ("a_frame", "Diamond Plaza, beside the spawn run, and Chrome Heights, by the Mega Ramp", "prop_aframe.jpg"),
    "funbox-ramp": ("funbox", "Diamond Plaza, the other side of the spawn run", "prop_funbox.jpg"),
    "quarter-pipe": ("quarter", "Diamond Plaza, both ends of the south terrace", "prop_quarter.jpg"),
    "pyramid-538857": ("pyramid", "Diamond Plaza, below the west stairs, and under the Mega Ramp gap", "prop_pyramid.jpg"),
    "rail-03": ("rail", "Across the top of the plaza pyramid", "prop_pyramid.jpg"),
    "street-skateboard": ("street", "Spare boards lying about Diamond Plaza", "prop_aframe.jpg"),
    "long-skateboard": ("long", "Spare boards in Diamond Plaza and Chrome Heights", "prop_funbox.jpg"),
}
PROP_NOT = {
    "rail-01": "One rail shape was enough: rail-03 fits on top of the pyramid.", "rail-02": "One rail shape was enough: rail-03 fits on top of the pyramid.",
    "half-pipe-538860": "The Yard already has a larger half pipe with its own rails and collision.",
    "spine-538861": "Our spines are built from the same curve as the ramps beside them, so the joins stay smooth.",
    "cruiser-skateboard": "Two kinds of spare board were enough.",
}


def rider_clips():
    """Clip ids the rider asks for by name."""
    code = (GAME / "player/rider_visual.gd").read_text()
    tables = "".join(re.findall(r"const SKATE_\w+ := \{.*?\}", code, re.S))
    calls = "\n".join(l for l in code.splitlines() if re.search(r"_skate\(|_spun\(", l))
    return set(re.findall(r'"([a-z0-9_]+)"', tables + calls))


def park_pieces():
    tool = (GAME / "tools/parks_props.py")
    parks = "\n".join(p.read_text() for p in (GAME / "world/parks").glob("*.gd"))
    if not tool.exists():
        return {}
    pieces = dict(re.findall(r'"(\w+)": \("([\w-]+)", \d', tool.read_text()))
    return {f: n for n, f in pieces.items() if f'"{n}"' in parks}


def judge(pack, name, by_pack, clips, pieces):
    """status, where, reason, picture of one file, by its path in the pack (raw/ and archive.zip! taken off)."""
    parts, base = Path(name).parts, Path(name).name
    if base == ".gitignore":
        return "used", "", "Keeps the packed clips out of git.", ""
    if name.endswith(".zip"):
        return "used", "", "The pack as bought, kept as the master copy. Its files are listed one by one below.", ""
    if pack == BOARD:
        if parts[0] == "packed":
            if base == "index.json":
                return "used", "Read by the game to find the clips", "Names, lengths and event times of the packed clips.", ""
            cid = base[:-4]
            if cid in clips:
                return "used", *[WHERE.get(cid, ("In the rider's trick table", ""))[0]], "Packed for the game by tools/skate_import.py.", WHERE.get(cid, ("", ""))[1]
            return "rejected", "", "Packed, but the rider never plays it. " + WHY_NOT.get(LOOP_OF.get(cid, cid), "Its loop is played instead."), ""
        folder = parts[2]
        cid = by_pack.get(folder, "")
        live = cid if cid in clips else SOURCE_OF_LOOP.get(cid, "")
        if base.endswith(".fbx") and len(parts) == 4:
            if live in clips:
                w = WHERE.get(live, ("", ""))
                return "used", w[0], "Source of the packed clip %s." % live, w[1]
            return "rejected", "", WHY_NOT.get(cid, "Not played."), ""
        if base.endswith(".json") or base.endswith(".ini"):
            return "rejected", "", "Export settings for the vendor's own programs. The importer reads the FBX only.", ""
        if "Dummy" in name:
            return "rejected", "", "Skin of the grey dummy in the capture. The hero wears his own.", ""
        return "rejected", "", "Skin of the board in the capture. The hero rides his own board.", ""
    prop = next((p for p in parts if p in PROPS or p in PROP_NOT), "")
    if prop in PROP_NOT:
        return "rejected", "", PROP_NOT[prop], ""
    if prop not in pieces:
        return "pending", "", "Chosen, but no park places it yet.", ""
    _, where, pic = PROPS[prop]
    if parts[0] == "Texture sets":
        return "rejected", "", "Another colour of the same board. The one that comes with the model is used.", ""
    if base.endswith(".fbx"):
        return "used", where, "Shape of the prop. Collision and rails are the game's own.", pic
    if base.endswith(".json"):
        return "rejected", "", "Export settings for the vendor's own programs.", ""
    if re.search(r"_(metallic|Metallic)\.", base) and ".fbm" in name and "textures" not in name:
        return "rejected", "", "A second metal map of the same part. One of the two goes into the bake.", ""
    return "used", where, "Baked into the shared prop texture.", pic


def parks_rows():
    """The parks owner's own notes, by the end of the file's path. Pictures stay ours: theirs are working files."""
    path = os.environ.get("PARKS_CSV")
    if not path or not Path(path).exists():
        return {}
    return {r["file"]: dict(r, status=r.get("status") or r["used or rejected"]) for r in csv.DictReader(open(path, newline=""))}


def main():
    if not (SRC / BOARD).is_dir() or not (SRC / PARK).is_dir():
        sys.exit("Set LICENSED_DIR to the folder that holds %s and %s." % (BOARD, PARK))
    clips, pieces = rider_clips(), park_pieces()
    index = json.loads((SRC / BOARD / "packed/index.json").read_text())
    by_pack = {v["name"]: k for k, v in index.items() if not k.endswith("_loop")}
    over = parks_rows()
    rows, seen = [], {}
    for pack in (BOARD, PARK):
        files = sorted(p for p in (SRC / pack).rglob("*") if p.is_file())
        files.sort(key=lambda p: (p.suffix == ".zip", "packed" in p.parts, str(p)))
        for p in files:
            name = str(p.relative_to(SRC / pack))
            inner = name.removeprefix("raw/")
            todo = [(name, inner, hashlib.sha1(p.read_bytes()).hexdigest())]
            if p.suffix == ".zip":
                z = zipfile.ZipFile(p)
                todo += [(f"{name}!{i.filename}", i.filename, hashlib.sha1(z.read(i)).hexdigest()) for i in sorted(z.infolist(), key=lambda i: i.filename) if not i.is_dir()]
            for shown, path, digest in todo:
                status, where, why, pic = judge(pack, path, by_pack, clips, pieces)
                r = next((r for f, r in over.items() if pack == PARK and ("/" + path).endswith("/" + f)), None)
                if r:
                    status, where, why = r["status"], r["where in the game"] or where, r["reason"] or why
                twin = seen.get((pack, digest))
                if twin:
                    why = ("Duplicate of %s, which is the copy in use." if status == "used" else "Duplicate of %s. ") % twin + ("" if status == "used" else why)
                else:
                    seen[(pack, digest)] = shown
                rows.append([pack, shown, status, where, why.strip(), PICS + pic if pic and "/" not in pic else pic])
    out = Path(sys.argv[1])
    with open(out, "w", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["pack", "file", "status", "where in the game", "reason", "picture"])
        w.writerows(rows)
    count = {}
    for r in rows:
        count[(r[0], r[2])] = count.get((r[0], r[2]), 0) + 1
    print(len(rows), "rows,", sum("Duplicate" in r[4] for r in rows), "duplicates;", ", ".join(f"{k[0]} {k[1]}: {v}" for k, v in sorted(count.items())))
    # nothing bought may be tracked: by place, by kind, and by content
    tracked = subprocess.run(["git", "ls-files", "-s"], cwd=GAME.parent, capture_output=True, text=True).stdout.splitlines()
    names = [l.split("\t", 1)[1] for l in tracked]
    bad = [n for n in names if re.search(r"(mocap_skate|props_skate)/(?!\.gitignore$)|\.fbx$|\.iMotion", n)]
    sizes = {len(p.read_bytes()) for pack in (BOARD, PARK) for p in (SRC / pack).rglob("*") if p.is_file() and p.name != ".gitignore"}
    digests = {d for (_, d), n in seen.items() if not n.endswith(".gitignore")}
    for n in names:
        q = GAME.parent / n
        if q.is_file() and q.stat().st_size in sizes and hashlib.sha1(q.read_bytes()).hexdigest() in digests:
            bad.append(n)
    print("tracked by git:", ", ".join(sorted(set(bad))) if bad else "none of it")
    return 1 if bad else 0


sys.exit(main())
