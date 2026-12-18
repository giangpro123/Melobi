# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Melobi is a **Max 9** patch (not Max 8) for children: touch photos of six Vietnamese instruments to play them, turn on a backing "band", and record a 2-bar loop. Sound comes from the **sfizz 1.2.3** VST3 sampler. An Android app (built elsewhere, shipped as `Melobi.apk` in Releases, `*.apk` is gitignored) is an optional OSC touch controller. `README.md` is the user-facing setup guide (English + Vietnamese) and must stay in step with behaviour changes.

There is no build, lint or test tooling. To run it, open `Melobi/Melobi.maxpat` in Max 9 and lock the patch (Cmd/Ctrl+E). Patches are plain JSON, so you can inspect or script-edit them (e.g. with `python3 -c 'import json…'`). Keep them valid JSON with LF line endings (`.gitattributes`). The patch deliberately uses only stock Max objects and `nc.*` abstractions, with no JS or externals.

Untracked at the repo root: `max-sdk/` (reference only, not used by the patch) and `openrouterkey` (a secret, gitignored; never commit it or print it).

## Instruments and file naming

The six instrument ids are `bau`, `tranh`, `sao`, `trung`, `trong`, `gong`. Each has a matching set in `Melobi/`:
- `<id>.sfz`: sfizz mapping into `samples/<folder>/` (folder names differ from ids, e.g. `dan_bau`, `cong_chieng`, `trong_com`).
- `<id>.vstpreset`: sfizz state holding an **absolute path** to the `.sfz`: `C:/Users/Public/Melobi/<id>.sfz` in the root copies, `/Users/Shared/Melobi/<id>.sfz` in `presets_mac/`. That is why the README requires the folder to sit at exactly that location. Changing the location means regenerating both sets.
- `<id>.loops.txt`: a `coll` file of band patterns (see Looper).
- `photo.<id>.png`: the touch surface, with playing zones drawn on.

## Signal and message flow

`touch -> p touch_<id> -> scale step -> nc.sound <id> -> sfizz (vst~) -> send~ nc.left/right -> p mixer -> ezdac~`

Everything is wired by named `send`/`receive` rather than patch cords. The naming convention is the key to the architecture:
- Global: `nc.step` (16th-note counter 0–31, from `p clock`), `nc.tempo`, `nc.root`, `nc.scale`, `nc.flush`, `nc.click`, `nc.metro`, `nc.apphost`; audio buses `nc.left`, `nc.right`.
- Per instrument (`#1` = id inside abstractions): `<id>.touch`, `<id>.rod` (bầu bend), `<id>.ctl` (on/src/rec/clear/vol/gui to `nc.sound`), `<id>.band`, `<id>.note`, `<id>.recstate`, `<id>.count`.
- UI objects in `Melobi.maxpat` have scripting names like `<id>_on`, `<id>_src`, `<id>_rec`, `<id>_vol`, `<id>_band`, `play`, `tempo`, `key`, `scale`, `reverb`, `master`. Abstractions set them with `pattrforward parent::<name>` (or `parent::parent::` from one level deeper), so **renaming a UI object's varname breaks the abstractions and the app bridge**.

**Notes are stored as scale steps, not MIDI notes.** Touch handlers (`funbuff` maps a pixel coordinate to a step) and loops emit `step velocity`. `nc.scale <base> <flag>` converts them using `nc.root`/`nc.scale`, so everything stays in tune when key or scale changes. `nc.sound <id> <base-midi> <note-ms> <flag>`: the last arg is 0 for `trong` (drums do not follow the scale).

### Abstractions (`Melobi/nc.*.maxpat`)
- `nc.sound`: per-instrument engine: scale mapping, `makenote`, the `voice` subpatcher (`vst~` loading `plug_vst3 sfizz` then `read <id>.vstpreset` after a delay), volume, and hosting `nc.looper` + `nc.recarm`.
- `nc.looper`: plays the `coll <id>.loops.txt` on `nc.step`. Coll lines are `index, step velocity;`. Preset patterns sit at `src*32 + tick` (32 sixteenths = 2 bars), and the user's recorded "Mine" loop lives at 64–95.
- `nc.recarm`: Rec button state machine (4-3-2-1 count-in on `nc.step`, publishes `<id>.recstate` / `<id>.count`).
- `nc.controls`: binds a strip of UI (on/src/rec/vol/band) to `<id>.ctl`.
- `nc.touch`, `nc.slide`, `nc.bend`, `nc.gong`: gesture helpers (touch decode, swipe/glissando dedupe, bầu rod pitch bend, gong tap/hold/stop).
- `nc.app`, `nc.appband`: OSC to UI bridge for the phone app.

### Phone app (OSC)
`p app` in `Melobi.maxpat`: `udpreceive 7400` routes `/<id>/<cmd>` and `/band/...` into `nc.app`/`nc.appband`. Max broadcasts back with `udpsend 255.255.255.255 7401` (host beacon every second, plus step, rec state, count-in and played notes). Keep these addresses stable, since the APK is not in this repo.
