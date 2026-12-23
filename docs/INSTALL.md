<p align="center"><a href="../README.md"><img src="images/install.jpg" alt="Get rolling: ShoeMoney points at the title with both hands"></a></p>

<p align="center">🏠 <a href="../README.md">Front page</a> &nbsp;·&nbsp; <a href="PLAY.md">How to Play</a> ➡️</p>

# 📦 Install

Four steps, whatever you have: download, unpack, start, wait half a minute. There is no installer. The game only creates [a folder for your save](#-your-save-and-photos).

🪟 [Windows](#-windows) · 🍎 [Mac](#-mac) · 🐧 [Linux](#-linux) · 🚀 [The first start](#-the-first-start) · 🩹 [If something is off](#-if-something-is-off) · 💾 [Your save](#-your-save-and-photos)

<!-- SLOT 1.1 downloads: when v1.1.0 is published, point the buttons and the file names below straight at its files, fill in the real
     sizes here and in docs/images/dl-*.svg, and do the same in README.md. Until then they open the Releases page. -->
<p align="center">
  <a href="https://github.com/shoemoney/neon-grind/releases/latest"><img src="images/dl-windows.svg" width="31%" alt="Download for Windows, 64-bit"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/latest"><img src="images/dl-mac.svg" width="31%" alt="Download for Mac, about 700 MB"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/latest"><img src="images/dl-linux.svg" width="31%" alt="Download for Linux, 64-bit"></a>
</p>

The buttons open the newest release. Scroll down to **Assets** and click the file for your computer:

| You have | Take this file | You need |
|---|---|---|
| 🪟 Windows, 64‑bit | `NeonGrind-windows.zip` | A graphics card with Vulkan |
| 🍎 Mac | `NeonGrind-macos.zip`, about 700 MB | macOS 14 or later on Apple Silicon (M1 or newer) |
| 🐧 Linux, 64‑bit | `NeonGrind-linux.tar.xz` | A graphics card with Vulkan |

Not sure which Mac you have? Apple menu > **About This Mac**. If it says M1, M2 or any other M, you are fine. The file also has an Intel version inside, but nobody has tried it yet.

<!-- SLOT 1.1 tested: one line saying which of the steps below were repeated with the published 1.1 files, on what, and when. -->
## 🪟 Windows

1. Open your **Downloads** folder.
2. Right-click `NeonGrind-windows.zip`, click **Extract All**, then **Extract** (recommended: leave the folder as it is).
3. In the folder that opens, double-click `NeonGrind.exe`.
4. If a blue "Windows protected your PC" box appears, click **More info**, then **Run anyway**. It appears because the game is not code-signed.
5. Now go to [The first start](#-the-first-start).

Nobody has done these steps on a real Windows PC yet. If one of them is wrong, [tell us](https://github.com/shoemoney/neon-grind/issues).

## 🍎 Mac

1. Open your **Downloads** folder and double-click `NeonGrind-macos.zip`. An app called **ShoeMoney- Neon Grind** appears.
2. Drag the app into **Applications**.
3. Double-click it there. macOS refuses, because the app is not notarized by Apple. Click **Done**, not the bin.
4. Let it through, one of two ways:
   - **With the mouse (recommended):** open **System Settings > Privacy & Security**, scroll down to the message about the game and click **Open Anyway**. Confirm, and it starts.
   - **With the Terminal:** paste this, press Enter, then open the app again.

     ```bash
     xattr -dr com.apple.quarantine "/Applications/ShoeMoney- Neon Grind.app"
     ```
5. Now go to [The first start](#-the-first-start). You only do this once.

## 🐧 Linux

1. Open a terminal in your **Downloads** folder.
2. Unpack the game and start it (recommended):

   ```bash
   tar -xf NeonGrind-linux.tar.xz
   ./NeonGrind.x86_64
   ```

   With the mouse instead: right-click the file, choose **Extract**, then double-click `NeonGrind.x86_64`. Some file managers ask first. Say **Run**.
3. Now go to [The first start](#-the-first-start).

## 🚀 The first start

1. **Wait about half a minute.** The very first launch prepares the graphics, once, behind the loading screen. A slower computer takes longer. It has not crashed. Later starts skip this.
2. **The opening film plays.** Watch it (recommended, it is short), or press Space, Enter or Esc to skip. On a gamepad, press A or Start. You can watch it later from the title page, under **Watch Intro**.
3. **Press any key** on the title page.
4. Click **New Game** (already selected). If you have a save, **Continue** is selected instead.
5. The game asks four small things: text size, subtitles, colours and hints. Click **Start Skating** (recommended). You can change all of it later.

Hands on the board: **W** pushes, **Space** jumps, the **mouse** looks around. The first mission shows you the rest.

## 🩹 If something is off

<details open>
<summary><b>Problems and fixes</b></summary>


| Problem | Do this |
|---|---|
| The first start takes ages | Leave it for a few minutes. It happens once |
| It runs slowly | Pause > Settings > Display > Quality. High is the start setting. Try Medium first (recommended), then Low |
| The mouse turns the camera too fast | Pause > Settings > Camera > Camera Sensitivity |
| The camera shakes too much | Pause > Settings > Camera > Camera Shake |
| Up is down | Pause > Settings > Camera > Invert Camera Y |
| Fights flash too much | Pause > Settings > Accessibility > Reduce Flashes |
| The words are too small | Pause > Settings > Accessibility > Text Size |
| A key is in a silly place | Pause > Settings > Controls > Change Keys and Buttons |
| The hints show the wrong buttons | Pause > Settings > Controls > Pad Icons |
| The gamepad does nothing | Plug it in, then press any button |
| You are stuck in the scenery | Press R, or click the right stick. You go back to the last safe spot |

</details>

## 💾 Your save and photos

✅ **Your 1.0 save works in 1.1.** Money, missions, upgrades and turf come along. You do not have to copy anything.

The game saves by itself. Saves (`neon_grind.save`) and the `photos` folder live here:

| | Folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\ShoeMoney- Neon Grind` |
| Mac | `~/Library/Application Support/Godot/app_userdata/ShoeMoney- Neon Grind` |
| Linux | `~/.local/share/godot/app_userdata/ShoeMoney- Neon Grind` |


To uninstall, delete the game. Delete that folder too if you never want to see your save again.

Rolling? Good. Now [learn some tricks](PLAY.md). 🛹

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="../README.md"><img src="images/prev-readme.svg" width="46%" alt="Back to the front page"></a>
  <a href="PLAY.md"><img src="images/next-play.svg" width="46%" alt="Next: How to Play"></a>
</p>
