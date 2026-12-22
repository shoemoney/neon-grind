<p align="center"><a href="docs/PLAY.md"><img src="docs/images/hero.jpg" alt="ShoeMoney with his hands on his face, mouth wide open, next to himself grinding a neon rail with a chrome arm"></a></p>

<p align="center">
  <a href="https://github.com/shoemoney/neon-grind/actions/workflows/tests.yml"><img src="https://github.com/shoemoney/neon-grind/actions/workflows/tests.yml/badge.svg" alt="Test suites status"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases"><img src="https://img.shields.io/github/v/release/shoemoney/neon-grind?color=FF28AA&labelColor=070814" alt="Latest release"></a>
  <a href="https://godotengine.org/download/archive/4.7.2-stable/"><img src="https://img.shields.io/badge/Godot-4.7.2-26AAFF?logo=godotengine&logoColor=white&labelColor=070814" alt="Built with Godot 4.7.2"></a>
  <a href="#-quick-start"><img src="https://img.shields.io/badge/Windows%20%7C%20macOS%20%7C%20Linux-26AAFF?labelColor=070814" alt="Runs on Windows, macOS and Linux"></a>
</p>

# ShoeMoney: Neon Grind

**Dallas, 2089. You are bald, you have a chrome arm, and you brought a skateboard.** 🛹<br>
Skate a big wet city, bash the Razorbacks, lose the drones. All in one combo.


<p align="center">
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.exe"><img src="docs/images/dl-windows.svg" width="31%" alt="Download for Windows, 232 MB"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.zip"><img src="docs/images/dl-mac.svg" width="31%" alt="Download for Mac, 183 MB zip"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.x86_64"><img src="docs/images/dl-linux.svg" width="31%" alt="Download for Linux, 196 MB"></a>
</p>

<p align="center">Not code-signed, so your computer complains once. <a href="docs/INSTALL.md">Install</a> shows the way past.</p>


> 😖 **Pain:** "I just want to skate a big city and cause a little trouble. Every game makes me pick one."
>
> ✨ **Potential:** what if one combo ran from a kickflip into a gang brawl, then lost the drones that saw you?
>
> ✅ **Proof:** 204 to 281 fps average by place (Mac Studio M3 Ultra, 1920x928, High). On Linux, one line:
>
> ```bash
> curl -fLO \
>   https://github.com/shoemoney/neon-grind/releases/latest/download/NeonGrind.x86_64 &&
> chmod +x NeonGrind.x86_64 &&
> ./NeonGrind.x86_64
> ```

<p align="center"><img src="docs/images/grind.gif" width="80%" alt="ShoeMoney flips onto a curved glowing rail in Diamond Plaza and grinds it as the combo counter climbs"></p>

<p align="center"><img src="docs/images/ticker.svg" width="100%" alt="Scrolling neon sign: kickflip, grind, bash, lose the drones, bank it"></p>

Neon Grind is an open-district skating game with a crime problem. String kickflips into a 480 metre neon rail, hang off the back of a moving limo and bash a Razorback into next week, if your thumbs are up to it. Baron Voss runs the town. He would rather you did not.


