// Regenerates tests/deckcodes/fixtures/oracle.json with the upstream encoder.
// usage: node tests/deckcodes/gen_oracle.js <path to built RiftboundDeckCodes checkout>
const path = process.argv[2];
const { getCodeFromDeck, getDeckFromCode } = require(require("path").resolve(path, "dist/index.js"));
const one = (c, n) => [{ cardCode: c, count: n }];
const cases = [
  ["v5 13x VEN-097", one("VEN-097", 13), [], undefined],
  ["v5 40x VEN-097", one("VEN-097", 40), [], undefined],
  ["v5 20x VEN-097 + side 4x VEN-050", one("VEN-097", 20), one("VEN-050", 4), undefined],
  ["v5 128x VEN-097", one("VEN-097", 128), [], undefined],
  ["v5 200x VEN-097", one("VEN-097", 200), [], undefined],
  ["SP VEN-SP1 x3", one("VEN-SP1", 3), [], undefined],
  ["SP VEN-SP1a x3", one("VEN-SP1a", 3), [], undefined],
  ["SP mixed 001/SP1/SP2", [{cardCode:"VEN-001",count:3},{cardCode:"VEN-SP1",count:3},{cardCode:"VEN-SP2",count:3}], [], undefined],
  ["LGC-029 x1", one("LGC-029", 1), [], undefined],
  ["LGC + VEN-SP1 + RAD-SP5 champion deck", [{cardCode:"LGC-029",count:3},{cardCode:"LGC-041",count:2},{cardCode:"VEN-SP1",count:1},{cardCode:"RAD-SP5",count:1}], one("LGC-135", 2), "VEN-SP1"],
  ["LGC rune + high count", [{cardCode:"LGC-171",count:12},{cardCode:"RAD-R06a",count:3}], [], undefined],
];
const out = cases.map(([name, main, side, champ]) => {
  const code = getCodeFromDeck(main, side, champ);
  const d = getDeckFromCode(code);
  return { name, code, decoded: { mainDeck: d.mainDeck, sideboard: d.sideboard || [], chosenChampion: d.chosenChampion } };
});
process.stdout.write(JSON.stringify(out, null, 2) + "\n");
