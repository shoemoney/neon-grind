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

☝️ Run the import twice on a fresh clone: the first pass cannot load four model images, and the second is clean. The first pass takes about 15 s on a fast PC.

## 🗺️ Where things live


<details open>
<summary><b>Folder map</b></summary>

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
| Combo rules | `game/player/tricks.gd` |
| Missions | `game/story/mission_data.gd` |
| Street jobs | `game/story/jobs.gd` |
| What the police send | `RESPONSE` in `game/ai/combat.gd` |

A mission is plain data. This is all of mission 2:

```gdscript
{"id": "m2", "title": "Paint the Town",
 "blurb": "Cover four Razorback tags.",
 "reward": 1000, "mark": "hq", "stakes": "s_m2", "steps": [
    {"say": "m2_intro", "goals": [
        {"type": "tag", "count": 4,
         "text": "Tag Razorback walls: hold [C] / (L3)"}]},
], "outro": ["m2_outro"]},
```

## 🧪 Test

```bash
game/tools/test.sh          # all suites, six at a time
JOBS=2 game/tools/test.sh   # kinder to a small machine
```


There are 12 suites. They run on a fixed clock, so a slow machine gets the same answer as a fast one. GitHub runs them on every push and pull request. Merge only when they pass.

```mermaid
%%{init: {"themeVariables": {"edgeLabelBackground": "#070814", "textColor": "#f0f6fc"}}}%%
flowchart TB
    P["📤 Push or pull request"] --> G["⬇️ Get Godot 4.7.2"] --> I["📦 Clean import, twice"]
    I --> S["🧪 test.sh, 12 suites"] --> OK{"All pass?"}
    I -->|"parse or image error"| R["❌ Red"]
    OK -->|yes| V["✅ Green"]
    OK -->|no| R
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class P,G,I,S,OK,V n
    class R p
```

## 📸 Take pictures and video

These need a display and a GPU.

```bash
game/tools/shot.sh res://tests/play.gd x.png OUTDIR=/tmp/shots SCENES=plaza,yard
game/tools/film.sh out.mp4 plaza,mega,boss 6
```

Scenes: `plaza`, `cut`, `row`, `roof`, `yard`, `heights`, `mega`, `loop`, `street`, `boss`.

## 📦 Build

Install the Godot 4.7.2 export templates, then:

```bash
game/tools/build.sh                  # Linux, Windows and macOS, into build/
game/tools/bench_mac.sh <ssh-host>   # benchmark the Mac build on another machine
```

To benchmark any build, start it with `NG_BENCH=out.txt` set.

## 🙏 One request

The hero is a real person, with his real face and a clone of his real voice. Mod the game all you like, but do not lift Jeremy out of it.

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="MAKING-OF.md"><img src="images/prev-making.svg" width="46%" alt="Previous: How It Was Made"></a>
  <a href="../README.md"><img src="images/next-readme.svg" width="46%" alt="Back to the front page"></a>
</p>
