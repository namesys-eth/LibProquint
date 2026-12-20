// SPDX-License-Identifier: WTFPL.ETH
//
// The TS port must agree with the Solidity library on every function it exposes. The fixed
// vectors in ../test/data/vectors.json are written by test/LibProquintArtifacts.t.sol
// (refresh with `forge test --match-path test/LibProquintArtifacts.t.sol`).

import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import upstream from "proquint";

import {
  coerce,
  coerceQuint,
  decode,
  decodeBytes,
  decodeQuint,
  dnsEncode,
  encode,
  encodeBytes,
  encodeQuint,
  InvalidCharacterError,
  isSymmetric,
  isValidLabel,
  isValidQuint,
  normalize,
} from "../src/proquint.ts";

const here = dirname(fileURLToPath(import.meta.url));
const vectors = JSON.parse(readFileSync(join(here, "..", "..", "test", "data", "vectors.json"), "utf8"));

// --- reference: Wilkerson's 2009 spec (MSB-first, halves in ID order, no normalization) ----

const CONS = "bdfghjklmnprstvz";
const VOW = "aiou";

function specQuint(n: number): string {
  return CONS[(n >> 12) & 0xf] + VOW[(n >> 10) & 3] + CONS[(n >> 6) & 0xf] + VOW[(n >> 4) & 3] + CONS[n & 0xf];
}

function specLabel(id: number): string {
  return `${specQuint(id >>> 16)}-${specQuint(id & 0xffff)}`;
}

const rev = (s: string) => [...s].reverse().join("");

// --- tests ---------------------------------------------------------------------------------

test("matches the Solidity vectors", () => {
  for (const { id, quint } of vectors.quints) {
    const n = Number(id);
    assert.equal(encodeQuint(n), quint, `encodeQuint(${id})`);
    assert.equal(decodeQuint(quint), n, `decodeQuint(${quint})`);
  }
  for (const { id, normalized, isSymmetric: sym, label, node } of vectors.ids) {
    const n = Number(id);
    assert.equal(encode(n), label, `encode(${id})`);
    assert.equal(decode(label), Number(normalized), `decode(${label})`);
    assert.equal(normalize(n), Number(normalized), `normalize(${id})`);
    assert.equal(isSymmetric(n), sym, `isSymmetric(${id})`);
    assert.match(node, /^0x[0-9a-f]{64}$/, `node for ${id}`);
  }
});

test("exhaustive uint16 round-trip: decodeQuint(encodeQuint(n)) === n", () => {
  const re = /^[bdfghjklmnprstvz][aiou][bdfghjklmnprstvz][aiou][bdfghjklmnprstvz]$/;
  for (let n = 0; n <= 0xffff; n++) {
    const q = encodeQuint(n);
    assert.match(q, re, `encodeQuint(0x${n.toString(16)}) must be a CVCVC quint`);
    assert.equal(decodeQuint(q), n, `round-trip 0x${n.toString(16)}`);
  }
});

test("decode(encode(id)) === normalize(id) over sampled uint32s", () => {
  for (let k = 0; k < 65536; k++) {
    const id = (k * 0x9e3779b1) >>> 0; // odd multiplier: full cycle over uint16, varied halves
    assert.equal(decode(encode(id)), normalize(id), `id 0x${id.toString(16)}`);
    assert.equal(encode(id), encode(normalize(id)), `canonical label for 0x${id.toString(16)}`);
  }
});

test("normalize and isSymmetric semantics", () => {
  assert.equal(normalize(0x00010000), 0x00000001);
  assert.equal(normalize(0x00000001), 0x00000001);
  assert.equal(normalize(0xffffffff), 0xffffffff);
  assert.equal(normalize(0xdeadbeef), 0xbeefdead);
  assert.ok(isSymmetric(0x00000000));
  assert.ok(isSymmetric(0x12341234));
  assert.ok(isSymmetric(0xffffffff));
  assert.ok(!isSymmetric(0x00000001));
  assert.ok(!isSymmetric(0x12341235));
  // signed negative int32 inputs are treated as unsigned uint32
  assert.equal(encode(-1), "zuzuz-zuzuz");
  assert.equal(normalize(-1), 0xffffffff);
  assert.ok(isSymmetric(-1));
});

