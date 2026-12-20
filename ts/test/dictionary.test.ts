// SPDX-License-Identifier: WTFPL.ETH
//
// Tests for the lenient/coercion helpers (`ts/src/proquint.ts`) and the English-dictionary
// helpers (`ts/src/dictionary.ts`, backed by `ts/src/data/dict.json` built by `build-dict.ts`).

import test from "node:test";
import assert from "node:assert/strict";

import {
  coerce,
  coerceQuint,
  decode,
  decodeQuint,
  encode,
  encodeQuint,
  InvalidCharacterError,
  isSymmetric,
  isValidLabel,
  isValidQuint,
  normalize,
  randomId,
  randomProquint,
} from "../src/proquint.ts";
import {
  CLEAN_5,
  DICT_SOURCE,
  isCleanWord,
  randomWord10,
  randomWordPair,
  suggest,
  WORDS_10,
  WORDS_5,
} from "../src/dictionary.ts";

// --- strict predicates ------------------------------------------------------------------------

test("isValidQuint / isValidLabel", () => {
  assert.ok(isValidQuint("vital"));
  assert.ok(!isValidQuint("hello")); // 'e'/'o' at consonant slots, wrong roles
  assert.ok(!isValidQuint("vital-")); // wrong length
  assert.ok(isValidLabel("vital-robot"));
  assert.ok(!isValidLabel("vitalrobot")); // missing separator
  assert.ok(!isValidLabel("hello-world"));
  assert.ok(!isValidLabel("VITAL-ROBOT")); // strict lowercase
});

// --- dictionary integrity ---------------------------------------------------------------------

test("WORDS_5 keeps all 5-letter words; CLEAN_5 is its strict cvcvc subset", () => {
  assert.ok(WORDS_5.length > CLEAN_5.length);
  assert.ok(WORDS_5.includes("hello"));
  assert.ok(!CLEAN_5.includes("hello"));
  const all = new Set(WORDS_5);
  for (const w of WORDS_5) {
    assert.match(w, /^[a-z]{5}$/);
    assert.equal(isCleanWord(w), isValidQuint(w), `isCleanWord(${w})`);
  }
  for (const w of CLEAN_5) {
    assert.ok(all.has(w), `${w} in WORDS_5`);
    assert.ok(isValidQuint(w), `isValidQuint(${w})`);
    assert.ok(isCleanWord(w), `isCleanWord(${w})`);
    assert.equal(encodeQuint(decodeQuint(w)), w, `round-trip ${w}`);
  }
});

test("WORDS_10: every entry is two clean quints and round-trips", () => {
  assert.ok(WORDS_10.length > 0);
  for (const w of WORDS_10) {
    assert.equal(w.length, 10);
    assert.ok(isCleanWord(w), `isCleanWord(${w})`);
    const label = `${w.slice(0, 5)}-${w.slice(5, 10)}`;
    assert.ok(isValidLabel(label), `isValidLabel(${label})`);
    assert.ok(isCleanWord(label), `isCleanWord(${label})`);
    assert.equal(decode(label), normalize(decode(label)));
    assert.equal(decode(encode(decode(label))), decode(label), `round-trip ${w}`);
  }
  assert.ok(!isCleanWord("hello-world"));
  assert.ok(!isCleanWord("helloworld"));
  assert.ok(!isCleanWord("vital-"));
});

// --- coercion ----------------------------------------------------------------------------------

test("coerceQuint: valid quint stays exact, invalid letters coerce to 0", () => {
  assert.deepEqual(coerceQuint("vital"), { quint: "vital", id: decodeQuint("vital"), exact: true });
  assert.deepEqual(coerceQuint("VITAL"), { quint: "vital", id: decodeQuint("vital"), exact: true });
  const c = coerceQuint("hello");
  assert.equal(c.exact, false);
  assert.ok(isValidQuint(c.quint), `coerced quint is valid: ${c.quint}`);
  assert.equal(encodeQuint(c.id), c.quint);
  const q = coerceQuint("qwxyz");
  assert.equal(q.exact, false);
  assert.ok(isValidQuint(q.quint));
});

test("coerceQuint rejects non-letters and wrong lengths", () => {
  assert.throws(() => coerceQuint("hel10"), InvalidCharacterError);
  assert.throws(() => coerceQuint("hi"), InvalidCharacterError);
  assert.throws(() => coerceQuint("helloo"), InvalidCharacterError);
  assert.throws(() => coerceQuint(""), InvalidCharacterError);
  // all 26 lowercase and uppercase letters coerce to valid quints; out-of-alphabet map to 0
  for (let i = 0; i < 26; i++) {
    const ch = String.fromCharCode(97 + i);
    const lower = coerceQuint(ch.repeat(5));
    const upper = coerceQuint(ch.toUpperCase().repeat(5));
    assert.deepEqual(upper, lower, `case-insensitive ${ch}`);
    assert.ok(isValidQuint(lower.quint), `valid quint for ${ch}`);
    assert.equal(encodeQuint(lower.id), lower.quint);
  }
  for (const ch of ["c", "e", "q", "w", "x", "y"]) {
    assert.equal(coerceQuint(ch.repeat(5)).quint, "babab", `out-of-alphabet ${ch} -> babab`);
    assert.equal(coerceQuint(ch.repeat(5)).exact, false);
  }
});

