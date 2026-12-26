<p align="center"><a href="../README.md"><img src="images/dev.jpg" alt="Under the deck: ShoeMoney looks shocked in front of Chrome Heights"></a></p>

<p align="center">⬅️ <a href="MAKING-OF.md">How It Was Made</a> &nbsp;·&nbsp; 🏠 <a href="../README.md">Front page</a></p>

# 🔧 Under the Deck

GDScript only, Godot 4.7.2, Forward+ renderer, Jolt physics at 120 steps a second.

## 🚀 First run

```bash
git clone https://github.com/shoemoney/neon-grind.git
cd neon-grind
godot --headless --path game --import
godot --headless --path game --import   # yes, twice
godot --path game
```

☝️ Run the import twice on a fresh clone. In Godot 4.7.2 the first pass over an empty project can crash after its work is done. The second is clean. The very first start of the game then prepares its graphics for a while, once.

## 🗺️ Where things live


<details open>
<summary><b>Folder map</b></summary>

| Folder | What is in it |
|---|---|
| `game/core` | Shared state and signals (`G`), hit-stop and slow motion (`Juice`), `Rail`, the first-start rehearsal, benchmark |
| `game/player` | Skating physics, tricks, falls, camera, characters, the crew and their animation |
| `game/world` | City builder, buildings, shops, signs. `world/parks` has the skate parks, one file per place, and the secrets |
| `game/look` | Shaders, lighting, rain, particles, the mirror in the wet streets |
| `game/ai` | Gangs and their gear, police heat, drones, traffic, boss, combat, the crowd at the skate spots |
| `game/story` | Missions, street jobs, runs, raids, dailies, Legend Lines, turf, shop goods, hot money, the ending, voice script |
| `game/intro` | The opening film: `film.gd` is the machine, each `cut_*.gd` is one version of the film |
| `game/ui` | HUD, menus, map, key bindings, hints, photo mode |
| `game/audio` | Sound engine, mixer, and the recordings the sounds are cut from |
| `game/assets` | Models, textures, motion clips, music, voices. Credits sit next to the files |
| `game/tests` | Test suites, and the bot that plays the game |
| `game/tools` | Test, capture, build and asset scripts |

</details>

## 📡 Boot order and the signal hub


Parts talk through 26 signals on `G` (`game/core/game_state.gd`). Start reading there.

`game/main.gd` builds the game in this order:

<p align="center"><img src="images/diagrams/boot-order.png" width="777" alt="Boot order in 11 steps: Menus, Look, City, Skater, RiderVisual, CameraRig, Traffic, Crowd, Combat, Missions, Hud"></p>

And once it is running, they all talk through the hub:

<p align="center"><img src="images/diagrams/hub.png" width="508" alt="Skater, Combat and Missions talk both ways with the hub G. G feeds Hud, Juice for hit-stop and shake, and Sfx for sound"></p>

## 🛹 The skater state machine

Every move starts on the ground. The seven states in `game/player/skater.gd`, running on Jolt physics at 120 Hz. This is the main traffic, not every edge case.

<p align="center"><img src="images/diagrams/skater-states.png" width="560" alt="The skater states: ground, manual, skitch, air, grind, wallride and bail, and what leads from one to the next"></p>

## ✏️ Change something

| To change | Edit |
|---|---|
| How skating feels | The constants at the top of `game/player/skater.gd` |
| Flips and grabs | `FLIPS` and `GRABS` in the same file |
| Which captured move plays for a trick | `game/player/skate_clip.gd` and `game/player/rider_visual.gd` |
| Combo rules | `game/player/tricks.gd` |
| Missions | `game/story/mission_data.gd` |
| Street jobs | `game/story/jobs.gd` |
| Dailies | `POOL` in `game/story/dailies.gd` |
| Secrets | `LIST` in `game/world/parks/secrets.gd` |
| Shop prices | Upgrades: `shop_items()` in `game/story/missions.gd`. Boards, prints and HQ: `game/story/hustle_goods.gd` |
| What a Razorback wears | `LOOKS` in `game/player/crew.gd` |
| What tells a gunner from a brute | `ROLE` and the role functions (`_fists`, `_guns`, `_walls`, `_wheels`, `_police`) in `game/ai/gear.gd` |
| Where the crowd stands, and what it does | `SPOTS`, `SIT`, `STAND` and `NEWS` in `game/ai/audience.gd` |
| The riding tips while it loads | `HOW` in `game/ui/loader.gd` |
| Default keys and buttons | The input map in `game/project.godot`. The menu lists them from `ROWS` in `game/ui/bindings.gd` |
| The intro | Which cut plays: the `extends` line of `game/intro/intro.gd`. Its shots and words: `SHOTS` and `LINES` in that `cut_*.gd` |
| What the police send | `RESPONSE` in `game/ai/combat.gd` |

A mission is plain data. This is all of mission 2:

