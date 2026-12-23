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
| `game/look` | Shaders, lighting, rain, particles |
| `game/ai` | Gangs, police heat, drones, traffic, boss, combat |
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

```mermaid
flowchart LR
    subgraph one["Steps 1 to 4"]
        direction TB
        A["1 Menus"] --> B["2 Look"] --> C["3 City"] --> D["4 Skater"]
    end
    subgraph two["Steps 5 to 8"]
        direction TB
        E["5 RiderVisual"] --> F["6 CameraRig"] --> H["7 Traffic"] --> I["8 Crowd"]
    end
    subgraph three["Steps 9 to 11"]
        direction TB
        J["9 Combat"] --> K["10 Missions"] --> L["11 Hud"]
    end
    one --> two --> three
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    class A,B,C,D,E,F,H,I,J,K,L n
    classDef g fill:transparent,stroke:#26AAFF,stroke-dasharray:4
    class one,two,three g
```

And once it is running, they all talk through the hub:

```mermaid
flowchart LR
    S["🛹 Skater"] <--> G(("📡 G"))
    C["👊 Combat"] <--> G
    M["📖 Missions"] <--> G
    G --> H["🖥️ Hud"]
    G --> J["💥 Juice<br/>hit-stop, shake"]
    G --> X["🔊 Sfx<br/>sound"]
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef hub fill:#FF28AA,stroke:#ffffff,color:#ffffff,stroke-width:3px
    class S,C,M,H,J,X n
    class G hub
```

## 🛹 The skater state machine

Every move starts on the ground. The seven states in `game/player/skater.gd`, running on Jolt physics at 120 Hz. This is the main traffic, not every edge case.

```mermaid
%%{init: {"themeVariables": {"edgeLabelBackground": "#070814", "textColor": "#f0f6fc"}}}%%
flowchart TB
    G["🛹 GROUND"]
    M["MANUAL"]
    S["SKITCH"]
    A["🪂 AIR"]
    R["GRIND"]
    W["WALLRIDE"]
    X["💥 BAIL"]
    S <-->|"hang on a car"| G
    G <-->|"manual"| M
    G <-->|"ollie, land"| A
    M -->|"ollie"| A
    G -->|"catch a rail"| R
    A <-->|"rail"| R
    A <-->|"wall"| W
    A -->|"bad landing"| X
    R -->|"lose balance"| X
    M -->|"lose balance"| X
    X -->|"get up"| G
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class G,M,S,A,R,W n
    class X p
```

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


There are 32 suites. Nearly all of them run on a fixed clock, so a slow machine gets the same answer as a fast one. GitHub runs them on every pull request and on `main`, in five groups side by side. It also makes a clean import and checks that nothing private or bought slipped into the repo. Merge only when they pass.

```mermaid
%%{init: {"themeVariables": {"edgeLabelBackground": "#070814", "textColor": "#f0f6fc"}}}%%
flowchart TB
    P["📤 Pull request or main"] --> G["⬇️ Get Godot 4.7.2"] --> I["📦 Clean import, twice"]
    I --> S["🧪 Five groups, 32 suites"] --> OK{"All pass?"}
    I -->|"parse or image error"| R["❌ Red"]
    OK -->|yes| V["✅ Green"]
    OK -->|no| R
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class P,G,I,S,OK,V n
    class R p
```

## 🧾 The files that are not here

Three folders are left out of this repo on purpose:

| Folder | What goes in it | Without it |
|---|---|---|
| `game/assets/mocap_skate` | Captured skate tricks, from a bought pack | The hero uses the poses in `game/player/poses.gd` |
| `game/assets/props_skate` | Ramps, rails and boards, from a bought pack | The parks draw their own pieces. You skate on exactly the same shapes |
| `game/assets/people_bought` | People for the street and the gang, and their gestures, from bought packs | The street and the gang use our own sculpts and clips |

The licence lets us ship them inside the game but not hand them out. Everything runs without them. If you own the packs, `skate_import.py`, `parks_props.py`, `people.py` and `moves_import.py` in `game/tools` turn them into the files the game reads. The names of the packs are in the [Credits](MAKING-OF.md#-credits).

## 📸 Take pictures and video

These need a display and a GPU.

```bash
game/tools/shot.sh res://tests/play.gd x.png OUTDIR=/tmp/shots SCENES=plaza,yard
game/tools/film.sh out.mp4 plaza,mega,boss 6
game/tools/walkthrough/pictures.sh list         # every new picture in these docs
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
```

The packages land in `build/dist`, with a `SHA256SUMS.txt`. The version number comes from `config/version` in `game/project.godot` and from nowhere else. Leave `PUBLIC=1` out only if you have all three bought folders. The script stops and says so if you do not.

🍎 **Mac packages:** set `MAC_ON=<ssh-host>` to export on a Mac with Xcode. That puts the prepared graphics into the package: about 780 MB, a first launch of 40 to 60 seconds, and macOS 14 or later on Apple Silicon. Without it the package is smaller and the first launch takes minutes.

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