test("matches upstream proquint@0.0.1 (deoxxa/proquint) reversed per-quint", () => {
  // Note: deoxxa/proquint@0.0.1 has a legacy LSB-first bit-order bug (reverses each 5-char
  // quint), does NOT sort halves canonically, and has no input validation.
  const b2 = Buffer.alloc(2);
  for (let n = 0; n <= 0xffff; n++) {
    b2.writeUInt16BE(n, 0);
    assert.equal(encodeQuint(n), rev(upstream.encode(b2)), `upstream uint16 0x${n.toString(16)}`);
  }
  const b4 = Buffer.from([127, 0, 0, 1]);
  assert.equal(upstream.encode(b4), "basul-dabab");
  assert.equal(encode(0x7f000001), "babad-lusab");
  for (let k = 0; k < 2000; k++) {
    const id = (k * 0x9e3779b1) >>> 0;
    b4.writeUInt32BE(id, 0);
    const [h1, h2] = upstream.encode(b4).split("-").map(rev);
    const lo = id >>> 16 <= (id & 0xffff) ? h1 : h2;
    const hi = id >>> 16 <= (id & 0xffff) ? h2 : h1;
    assert.equal(encode(id), `${lo}-${hi}`, `upstream uint32 0x${id.toString(16)}`);
  }
});

test("decodeQuint rejects every non-role byte (0x00..0xff) at every position and emoji", () => {
  for (let p = 0; p < 5; p++) {
    const allowed = p & 1 ? VOW : CONS;
    for (let b = 0; b <= 0xff; b++) {
      const ch = String.fromCharCode(b);
      const q = "babab".slice(0, p) + ch + "babab".slice(p + 1);
      if (allowed.includes(ch)) {
        assert.doesNotThrow(() => decodeQuint(q), `decodeQuint should accept byte 0x${b.toString(16)} at ${p}`);
      } else {
        assert.throws(() => decodeQuint(q), InvalidCharacterError, `decodeQuint should reject byte 0x${b.toString(16)} at ${p}`);
      }
    }
  }
  assert.throws(() => decodeQuint("😀aba"), InvalidCharacterError);
});

test("decode rejects every non-role byte (0x00..0xff) at every position and emoji", () => {
  for (let p = 0; p < 11; p++) {
    const allowed = p === 5 ? "-" : p === 1 || p === 3 || p === 7 || p === 9 ? VOW : CONS;
    for (let b = 0; b <= 0xff; b++) {
      const ch = String.fromCharCode(b);
      const l = "babab-babab".slice(0, p) + ch + "babab-babab".slice(p + 1);
      if (allowed.includes(ch)) {
        assert.doesNotThrow(() => decode(l), `decode should accept byte 0x${b.toString(16)} at ${p}`);
      } else {
        assert.throws(() => decode(l), InvalidCharacterError, `decode should reject byte 0x${b.toString(16)} at ${p}`);
      }
    }
  }
  assert.throws(() => decode("babab-😀aba"), InvalidCharacterError);
});

test("decodeQuint rejects invalid characters at every position", () => {
  const bad = ["\x00", "0", "`", "c", "y", "\u0080", "A", "-"];
  for (let p = 0; p < 5; p++) {
    for (const ch of bad) {
      const q = "babab".slice(0, p) + ch + "babab".slice(p + 1);
      assert.throws(() => decodeQuint(q), InvalidCharacterError, `decodeQuint(${JSON.stringify(q)})`);
    }
  }
  // wrong role: vowel at a consonant slot, consonant at a vowel slot
  for (const q of ["aabab", "bbbab", "baaab", "babbb", "babaa"]) {
    assert.throws(() => decodeQuint(q), InvalidCharacterError, `decodeQuint(${q})`);
  }
  // wrong lengths
  for (const q of ["", "baba", "bababb", "babab-babab"]) {
    assert.throws(() => decodeQuint(q), InvalidCharacterError, `decodeQuint(${JSON.stringify(q)})`);
  }
});

test("decode rejects invalid characters at every position", () => {
  const bad = ["\x00", "0", "`", "c", "y", "\u0080", "A"];
  for (let p = 0; p < 11; p++) {
    if (p === 5) continue; // separator position covered below
    for (const ch of bad) {
      const l = "babab-babab".slice(0, p) + ch + "babab-babab".slice(p + 1);
      assert.throws(() => decode(l), InvalidCharacterError, `decode(${JSON.stringify(l)})`);
    }
  }
  // wrong separator
  for (const sep of ["a", "0", "\x00", "/", "b"]) {
    const l = "babab-babab".slice(0, 5) + sep + "babab-babab".slice(6);
    assert.throws(() => decode(l), InvalidCharacterError, `decode(${JSON.stringify(l)})`);
  }
  // wrong role / separator at a letter position
  for (const l of ["aabab-babab", "babab-aabab", "bbbab-babab", "babab-bbabb", "babab-babaa", "-abab-babab", "babab-bab-b"]) {
    assert.throws(() => decode(l), InvalidCharacterError, `decode(${l})`);
  }
  // wrong lengths
  for (const l of ["", "babab", "babab-baba", "babab-bababb"]) {
    assert.throws(() => decode(l), InvalidCharacterError, `decode(${JSON.stringify(l)})`);
  }
});

