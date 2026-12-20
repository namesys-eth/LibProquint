// SPDX-License-Identifier: WTFPL.ETH
//
// Barrel export for the LibProquint TypeScript port.

export {
  InvalidCharacterError,
  encode1,
  encode,
  decode1,
  decode,
  isSymmetric,
  normalize,
  isValidQuint,
  isValidLabel,
  coerce1,
  coerce,
  randomId,
  randomProquint,
} from "./proquint.ts";

export {
  isPalindrome,
  leadingZeros,
  popcount,
  distance,
  traits,
  generate,
  tokenURI,
  type ProquintTraits,
} from "./identicon.ts";

export {
  DICT_SOURCE,
  WORDS_5,
  CLEAN_5,
  WORDS_10,
  isCleanWord,
  randomWordPair,
  randomWord10,
  suggest,
} from "./dictionary.ts";
