# LibProquint — Specification

## 1. Summary

`LibProquint` encodes 16-bit halves as pronounceable 5-character ASCII quints (`cvcvc`) and
32-bit IDs as canonical 11-character labels (`cvcvc-cvcvc`, smaller half first), with ERC-137
namehash over an empty parent node. `LibIdenticon` renders a canonical ID and owner address as
a 1000×1000 SVG badge and base64 `tokenURI` JSON with byte-level traits.

## 2. Solidity Interface

```solidity
library LibProquint {
    error InvalidCharacter();
    error InvalidDNSName();

    uint128 internal constant CONSONANT_MASK;  // b d f g h j k l m n p r s t v z
    uint128 internal constant VOWEL_MASK;      // a i o u

    function encodeQuint(bytes2 id) internal pure returns (bytes5 quint);
    function encode(bytes4 id) internal pure returns (bytes11 label);
    function decodeQuint(bytes5 input) internal pure returns (bytes2 half);
    function decode(bytes11 input) internal pure returns (bytes4 id);
    function isSymmetric(bytes4 id) internal pure returns (bool);
    function normalize(bytes4 id) internal pure returns (bytes4);
    function hashId(bytes4 id) internal pure returns (bytes11 label, bytes32 node);
    function namehashId(bytes4 id) internal pure returns (bytes32 node);
    function namehash(bytes11 label) internal pure returns (bytes32 node);
    function namehash(bytes memory dns) internal pure returns (bytes32 node);
}

library LibIdenticon {
    function isPalindrome(bytes11 label) internal pure returns (bool);
    function leadingZeros(bytes4 id) internal pure returns (uint8);
    function popcount(bytes4 id) internal pure returns (uint8);
    function distance(bytes4 id) internal pure returns (uint16);
    function generate(bytes4 id, address owner) internal pure returns (string memory svg);
    function tokenURI(bytes4 id, address owner) internal pure returns (string memory);
}
```

## 3. Alphabet & Bit Encoding

Encoding matches Daniel S. Wilkerson's 2009 proposal ([arXiv:0901.4016](https://arxiv.org/abs/0901.4016)),
IETF `draft-rayner-proquint-11`, and IPFS Multibase `p`.

Four-bit consonant alphabet (`C`):

    0 1 2 3 4 5 6 7 8 9 A B C D E F
    b d f g h j k l m n p r s t v z

Two-bit vowel alphabet (`V`):

    0 1 2 3
    a i o u

A 16-bit half `n` encodes **MSB-first** as `4-2-4-2-4` bits:

     0 1 2 3 4 5 6 7 8 9 A B C D E F
    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
    |con    |vo |con    |vo |con    |
    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+

`encodeQuint(n)` = `C[n >> 12] || V[(n >> 10) & 3] || C[(n >> 6) & 0xf] || V[(n >> 4) & 3] || C[n & 0xf]`.

`encode(id)` normalizes the two 16-bit halves `hi = id[0:2]`, `lo = id[2:4]` (§4) and emits
`encodeQuint(min(hi, lo)) || "-" || encodeQuint(max(hi, lo))`.

### Upstream IPv4 Reference Vectors (Unnormalized vs Canonical)

| IPv4 | Hex ID | Upstream (input order) | Canonical (`LibProquint`) |
|------|--------|------------------------|---------------------------|
| 127.0.0.1 | `0x7f000001` | `lusab-babad` | `babad-lusab` |
| 63.84.220.193 | `0x3f54dcc1` | `gutih-tugad` | `gutih-tugad` |
| 63.118.7.35 | `0x3f760723` | `gutuk-bisog` | `bisog-gutuk` |
| 140.98.193.141 | `0x8c62c18d` | `mudof-sakat` | `mudof-sakat` |
| 64.255.6.200 | `0x40ff06c8` | `haguz-biram` | `biram-haguz` |
| 128.30.52.45 | `0x801e342d` | `mabiv-gibot` | `gibot-mabiv` |
| 147.67.119.2 | `0x93437702` | `natag-lisaf` | `lisaf-natag` |
| 212.58.253.68 | `0xd43afd44` | `tibup-zujah` | `tibup-zujah` |
| 216.35.68.215 | `0xd82344d7` | `tobog-higil` | `higil-tobog` |
| 12.110.110.204 | `0x0c6e6ecc` | `budov-kuras` | `budov-kuras` |

