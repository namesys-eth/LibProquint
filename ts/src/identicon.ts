// SPDX-License-Identifier: WTFPL.ETH
//
// TypeScript port of `src/LibIdenticon.sol`: byte-level traits (`isPalindrome`,
// `leadingZeros`, `popcount`, `distance`, `traits`), the 1000x1000 SVG badge (`generate`), and
// the base64 `tokenURI` — byte-for-byte identical to the Solidity library (cross-checked
// against `../test/data/*.svg` and `../test/data/identicons.json` in `identicon.test.ts`).

import { encode, isSymmetric, normalize } from "./proquint.ts";
import { renderData } from "../../lib/LibBlockies/ts/blockies.ts";

/** True iff `label[0..4] == reverse(label[6..10])` — mirror image around the separator. */
export function isPalindrome(label: string): boolean {
  if (label.length !== 11) return false;
  for (let k = 0; k < 5; k++) if (label[k] !== label[10 - k]) return false;
  return true;
}

/** Count of leading `0x00` bytes (0..4) of the canonical form of `id`. */
export function leadingZeros(id: number): number {
  const n = normalize(id) >>> 0;
  let out = 0;
  for (let k = 0; k < 4 && ((n >>> ((3 - k) * 8)) & 0xff) === 0; k++) out++;
  return out;
}

/** Hamming weight (set bits, 0..32) of a uint32 — same SWAR sequence as the library. */
export function popcount(id: number): number {
  let n = id >>> 0;
  n -= (n >>> 1) & 0x55555555;
  n = (n & 0x33333333) + ((n >>> 2) & 0x33333333);
  n = (n + (n >>> 4)) & 0x0f0f0f0f;
  return (Math.imul(n, 0x01010101) >>> 24) & 0xff;
}

/** Gap between the two halves of the canonical ID: `lo16 - hi16` (0..65535; 0 iff symmetric). */
export function distance(id: number): number {
  const n = normalize(id) >>> 0;
  return (n & 0xffff) - (n >>> 16);
}

/** All `tokenURI` attribute values for a proquint ID (normalized internally). */
export interface ProquintTraits {
  name: string;
  id: string; // normalized `0x` hex ID
  symmetric: boolean;
  palindrome: boolean;
  leadingZeros: number;
  popcount: number;
  distance: number;
  firstName: string;
  lastName: string;
}

export function traits(id: number): ProquintTraits {
  const uid = normalize(id) >>> 0;
  const label = encode(uid);
  return {
    name: label,
    id: "0x" + uid.toString(16).toUpperCase().padStart(8, "0"),
    symmetric: isSymmetric(uid),
    palindrome: isPalindrome(label),
    leadingZeros: leadingZeros(uid),
    popcount: popcount(uid),
    distance: distance(uid),
    firstName: label.slice(0, 5),
    lastName: label.slice(6, 11),
  };
}

// --- internals: replicate LibBlockies.generateFragment + _svg byte-for-byte ------------------

const SQUARES = Array.from({ length: 32 }, (_, i) => `M${i & 3},${i >> 2}h1v1h-1`);
const hsl = (c: [number, number, number]): string => `hsl(${c[0]},${c[1]}%,${c[2]}%)`;

const toBase64 = (str: string): string =>
  typeof btoa === "function" ? btoa(str) : Buffer.from(str, "binary").toString("base64");

/** Same output as `LibBlockies.generateFragment(owner)`: `(fragment, bgColor)`. */
function fragment(owner: string | bigint): { blockies: string; bgColor: string } {
  const { palette, data } = renderData(owner);
  let color = "";
  let spot = "";
  for (let i = 0; i < 32; i++) {
    if (data[i] === 1) color += SQUARES[i];
    else if (data[i] === 2) spot += SQUARES[i];
  }
  return {
    blockies:
      `<g id="k"><path fill="${hsl(palette[1])}" d="${color}"/>` +
      `<path fill="${hsl(palette[2])}" d="${spot}"/></g>` +
      `<use href="#k" transform="matrix(-1 0 0 1 8 0)"/>`,
    bgColor: hsl(palette[0]),
  };
}

function _svg(fullName: string, hexId: string, owner: string | bigint): string {
  const { blockies, bgColor } = fragment(owner);
  return (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" style="user-select:none;font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace">' +
    "<style>text{fill:#fff;font-weight:700;text-anchor:middle;stroke:#000;stroke-width:6px;stroke-linejoin:round;paint-order:stroke fill;filter:drop-shadow(0 3px 4px #0009)}" +
    ".nm{font-size:120px;text-transform:uppercase}.id{font-size:60px;dominant-baseline:central}</style>" +
    `<rect width="1000" height="1000" fill="${bgColor}"/>` +
    '<g transform="translate(100 75) scale(100)" shape-rendering="crispEdges">' +
    blockies +
    "</g>" +
    `<text x="500" y="825" textLength="400" lengthAdjust="spacingAndGlyphs" class="id">${hexId}</text>` +
    `<text x="500" y="975" textLength="808" lengthAdjust="spacingAndGlyphs" class="nm">${fullName}</text></svg>`
  );
}

/** Same output as `LibIdenticon.generate(id, owner)`. */
export function generate(id: number, owner: string | bigint): string {
  const uid = normalize(id) >>> 0;
  return _svg(encode(uid), "0x" + uid.toString(16).toUpperCase().padStart(8, "0"), owner);
}

/** Same output as `LibIdenticon.tokenURI(id, owner)`. */
export function tokenURI(id: number, owner: string | bigint): string {
  const t = traits(id);
  const json =
    `{"name":"${t.name}",` +
    `"description":"Proquint - human-readable pronounceable identifier",` +
    `"image":"data:image/svg+xml;base64,${toBase64(_svg(t.name, t.id, owner))}",` +
    `"attributes":[` +
    `{"trait_type":"Name","value":"${t.name}"},` +
    `{"trait_type":"ID","value":"${t.id}"},` +
    `{"trait_type":"Symmetric","value":"${t.symmetric}"},` +
    `{"trait_type":"Palindrome","value":"${t.palindrome}"},` +
    `{"display_type":"number","trait_type":"Leading Zeros","value":${t.leadingZeros}},` +
    `{"display_type":"number","trait_type":"Popcount","value":${t.popcount}},` +
    `{"display_type":"number","trait_type":"Distance","value":${t.distance}},` +
    `{"trait_type":"First Name","value":"${t.firstName}"},` +
    `{"trait_type":"Last Name","value":"${t.lastName}"}]}`;
  return "data:application/json;base64," + toBase64(json);
}
