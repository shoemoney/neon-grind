<p align="center"><a href="docs/PLAY.md"><img src="docs/images/hero.jpg" alt="ShoeMoney with his hands on his face, mouth wide open, next to himself grinding a neon rail with a chrome arm"></a></p>

<p align="center">
  <b><a href="docs/INSTALL.md">Install it</a></b> &nbsp;·&nbsp;
  <b><a href="docs/PLAY.md">Learn to play</a></b> &nbsp;·&nbsp;
  <b><a href="docs/MAKING-OF.md">See how it was made</a></b> &nbsp;·&nbsp;
  <b><a href="docs/DEVELOP.md">Build it yourself</a></b>
</p>

# ShoeMoney: Neon Grind

**It is 2089. Dallas is wet, purple and run by a man named Baron Voss. You are bald, you have a chrome arm, and you brought a skateboard.** 🛹

Neon Grind is an open-district skating game with a crime problem. String kickflips into a 480 metre neon rail, hang off the back of a moving limo, bash a Razorback into next week, then lose the security drones that saw you do it. All in one combo, if your thumbs are up to it.

<p align="center"><img src="docs/images/grind.gif" width="80%" alt="ShoeMoney flips onto a curved glowing rail in Diamond Plaza and grinds it as the combo counter climbs"></p>

## What is in it

| | |
|---|---|
| 🛹 **Skate** | Flips, tweakable grabs, grinds, manuals, reverts, lip stalls, wallrides, spine transfers and more than 300 rails |
| 🌃 **Roam** | Five districts, seven landmarks, live traffic, pedestrians and a lot of rain |
| 👊 **Scrap** | Razorback crews, a coin blaster, five levels of police heat and a boss on a flying throne |
| 📖 **Story** | 12 missions with 80 voiced lines |
| 💰 **Hustle** | Six kinds of street job, 12 Legend Lines, 30 hidden logos, turf to own and upgrades to buy |
| 📸 **Show off** | Photo mode, from the pause menu |

<table>
  <tr>
    <td width="50%"><img src="docs/images/mega.jpg" alt="High over Chrome Heights in the middle of the Mega Ramp jump"><br><b>Chrome Heights.</b> The ramp has distance markers. You will want them.</td>
    <td width="50%"><img src="docs/images/fight.gif" alt="A fight with Razorbacks on hoverboards in their yard"><br><b>Razorback Yard.</b> They were here first. They will not be here last.</td>
  </tr>
  <tr>
    <td><img src="docs/images/cut.gif" alt="Skating the drainage channel called The Cut and grinding a ramp edge"><br><b>The Cut.</b> A storm drain with excellent transitions.</td>
    <td><img src="docs/images/boss.jpg" alt="Baron Voss hovering over his arena behind a wall of light"><br><b>Baron Voss.</b> Never takes the stairs.</td>
  </tr>
</table>

## Play in one minute

1. Get the build for your computer from the [Releases page](https://github.com/shoemoney/neon-grind/releases). Any trouble opening it, see [Install](docs/INSTALL.md).
2. Pick **New Game**. The first mission teaches you the basics while Della insults you.
3. Remember these four. Everything else can wait.

| | Keyboard | Gamepad |
|---|---|---|
| Push and steer | WASD | Left stick |
| Ollie (hold, then let go) | Space | A |
| Flip, in the air | J | X |
| Grind, near a rail | L | Y |

The full controls, trick list and mission guide are in [How to Play](docs/PLAY.md).

## Run it from source

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/), then:

```bash
git clone https://github.com/shoemoney/neon-grind.git
cd neon-grind
godot --headless --path game --import   # first time only
godot --headless --path game --import   # yes, twice: the second pass finishes four models
godot --path game
```

More in [Under the Deck](docs/DEVELOP.md).
