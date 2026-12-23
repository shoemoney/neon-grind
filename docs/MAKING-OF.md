<p align="center"><a href="../README.md"><img src="images/making.jpg" alt="How it was made: ShoeMoney looks shocked in front of Razorback graffiti"></a></p>

<p align="center">⬅️ <a href="PLAY.md">How to Play</a> &nbsp;·&nbsp; 🏠 <a href="../README.md">Front page</a> &nbsp;·&nbsp; <a href="DEVELOP.md">Under the Deck</a> ➡️</p>

# 🎬 How It Was Made

One prompt asked for skateboarding, gangsters and cyberpunk in one game, with ShoeMoney as the hero. A team of AI agents built it. Then AI models from several companies looked at every version and said what was wrong with it. They were not gentle. 🔪

📊 [Numbers](#-the-numbers) · 🧩 [The work](#-how-the-work-was-split) · 🔎 [The harsh part](#-the-harsh-part) · 🔨 [What was rebuilt](#-what-was-rebuilt-and-why) · ⏱ [Speed](#-speed) · 💥 [What went wrong](#-things-that-went-wrong) · 🙏 [Credits](#-credits)

## 📊 The numbers


| What | In 1.0 | In 1.1 |
|---|---|---|
| Engine | Godot 4.7.2 | Godot 4.7.2 |
| Code | 100 GDScript files, 32,700 lines | 274 files, more than 107,000 lines |
| Models | 16 | 32 |
| Captured moves | 0 | 85 free clips in this repo. In the downloads also 26 bought skate tricks and 45 moves for sitting, strolling and talking |
| Test suites | 12 | 32 |
| Voiced lines | 80 | 117. The hero is Jeremy himself on 18 of them, and his cloned voice on the rest |
| Music | 6 tracks | The same 6, cut into 18 layers that follow the action, plus scores for the films |
| Sound files | 88 | 509, cut from 202 real recordings and some synthesis |

## 🧩 How the work was split

Each agent owned one part: skating, characters, city, skate parks, look, combat, missions, menus or sound. Two agents never edited the same file. One coordinator joined the parts, ran the tests and handed out the next round of fixes. For 1.1 there were about 16 of them at once, in one folder, each holding a list of files nobody else could touch.


- **The hero** began as pictures of Jeremy Schoemaker, became a 3D sculpt, and was then rigged in Blender. In 1.0 his skating poses were driven by code. In 1.1 a real skater does the pushing, popping, flipping and grinding, and code does what nobody recorded: grabs, wallrides and landing on his face.
- **The Razorbacks** are 36 people put together from parts: one body, another head, one wardrobe. In the downloads some of them, and most people in the street, are bought characters.
- **The city** is built by code when the game loads.
- **A bot plays the game.** It skates through each district and takes the screenshots, which is how most ugly things were caught. A second bot plays the late game at three skill levels, from slow to annoying.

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

## 🔎 The harsh part

```mermaid
flowchart LR
    B["🔨 Build"] --> P["🤖 Bot plays it<br/>and films it"]
    P --> J["🔎 Fresh eyes say<br/>what is wrong"]
    J --> F["🩹 Fix what<br/>they named"]
    F --> B
    classDef n fill:#070814,stroke:#26AAFF,color:#ffffff,stroke-width:3px
    classDef p fill:#070814,stroke:#FF28AA,color:#ffffff,stroke-width:3px
    class B,P,F n
    class J p
```

After each round a bot plays the same scenes. AI models from several companies get the pictures and the film. They are not told who made it, what changed or what anyone said before. The pictures come from fixed moments, so nobody can pick the flattering ones.

### The scores

For 1.1 there were eight rounds, judged by nine AI models from outside, who saw only film and pictures. The goal was written down first: **10 out of 10**. We did not get there.

| Round | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|
| Overall, out of 10 | 6.9 | 6.9 | 6.8 | 7.1 | 7.1 | 7.0 | 7.2 | 7.1 |

That is a 7. It moved a little, then it stood still. Version 1.0 ended at 6.5 with an earlier panel. In the last round the game's own style and the depth of play came out best, at 8.0. The character models came out worst at 6.0, then animation at 6.2. Nobody called it a game of the year. The ten stays the goal for a later version.

The small print:

- Each round score is the middle one of the nine. In round 1 only seven could be reached.
- A second panel saw the film of round 1 too. It was harsher and gave it 6.5.
- One of the nine comes from the same model family as the builders. Leave it out and round 8 is 7.05.

### The complaints

The score tells you where you are. The list of complaints tells you what to do. Some favourites:

> "...its systems ambition outruns its stiff animation, low-detail characters and empty flat plazas..."
>
> "...fights you can barely read."

And on the villain's throne:

> "...assembled from flat-shaded geometric primitives."

He has a different throne now.

These are machines looking at films. No person has played 1.1 from start to finish by hand yet. That is the next test, and the one that counts.

## 🔨 What was rebuilt, and why

Every change below started as a complaint.

| They said | So we |
|---|---|
| 🕺 "Stiff" | Swapped poses made by code for captured moves. First free clips for walking, fighting and falling, then a bought pack of real skate tricks |
| 🧍 Characters like mannequins | Rebuilt the cast: new gang, new police, new people in the street. ShoeMoney got pores, stubble, separate fingers and eyes that move |
| 👯 The same thug six times | 36 Razorbacks in black leather and pink, dealt out like cards, so twins only turn up when the deck is empty |
| 🤕 A fall like a falling plank | Eight kinds of fall with weight, picked by what hit him and how fast he was |
| 🔊 "Grating sound design" | Threw out most of the computer-made sounds and cut new ones from field recordings |
| 💡 Boss effects that turn the screen white | Turned the glow down and drew the warnings on the floor instead |
| 🏗️ Empty plazas | Rebuilt every park with more to hit on the way, and gave each district its own look |
| 👊 Fights nobody can read | Enemies wait at a distance, the one whose turn it is gets an outline, and gold and red mean one thing each |
| 💬 Dialogue sitting on the combo | Moved the talking to the top of the screen and wrote a test that fails if they touch again |
| 🎥 A camera inside a wall | Taught it to go round walls and people, and filmed test routes that fail when it does not |

## ⏱ Speed

1.1 draws a lot more than 1.0, so the old numbers do not count any more. The finished 1.1 build has not been measured yet, and neither has an ordinary gaming PC. If yours stutters, go to Settings > Display > Quality and pick Medium.

What did get quicker: a first start on a Mac took nearly three minutes, because macOS built every shader on the spot. Now most of that work is inside the download. That is also why the Mac file is so big. Expect 40 to 60 seconds for a first start, once.

## 💥 Things that went wrong

**In 1.0**

- The first reviewers were shown a menu test scene with a stand-in dummy in it. They noticed the dummy.
- **Healing flashed the screen red**, as if medicine hurt.
- One pose made street characters look like they were stuck in a T-pose. They were dodging.
- The mouse did not turn the camera. There was a sensitivity slider, which only the gamepad ever obeyed.

**On the way to 1.1**

- **The kickflip spun the wrong way.** So did the heelflip, the shove-it and the tre flip. Nobody noticed until the captured tricks arrived and the two boards turned in opposite directions.
- **11 of the 16 secrets could not be found by anyone.** The game asked "is a combo running?" and always answered no. The test passed, because the test had its own idea of a combo.
- **Crime did not pay. Repeats did.** One mission could be played again for $3,000 every 20 seconds. A bot found that. It did not feel bad about it.
- **All tests passed with 17 features switched off.** A reviewer broke 17 things on purpose, and every suite said fine. There are suites that watch the wiring now.
- **It crashed when you quit.** 47 times out of 120 on a test build. The cause was spare people kept backstage, who were still standing there when the lights went out. After the fix: 0 out of 90.
- **The first start froze for more than a second** whenever something new exploded. The game now rehearses everything behind the loading screen.
- **A bot got stuck in a bowl for six minutes.** It rode up one side, down, up the other side, down. It was doing exactly what it was told. Now the third plain trip up the wall lets you out.
- **A man floated above The Cut.** He was startled, and he was startled with both feet at once, again and again. Now he uses one foot at a time.
- **People in the street walked through each other** when nobody was looking, and came round the corner as one person with four arms.
- **Voss's throne was made of boxes and cylinders.** Everybody noticed.
- **The first start could hang for ever** on a processor with few threads. The helpers that load models and the ones that build shaders were politely waiting for each other. Found the night before the release.
- **Halfway through, every builder lost its memory.** A restart cut them all off in the middle of their work. The files survived, so the next ones read the notes and carried on.

## 🙏 Credits

People and packs this game stands on. It would be standing on a T-pose otherwise.

| What | From | Terms |
|---|---|---|
| 🕺 Body motion | The data used in this project was obtained from [mocap.cs.cmu.edu](http://mocap.cs.cmu.edu). The database was created with funding from NSF EIA-0196217. BVH conversion by Bruce Hahne | Free for research and commercial projects |
| 🥊 Punches, kicks and guards | "Open Motion Project by [ACCAD](https://accad.osu.edu/research/motion-lab/mocap-system-and-data)/The Ohio State University". Changed by us: put on our skeleton, cut and sped up | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| 🛹 Skate tricks | "Skateboard" motion pack by Reallusion | Bought. In the downloads, not in this repo |
| 🧱 Ramps and rails | "Props Collection - Skateboard & Skatepark" by Reallusion | Bought. In the downloads, not in this repo |
| 🧍 People in the street and their small talk | "Party People 1", "Party People 2" and "Catering Staff" by Reallusion ActorCore, and ActorCore motions | Bought. In the downloads, not in this repo |
| 🔊 Recordings | 202 clips from [Freesound](https://freesound.org), many by way of the [FSD50K](https://zenodo.org/records/4060432) dataset | CC0 |
| 🔊 Sound layers | Impact Sounds, Sci-Fi Sounds and UI SFX Set by [Kenney](https://www.kenney.nl) | CC0 |
| 🪑 Street props and wall textures | [Poly Haven](https://polyhaven.com) | CC0 |
| 🔤 Fonts | [Black Ops One](https://github.com/SorkinType/Black-Ops) and [Chakra Petch](https://github.com/m4rc1e/Chakra-Petch) | SIL Open Font License |
| ⚙️ Engine | [Godot](https://godotengine.org) 4.7.2, with Jolt physics | MIT |

ShoeMoney speaks with Jeremy Schoemaker's own voice: recorded by himself for 18 lines and many of the grunts, and a clone made by and for him for the rest. The other voices, the six music tracks and the parts of the film score are machine made, and no real person was imitated for them. File by file, it is all in the `CREDITS.txt` next to the [sounds](../game/audio/CREDITS.txt), [voices](../game/assets/vo/CREDITS.txt), [motion clips](../game/assets/mocap/CREDITS.txt), [characters](../game/assets/models/CREDITS.txt), [street props](../game/assets/models/street/CREDITS.txt) and [textures](../game/assets/tex/city/CREDITS.txt).

<details>
<summary>🎤 <b>Everyone who recorded a door, a pan or a skateboard</b></summary>

`000600`, `13F_Panska_Tlolkova_Matilda`, `13GPanska_Lakota_Jan`, `13GPanska_Langerova_Lucie`, `14FPanskaBubik_Lukas`, `1sticky8`, `21100495`, `Adam_N`, `aglinder`, `alegemaate`, `Alex_hears_things`, `Alexbuk`, `apinasaundi`, `BerlinGameScene`, `BlacklightKabuki`, `BlackNeon1234`, `blaukreuz`, `Breviceps`, `Bruno_Garcez`, `bspiller5`, `C-V`, `callumgrgbrrgbrvb`, `ChemiCatz`, `cinevid`, `clif_creates`, `conleec`, `corkscr3w`, `craigsmith`, `Cribbler`, `csaszi`, `danielrutterfilms`, `DesignDean`, `Diramus`, `Donmann`, `dr19`, `DylanTheFish`, `eardeer`, `Ephisus`, `EricsSoundschmiede`, `esperar`, `FartMuffin`, `florianreichelt`, `FoolBoyMedia`, `FOSSarts`, `fridobeck`, `ggc9`, `giddster`, `GiocoSound`, `greenvwbeetle`, `GregorQuendel`, `harrisonlace`, `hintringer`, `ihitokage`, `iokera`, `janbezouska`, `jayfrosting`, `jjjeahh`, `jongrubbs`, `JuanFeB`, `khenshom`, `kinglseyzissou`, `Kinoton`, `Kp69606`, `krnash`, `LanooskiProductions`, `leo153`, `leonelmail`, `LightDJ`, `Link-Boy`, `Lunardrive`, `macdaddyno1`, `markgia`, `mbezzola`, `mdsn`, `megashroom`, `memuse`, `metrostock99`, `michorvath`, `mickyman5000`, `mikewest`, `monotraum`, `Mrthenoronha`, `Necrosensual`, `NeoSpica`, `newagesoup`, `nicktermer`, `nico-audio`, `nolimitkid`, `parabolix`, `pawsound`, `peridactyloptrix`, `PHetish`, `Pogmog`, `PostProdDog`, `Project_Trident`, `qubodup`, `ReadeOnly`, `reg7783`, `Reitanna`, `rodincoil`, `rokenjocu`, `Roxis_Boy`, `rsn267`, `Ryding`, `s-light`, `schafferdavid`, `Sclolex`, `shnur_`, `sophoclesarvanitis`, `SoundCollectah`, `Spankous`, `SpliceSound`, `Starvolt`, `subcidal`, `Timmeh515`, `tjandrasounds`, `toiletrolltube`, `Vesperia94`, `visionear`, `Vrymaa`, `xkeril`, `yfjesse`, `Yoyodaman234`, `zembacraftworks`.

Thank you. Somebody dropped a pan so that a Razorback could fall over properly.

</details>

Want to poke at the insides? Go [Under the Deck](DEVELOP.md).

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="PLAY.md"><img src="images/prev-play.svg" width="46%" alt="Previous: How to Play"></a>
  <a href="DEVELOP.md"><img src="images/next-develop.svg" width="46%" alt="Next: Under the Deck"></a>
</p>