test("every valid character is accepted", () => {
  for (const c of CONS) {
    for (const v of VOW) {
      assert.doesNotThrow(() => decodeQuint(c + v + c + v + c));
    }
  }
});

// Standard MSB-first bit order per Wilkerson's 2009 spec (arXiv:0901.4016), IETF
// draft-rayner-proquint-11, and IPFS Multibase `p`. Only difference: halves are sorted
// min-first (which also sorts quints alphabetically), e.g. 0x7f000001 -> "babad-lusab".
test("relationship to Wilkerson's 2009 MSB-first spec", () => {
  assert.equal(specLabel(0x7f000001), "lusab-babad", "spec sanity check (127.0.0.1)");
  assert.equal(encode(0x7f000001), "babad-lusab");
  const specExamples: [string, string][] = [
    ["127.0.0.1", "lusab-babad"],
    ["63.84.220.193", "gutih-tugad"],
    ["63.118.7.35", "gutuk-bisog"],
    ["140.98.193.141", "mudof-sakat"],
    ["64.255.6.200", "haguz-biram"],
    ["128.30.52.45", "mabiv-gibot"],
    ["147.67.119.2", "natag-lisaf"],
    ["212.58.253.68", "tibup-zujah"],
    ["216.35.68.215", "tobog-higil"],
    ["12.110.110.204", "budov-kuras"],
  ];
  for (const [ip, expected] of specExamples) {
    const [a, b, c, d] = ip.split(".").map(Number);
    const id = (((a << 24) | (b << 16) | (c << 8) | d) >>> 0);
    assert.equal(specLabel(id), expected, `spec(${ip})`);
  }
  for (let n = 0; n <= 0xffff; n++) {
    assert.equal(encodeQuint(n), specQuint(n), `encodeQuint(0x${n.toString(16)}) vs spec`);
  }
  // Spec order is unnormalized high-then-low; ours is min-then-max (and alphabetical!).
  for (let k = 0; k < 1000; k++) {
    const id = (k * 0x01234567) >>> 0;
    const [lo, hi] = [id >>> 16, id & 0xffff].sort((a, b) => a - b);
    assert.equal(encode(id), `${specQuint(lo)}-${specQuint(hi)}`, `encode(0x${id.toString(16)})`);
  }
});

// --- lenient helpers: predicates + coercion idempotency -----------------------------------------

const LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
const GARBAGE = "abcdefghijklmnopqrstuvwxyz-0123456789 !";
const rnd = (n: number, alpha = LETTERS): string =>
  Array.from({ length: n }, () => alpha[crypto.getRandomValues(new Uint32Array(1))[0] % alpha.length]).join("");

test("isValidQuint/isValidLabel agree with decodeQuint/decode over 10k samples", () => {
  for (let k = 0; k < 10000; k++) {
    // Mix: random uint16 encodings (valid) and garbage strings (mostly invalid).
    const q = k & 1 ? encodeQuint(k) : rnd(5, GARBAGE);
    const l = k & 1 ? encode(k * 0x01234567) : rnd(11, GARBAGE);
    let quintOk = true;
    try {
      decodeQuint(q);
    } catch {
      quintOk = false;
    }
    assert.equal(isValidQuint(q), quintOk, `isValidQuint(${JSON.stringify(q)})`);
    let labelOk = true;
    try {
      decode(l);
    } catch {
      labelOk = false;
    }
    assert.equal(isValidLabel(l), labelOk, `isValidLabel(${JSON.stringify(l)})`);
  }
});

test("coerceQuint/coerce are idempotent over 10k random inputs", () => {
  for (let k = 0; k < 10000; k++) {
    const c1 = coerceQuint(rnd(5));
    const c1b = coerceQuint(c1.quint);
    assert.equal(c1b.quint, c1.quint);
    assert.equal(c1b.id, c1.id);
    assert.equal(c1b.exact, true, `coerceQuint(${c1.quint}).exact`);

    const input = k & 1 ? `${rnd(5)}-${rnd(5)}` : rnd(10);
    const c = coerce(input);
    const cb = coerce(c.label);
    assert.equal(cb.label, c.label);
    assert.equal(cb.id, c.id);
    assert.equal(cb.exact, true, `coerce(${c.label}).exact`);
  }
});