### Adaptations from Upstream

- **Canonical ordering**: upstream emits halves in input order; `LibProquint` emits the smaller
  half first (§4). Because both alphabets are sorted alphabetically, numeric order equals
  alphabetical order.
- **Fixed widths**: `bytes2` and `bytes4` only (plus ERC-137 namehash).

## 4. Canonical Form & Symmetry

- `normalize(id) = min(hi, lo) || max(hi, lo)`. Two raw IDs with swapped halves (e.g.
  `0x00010000` and `0x00000001`) represent the same canonical identifier (`babab-babad`).
- `isSymmetric(id)` is `true` iff `hi == lo` (repeated-quint label, e.g. `damuh-damuh`).
- There are exactly **65,536** symmetric IDs and `65,536 · 65,537 / 2` = **2,147,516,416**
  canonical IDs, mapping bijectively to one label and one ERC-137 node.

## 5. Strict Validation

- `decodeQuint(input)` accepts exactly 5 bytes matching `C V C V C` (lowercase ASCII only).
- `decode(input)` accepts exactly 11 bytes matching `C V C V C "-" C V C V C` (lowercase ASCII
  only, separator `0x2d` at index 5).
- Any byte outside its slot's role set (`< 97`, `> 122`, out-of-alphabet lowercase letters,
  wrong-role letters, or non-`-` at index 5) MUST revert with bare `InvalidCharacter()`
  (4-byte selector, no arguments).
- `CONSONANT_MASK` and `VOWEL_MASK` are 128-bit ASCII bitmasks (bit `c` set iff byte `c` is
  allowed).

## 6. Namehash

- `namehash(label)` (`bytes11`) = `keccak256(bytes32(0) || keccak256(label))` (ERC-137 over empty parent).
- `namehashId(id)` (`bytes4`) = `namehash(encode(id))`.
- `hashId(id)` = `(encode(id), namehash(encode(id)))`.
- `namehash(dns)` (`bytes memory`) computes the recursive ERC-137 namehash over an ENSIP-10 DNS wire-format
  name (`[len, ...labelBytes, ..., 0x00]`). Root `0x00` yields `bytes32(0)`. Empty, truncated,
  unterminated, or trailing-byte inputs MUST revert `InvalidDNSName()`.
- **Namespace convention**: the base identifier is always hyphenated `cvcvc-cvcvc` (never
  `cvcvc.cvcvc` or `cvcvc.cvcvc.cvcvc`, keeping `.eth` and DNSSEC TLDs conflict-free).
  `namehash(bytes memory)` preserves `-` and `.` as distinct separators so both hyphenated multi-quint
  labels (`cvcvc-cvcvc-cvcvc`, …) and dotted sub-namespaces over the base block
  (`cvcvc.cvcvc-cvcvc`, `q4.q3.cvcvc-cvcvc`, `sub.cvcvc-cvcvc.eth`) produce distinct,
  unambiguous ERC-137 nodes.

## 7. Invariants

- `decodeQuint(encodeQuint(h)) == h` for all `h: bytes2`.
- `decode(encode(id)) == normalize(id)` and `encode(id) == encode(normalize(id))` for all `id: bytes4`.
- `normalize(id)` is idempotent, half-swap invariant, and guarantees `out[0:2] <= out[2:4]`.
- `isSymmetric(id)` iff `id[0:2] == id[2:4]` iff `distance(id) == 0`.
- `hashId(id)` equals `(encode(id), namehashId(id))`.
- All fixed-size return values have clean unused bits.

## 8. Identicon SVG & `tokenURI` Schema

### SVG (`generate(id, owner)`)

- Root `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000">` with monospace font
  stack `ui-monospace,SFMono-Regular,Menlo,Consolas,monospace` and `user-select:none`.
- Full-bleed square `<rect width="1000" height="1000" fill="<bgColor>"/>`.
- 800×800 Blockies identicon (from `LibBlockies`) inside
  `<g transform="translate(100 75) scale(100)" shape-rendering="crispEdges">`.
  `shape-rendering="crispEdges"` applies to the Blockies `<g>` only.
- Text styling: white fill, 700 weight, centered anchor, 6px `#000` round-joined stroke
  (`paint-order:stroke fill`), `filter:drop-shadow(0 3px 4px #0009)`. No scrim rectangles.