test("coerce: valid label stays exact, canonical normalization enforced", () => {
  assert.deepEqual(coerce("robot-vital"), {
    label: "robot-vital",
    id: decode("robot-vital"),
    exact: true,
  });
  assert.deepEqual(coerce("radar-radar"), { label: "radar-radar", id: decode("radar-radar"), exact: true });
  const swapped = coerce("zuzuz-babab");
  assert.equal(swapped.label, "babab-zuzuz");
  assert.equal(swapped.exact, false);
  const bare = coerce("humanrobot");
  assert.equal(bare.label, "human-robot");
  assert.equal(bare.exact, true);
  assert.equal(bare.id, decode("human-robot"));
});

test("coerce: invalid inputs coerce or throw", () => {
  const c = coerce("hello-world");
  assert.equal(c.exact, false);
  assert.ok(isValidLabel(c.label), `coerced label is valid: ${c.label}`);
  assert.equal(decode(c.label), c.id);
  const chain = coerce("blockchain");
  assert.equal(chain.exact, false);
  assert.ok(isValidLabel(chain.label));
  assert.throws(() => coerce("ethereum10"), InvalidCharacterError);
  assert.throws(() => coerce("vital"), InvalidCharacterError);
});

// --- random helpers ----------------------------------------------------------------------------

test("randomId / randomProquint are canonical", () => {
  for (let k = 0; k < 64; k++) {
    const id = randomId();
    assert.ok(Number.isInteger(id) && id >= 0 && id <= 0xffffffff);
    assert.equal(id, normalize(id), "always normalized");
    const p = randomProquint();
    assert.equal(p.id, normalize(p.id));
    assert.equal(decode(p.label), p.id);
    assert.ok(isValidLabel(p.label));
  }
});

test("randomWordPair / randomWord10 return real clean dictionary words", () => {
  for (let k = 0; k < 32; k++) {
    const { id, label } = randomWordPair();
    assert.equal(decode(label), id);
    for (const w of label.split("-")) assert.ok(CLEAN_5.includes(w), `${w} is a clean dictionary word`);
    const r = randomWord10();
    assert.equal(decode(r.label), r.id);
    assert.ok(isValidLabel(r.label));
  }
});

// --- suggest -----------------------------------------------------------------------------------

test("suggest coerces 5- and 10/11-letter input to canonical proquints", () => {
  assert.deepEqual(suggest("vital"), {
    id: ((decodeQuint("vital") << 16) | decodeQuint("vital")) >>> 0,
    label: "vital-vital",
    exact: true,
  });
  const sym = suggest("robot");
  assert.equal(sym.id, ((decodeQuint("robot") << 16) | decodeQuint("robot")) >>> 0);
  assert.ok(isSymmetric(sym.id));
  assert.equal(decode(sym.label), sym.id);
  assert.deepEqual(suggest("humanrobot"), coerce("humanrobot"));
  assert.deepEqual(suggest("robot-vital"), coerce("robot-vital"));
  assert.equal(suggest("hello").exact, false);
  assert.throws(() => suggest("ethereum10"), InvalidCharacterError);
});

// --- dict.json integrity + suggest fuzz ----------------------------------------------------------

test("dict.json: source pinned, lists sorted and unique", () => {
  assert.equal(DICT_SOURCE, "dwyl/english-words@words_alpha.txt");
  for (const list of [WORDS_5, CLEAN_5, WORDS_10]) {
    assert.deepEqual([...list].sort(), [...list], "sorted");
    assert.equal(new Set(list).size, list.length, "unique");
  }
});

test("suggest fuzz: 1000 random word-ish inputs", () => {
  const letters = "abcdefghijklmnopqrstuvwxyz";
  const rnd = (n: number) =>
    Array.from({ length: n }, () => letters[crypto.getRandomValues(new Uint32Array(1))[0] % 26]).join("");
  for (let k = 0; k < 1000; k++) {
    const s5 = suggest(rnd(5));
    assert.ok(isSymmetric(s5.id), "5-letter suggest is symmetric");
    assert.equal(decode(s5.label), s5.id);
    assert.equal(s5.label.split("-")[0], s5.label.split("-")[1]);
    const s = suggest(k & 1 ? `${rnd(5)}-${rnd(5)}` : rnd(10));
    assert.equal(decode(s.label), s.id);
    assert.ok(isValidLabel(s.label));
    assert.equal(suggest(s.label).exact, true, `suggest(${s.label}) is canonical`);
  }
});
