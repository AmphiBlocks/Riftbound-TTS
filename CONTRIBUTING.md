# Contributing to Riftbound-TTS

Thanks for helping! Bug fixes, new cards, images, and script improvements are all welcome.

**AI-assisted PRs are welcome.** Say in the PR which parts were AI-assisted, and make sure you
have read, run and tested the result yourself - you are responsible for what you submit.

## Repo layout

| Path | What it is |
| --- | --- |
| `src/global/`, `src/objects/<guid>-<slug>/` | **Source of truth for all Lua scripts and XmlUI.** Edit these. |
| `src/manifest.json` | Generated map from each file to its object (by GUID). Do not hand-edit. |
| `Riftbound-LGS-Table.json` | The packed TTS save that players load and that gets published. Built from `src/` by `pack`. |
| `riftbound_jpg/` | Card images, `<card-id>.jpg`, served live from `main` (see below). |
| `riftbound-sheet-docs/` | Card-data scraper and Google Sheet notes (maintainer tooling). |
| `scripts/` | Older data/generation helpers (collation, image conversion). |
| `tests/` | Deck-code and card-library tests (Lua) with pinned upstream fixtures. |
| `tools/tts_pipeline.py` | extract / pack / check / context. |
| `tools/tts-publish/` | Steam Workshop publishing. **Maintainer only.** |

Objects that sit inside a bag or deck use the bag's GUID as a prefix, e.g.
`src/objects/421f2d.e6da45-quick-actions-panel/`.

## The one rule: edit `src/`, never the packed JSON

The script strings inside `Riftbound-LGS-Table.json` are generated. CI runs
`python tools/tts_pipeline.py check`, which fails if the packed save does not equal
`pack(src/)` - for example if a script was edited directly in the JSON, or `src/` was
edited but not packed.

Non-script data (object positions, decks, images on objects) still lives only in the JSON.
Change those in TTS (see "Working in TTS" below) or, for one-off coordinate fixes, edit the
object's `Transform` in the JSON directly.

## Setup

- Python 3.9+ (no packages needed for the pipeline and tests; `pip install Pillow` only for the image scraper)
- Lua 5.2+ for the tests (`lua5.2` matches TTS's MoonSharp best; 5.3/5.4 also work)
- Tabletop Simulator, to try your change

## Everyday workflow

```sh
# 1. If you changed anything in TTS and saved, pull it into src/ first
python tools/tts_pipeline.py extract

# 2. Edit files under src/

# 3. Pack src/ into the save and verify
python tools/tts_pipeline.py pack
python tools/tts_pipeline.py check

# 4. Run the tests and the Lua syntax check
python tests/run_tests.py                 # add --lua lua5.2 if `lua` is not on PATH
python tools/lua_syntax_check.py          # add --luac luac5.2 if needed
python tools/lint_images.py --base origin/main

# 5. Commit src/ AND Riftbound-LGS-Table.json (and src/manifest.json if it changed)
```

`pack` refuses to overwrite a script that was changed in the JSON since the last
extract (e.g. you edited it in TTS) - run `extract` first. `extract` refuses to overwrite
`src/` edits you have not packed yet. `--force` overrides either.

`python tools/tts_pipeline.py context` writes `build/context/CONTEXT.md` and `CALLS.json`
(a script index and Global.call / GUID reference graph) - handy for orienting yourself or an AI.

### Working in TTS

To test, copy (or symlink) `Riftbound-LGS-Table.json` into
`Documents/My Games/Tabletop Simulator/Saves/` and load it from Games -> Save & Load.
If you edit scripts in TTS's editor, or move/add objects, save over that file, copy it
back into the repo, then run `extract` so `src/` picks up the changes. A new scripted
object only gets a `src/` folder after it exists in the save and you run `extract`.

## Card data

The card library (`src/objects/c2d323-riftbound-cardlibrary/LuaScript.lua`) is generated
from the maintainer's Google Sheet ("TTS Lua Script (Automatically Generated)" tab) and is
replaced wholesale on every regeneration, so **do not edit it by hand** - your change would be lost.
For card text or stats fixes, open an issue or describe the change in your PR; the maintainer
updates the sheet (see `riftbound-sheet-docs/sheets-bridge.md`).

Card ids follow the printed collector numbers:

| Pattern | Example | Meaning |
| --- | --- | --- |
| `<SET>-<NNN>` | `VEN-097` | normal card |
| `<SET>-<NNN>a` / `s` / `as` | `RAD-138a`, `UNL-230s` | alternate art / signed / both |
| `<SET>-R<NN>[a]` | `RAD-R06a` | rune |
| `<SET>-T<NN>` | `LGC-T06` | token |
| `<SET>-SP<N>` | `VEN-SP1` | special (SP) printing |

Set codes: `OGN` Origins, `OGS` Proving Grounds, `ARC` Arcane, `SFD` Spiritforged, `UNL` Unleashed,
`VEN` Vendetta, `RAD` Radiance, `LGC` Legacy.

## Card images

- `riftbound_jpg/<card-id>.jpg`, where `<card-id>` exists in the card library.
- A real baseline JPEG (not a renamed PNG/WebP), portrait card shape, ideally 744x1039 or larger.
- Add where it came from to `riftbound_jpg/.piltover_image_sources.json`
  (`{"<card-id>": {"image_url": "...", "image_source": "official" | "temporary"}}`).
  `riftbound-sheet-docs/piltover_spoilers_to_sheet.py --set <SET> --download-jpg-dir riftbound_jpg`
  does all of this for Piltover Archive art.
- **Images go live the moment they are merged to `main`**: tables load them from
  `raw.githubusercontent.com/AmphiBlocks/Riftbound-TTS/main/riftbound_jpg/`. Only submit art you
  are allowed to share.

CI (`tools/lint_images.py`) checks all of the above.

## Deck codes

`src/objects/7dffc9-riftbound-deck-codes/` is a Lua port of
[Piltover-Archive/RiftboundDeckCodes](https://github.com/Piltover-Archive/RiftboundDeckCodes).
`tests/deckcodes/fixtures/` pins that repo's fixtures; when the format changes upstream,
follow `tests/deckcodes/fixtures/upstream/README.md` to re-sync and keep the tests green.

## Line endings

Everything text is LF (`.gitattributes` enforces it, regardless of `core.autocrlf`).
`pack` restores any CRLFs the save needs for untouched scripts, so diffs stay clean.

## Publishing to Steam Workshop

Publishing is **maintainer-only** and happens after a PR is merged and tested in TTS
(`tools/tts-publish/README.md`).