- Hex ID (`class="id"`, `font-size:60px`, `dominant-baseline:central`): centered at `(500, 825)`,
  `textLength="400"`, `lengthAdjust="spacingAndGlyphs"`. Format: literal `0x` + 8 uppercase hex
  digits of `normalize(id)` (e.g. `0xBEEFDEAD`).
- Label (`class="nm"`, `font-size:120px`, `text-transform:uppercase`): centered at `(500, 975)`,
  `textLength="808"`, `lengthAdjust="spacingAndGlyphs"`. Content: lowercase `encode(id)`.

### Byte-Level Traits

- `isPalindrome(label)`: `label[0..4] == reverse(label[6..10])` (length MUST be 11).
  Independent of `isSymmetric` (`babad-dabab` is palindrome non-symmetric; `babad-babad` is
  symmetric non-palindrome).
- `leadingZeros(id)`: count of leading `0x00` bytes in `normalize(id)` (`0..4`).
- `popcount(id)`: Hamming weight (set bits) of the 32-bit word (`0..32`).
- `distance(id)`: `uint16(lo16) - uint16(hi16)` on `normalize(id)` (`0..65535`).

### Metadata (`tokenURI(id, owner)`)

Returns `data:application/json;base64,<json>` with:

- `name`: canonical label (`encode(id)`).
- `description`: `"Proquint - human-readable pronounceable identifier"`.
- `image`: `data:image/svg+xml;base64,<svg>` (exact output of `generate(id, owner)`).
- `attributes` (exact order):
  1. `Name` (string): canonical label
  2. `ID` (string): `0x` + 8 uppercase hex digits
  3. `Symmetric` (string): `"true"` or `"false"`
  4. `Palindrome` (string): `"true"` or `"false"`
  5. `Leading Zeros` (number, `display_type: "number"`): `0..4`
  6. `Popcount` (number, `display_type: "number"`): `0..32`
  7. `Distance` (number, `display_type: "number"`): `0..65535`
  8. `First Name` (string): first 5-char quint
  9. `Last Name` (string): second 5-char quint

## 9. Off-Chain TypeScript Contract

- **Strict parity**: `encodeQuint`, `encode`, `decodeQuint`, `decode`, `isSymmetric`, `normalize`,
  `isPalindrome`, `leadingZeros`, `popcount`, `distance`, `traits`, `generate`, and `tokenURI`
  match Solidity byte-for-byte. `decodeQuint`/`decode` throw `InvalidCharacterError` on invalid
  input. `isValidQuint` and `isValidLabel` are non-throwing strict predicates. `dnsEncode(name)`
  encodes dot-separated names (base `cvcvc-cvcvc`, hyphenated multi-quint `cvcvc-cvcvc-cvcvc`,
  or dotted sub-namespaces `cvcvc.cvcvc-cvcvc` / `sub.cvcvc-cvcvc.eth`) into ENSIP-10 DNS wire
  format (`Uint8Array`), throwing `InvalidCharacterError` on empty labels or labels exceeding
  255 UTF-8 bytes. (`namehash`, `namehashId`, and `hashId` are Solidity-only.)
- **Unsigned 32-bit semantics**: numeric ID arguments are treated as unsigned `uint32`.
- **Lenient input mapping**: `coerceQuint` accepts 5 ASCII letters `[a-zA-Z]`; `coerce` accepts 10
  ASCII letters or `xxxxx-xxxxx`. Each letter maps through the alphabet index table
  (consonants `0..15`, vowels masked to `0..3`, out-of-alphabet letters to `0`), re-encodes
  canonically, and reports `exact = true` iff the input (case-insensitive, `-` optional for
  10-letter `coerce` input) was already canonical. Non-letter or wrong-length input throws
  `InvalidCharacterError`.
- **Dictionary helpers**: `WORDS_5` (all lowercase 5-letter dictionary words), `CLEAN_5`
  (strict `cvcvc` subset of `WORDS_5`), `WORDS_10` (clean 10-letter `cvcvc`+`cvcvc` words),
  `isCleanWord` (strict 5/10/11-char cleanliness check), `randomWordPair` (from `CLEAN_5`),
  `randomWord10` (from `WORDS_10`), and `suggest` (5 letters → symmetric `quint-quint`; 10/11
  chars → `coerce`).

## 10. Non-goals

- Resolver/wildcard resolution policy, on-chain sub-namespace registries, and pricing logic.
