<p align="center"><a href="../README.md"><img src="images/install.jpg" alt="Get rolling: ShoeMoney points at the title with both hands"></a></p>

<p align="center">🏠 <a href="../README.md">Front page</a> &nbsp;·&nbsp; <a href="PLAY.md">How to Play</a> ➡️</p>

# 📦 Install

Download the file for your computer. There is no installer. The game only creates [a folder for your save](#-your-save-and-photos). Older and newer builds are on the [Releases page](https://github.com/shoemoney/neon-grind/releases).


<p align="center">
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.exe"><img src="images/dl-windows.svg" width="31%" alt="Download for Windows, 232 MB"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.zip"><img src="images/dl-mac.svg" width="31%" alt="Download for Mac, 183 MB zip"></a>
  <a href="https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.x86_64"><img src="images/dl-linux.svg" width="31%" alt="Download for Linux, 196 MB"></a>
</p>

| You have | Download | Size |
|---|---|---|
| 🪟 Windows, 64‑bit | [`NeonGrind.exe`](https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.exe) | 232 MB |
| 🍎 Mac, Apple Silicon or Intel | [`NeonGrind.zip`](https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.zip) | 183 MB |
| 🐧 Linux, 64‑bit | [`NeonGrind.x86_64`](https://github.com/shoemoney/neon-grind/releases/download/v1.0.0/NeonGrind.x86_64) | 196 MB |

🖥️ You need a graphics card that supports Vulkan (Windows and Linux) or Metal (Mac).

> 🧪 **Tested on 2026-12-22:** the Linux steps in a clean Ubuntu 24.04 container (headless) and the Mac steps on macOS 27.2.1. The Windows steps have not been tested.

## 🪟 Windows

1. Double-click `NeonGrind.exe`.
2. If a blue "Windows protected your PC" box appears, click **More info**, then **Run anyway**. It appears because the game is not code-signed.

## 🍎 Mac

1. Double-click `NeonGrind.zip` to unpack it, then drag the app to Applications.
2. Open it once. macOS refuses, because the app is not notarized by Apple.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

If you prefer the terminal, this does the same job:

```bash
xattr -dr com.apple.quarantine "/Applications/ShoeMoney- Neon Grind.app"
```

## 🐧 Linux

One line, download to skating:

```bash
curl -fLO \
  https://github.com/shoemoney/neon-grind/releases/latest/download/NeonGrind.x86_64 &&
chmod +x NeonGrind.x86_64 &&
./NeonGrind.x86_64
```

Already downloaded it?

```bash
chmod +x NeonGrind.x86_64
./NeonGrind.x86_64
```

## 🩹 If something is off

<details open>
<summary><b>Problems and fixes</b></summary>


| Problem | Do this |
|---|---|
| It runs slowly | Pause > Settings > Quality, choose Medium or Low |
| The camera shakes too much | Pause > Settings > Camera Shake |
| Up is down | Pause > Settings > Invert Camera Y |
| The gamepad does nothing | Plug it in, then press any button |
| You are stuck in the scenery | Press R, or click the right stick |

</details>

## 💾 Your save and photos

The game saves by itself. Saves (`neon_grind.save`) and the `photos` folder live here:

| | Folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\ShoeMoney- Neon Grind` |
| Mac | `~/Library/Application Support/Godot/app_userdata/ShoeMoney- Neon Grind` |
| Linux | `~/.local/share/godot/app_userdata/ShoeMoney- Neon Grind` |


To uninstall, delete the game file and that folder.

Rolling? Good. Now [learn some tricks](PLAY.md). 🛹

<p align="center"><img src="images/rail.svg" width="100%" alt="Divider: a skateboard grinding a neon rail"></p>

<p align="center">
  <a href="../README.md"><img src="images/prev-readme.svg" width="46%" alt="Back to the front page"></a>
  <a href="PLAY.md"><img src="images/next-play.svg" width="46%" alt="Next: How to Play"></a>
</p>
