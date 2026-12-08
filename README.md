# fortnite-linux-stw

Linux tooling for **Fortnite — Save the World** (and Battle Royale) running through
[Heroic Games Launcher](https://heroicgameslauncher.com/) with the `legendary`
runner, Proton and `umu`.

Two problems solved in this repo:

| Problem | Fix |
| --- | --- |
| Save the World crashes on launch after a failed game update (corrupt pak files) | [`fortnite-fix`](src/fortnite-fix.sh) |
| Stretched 1720x1080 → 1920x1080 with no black bars, only while Fortnite runs | [gamescope recipe](docs/gamescope-stretched-resolution.md) |

Both are per-game: nothing on the desktop or in the system is changed.

## Quick start

```bash
git clone https://github.com/mrmariixx/fortnite-linux-stw
cd fortnite-linux-stw
./install.sh          # installs fortnite-fix and fortnite-heroic into ~/.local/bin

fortnite-fix --dry-run   # see what it would do
fortnite-fix             # repair
```

Then launch the game as usual (from Heroic, or with `fortnite-heroic`).

## `fortnite-fix`

Repairs a Fortnite install that was left broken by an interrupted update.

```
fortnite-fix                 repair: clean leftovers + verify/repair files
fortnite-fix --dry-run       show what would be done, change nothing
fortnite-fix --deep          also clear crash dumps and legendary temp files
fortnite-fix --no-clean      skip removal of *.o.ucas / *.o.utoc leftovers
fortnite-fix --no-verify     only clean leftovers, no integrity check
fortnite-fix --all           verify DLCs too (Save the World, LEGO, UEFN)
```

What it does, in order:

1. **Preflight** — checks `python3`, locates the `legendary` binary bundled with
   Heroic, reads the install path from Heroic's `installed.json`, checks free disk
   space.
2. **Safety checks** — aborts if Fortnite is running or if `legendary` is already
   busy (update/verify in progress). A `flock` prevents two concurrent runs.
3. **Cleanup** — removes stray `*.o.ucas` / `*.o.utoc` files left by an aborted
   update (keeps `.o.umeta`), printing how many files and how much space.
4. **Repair** — `legendary -y verify Fortnite` re-downloads **only** the corrupt
   chunks. No 100+ GB reinstall.
5. **Log** — everything is written to
   `~/.local/state/fortnite-fix/fix-YYYYmmdd-HHMMSS.log`.

Exit code is `0` on success, `1` on failure. The script is idempotent: run it as
often as you like.

### Requirements

- Linux with [Heroic Games Launcher](https://heroicgameslauncher.com/) using the
  **legendary** runner (Epic games)
- `bash`, `python3`, `find`, `flock` (util-linux)
- Fortnite installed through Heroic
- Network access only if files actually need to be re-downloaded

### Environment variables

| Variable | Default | Meaning |
| --- | --- | --- |
| `FORTNITE_APP` | `Fortnite` | legendary app name |
| `LEGENDARY_BIN` | auto-detected | path to a custom `legendary` binary |
| `LEGENDARY_CONFIG_PATH` | `~/.config/heroic/legendaryConfig/legendary` | legendary config dir |
| `MIN_FREE_GB` | `5` | minimum free space warning threshold |

## `fortnite-heroic`

Small launcher helper: starts Heroic if needed, waits for the initial library
refresh to finish (it can otherwise cancel the first launch), then fires the
`heroic://launch?appName=Fortnite&runner=legendary` deep link. Does nothing if the
game is already running — handy for a keyboard shortcut or a Stream Deck button.

## Documentation

- [Save the World crash: root cause and manual fix](docs/stw-crash-fix.md)
- [Stretched resolution with gamescope (no black bars)](docs/gamescope-stretched-resolution.md)

## Tested on

CachyOS (Arch-based), Hyprland on Wayland, NVIDIA RTX 5060 (proprietary driver),
Heroic + `legendary` + Proton. The scripts are distro-agnostic apart from the
bundled legendary path, which is auto-detected.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `legendary not found` | Heroic not installed in a standard location | `export LEGENDARY_BIN=/path/to/legendary` |
| `Fortnite is running` | game not fully closed | close the game, including `FortniteLauncher.exe` |
| `legendary is already working` | Heroic is updating or verifying | wait for it to finish |
| verify fails instantly | Epic login expired | `legendary auth` |
| verify fails with disk errors | not enough free space | free space, then re-run |
| Save the World still crashes after repair | corrupt shader cache or GPU driver issue | run with `--deep`, update the driver |

## Disclaimer

Unofficial project. Not affiliated with or endorsed by Epic Games. Fortnite and
Epic Games are trademarks of Epic Games, Inc. Use at your own risk: this tool only
verifies and re-downloads game files, it does not modify or patch the game.

## License

[MIT](LICENSE)
