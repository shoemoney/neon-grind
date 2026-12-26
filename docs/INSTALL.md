<p align="center"><a href="../README.md"><img src="images/install.jpg" alt="Get rolling: ShoeMoney points at the title with both hands"></a></p>

<p align="center">🏠 <a href="../README.md">Front page</a> &nbsp;·&nbsp; <a href="PLAY.md">How to Play</a> ➡️</p>

# 📦 Install

Four steps, whatever you have: download, unpack, start, wait a minute. There is no installer. The game only creates [a folder for your save](#-your-save-and-photos).

🪟 [Windows](#-windows) · 🍎 [Mac](#-mac) · 🐧 [Linux](#-linux) · 🚀 [The first start](#-the-first-start) · 🩹 [If something is off](#-if-something-is-off) · 💾 [Your save](#-your-save-and-photos)

<p align="center">
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-windows.zip"><img src="images/dl-windows.svg" width="31%" alt="Download for Windows, 64-bit"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-macos.zip"><img src="images/dl-mac.svg" width="31%" alt="Download for Mac, about 780 MB"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-linux.tar.xz"><img src="images/dl-linux.svg" width="31%" alt="Download for Linux, 64-bit"></a>
</p>

| You have | Click this file | You need |
|---|---|---|
| 🪟 Windows, 64‑bit | [`NeonGrind-windows.zip`](https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-windows.zip) | A graphics card with DirectX 12 or Vulkan |
| 🍎 Mac | [`NeonGrind-macos.zip`](https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-macos.zip), about 780 MB | macOS 14 or later on Apple Silicon (M1 or newer) |
| 🐧 Linux, 64‑bit | [`NeonGrind-linux.tar.xz`](https://github.com/shoemoney/neon-grind/releases/download/v1.5.0/NeonGrind-linux.tar.xz) | A graphics card with Vulkan |

Everything else, checksums and older versions included, is on the [Releases page](https://github.com/shoemoney/neon-grind/releases).

Not sure which Mac you have? Apple menu > **About This Mac**. If it says M1, M2 or any other M, you are fine.

> 🧪 **Not tested yet:** graphics cards by AMD and Intel, Macs with an Intel chip, and Linux PCs with few processor threads. We tested on Linux with NVIDIA cards, on Apple Silicon Macs, and the Windows version on Linux with Wine. On a Windows Server machine at GitHub the public package started and played 20 out of 20 times without a picture, and once with a picture on Windows' own software Direct3D 12, without a graphics card. If yours is on that list, please [tell us](https://github.com/shoemoney/neon-grind/issues) how it goes.
>
> 🪟 **Windows, measured on 1.1.0** (the loading screen changed in 1.5, so 1.5 has not been timed on Windows yet): on an 8-thread PC the first start took about 2¼ minutes. On 4 threads it took about 4 minutes. The starts after that are short.

## 🪟 Windows

1. Open your **Downloads** folder.
2. Right-click `NeonGrind-windows.zip`, click **Extract All**, then **Extract** (recommended: leave the folder as it is).
3. In the folder that opens, double-click `NeonGrind.exe`.
4. If a blue "Windows protected your PC" box appears, click **More info**, then **Run anyway**. It appears because the game is not code-signed.
   - **No "Run anyway", and the message names Smart App Control?** Some Windows 11 PCs have this extra guard, and it cannot let a single app through. Leave it on and skip the game (recommended if you are unsure), or turn it off under **Windows Security > App & browser control > Smart App Control settings**.
5. Now go to [The first start](#-the-first-start).

## 🍎 Mac

1. Open your **Downloads** folder and double-click `NeonGrind-macos.zip`. An app called **ShoeMoney- Neon Grind** appears.
2. Drag the app into **Applications**.
3. Double-click it there. macOS refuses, because the app is not notarized by Apple. Click **Done**, not **Move to Trash**.
4. Let it through, one of two ways:
   - **With the mouse (recommended):** open **System Settings > Privacy & Security**, scroll down to the message about the game and click **Open Anyway**. Confirm with your login password, and it starts. The button is only there for about an hour after step 3. If it is gone, repeat step 3.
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

1. **Wait about a minute** (on Windows, see the note above: a few minutes). The first start builds the shaders, the small programs that draw the light and the rain. This happens once. The screen shows how far it has got, says roughly how long is left and shows you how to ride. It may stop for a few seconds; it has not crashed. Had enough? Hold **Esc** (B on a gamepad) to quit. Later starts are much quicker.
2. **The opening film plays.** Watch it (recommended, it is short), or press Space, Enter or Esc to skip. On a gamepad, press A or Start. You can watch it later from the title page, under **Watch Intro**. The long version is there too: **Watch the Director's Cut**.
3. **Press any key** on the title page.
4. Click **New Game** (already selected). If you have a save, **Continue** is selected instead.
5. The game asks four small things: text size, subtitles, colours and hints. Click **Start Skating** (recommended). You can change all of it later.

Hands on the board: **W** pushes, **Space** jumps, the **mouse** looks around. The first mission shows you the rest.

## 🩹 If something is off

<details open>
<summary><b>Problems and fixes</b></summary>


| Problem | Do this |
|---|---|
| The first start takes ages | About a minute is normal, once. Windows, measured on 1.1.0: about 2¼ minutes on 8 threads, about 4 on 4 threads. Give it that long |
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

✅ **Your old save works in 1.5**, from 1.0 or 1.1. Money, missions, upgrades and turf come along. You do not have to copy anything.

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
