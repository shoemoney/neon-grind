<p align="center"><a href="../README.md"><img src="images/dev.jpg" alt="Under the deck: ShoeMoney looks shocked in front of Chrome Heights"></a></p>

# Under the Deck

GDScript only, Godot 4.7.2, Forward+ renderer, Jolt physics at 120 steps a second.

## First run

```bash
git clone https://github.com/shoemoney/neon-grind.git
cd neon-grind
godot --headless --path game --import   # first time only
godot --headless --path game --import   # again: the first pass cannot load four model images
godot --path game
```

## Where things live

| Folder | What is in it |
|---|---|
| `game/core` | Shared state and signals (`G`), hit-stop and shake (`Juice`), `Rail`, benchmark |
| `game/player` | Skating physics, tricks, camera, characters and their animation |
| `game/world` | City builder, skate parks, landmarks, signs |
| `game/look` | Shaders, lighting, rain, particles |
| `game/ai` | Gangs, police heat, drones, traffic, boss, combat |
| `game/story` | Missions, street jobs, Legend Lines, turf, voice script |
| `game/ui` | HUD, menus, map, photo mode |
| `game/audio` | Sound engine |
| `game/tests` | Test suites, and the bot that plays the game |
| `game/tools` | Test, capture, build and asset scripts |

Parts talk through signals on `G` (`game/core/game_state.gd`). Start reading there.

## Change something

| To change | Edit |
|---|---|
| How skating feels | The constants at the top of `game/player/skater.gd` |
| Flips and grabs | `FLIPS` and `GRABS` in the same file |
| Combo rules | `game/player/tricks.gd` |
| Missions | `game/story/mission_data.gd` |
| Street jobs | `game/story/jobs.gd` |
| What the police send | `RESPONSE` in `game/ai/combat.gd` |

A mission is plain data. This is all of mission 2:

```gdscript
{"id": "m2", "title": "Paint the Town", "blurb": "Cover four Razorback tags.",
 "reward": 1000, "mark": "hq", "stakes": "s_m2", "steps": [
    {"say": "m2_intro", "goals": [{"type": "tag", "count": 4, "text": "Tag Razorback walls: hold [C] / (L3)"}]},
], "outro": ["m2_outro"]},
```

## Test

```bash
game/tools/test.sh          # all suites, six at a time
JOBS=2 game/tools/test.sh   # kinder to a small machine
```

Suites run on a fixed clock, so a slow machine gets the same answer as a fast one. GitHub runs them on every push. Merge only when they pass.

## Take pictures and video

These need a display and a GPU.

```bash
game/tools/shot.sh res://tests/play.gd x.png OUTDIR=/tmp/shots SCENES=plaza,yard
game/tools/film.sh out.mp4 plaza,mega,boss 6
```

Scenes: `plaza`, `cut`, `row`, `roof`, `yard`, `heights`, `mega`, `loop`, `street`, `boss`.

## Build

Install the Godot 4.7.2 export templates, then:

```bash
game/tools/build.sh                  # Linux, Windows and macOS, into build/
game/tools/bench_mac.sh <ssh-host>   # benchmark the Mac build on another machine
```

To benchmark any build, start it with `NG_BENCH=out.txt` set.

## One request

The hero is a real person, with his real face and a clone of his real voice. Mod the game all you like, but do not lift Jeremy out of it.
