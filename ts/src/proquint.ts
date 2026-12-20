// SPDX-License-Identifier: WTFPL.ETH
//
// TypeScript port of src/LibProquint.sol. Standard MSB-first bit order (matching Wilkerson 2009
// arXiv:0901.4016, IETF draft-rayner-proquint-11, and IPFS Multibase `p`), same alphabets, same
// canonicalization (smaller 16-bit half first — which also sorts quints alphabetically), and same
// strict validation (`InvalidCharacterError`).

export class InvalidCharacterError extends Error {
  constructor(message = "invalid proquint character") {
    super(message);
    this.name = "InvalidCharacterError";
  }
}

const CONSONANTS = "bdfghjklmnprstvz";
const VOWELS = "aiou";

// Bit position of each quint character inside the 16-bit half (MSB-first, per Wilkerson 2009).
const SHIFTS = [12, 10, 6, 4, 0];

/** Encode a 2-byte half (uint16) into a 5-character proquint quint (CVCVC pattern). */
export function encodeQuint(id: number): string {
  const n = id & 0xffff;
  return (
    CONSONANTS[n >> 12] +
    VOWELS[(n >> 10) & 0x03] +
    CONSONANTS[(n >> 6) & 0x0f] +
    VOWELS[(n >> 4) & 0x03] +
    CONSONANTS[n & 0x0f]
  );
}

/** Encode a 4-byte proquint ID (uint32) into an 11-char label `quint-quint`, min half first. */
export function encode(id: number): string {
  const i = id >>> 16;
  const j = id & 0xffff;
  const [lo, hi] = i <= j ? [i, j] : [j, i];
  return `${encodeQuint(lo)}-${encodeQuint(hi)}`;
}

/**
 * Decode a 5-character quint back into a uint16.
 * @throws {InvalidCharacterError} if the input isn't exactly a lowercase `cvcvc` quint.
 */
export function decodeQuint(input: string): number {
  if (input.length !== 5) throw new InvalidCharacterError();
  let n = 0;
  for (let p = 0; p < 5; p++) {
    // Vowels at positions 1 and 3, consonants elsewhere — a wrong-role letter misses its
    // table just like a non-ASCII or out-of-alphabet byte.
    const idx = (p & 1 ? VOWELS : CONSONANTS).indexOf(input[p]);
    if (idx < 0) throw new InvalidCharacterError();
    n |= idx << SHIFTS[p];
  }
  return n >>> 0;
}

/**
 * Decode an 11-character proquint label into a normalized uint32 (smaller half first).
 * @throws {InvalidCharacterError} on any malformed position or a wrong `-` separator.
 */
export function decode(input: string): number {
  if (input.length !== 11) throw new InvalidCharacterError();
  if (input[5] !== "-") throw new InvalidCharacterError();
  const i = decodeQuint(input.slice(0, 5));
  const j = decodeQuint(input.slice(6, 11));
  return (i <= j ? (i << 16) | j : (j << 16) | i) >>> 0;
}

/** Check if a proquint ID is symmetric (both 16-bit halves identical). */
export function isSymmetric(id: number): boolean {
  return (id >>> 16) === (id & 0xffff);
}

/** Normalize a proquint ID so the smaller 2-byte half comes first. */
export function normalize(id: number): number {
  const i = id >>> 16;
  const j = id & 0xffff;
  return (i <= j ? id : ((j << 16) | i)) >>> 0;
}

// --- lenient helpers (validation predicates, coercion, random registration) ------------------

/** Strict check: exactly 5 lowercase `cvcvc` characters. */
export function isValidQuint(input: string): boolean {
  if (input.length !== 5) return false;
  for (let p = 0; p < 5; p++) {
    if (!(p & 1 ? VOWELS : CONSONANTS).includes(input[p])) return false;
  }
  return true;
}

/** Strict check: exactly 11 lowercase `cvcvc-cvcvc` characters. */
export function isValidLabel(input: string): boolean {
  return (
    input.length === 11 &&
    input[5] === "-" &&
    isValidQuint(input.slice(0, 5)) &&
    isValidQuint(input.slice(6, 11))
  );
}

// Per-letter nibble value: consonants 0..15, vowels 0..3, out-of-alphabet letters map to 0 —
// mirrors `DECODE_LOOKUP` in src/LibProquint.sol (byte(letter - 97) of the bytes32).
const DECODE_MAP = [
  0, 0, 0, 1, 0, 2, 3, 4, 1, 5, 6, 7, 8, 9, 2, 10, 0, 11, 12, 13, 3, 14, 0, 0, 0, 15,
];

/**
 * Coerce any 5 ASCII letters `[a-zA-Z]` into the closest valid quint: each letter maps through
 * `DECODE_MAP` (consonant index, vowel index, or 0 for out-of-alphabet letters — `e` -> `a`,
 * `q` -> `b`), then re-encodes to a strict `cvcvc`. `exact` is true iff the input (ignoring
 * case) was already that quint.
 * @throws {InvalidCharacterError} unless input is exactly 5 ASCII letters.
 */