> 🟢 **Status:** 1.0 is playable. Read the [Known issues](docs/PLAY.md#-known-issues-in-10).

<table align="center">
  <tr>
    <td align="center">🤔&nbsp;<a href="#-why-neon-grind">Why</a></td>
    <td align="center">🎒&nbsp;<a href="#-what-is-in-it">What&nbsp;is&nbsp;in&nbsp;it</a></td>
  </tr>
  <tr>
    <td align="center">🔁&nbsp;<a href="#-the-combo-loop">Combo&nbsp;loop</a></td>
    <td align="center">🚀&nbsp;<a href="#-quick-start">Quick&nbsp;start</a></td>
  </tr>
  <tr>
    <td align="center">🎮&nbsp;<a href="#-controls">Controls</a></td>
    <td align="center">🧭&nbsp;<a href="#-roadmap">Roadmap</a></td>
  </tr>
  <tr>
    <td align="center">🔧&nbsp;<a href="#-build-from-source">Build&nbsp;it</a></td>
    <td align="center">📖&nbsp;<a href="docs/PLAY.md">How&nbsp;to&nbsp;Play</a></td>
  </tr>
  <tr>
    <td align="center">🎬&nbsp;<a href="docs/MAKING-OF.md">How&nbsp;It&nbsp;Was&nbsp;Made</a></td>
  </tr>
</table>

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

## 🤔 Why Neon Grind


| You want to | Here you get |
|---|---|
| 🛹 Keep a line going | Manuals and reverts join one ramp or rail to the next |
| 🌃 Go where you like | Five districts, seven landmarks, and a 480 metre rail above the streets |
| 👊 Start something | Razorback crews, a chrome arm and a gun that fires coins |
| 🚓 Get chased | Five levels of police heat, lost by staying out of sight |
| 📖 Have a reason | 12 missions, 80 voiced lines and a boss on a flying throne |
| 🧍 Play someone specific | A bald man from Dallas, with his real face and a clone of his real voice |

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

## 🎒 What is in it

<p align="center"><img src="docs/images/card-skate.svg" width="100%" alt="More than 300 rails. Every single one wants your trucks."></p>

### 🛹 Skate

Flips, tweakable grabs, grinds, manuals, reverts, lip stalls, wallrides and spine transfers. **Chrome Heights** has a Mega Ramp with distance markers. You will want them.


<p align="center"><img src="docs/images/megadrop.gif" width="80%" alt="Dropping the Mega Ramp in Chrome Heights, flying past the distance markers"></p>

<p align="center"><img src="docs/images/card-roam.svg" width="100%" alt="Five districts, seven landmarks, live traffic, a lot of rain"></p>

### 🌃 Roam

Live traffic, pedestrians and rain. **The Cut** is a storm drain with excellent transitions.

<table>
  <tr>
    <td width="50%"><img src="docs/images/cut.gif" alt="Skating the drainage channel called The Cut and grinding a ramp edge"><br><b>The Cut.</b> Pump the walls.</td>
    <td width="50%"><img src="docs/images/mega.jpg" alt="High over Chrome Heights in the middle of the Mega Ramp jump"><br><b>Chrome Heights.</b> Voss lives up here.</td>
  </tr>
</table>

<p align="center"><img src="docs/images/card-scrap.svg" width="100%" alt="Five heat stars, then a boss on a flying throne"></p>

### 👊 Scrap

Razorbacks, a coin blaster and police who take it personally. **Baron Voss** never takes the stairs.


<table>
  <tr>
    <td width="50%"><img src="docs/images/fight.gif" alt="A fight with Razorbacks on hoverboards in their yard"><br><b>Razorback Yard.</b> They were here first. They will not be here last.</td>
    <td width="50%"><img src="docs/images/boss.gif" alt="Skating around the arena while Baron Voss hovers overhead on his flying throne"><br><b>Baron Voss.</b> Three phases, one throne.</td>
  </tr>
</table>

<p align="center"><img src="docs/images/card-story.svg" width="100%" alt="12 missions with 80 voiced lines"></p>

### 📖 Story and hustle


| Side | What you get |
|---|---|
| 📖 **Story** | 12 missions with 80 voiced lines |
| 💰 **Hustle** | Six kinds of street job, 12 Legend Lines, 30 hidden logos, turf to own and upgrades to buy |
| 📸 **Show off** | Photo mode, from the pause menu |

<p align="center"><img src="docs/images/map.jpg" width="80%" alt="The in-game map with the mission list"></p>

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

## 🔁 The combo loop

```mermaid
%%{init: {"themeVariables": {"edgeLabelBackground": "#070814", "textColor": "#f0f6fc"}}}%%
flowchart TB
    T["🛹 Land a trick"] --> K{"Keep<br/>moving?"}
    K -->|"new trick: x goes up"| T
    K -->|"0.7 s, no trick"| B["🏦 Bank it"]
    K -->|"bail"| L["💥 All gone"]
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class T,K n
    class B,L p
```

Manuals and reverts join one rail or ramp to the next. The multiplier counts each trick twice at most, so mix them up. Roll for 0.7 seconds without a trick and the combo banks. Every 100 points you bank is **$1**, and dollars buy upgrades. The fine print is in [Combos and money](docs/PLAY.md#-combos-and-money).

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

## 🚀 Quick start

1. 📥 Grab a build with the [download buttons](#shoemoney-neon-grind) at the top. [Install](docs/INSTALL.md) has the steps.
2. 🎬 Pick **New Game**. The first mission teaches you the basics while Della insults you.
3. 🧠 Remember the buttons below. Everything else can wait.

## 🎮 Controls


| | ⌨️ Keyboard | 🎮 Gamepad |
|---|---|---|
| Push and steer | WASD | Left stick |
| Ollie (hold, then let go) | Space | A |
| Flip, in the air | J | X |
| Grind, near a rail | L | Y |
| Manual, revert | Ctrl | RB |
| Boost | Shift | RT |
| Bash | E or left click | none in 1.0 |

<details>
<summary>🕹️ <b>Every other button</b></summary>

| Action | Keyboard and mouse | Gamepad |
|---|---|---|
| Grab | K | B |
| Overclock | Q | LB |
| Coin blaster | F or right click | LT |
| Skitch, tag a wall, interact (hold) | C | L3 |
| Respawn | R | R3 |
| Map and missions | Tab | Back |
| Pause | Esc | Start |

</details>

The full trick list and mission guide are in [How to Play](docs/PLAY.md).

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

## 🧭 Roadmap


| State | What |
|---|---|
| ✅ Done | 1.0: five districts, 12 missions, combat, police heat and a boss, on Windows, macOS and Linux |
| 🔨 In progress | Next version: real motion capture, new character models, better fights, new sound, a gamepad button for Bash |
| ⬜ Planned | **No person has play-tested it by hand yet.** Planned: that, a measurement on an ordinary gaming PC, a run through the Windows install steps |

## 🔧 Build from source

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/), then:

```bash
git clone https://github.com/shoemoney/neon-grind.git
cd neon-grind
godot --headless --path game --import
godot --headless --path game --import   # yes, twice
godot --path game
```

☝️ A fresh clone needs the import twice because the first pass cannot load four model images; the second is clean.

More in [Under the Deck](docs/DEVELOP.md).

<p align="center"><img src="docs/images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center"><a href="docs/INSTALL.md"><img src="docs/images/footer.jpg" alt="ShoeMoney points at the words Go Skate. The Razorbacks are not going to bash themselves."></a></p>

<p align="center">🛹 <b>Made in a very wet version of Dallas.</b> 🌧️<br>No rails were harmed. Several were ground extremely hard.</p>

<p align="center"><a href="#shoemoney-neon-grind">⬆️ Back up top</a></p>
