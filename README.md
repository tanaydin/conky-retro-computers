# Conky Retro Computers

Eight [Conky](https://github.com/brndnmtthws/conky) system monitor themes that look like the home computers of the 1980s. Everything is drawn pixel by pixel with Lua and Cairo, bitmap fonts included, so there are no fonts or images to install.

![All eight themes](screenshots/all.png)

## Themes

| Commodore 64 | Amiga 500 | Apple II | Atari 800XL |
|:---:|:---:|:---:|:---:|
| ![C64](screenshots/c64.png) | ![Amiga](screenshots/amiga.png) | ![Apple II](screenshots/apple2.png) | ![Atari 800XL](screenshots/atari800xl.png) |
| `c64` | `amiga` | `apple2` | `atari800xl` |

| BBC Micro | Amstrad CPC 464 | MSX | ZX Spectrum |
|:---:|:---:|:---:|:---:|
| ![BBC Micro](screenshots/bbcmicro.png) | ![CPC 464](screenshots/cpc464.png) | ![MSX](screenshots/msx.png) | ![ZX Spectrum](screenshots/zxspectrum.png) |
| `bbcmicro` | `cpc464` | `msx` | `zxspectrum` |

The network, process and traffic values in the screenshots are sample data.

## What they show

- Clock, date and uptime
- CPU (total and per core), RAM including file cache, disk, swap and CPU temperature
- External drives, while they are mounted
- Local and public IP address, Wi-Fi name and signal, transfer rates with a history graph
- Disk read and write rates
- Top processes; click the list to open a task manager
- Weather for the cities you choose
- Kernel build progress, while you compile a kernel

Bars change color as values get high. The Amiga theme also shows a Guru Meditation when the CPU overheats or when memory or the disk is nearly full.

## Requirements

- Linux with X11
- Conky with Lua and Cairo support, built with Lua 5.3 or newer. Developed on Conky 1.19.6; on Debian, Ubuntu and Mint install `conky-all`.
- `curl` and `jq` for the weather and public IP
- A compositor such as picom, for a transparent background around the theme
- Optional: `xdotool` and `python3` for the hand cursor over the process list, `pkexec` and a task manager for clicking on it

```sh
sudo apt install conky-all curl jq xdotool
```

## Install

```sh
git clone https://github.com/tanaydin/conky-retro-computers.git
cd conky-retro-computers
./switch.sh c64
```

The folder can live anywhere, as long as its path has no spaces.

## Switching themes

```sh
./switch.sh            # list themes, * marks the running one
./switch.sh c64        # switch to a theme
./switch.sh random     # switch to a random other theme
./switch.sh stop       # stop
```

Bind `/path/to/conky-retro-computers/switch.sh random` to a key in your desktop's keyboard settings to change themes with a shortcut. To start a theme at login, add `/path/to/conky-retro-computers/switch.sh c64` to your autostart programs.

You can also start a theme directly: `conky -c /path/to/conky-retro-computers/c64.conf`

## Settings

Edit `settings.lua`, then switch to a theme again to restart it.

| Setting | Meaning |
|---|---|
| `cities` | Cities in the weather section |
| `processes` | Rows in the process list (max 10) |
| `head` | Monitor to draw on, `0` is the first |
| `alignment`, `gap_x` | Position on the screen |
| `taskmanager` | Program opened by clicking the process list |
| `kernel_dir`, `kernel_log`, `kernel_objects` | Kernel build to follow, see below |
| `wired`, `wifi`, `disk` | Device names; `nil` detects them automatically |

The themes are designed for 1080p and scale with the screen height.

## Kernel build progress

<img src="screenshots/kernel-build.png" alt="C64 theme during a kernel build" align="right" width="300">

Compile a kernel and an extra section appears with the version, state (running, linking or paused), elapsed time, compiled objects and a progress bar. It disappears when the build ends. In the C64, Atari, CPC, MSX and Spectrum themes the border also flashes, like a game loading from tape.

The themes follow the build log, so write the output of `make` to a file in the folder set as `kernel_dir`:

```sh
mkdir -p ~/kernel
cd linux-7.3.10
make -j"$(nproc)" 2>&1 | tee ~/kernel/build-7.3.10.log
```

In `settings.lua`:

```lua
kernel_dir     = '~/kernel',      -- folder to watch; nil turns this off
kernel_log     = 'build*.log',    -- the newest matching file is followed
kernel_objects = nil,             -- objects in a full build
```

- The version is taken from the log's file name.
- The percentage compares the log with the previous one in the same folder. For a first build, set `kernel_objects` or only the object count is shown.
- The output must be the normal short kind (`CC kernel/fork.o`), not `V=1`.

<br clear="right">

## Good to know

- **Network requests:** the weather comes from [wttr.in](https://wttr.in), which receives your city names. The public IP is looked up once a minute at api.ipify.org, or checkip.amazonaws.com if that fails.
- **Root access:** clicking the process list opens the task manager as root through `pkexec`, which asks for your password.
- **Temperature:** read from the `coretemp` sensor (Intel). `k10temp` (AMD) is supported but untested.

## Files

| Path | Purpose |
|---|---|
| `<theme>.conf` | Starts a theme |
| `settings.lua` | Your settings |
| `themes/` | The look of each theme |
| `lib/retro8.lua` | Shared renderer for all themes except `c64` and `amiga` |
| `lib/window.lua`, `lib/detect.lua`, `lib/helpers.lua` | Window setup, device detection, data |
| `scripts/` | Weather, public IP, kernel build and mouse cursor |

To make your own 8-bit theme, copy one of the smaller files in `themes/` (for example `msx.lua`) and add a matching `.conf`. Code comments are partly in Turkish.

## License

[GPL-3.0](LICENSE). Computer names are trademarks of their owners; this project is not affiliated with them.