export function coerceQuint(input: string): { quint: string; id: number; exact: boolean } {
  if (!/^[a-zA-Z]{5}$/.test(input)) throw new InvalidCharacterError();
  const lc = input.toLowerCase();
  let n = 0;
  for (let p = 0; p < 5; p++) {
    // Vowel positions hold 2 bits — mask consonant-index values (0..15) down to 0..3.
    n |= (DECODE_MAP[lc.charCodeAt(p) - 97] & (p & 1 ? 0x03 : 0x0f)) << SHIFTS[p];
  }
  const quint = encodeQuint(n);
  return { quint, id: n >>> 0, exact: quint === lc };
}

/**
 * Coerce `xxxxx-xxxxx` or 10 bare letters `xxxxxxxxxx` into a canonical label: both halves are
 * coerced via `coerceQuint`, then the ID is normalized (smaller half first). `exact` is true iff
 * the input (ignoring case, and with `-` optional for 10-letter input) was already the canonical
 * label (right quints in canonical order).
 * @throws {InvalidCharacterError} unless input is 10 or 11 chars (with `-` at index 5) of ASCII letters.
 */
export function coerce(input: string): { label: string; id: number; exact: boolean } {
  let h1: string, h2: string;
  if (input.length === 11) {
    if (input[5] !== "-") throw new InvalidCharacterError();
    [h1, h2] = [input.slice(0, 5), input.slice(6, 11)];
  } else if (input.length === 10) {
    [h1, h2] = [input.slice(0, 5), input.slice(5, 10)];
  } else {
    throw new InvalidCharacterError();
  }
  const c1 = coerceQuint(h1);
  const c2 = coerceQuint(h2);
  const id = normalize(((c1.id << 16) | c2.id) >>> 0);
  const label = encode(id);
  const given = input.length === 11 ? input.toLowerCase() : `${h1.toLowerCase()}-${h2.toLowerCase()}`;
  return { label, id, exact: label === given };
}

/** Random normalized proquint ID (canonical `uint32`). */
export function randomId(): number {
  const buf = new Uint32Array(1);
  crypto.getRandomValues(buf);
  return normalize(buf[0]);
}

/** Random canonical `{ id, label }` proquint. */
export function randomProquint(): { id: number; label: string } {
  const id = randomId();
  return { id, label: encode(id) };
}

const UTF8 = new TextEncoder();

/**
 * Encode a dot-separated name into ENSIP-10 / RFC 1035 DNS wire format
 * (`[len, ...bytes, ..., 0]`). `""` encodes to `Uint8Array([0])`.
 * @throws {InvalidCharacterError} on empty labels (`.a`, `a.`, `a..b`) or labels > 255 bytes.
 */
export function dnsEncode(name: string): Uint8Array {
  if (name === "") return new Uint8Array([0]);
  const labels = name.split(".");
  const chunks: Uint8Array[] = [];
  let total = 1; // trailing 0x00 terminator
  for (const label of labels) {
    if (label.length === 0) throw new InvalidCharacterError("empty DNS label");
    const bytes = UTF8.encode(label);
    if (bytes.length > 255) throw new InvalidCharacterError("DNS label exceeds 255 bytes");
    chunks.push(bytes);
    total += 1 + bytes.length;
  }
  const out = new Uint8Array(total);
  let off = 0;
  for (const bytes of chunks) {
    out[off++] = bytes.length;
    out.set(bytes, off);
    off += bytes.length;
  }
  return out;
}

/**
 * Encode arbitrary even-length bytes into an ordered MSB-first proquint string
 * (no `P1 <= P2` sorting — matches Wilkerson 2009 / IETF `draft-rayner-proquint-11` / IPFS `p`).
 * @throws {InvalidCharacterError} if `data.length` is odd.
 */
export function encodeBytes(data: Uint8Array): string {
  if (data.length & 1) throw new InvalidCharacterError("proquint byte length must be even");
  if (data.length === 0) return "";
  const parts: string[] = new Array(data.length >>> 1);
  for (let i = 0; i < parts.length; i++) {
    parts[i] = encodeQuint((data[i << 1] << 8) | data[(i << 1) | 1]);
  }
  return parts.join("-");
}

/**
 * Decode an ordered hyphen-separated proquint string back into raw bytes.
 * @throws {InvalidCharacterError} on malformed length, separator, or characters.
 */
export function decodeBytes(input: string): Uint8Array {
  if (input.length === 0) return new Uint8Array(0);
  if ((input.length + 1) % 6 !== 0) throw new InvalidCharacterError("invalid proquint length");
  const words = (input.length + 1) / 6;
  const out = new Uint8Array(words << 1);
  for (let i = 0; i < words; i++) {
    const off = i * 6;
    if (i > 0 && input[off - 1] !== "-") throw new InvalidCharacterError();
    const h = decodeQuint(input.slice(off, off + 5));
    out[i << 1] = h >>> 8;
    out[(i << 1) | 1] = h & 0xff;
  }
  return out;
}
