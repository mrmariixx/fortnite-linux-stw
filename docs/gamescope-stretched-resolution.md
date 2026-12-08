# Stretched resolution on Linux: 1720x1080 → 1920x1080, no black bars

Goal: Fortnite renders at **1720x1080** and is stretched to fill the **1920x1080**
panel, with no black bars, **only while the game runs**. The desktop keeps its
normal resolution.

On Wayland the compositor cannot distort a window, so the game has to be wrapped
in [gamescope](https://github.com/ValveSoftware/gamescope), which renders to an
offscreen surface at the game resolution and scales it to the output.

## Heroic setup

Heroic has a per-game **Gamescope** panel: `Fortnite → Settings → Gamescope`.

| Field | Value |
| --- | --- |
| Upscaling | on |
| Game width | `1720` |
| Game height | `1080` |
| Upscale width | `1920` |
| Upscale height | `1080` |
| Upscale method | **Stretch** |
| Window type | **Fullscreen** |
| FPS limiter | `600` (see below) |
| Force grab cursor | on |
| MangoHud | optional, useful for testing |

## What Heroic actually runs

```
gamescope -w 1720 -h 1080 -W 1920 -H 1080 -S stretch -f -r 600 \
          --force-grab-cursor --mangoapp -- \
          gamemoderun umu-run .../FortniteLauncher.exe ...
```

| Flag | Meaning |
| --- | --- |
| `-w` / `-h` | internal (game) resolution: 1720x1080 |
| `-W` / `-H` | output resolution: 1920x1080 |
| `-S stretch` | stretch instead of letterbox → no black bars |
| `-f` | fullscreen |
| `-r 600` | **nested refresh**: the refresh rate advertised to the game |
| `--force-grab-cursor` | keeps the mouse captured in the game window |

### Why `-r 600`

`-r` is not a frame cap: it is the refresh rate gamescope reports to the game.
On a 60 Hz panel, without it the game's swapchain is told `16.67 ms` and the frame
rate collapses to 60. With `-r 600` the swapchain is told `1.67 ms` and the game
is free to render up to 600 fps.

Note: this field must **not** be left at `0`. Zero means "use the output refresh",
which puts the game back at 60 fps.

## In-game settings

`GameUserSettings.ini` → `[ScalabilityGroups]` and `[/Script/Engine.GameUserSettings]`:

| Setting | Value |
| --- | --- |
| `FrameRateLimit` | `0.000000` (unlimited) |
| `bUseVSync` | `False` |
| `bUseDynamicResolution` | `False` |
| `sg.ResolutionQuality` | `75`–`100` (3D resolution) |
| other `sg.*` | `0` (lowest) for maximum fps |

Epic's cloud settings sync can overwrite this file; if the values revert, set them
again while the game is closed.

## Expected result

```
[Gamescope WSI] Swapchain received new refresh cycle: 1.67ms
```

`1.67 ms` confirms the 600 Hz unlock. In the menus MangoHud reports 300+ fps at
~36% GPU load on an RTX 5060 at 1720x1080.

## Reality check

The panel still refreshes at 60 Hz, so **visible smoothness stays 60 fps**. What
you gain from rendering above 60 is lower input latency and more stable frame
pacing. There is no software trick that makes a 60 Hz panel show 144 fps.

## Caveats

- **EAC**: Easy Anti-Cheat runs fine under gamescope in this setup. If the game
  does not start, shows a black screen or an anti-cheat error, disable Upscaling
  in the Gamescope panel and launch normally.
- **Nested mode**: gamescope presents through the Wayland compositor, so the
  compositor remains the final gate for the display. FPS counters inside the
  game can exceed the panel refresh, the panel cannot.
- **Cloud settings**: Fortnite can restore its own resolution/fps settings on
  launch. Keep `FrameRateLimit=0`, VSync off and dynamic resolution off.

## Reverting

Turn **Upscaling** off in the Gamescope panel (and the FPS limiter, if you enabled
it). Nothing outside the per-game Heroic config is touched.
