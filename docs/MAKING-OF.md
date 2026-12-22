<p align="center"><a href="../README.md"><img src="images/making.jpg" alt="How it was made: ShoeMoney looks shocked in front of Razorback graffiti"></a></p>

<p align="center">⬅️ <a href="PLAY.md">How to Play</a> &nbsp;·&nbsp; 🏠 <a href="../README.md">Front page</a> &nbsp;·&nbsp; <a href="DEVELOP.md">Under the Deck</a> ➡️</p>

# 🎬 How It Was Made

One prompt asked for skateboarding, gangsters and cyberpunk in one game, with ShoeMoney as the hero. A team of AI agents built it, then other companies' AI models reviewed it, and they were not gentle. 🔪

## 📊 The numbers


| What | How much |
|---|---|
| Engine | Godot 4.7.2 |
| Code | 100 GDScript files, more than 32,700 lines |
| Models | 16 |
| Test suites | 12, run on every push |
| Voiced lines | 80, with Jeremy's cloned voice as the hero |
| Music | 6 tracks |

## 🧩 How the work was split

Each agent owned one part: skating, characters, city, skate parks, look, combat, missions, menus or sound. Two agents never edited the same file. One coordinator joined the parts, ran the tests and handed out the next round of fixes.


- **The hero** began as pictures of Jeremy, became a 3D sculpt, and was then rigged in Blender. His skating poses are driven by code.
- **The city** is built by code when the game loads.
- **A bot plays the game.** It skates through each district and takes the screenshots, which is how most ugly things were caught.

The parts stay out of each other's way by talking through one signal hub called `G`.

```mermaid
flowchart LR
    S["🛹 Skater"] <--> G(("📡 G<br/>signal hub"))
    W["🌃 City, traffic,<br/>crowd"] <--> G
    C["👊 Combat<br/>and heat"] <--> G
    M["📖 Missions"] <--> G
    G --> H["🖥️ HUD and menus"]
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef hub fill:#FF28AA,stroke:#ffffff,color:#ffffff,stroke-width:3px
    class S,W,C,M,H n
    class G hub
```

## ⚖️ The jury

```mermaid
flowchart LR
    B["🔨 Build"] --> P["🤖 Bot plays it<br/>and takes pictures"]
    P --> J["⚖️ Fresh jury<br/>scores it blind"]
    J --> F["🩹 Fix what<br/>they named"]
    F --> B
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class B,P,F n
    class J p
```

After each round, fresh models from several companies scored screenshots, and some also watched video. They were not told who made the game or what earlier rounds had scored.


| Round | Seats | Median score out of 10 |
|---|---|---|
| 1 | 2 | 5.9 |
| 2 | 6 | 7.15 |
| 3 | 5 | 6.8 |
| 4 | 8 | 6.65 |
| 5 | 8 | 6.5 |

The panel changed between rounds, so small moves mean little. The honest summary: it got better once, then stopped at "good".

<details>
<summary><b>Final round, category by category</b></summary>

| Final round | Score |
|---|---|
| Performance | 8.0 |
| Gameplay depth | 7.55 |
| Level design | 6.9 |
| Movement | 6.8 |
| Lighting | 6.6 |
| HUD | 6.5 |
| Combat | 6.2 |
| World art | 6.15 |
| Animation | 5.45 |
| Character models | 5.0 |

</details>


The goal was game of the year. No juror gave it that. Animation and characters are the weak spots, so the next version is being built around real motion capture and new character sculpts.

## 🏎️ Speed

Average frames per second on a Mac Studio (M3 Ultra) at 1920 x 928, High quality:


| Place | FPS |
|---|---|
| Boss fight | 281 |
| Chrome Heights | 262 |
| The Cut | 251 |
| Shoe HQ | 249 |
| Neon Row | 248 |
| Diamond Plaza | 231 |
| Razorback Yard | 204 |

The slowest single frame took 14.8 ms. That is a very fast computer, and an ordinary gaming PC has not been measured yet.

## 💥 Things that went wrong

- The first jury was shown a menu test scene with a stand-in dummy in it. The jury noticed the dummy.
- **Healing flashed the screen red**, as if medicine hurt.
- One pose made street characters look like they were stuck in a T-pose. They were dodging.
- The first special effect of each kind froze the game for up to 0.7 seconds. They are now all warmed up behind the loading screen.

Want to poke at the insides? Go [Under the Deck](DEVELOP.md).

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="PLAY.md"><img src="images/prev-play.svg" width="46%" alt="Previous: How to Play"></a>
  <a href="DEVELOP.md"><img src="images/next-develop.svg" width="46%" alt="Next: Under the Deck"></a>
</p>
