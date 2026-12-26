#!/usr/bin/env python3
"""tools/licensed.txt is the list of the bought files a full build is made of: sha256 and file name, nothing else.
  licensed.py check            exit 1 when a file of the list is missing or different, or a bought folder holds one the list does not name
  licensed.py write [assets]   write the list anew from the bought folders (of this project, or of another assets folder)
Run `write` after remaking any bought file, commit the list, and copy the files to every machine that builds."""
import hashlib, sys
from pathlib import Path

FOLDERS = ("mocap_skate", "props_skate", "people_bought", "sfx_bought")
GAME = Path(__file__).resolve().parent.parent
LIST = GAME / "tools" / "licensed.txt"


def found(assets):
    """-> {folder/name: sha256}. Left out: what godot makes itself at import, and the notes table.csv, which no package carries."""
    out = {}
    for folder in FOLDERS:
        for f in (assets / folder).rglob("*"):
            name = f.relative_to(assets).as_posix()
            if f.is_file() and not f.name.startswith(".") and f.suffix not in (".import", ".translation", ".uid") and name != "sfx_bought/table.csv":
                out[name] = hashlib.sha256(f.read_bytes()).hexdigest()
    return out


def check(assets):
    want = dict(line.split("  ", 1)[::-1] for line in LIST.read_text().splitlines() if line)
    have = found(assets)
    bad = [f"MISSING  {n}" for n in sorted(want.keys() - have.keys())]
    bad += [f"CHANGED  {n}" for n in sorted(want.keys() & have.keys()) if want[n] != have[n]]
    bad += [f"NOT ON THE LIST  {n}" for n in sorted(have.keys() - want.keys())]
    for b in bad[:30]:
        print("  " + b)
    print(f"  {len(bad)} bought files are not as tools/licensed.txt has them" if bad else f"  {len(want)} bought files, all as listed")
    return 1 if bad or not want else 0


def write(assets):
    have = found(assets)
    empty = [f for f in FOLDERS if not any(n.startswith(f + "/") for n in have)]
    if empty:
        sys.exit(f"no files in {', '.join(empty)}: the list stays as it was")
    LIST.write_text("".join(f"{have[n]}  {n}\n" for n in sorted(have)))
    print(f"  {len(have)} files listed in {LIST.name}")


if __name__ == "__main__":
    if sys.argv[1:] == ["check"]:
        sys.exit(check(GAME / "assets"))
    elif len(sys.argv) in (2, 3) and sys.argv[1] == "write":
        write(Path(sys.argv[2]) if len(sys.argv) == 3 else GAME / "assets")
    else:
        sys.exit(__doc__)
