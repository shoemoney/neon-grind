#!/usr/bin/env python3
"""facts.py   Counts everything the docs and the walkthrough take for granted, from the code and assets as they are now. Prints JSON.

facts.py --script   Holds script.json against them: which lines to rewrite and record again. Exits 1 if there are any."""
import json, re, subprocess, sys
from pathlib import Path

G = Path(__file__).resolve().parents[2]


def text(p):
    return (G / p).read_text()


def tracked(pattern):
    r = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", pattern], cwd=G, capture_output=True, text=True).stdout.split("\n")
    return [G / f for f in r if f and (G / f).exists()]


code = tracked("*.gd")
missions = [m for m in re.findall(r'\{"id": "(m\d+)", "title": "([^"]+)", "blurb": "[^"]*", "reward": (\d+)', text("story/mission_data.gd"))]
state = text("core/game_state.gd")
combat = text("ai/combat.gd")
music = [p.stem for p in (G / "assets/music").glob("*.ogg")]
facts = {
    "version": re.search(r'config/version="([^"]+)"', text("project.godot"))[1],
    "gd_files": len(code), "gd_lines": sum(len(p.read_text().splitlines()) for p in code),
    "suites": len([p for p in tracked("tests/test_*.gd")]),
    "models": len([p for p in tracked("assets/models/*.glb")]) , "voiced_lines": len([l for l in json.loads(text("story/lines.json")) if (G / f"assets/vo/{l['id']}.mp3").exists()]),
    "music_tracks": len({m.split("_")[0] for m in music}), "music_stems": len(music),
    "sounds": len([p for p in tracked("assets/sfx/*") if p.suffix in (".wav", ".ogg", ".mp3")]),
    "mocap_clips": len([p for p in tracked("assets/mocap/*.res")]),
    "signals": len(re.findall(r"^signal ", state, re.M)), "missions": [[t, int(r)] for _, t, r in missions],
    "response": re.search(r"const RESPONSE := (.+)", combat)[1], "unseen_seconds": float(re.search(r"const GRACE := ([\d.]+)", combat)[1]),
    "secrets": len(re.findall(r'^\t\{"id":', text("world/parks/secrets.gd"), re.M)), "secret_cash": int(re.search(r"SECRET_CASH := (\d+)", text("story/missions.gd"))[1]),
    "logos": len(re.findall(r"Vector3\(", re.search(r"const LOGOS.*?\n\]", text("story/mission_data.gd"), re.S)[0])),
    "legend_lines": len(re.findall(r'^\t\{"name":', text("story/legends.gd"), re.M)), "gaps": len(re.findall(r'\{"name":', re.search(r"var _gaps.*?\n\]", text("story/missions.gd"), re.S)[0])),
    "job_types": len(re.search(r"const TYPES: Array\[String\] = \[(.*?)\]", text("story/jobs.gd"))[1].split(",")),
    "settings_tabs": re.findall(r'"(\w+)"', re.search(r"const TABS: PackedStringArray = \[(.*?)\]", text("ui/menus.gd"))[1]),
    "boot_order": re.findall(r"^\t(\w+) = \w+\.new\(\)$", re.search(r"func _ready.*?\nfunc ", text("main.gd"), re.S)[0], re.M),
    "folders": sorted(str(p.relative_to(G)) for p in G.iterdir() if p.is_dir() and p.name not in (".godot", "shots")),
}
KEYS = {4194325: "Shift", 4194326: "Ctrl", 4194306: "Tab", 4194305: "Esc", 32: "Space"}
PAD = ["A", "B", "X", "Y"]
for name, block in re.findall(r"^(\w+)=\{(.*?)^\}", text("project.godot").split("[input]", 1)[1], re.S | re.M):
    key = re.search(r'"physical_keycode":(\d+)', block)
    pad = re.search(r'InputEventJoypadButton.*?"button_index":(\d+)', block)
    if key:
        facts["key_" + name] = KEYS.get(int(key[1]), chr(int(key[1])) if int(key[1]) < 128 else key[1])
    if pad and int(pad[1]) < 4:
        facts["pad_" + name] = PAD[int(pad[1])]
response = json.loads(facts["response"])
story, menus, skater = text("story/missions.gd"), text("ui/menus.gd"), text("player/skater.gd")
pay = re.search(r"func combo_cash.*?\n\n", state, re.S)
costs = {n: int(c) for n, c in re.findall(r'\["\w+", "([^"]+)", "[^"]*", (\d+)\]', story)}
facts |= {
    "response_1": response[1], "response_5": response[5], "mission_count": len(missions),
    "kickflip_points": int(re.search(r'"": \["Kickflip", "kickflip", [\d.]+, (\d+)', skater)[1]),
    "mega_deck": round(float(re.search(r'mark\("mega_top", Vector3\([^,]+, ([\d.]+)', text("world/parks/heights.gd"))[1])),
    "grind_refill": float(re.search(r"_recharge \+= delta \* \(([\d.]+) if", combat)[1]), "pay_grows": bool(pay) or "sum / 100" in text("player/tricks.gd"),
    "ranks": [re.findall(r'"([^"]+)"', re.search(r"const RANKS.*", text("story/jobs.gd"))[0])[i] for i in (0, -1)],
    "dailies": len(re.search(r"const POOL: Array = \[\n(.*?)\n\]", text("story/dailies.gd"), re.S)[1].split("\t],")) - (1 if text("story/dailies.gd").count("\t],\n]") else 0),
    "logo_bonus": int(re.search(r"G\.add_money\((\d+)\)\n[^\n]*Every diamond logo", story)[1]), "couplings": int(re.search(r"COUPLING CUT  %d/(\d)", text("ai/boss.gd"))[1]),
    "platforms": sorted(re.findall(r'^name="(\w+)"', text("export_presets.cfg"), re.M)), "first_buy": min(costs, key=costs.get),
    "flood_mission": next((m[0] for m in re.findall(r'"title": "([^"]+)"(.*?)"outro"', text("story/mission_data.gd"), re.S) if '"flood": true' in m[1]), None),
    "streak_step": float(re.search(r"const STEP := ([\d.]+)", text("story/hustle_run.gd"))[1]), "rent": "Rent collected" in text("story/turf.gd"),
    "raid_kinds": len(re.search(r"const KINDS: Array\[String\] = \[(.*?)\]", text("story/hustle_raids.gd"))[1].split(",")),
    "gold_board": next(iter(re.findall(r'"id": "gold", "name": "([^"]+)"', text("story/hustle_goods.gd"))), None),
}
if sys.argv[1:] == ["--script"]:
    script, bad = json.loads((Path(__file__).parent / "script.json").read_text()), 0
    for line in (l for c in script["chapters"] for l in c["lines"]):
        for k, v in line.get("facts", {}).items():
            if facts.get(k) != v:
                bad += 1
                print(f"RECORD AGAIN {line['id']}: {k} is {facts.get(k)!r} in the game, {v!r} in the script. \"{line['text']}\"")
    print("the script agrees with the code" if not bad else f"{bad} facts have moved")
    sys.exit(1 if bad else 0)
print(json.dumps(facts, indent=1))