test("dnsEncode produces ENSIP-10 DNS wire format and rejects invalid names", () => {
  assert.deepEqual(dnsEncode(""), new Uint8Array([0]));
  assert.deepEqual(
    dnsEncode("babad-lusab"),
    new Uint8Array([11, ...Buffer.from("babad-lusab"), 0]),
  );
  assert.deepEqual(
    dnsEncode("vital-babad-lusab"),
    new Uint8Array([17, ...Buffer.from("vital-babad-lusab"), 0]),
  );
  assert.deepEqual(
    dnsEncode("vital.babad-lusab"),
    new Uint8Array([5, ...Buffer.from("vital"), 11, ...Buffer.from("babad-lusab"), 0]),
  );
  assert.deepEqual(
    dnsEncode("vital.babad-lusab.eth"),
    new Uint8Array([5, ...Buffer.from("vital"), 11, ...Buffer.from("babad-lusab"), 3, ...Buffer.from("eth"), 0]),
  );
  // hyphenated 3-quint vs dotted sub.base have equal 19-byte wire length but distinct bytes
  const w3 = dnsEncode("vital-babad-lusab");
  const wSub = dnsEncode("vital.babad-lusab");
  assert.equal(w3.length, 19);
  assert.equal(wSub.length, 19);
  assert.notDeepEqual(w3, wSub);
  // 4-label tree
  assert.deepEqual(
    dnsEncode("a.b.babad-lusab.eth"),
    new Uint8Array([1, 97, 1, 98, 11, ...Buffer.from("babad-lusab"), 3, ...Buffer.from("eth"), 0]),
  );
  // 255-byte label accepted, 256-byte label rejected, multi-byte UTF-8 measured in bytes
  assert.equal(dnsEncode("a".repeat(255)).length, 257);
  assert.equal(dnsEncode("é".repeat(127)).length, 256); // 254 UTF-8 bytes + len + NUL
  assert.throws(() => dnsEncode("é".repeat(128)), InvalidCharacterError); // 256 UTF-8 bytes
  for (const bad of [".a", "a.", "a..b", "a".repeat(256)]) {
    assert.throws(() => dnsEncode(bad), InvalidCharacterError, `dnsEncode(${bad.length} chars)`);
  }
});

test("encodeBytes / decodeBytes preserve word order across arbitrary even lengths", () => {
  assert.equal(encodeBytes(new Uint8Array(0)), "");
  assert.deepEqual(decodeBytes(""), new Uint8Array(0));

  // Unnormalized Wilkerson 2009 order preserved across all 10 IPv4 vectors
  const specExamples: [string, string][] = [
    ["127.0.0.1", "lusab-babad"],
    ["63.84.220.193", "gutih-tugad"],
    ["63.118.7.35", "gutuk-bisog"],
    ["140.98.193.141", "mudof-sakat"],
    ["64.255.6.200", "haguz-biram"],
    ["128.30.52.45", "mabiv-gibot"],
    ["147.67.119.2", "natag-lisaf"],
    ["212.58.253.68", "tibup-zujah"],
    ["216.35.68.215", "tobog-higil"],
    ["12.110.110.204", "budov-kuras"],
  ];
  for (const [ip, expected] of specExamples) {
    const raw = new Uint8Array(ip.split(".").map(Number));
    assert.equal(encodeBytes(raw), expected, `encodeBytes(${ip})`);
    assert.deepEqual(decodeBytes(expected), raw, `decodeBytes(${expected})`);
  }

  // 2, 6, 20, and 32-byte round-trips
  assert.equal(encodeBytes(new Uint8Array([0x7f, 0x00])), "lusab");
  assert.equal(encodeBytes(Buffer.from("deadbeef1234", "hex")), "tupot-ruroz-damuh");
  for (const len of [2, 4, 6, 20, 32]) {
    const buf = crypto.getRandomValues(new Uint8Array(len));
    assert.deepEqual(decodeBytes(encodeBytes(buf)), buf, `round-trip ${len}B`);
  }

  // Invalid lengths, separators, and characters
  assert.throws(() => encodeBytes(new Uint8Array([1])), InvalidCharacterError);
  assert.throws(() => encodeBytes(new Uint8Array([1, 2, 3])), InvalidCharacterError);
  for (const bad of ["baba", "babab-", "babab_babab", "aabab-babab", "babab-babab-a"]) {
    assert.throws(() => decodeBytes(bad), InvalidCharacterError, `decodeBytes(${bad})`);
  }
});