```gdscript
{"id": "m2", "title": "Paint the Town", "blurb": "Cover four Razorback tags, then skate until the whole Plaza flips.",
 "reward": 1000, "combo": 6000, "mark": "north_gate", "stakes": "s_m2", "steps": [
    {"say": "m2_intro", "aside": 0.22, "goals": [{"type": "tag", "count": 4, "walls": [11, 10, 8, 9],
        "text": "Tag Razorback walls: hold [C] / (L3) as you roll past"}]},
    {"say": "m2_sign", "line_up": true, "finale": "walls", "goals": [{"type": "bank", "score": 2500, "rail": true,
        "text": "Sign it: one big combo turns the Plaza blue"}]},
], "outro": ["m2_outro"]},
```

## 🧪 Test

```bash
game/tools/test.sh          # all suites, six at a time
JOBS=2 game/tools/test.sh   # kinder to a small machine
```


There are 50 suites. Nearly all of them run on a fixed clock, so a slow machine gets the same answer as a fast one. GitHub runs them on every pull request and on `main`, in five groups side by side. It also makes a clean import and checks that nothing private or bought slipped into the repo. Merge only when they pass.

<p align="center"><img src="images/diagrams/checks.png" width="400" alt="A pull request or a push to main gets Godot 4.7.2, imports twice, runs all suites in five groups, and is green only when all pass"></p>

## 🧾 The files that are not here

Three folders are left out of this repo on purpose:

| Folder | What goes in it | Without it |
|---|---|---|
| `game/assets/mocap_skate` | Captured skate tricks, from a bought pack | The hero uses the poses in `game/player/poses.gd` |
| `game/assets/props_skate` | Ramps, rails and boards, from a bought pack | The parks draw their own pieces. You skate on exactly the same shapes |
| `game/assets/people_bought` | People for the street, the gang and the crowd, their gestures and what they hold or sit on, from bought packs | They all use our own sculpts and clips, and the crowd stands |

The licence lets us ship them inside the game but not hand them out. Everything runs without them. If you own the packs, `skate_import.py`, `parks_props.py`, `people.py` and `moves_import.py` in `game/tools` turn them into the files the game reads. The names of the packs are in the [Credits](MAKING-OF.md#-credits).

## 📸 Take pictures and video

These need a display and a GPU.

```bash
game/tools/shot.sh res://tests/play.gd x.png OUTDIR=/tmp/shots SCENES=plaza,yard
game/tools/film.sh out.mp4 plaza,mega,boss 6
game/tools/walkthrough/pictures.sh list         # the pictures it knows how to take
game/tools/walkthrough/pictures.sh crown.jpg    # take one of them again
game/tools/walkthrough/walkthrough.sh all       # film, narrate and cut the walkthrough
```

Scenes: `plaza`, `cut`, `row`, `roof`, `yard`, `heights`, `mega`, `loop`, `street`, `boss`, `first`, `flood`, `tag`, `repo`, `shop`, `map`, `photo`.

## 📦 Build

Install the Godot 4.7.2 export templates (editor: **Editor > Manage Export Templates**), then:

```bash
PUBLIC=1 game/tools/build.sh                    # all three, without the bought files: what a clone can build
PUBLIC=1 game/tools/build.sh linux              # only one of linux, windows, macos
game/tools/smoke.sh build/dist/<package> 5      # start it five times, play, quit, count bad exits
game/tools/starts.sh build/dist/<linux package>   # release day: 20 cold starts
```

The packages land in `build/dist`, with a `SHA256SUMS.txt`. The version number comes from `config/version` in `game/project.godot` and from nowhere else. Leave `PUBLIC=1` out only if you have all three bought folders. The script stops and says so if you do not.

A full build also stops unless the bought files match `game/tools/licensed.txt`. After remaking one: `python3 game/tools/licensed.py write`.

🍎 **Mac packages:** set `MAC_ON=<ssh-host>` to export on a Mac with Xcode. That puts the prepared graphics into the package: about 780 MB, a first launch of 19 to 37 seconds (the figures in the build script), and macOS 14 or later on Apple Silicon. Without it the package is smaller and the first launch takes 100 to 165 seconds.

A few switches, set in the environment:

| Switch | Does |
|---|---|
| `NG_NOSAVE=1` | Never touches your save. For test runs, so it also leaves the mouse alone and skips the intro |
| `NG_BENCH=out.txt` | Runs the benchmark and writes the result there |
| `NG_INTRO=skate` | Shows another cut of the intro: `skate`, `flare` or `story` |
| `NG_PEOPLE=0` | Leaves the bought people out |
| `NG_LOADLOG=1` | Prints how long each step of loading took |

`game/tools/bench_mac.sh <ssh-host>` runs the benchmark of the finished Mac package on another machine.

## 🙏 One request

The hero is a real person, with his real face and a clone of his real voice. Mod the game all you like, but do not lift Jeremy out of it.

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="MAKING-OF.md"><img src="images/prev-making.svg" width="46%" alt="Previous: How It Was Made"></a>
  <a href="../README.md"><img src="images/next-readme.svg" width="46%" alt="Back to the front page"></a>
</p>
