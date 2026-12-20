// SPDX-License-Identifier: WTFPL.ETH
//
// Builds ts/src/data/dict.json from dwyl/english-words `words_alpha.txt`:
//   - words5:  all lowercase 5-letter words ([a-z]{5})
//   - clean5:  5-letter words that are valid proquint quints (cvcvc)
//   - words10: 10-letter words made of two valid proquint quints (cvcvc-cvcvc)
//
//   node ts/src/build-dict.ts          # fetch words_alpha.txt from GitHub
//   node ts/src/build-dict.ts <file>   # read a local word list instead (offline fallback)

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { isValidQuint } from "./proquint.ts";

const SOURCE = "dwyl/english-words@words_alpha.txt";
const REMOTE = "https://raw.githubusercontent.com/dwyl/english-words/master/words_alpha.txt";

const text = process.argv[2]
  ? readFileSync(process.argv[2], "utf8")
  : await (await fetch(REMOTE)).text();

const words5 = new Set<string>();
const clean5 = new Set<string>();
const words10 = new Set<string>();
for (const line of text.split(/\r?\n/)) {
  const w = line.trim().toLowerCase();
  if (!/^[a-z]+$/.test(w)) continue;
  if (w.length === 5) {
    words5.add(w);
    if (isValidQuint(w)) clean5.add(w);
  } else if (w.length === 10 && isValidQuint(w.slice(0, 5)) && isValidQuint(w.slice(5, 10))) {
    words10.add(w);
  }
}

const dict = {
  source: SOURCE,
  words5: [...words5].sort(),
  clean5: [...clean5].sort(),
  words10: [...words10].sort(),
};
const out = new URL("./data/dict.json", import.meta.url);
mkdirSync(new URL("./data/", import.meta.url), { recursive: true });
writeFileSync(out, JSON.stringify(dict) + "\n");
console.log(
  `words5: ${dict.words5.length}, clean5: ${dict.clean5.length}, words10: ${dict.words10.length} -> ${out.pathname}`,
);
