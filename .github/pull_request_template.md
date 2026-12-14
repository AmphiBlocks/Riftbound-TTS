## What does this change?

<!-- One or two sentences. Link an issue if there is one. -->

## Checklist

- [ ] Script changes are in `src/` (not hand-edited in `Riftbound-LGS-Table.json`), and I ran `python tools/tts_pipeline.py pack`
- [ ] `python tools/tts_pipeline.py check` and `python tests/run_tests.py` pass locally (CI runs them too)
- [ ] New card images are `riftbound_jpg/<card-id>.jpg`, real JPEGs, about 744x1039, with an entry in `riftbound_jpg/.piltover_image_sources.json`
- [ ] Card text/data changes: described below (the card library `c2d323` is generated from the Google Sheet; the maintainer applies them there)
- [ ] AI-assisted? Fine - say which parts, and confirm you reviewed and tested them

## How was it tested?

<!-- In TTS: what you loaded, what you clicked, which deck codes / deck lists you imported. -->
<!-- If you could not test in TTS, say so; the maintainer will. -->
