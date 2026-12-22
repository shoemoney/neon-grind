<p align="center"><a href="../README.md"><img src="images/install.jpg" alt="Get rolling: ShoeMoney points at the title with both hands"></a></p>

# Install

Download the file for your computer from the [Releases page](https://github.com/shoemoney/neon-grind/releases). There is no installer. The game only creates [a folder for your save](#your-save-and-photos).

| You have | Download |
|---|---|
| 🪟 Windows, 64-bit | `NeonGrind.exe` |
| 🍎 Mac, Apple Silicon or Intel | `NeonGrind.zip` |
| 🐧 Linux, 64-bit | `NeonGrind.x86_64` |

You need a graphics card that supports Vulkan (Windows and Linux) or Metal (Mac).

## Windows

1. Double-click `NeonGrind.exe`.
2. If a blue "Windows protected your PC" box appears, click **More info**, then **Run anyway**. It appears because the game is not code-signed.

## Mac

1. Double-click `NeonGrind.zip` to unpack it, then drag the app to Applications.
2. Open it once. macOS refuses, because the app is not notarized by Apple.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

If you prefer the terminal, this does the same job:

```bash
xattr -dr com.apple.quarantine "/Applications/ShoeMoney- Neon Grind.app"
```

## Linux

```bash
chmod +x NeonGrind.x86_64
./NeonGrind.x86_64
```

## If something is off

| Problem | Do this |
|---|---|
| It runs slowly | Pause > Settings > Quality, choose Medium or Low |
| The camera shakes too much | Pause > Settings > Camera Shake |
| Up is down | Pause > Settings > Invert Camera Y |
| The gamepad does nothing | Plug it in, then press any button |
| You are stuck in the scenery | Press R, or click the right stick |

## Your save and photos

The game saves by itself. Saves (`neon_grind.save`) and the `photos` folder live here:

| | Folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\ShoeMoney- Neon Grind` |
| Mac | `~/Library/Application Support/Godot/app_userdata/ShoeMoney- Neon Grind` |
| Linux | `~/.local/share/godot/app_userdata/ShoeMoney- Neon Grind` |

To uninstall, delete the game file and that folder.

Rolling? Good. Now [learn some tricks](PLAY.md). 🛹
