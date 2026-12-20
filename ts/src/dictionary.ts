// SPDX-License-Identifier: WTFPL.ETH
//
// Client-side word helpers for registration UIs: `dwyl/english-words` (`words_alpha.txt`)
// with all 5-letter words (`WORDS_5`), clean `cvcvc` 5-letter words (`CLEAN_5`), and clean
// `cvcvc-cvcvc` 10-letter words (`WORDS_10`), plus lenient coercion for arbitrary 5/10-letter
// vanity input (e.g. "hello-world" -> canonical proquint).

import { coerce, coerceQuint, decode, decodeQuint, encode, isValidLabel, isValidQuint, normalize } from "./proquint.ts";
import dict from "./data/dict.json" with { type: "json" };

/** Word-list provenance (see `build-dict.ts`). */
export const DICT_SOURCE: string = dict.source;

/** All 5-letter dictionary words (`[a-z]{5}`, sorted). */
export const WORDS_5: readonly string[] = dict.words5;
/** 5-letter dictionary words that are clean `cvcvc` proquint quints (sorted subset of `WORDS_5`). */
export const CLEAN_5: readonly string[] = dict.clean5;
/** 10-letter dictionary words made of two clean `cvcvc` quints (sorted). */
export const WORDS_10: readonly string[] = dict.words10;

const pick = <T>(arr: readonly T[]): T => arr[crypto.getRandomValues(new Uint32Array(1))[0] % arr.length];

/**
 * True iff `word` is strictly clean proquint syntax:
 * - 5 chars: valid lowercase `cvcvc` quint
 * - 10 chars: two concatenated valid lowercase `cvcvc` quints
 * - 11 chars: valid lowercase `cvcvc-cvcvc` label
 */
export function isCleanWord(word: string): boolean {
  if (word.length === 5) return isValidQuint(word);
  if (word.length === 10) return isValidQuint(word.slice(0, 5)) && isValidQuint(word.slice(5, 10));
  if (word.length === 11) return isValidLabel(word);
  return false;
}

/** Random pair of clean 5-letter `cvcvc` words as a canonical proquint. */
export function randomWordPair(): { id: number; label: string } {
  const a = decodeQuint(pick(CLEAN_5));
  const b = decodeQuint(pick(CLEAN_5));
  const id = normalize(((a << 16) | b) >>> 0);
  return { id, label: encode(id) };
}

/** Random clean 10-letter word as a canonical proquint (halves may swap into canonical order). */
export function randomWord10(): { id: number; label: string } {
  const w = pick(WORDS_10);
  const id = decode(`${w.slice(0, 5)}-${w.slice(5, 10)}`);
  return { id, label: encode(id) };
}

/**
 * Coerce word-ish input into its canonical proquint: 5 letters become the symmetric
 * `quint-quint`, 10 letters or `xxxxx-xxxxx` coerce both halves and normalize. Returns
 * `{ id, label, exact }` where `exact` reports whether the input was already clean canonical
 * proquint (ignoring case, and with `-` optional for 10-letter input).
 */
export function suggest(input: string): { id: number; label: string; exact: boolean } {
  if (input.length === 5) {
    const c = coerceQuint(input);
    return { id: ((c.id << 16) | c.id) >>> 0, label: `${c.quint}-${c.quint}`, exact: c.exact };
  }
  return coerce(input);
}
