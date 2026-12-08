# Save the World crashes on launch: corrupt pak files

Battle Royale starts fine, Save the World crashes while loading a mission (or on
the STW map). The log is full of pak read errors.

## Root cause

An interrupted Fortnite update leaves the patcher in a half-applied state:

- the base `.ucas` container ends up with a broken index, and
- the temporary `*.o.ucas` / `*.o.utoc` staging files are never cleaned up.

Battle Royale loads other pak chunks, so it keeps working. Save the World mounts
its own chunks (`pakchunk11` and friends) and dies on the corrupt index.

In the case that motivated this repo, `FortniteGame/Content/Paks/pakchunk11-WindowsClient.ucas`
plus three other Save the World chunks were corrupt after the failed 44.00 update,
and roughly 5 GB of `*.o.ucas` / `*.o.utoc` leftovers were still on disk.

## Diagnosis

`legendary verify` hashes every file and compares the result with the SHA-1 stored
in Epic's manifest for your installed build. A mismatch means the local file is
incomplete or corrupt, even if the game does not complain until it mounts it.

```bash
export LEGENDARY_CONFIG_PATH="$HOME/.config/heroic/legendaryConfig/legendary"
LEG=/usr/lib/heroic-games-launcher/app.asar.unpacked/build/bin/x64/linux/legendary

"$LEG" list-installed
"$LEG" verify Fortnite
```

In Heroic the same operation is available as **Settings → Verify and repair**
(the GUI version cannot clean the `*.o.*` leftovers, though).

## Manual fix

```bash
# 1. close Fortnite completely (including FortniteLauncher.exe)

# 2. drop the staging leftovers from the aborted update
PAKS="$HOME/Games/Heroic/Fortnite/FortniteGame/Content/Paks"
find "$PAKS" -type f \( -name '*.o.ucas' -o -name '*.o.utoc' \) -delete

# 3. verify and re-download only the broken chunks
export LEGENDARY_CONFIG_PATH="$HOME/.config/heroic/legendaryConfig/legendary"
/usr/lib/heroic-games-launcher/app.asar.unpacked/build/bin/x64/linux/legendary \
  -y verify Fortnite
```

`legendary verify` does not reinstall the game. It re-downloads only the chunks
whose hash does not match, which is usually tens to hundreds of MB instead of
100+ GB.

## Automated fix

```bash
fortnite-fix              # cleanup + verify
fortnite-fix --dry-run    # preview
fortnite-fix --all        # also verify the Save the World / LEGO / UEFN DLCs
```

See [`../src/fortnite-fix.sh`](../src/fortnite-fix.sh).

## Why not just reinstall?

A full reinstall is 100+ GB, takes far longer, and does not necessarily clean the
stale `*.o.*` files that confused the patcher in the first place. Verify + cleanup
solves the same problem in minutes.

## Prevention

- Let updates finish; do not quit Heroic mid-download.
- If an update crashes or you lose connection, run `fortnite-fix` before playing.
- Keep a few GB free: `legendary verify` needs room to write the replacement chunks.

## Expected result

```
Verification progress: 834/834 (100.0%)
[cli] INFO: Verification finished successfully.
```

After that Save the World launches, Battle Royale is untouched, and Easy Anti-Cheat
is happy because no game file was modified — only restored to the official hash.
