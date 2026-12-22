<p align="center"><img src="game/assets/tex/logo.png" width="140" alt="ShoeMoney logo"></p>

# ShoeMoney: Neon Grind

An open-district action skateboarding game set in rain-soaked neon Dallas, 2089. You are ShoeMoney: bald, chrome-armed and overdue to take your streets back from the Razorbacks, their boss Baron Voss, and a very disappointed Nova Security. Built in **Godot 4.7.2** (Forward+), GDScript only.

## Play

```bash
godot --path game                 # from source; the first run imports assets, give it a minute
game/tools/build.sh               # Linux, Windows and macOS builds into build/
```

| Action | Keyboard | Gamepad |
|---|---|---|
| Steer / push / brake | WASD or arrows | Left stick |
| Ollie (hold to load, release to pop) | Space | A |
| Flip (+ direction) | J | X |
| Grab (+ direction) | K | B |
| Grind / wallride / lip stall | L | Y |
| Manual / revert | Ctrl | RB |
| Boost | Shift | RT |
| Overclock (the world slows, you don't) | Q | LB |
| Chrome-arm bash | E or left click | |
| Coin blaster | F or right click | LT |
| Skitch / interact (hold) | C | L3 |
| Respawn / map / pause | R / Tab / Esc | R3 / Back / Start |

String flips, grinds and manuals together; repeats pay less, bails pay nothing. Bash thugs at speed. Tag their walls. Try not to get itemized and billed.

## Layout

| Folder | What lives there |
|---|---|
| `game/core` | Shared state and event bus (`G`), hit-stop and shake (`Juice`), `Rail` |
| `game/player` | Skater physics, tricks, camera, rigged characters and procedural animation |
| `game/world` | City builder, skate parks, landmarks, signs |
| `game/look` | Shaders, environment moods, rain, particles |
| `game/ai` | Gangs, police heat, drones, traffic, boss, combat |
| `game/story` | Missions, street jobs, legend lines, turf, voice script |
| `game/ui`, `game/audio` | HUD and menus; sound engine |
| `game/tests`, `game/tools` | Headless suites, the bot that plays the game, capture and build scripts |

## Develop

```bash
game/tools/test.sh                                   # every headless suite, in parallel
game/tools/shot.sh res://tests/play.gd x.png OUTDIR=/tmp/shots SCENES=plaza,yard   # bot plays, saves frames
game/tools/film.sh out.mp4 plaza,mega,boss 6         # true 60 fps gameplay video
```

**Keep this repository private.** It contains a real person's likeness and cloned voice.

Benchmark a macOS build on another machine: `game/tools/bench_mac.sh <ssh-host>`. Setting `NG_BENCH=out.txt` runs the same benchmark on any platform.
