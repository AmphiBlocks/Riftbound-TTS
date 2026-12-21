# Pinned upstream fixtures

`golden.json` and `golden-v6.json` are copied verbatim from
[Piltover-Archive/RiftboundDeckCodes](https://github.com/Piltover-Archive/RiftboundDeckCodes)
at commit `04db1cfff58a2120843ff3762c38149471c654d0` (2026-12-21, v1.7.0, adds `c = 4`),
path `test/fixtures/`. They are licensed under Apache-2.0 (see `LICENSE` in this folder,
Copyright 2025 PiltoverArchive).

`../oracle.json` was generated with that same upstream commit's encoder by
`tests/deckcodes/gen_oracle.js` (v5 sparse counts, SP cards, LGC cards, `c` variant).

To re-sync after an upstream format change:

```sh
git clone https://github.com/Piltover-Archive/RiftboundDeckCodes /tmp/rdc
cd /tmp/rdc && npm ci && npx tsc && cd -
cp /tmp/rdc/test/fixtures/golden*.json tests/deckcodes/fixtures/upstream/
node tests/deckcodes/gen_oracle.js /tmp/rdc > tests/deckcodes/fixtures/oracle.json
python tests/run_tests.py
```

Update the commit hash above when you do.
