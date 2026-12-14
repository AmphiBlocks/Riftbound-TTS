# AI Layout Notes - Riftbound LGS Table

Last updated: 2026-12-14

## Primary files
- Packed save (what TTS loads and what is published): `Riftbound-LGS-Table.json`
- Script source of truth: `src/` (see `CONTRIBUTING.md`)
  - Global: `src/global/LuaScript.lua`, `src/global/XmlUI.xml`
  - Objects: `src/objects/<guid>-<slug>/LuaScript.lua` (contained objects: `<bag-guid>.<guid>-<slug>`)
  - `src/manifest.json` maps each file to its object by GUID chain (generated; do not hand-edit)

## Preferred AI workflow
1. `python tools/tts_pipeline.py extract` - pull any edits made in TTS (saved via the symlink) into `src/`.
2. `python tools/tts_pipeline.py context` - writes `build/context/CONTEXT.md` (script index) and `build/context/CALLS.json` (Global.call / GUID reference graph).
3. Edit files under `src/` only. Never edit script strings inside the packed JSON.
4. `python tools/tts_pipeline.py pack` then `python tools/tts_pipeline.py check`.
5. `python tests/run_tests.py` (needs Lua 5.2+).

## Major script-bearing objects
- `c2d323` `Riftbound_CardLibrary` - generated from the Google Sheet tab "TTS Lua Script (Automatically Generated)"; do not hand-edit (see `riftbound-sheet-docs/sheets-bridge.md`)
- `02e062` `Encoder`
- `7deec9` `Riftbound Card Menu`
- `7dffc9` `Riftbound Deck Codes` - port of Piltover-Archive/RiftboundDeckCodes (v3-v6, SET_MAP incl. LGC = 7); tested by `tests/deckcodes/`
- `de4346` `πGlimpse`, `7a0067` `πNotepad`, `c369d7` `πMenu`
- `cd83de` `Auto Player Promoter`
- `c2d324` `Riftbound_CollationLibrary` - booster pack pools (`scripts/build_riftbound_collation.py`)
- `f0607e` / `53ddd0` / `35894d` / `a251c2` playmat templates (Lua + XmlUI)
- `3afac6` `Quick Actions Panel` (Lua + XmlUI)

## Containers worth checking
- `5ddb44` `Status Tokens`, `7fd7f6` `D6`, `9231d7` `Booster Packs`, `421f2d` `Quick Actions Menus` (infinite bags; their prototypes' scripts live under `src/objects/<bag>.<guid>-*`)

## Runtime notes
- Card images are served live from GitHub `main`: `https://raw.githubusercontent.com/AmphiBlocks/Riftbound-TTS/main/riftbound_jpg/<card-id>.jpg` (Global `getCardData`). Merging an image makes it live on every table immediately.
- Deck import (`importResolvedDeckText`) tries deck codes first (`DecodeDeckCodeToTables` -> `7dffc9`), then Pixelborn, then text lists.

## Caveat
- One-time object placement fixes: edit the object's `Transform` in the save JSON directly; `pack` leaves non-script fields alone.
