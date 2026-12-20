---
title: Canonical Proquint Identifiers, Namehash, URI Scheme, and Identicon Rendering
description: MSB-first proquint encoding, canonical 32-bit normalization, ENSIP-10 DNS namehash, pq:/pq:// URIs, and deterministic SVG/tokenURI metadata.
status: Draft
type: Standards Track
category: ERC
requires: ERC-137, ENSIP-10, RFC 3986
---

## Abstract

This specification defines a canonical encoding for 32-bit pronounceable identifiers (proquints),
ordered encoding for arbitrary even-length byte payloads, ERC-137 / ENSIP-10 namehash rules over a
hyphenated base namespace, `pq:` / `pq://` URI syntax, and a deterministic 1000×1000 SVG badge and
base64 `tokenURI` metadata schema.

## Motivation

Upstream proquint encoding (Wilkerson 2009, [arXiv:0901.4016](https://arxiv.org/abs/0901.4016);
IETF `draft-rayner-proquint-11`) maps 16-bit words to pronounceable `cvcvc` strings in input order.
For human-facing 32-bit identifiers, users routinely transpose the two 16-bit halves (`p2-p1` vs
`p1-p2`). Canonicalizing only the 32-bit base block (`P1 <= P2`) eliminates transposition ambiguity
while keeping ordered encoding available for arbitrary payloads and sub-namespaces. Pairing the
base block with a deterministic hyphenated namespace and on-chain identicon metadata yields a
self-contained, collision-free identifier standard across EVM contracts and off-chain clients.

## Specification

The key words "MUST", "MUST NOT", "REQUIRED", "SHALL", "SHALL NOT", "SHOULD", "SHOULD NOT",
"RECOMMENDED", "MAY", and "OPTIONAL" in this document are to be interpreted as described in RFC 2119.

### 1. Alphabet & Bit Encoding

Encoding MUST match Wilkerson 2009, IETF `draft-rayner-proquint-11`, and IPFS Multibase `p`.

Four-bit consonant alphabet (`C`):

    0 1 2 3 4 5 6 7 8 9 A B C D E F
    b d f g h j k l m n p r s t v z

Two-bit vowel alphabet (`V`):

    0 1 2 3
    a i o u

A 16-bit half `n` MUST encode **MSB-first** as `4-2-4-2-4` bits:

     0 1 2 3 4 5 6 7 8 9 A B C D E F
    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
    |con    |vo |con    |vo |con    |
    +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+

`encodeQuint(n)` = `C[n >> 12] || V[(n >> 10) & 3] || C[(n >> 6) & 0xf] || V[(n >> 4) & 3] || C[n & 0xf]`.

- `encode(id)` MUST normalize the two 16-bit halves `hi = id[0:2]`, `lo = id[2:4]` (§2) and emit
  `encodeQuint(min(hi, lo)) || "-" || encodeQuint(max(hi, lo))`.
- `encodeBytes(data)` MUST encode arbitrary even-length bytes in input order (no `P1 <= P2`
  sorting). Empty input MUST return `""`; odd byte length MUST revert `InvalidLength()`.

### 2. Canonical Form & Symmetry

- `normalize(id)` MUST return `min(hi, lo) || max(hi, lo)`. Two raw IDs with swapped halves
  (e.g. `0x00010000` and `0x00000001`) represent the same canonical identifier (`babab-babad`).
- `P1 <= P2` normalization MUST apply strictly to the 4-byte (`bytes4`) base block and MUST NOT
  be applied to child sub-labels or longer multi-quint payloads.
- `isSymmetric(id)` MUST return `true` iff `hi == lo` (e.g. `damuh-damuh`).
- The canonical space contains exactly **65,536** symmetric IDs and `65,536 * 65,537 / 2` =
  **2,147,516,416** canonical IDs, mapping bijectively to one label and one ERC-137 node.

### 3. Strict Validation & Errors

- `decodeQuint(input)` MUST accept exactly 5 bytes matching `C V C V C` (lowercase ASCII only).
- `decode(input)` MUST accept exactly 11 bytes matching `C V C V C "-" C V C V C` (lowercase ASCII
  only, separator `0x2d` at index 5) and MUST return `normalize(decoded)`.
- Any byte outside its slot's role set (`< 97`, `> 122`, out-of-alphabet lowercase letters,
  wrong-role letters, or non-`-` at index 5) MUST revert with bare `InvalidCharacter()` (4-byte
  selector, no arguments).
- `decodeBytes(input)` MUST be the ordered inverse of `encodeBytes`. Empty input MUST return empty
  bytes; non-empty input with `(len + 1) % 6 != 0` MUST revert `InvalidLength()`; any invalid
  quint byte or non-`-` separator MUST revert `InvalidCharacter()`.
- `CONSONANT_MASK` and `VOWEL_MASK` are 128-bit ASCII bitmasks with bit `c` set iff byte `c` is
  valid for that role.

### 4. Namehash & Namespace

- `namehash(bytes11 label)` MUST return `keccak256(bytes32(0) || keccak256(label))` (ERC-137 over
  an empty parent).
- `namehashId(bytes4 id)` MUST return `namehash(encode(id))`.
- `hashId(bytes4 id)` MUST return `(encode(id), namehash(encode(id)))`.
- `namehash(bytes memory dns)` MUST compute the recursive ERC-137 namehash over an ENSIP-10 DNS
  wire-format name (`[len, ...labelBytes, ..., 0x00]`). Root `0x00` MUST yield `bytes32(0)`.
  Empty, truncated, unterminated, or trailing-byte inputs MUST revert `InvalidDNSName()`.
- The base identifier MUST be hyphenated `cvcvc-cvcvc` (never `cvcvc.cvcvc` or
  `cvcvc.cvcvc.cvcvc`) to avoid colliding with `.eth` and DNSSEC TLDs. `namehash(bytes)` MUST
  preserve `-` and `.` as distinct bytes so hyphenated multi-quint labels (`cvcvc-cvcvc-cvcvc`)
  and dotted sub-namespaces (`cvcvc.cvcvc-cvcvc`, `q4.q3.cvcvc-cvcvc`, `sub.cvcvc-cvcvc.eth`)
  produce distinct ERC-137 nodes.

### 5. URI Scheme (`pq:` / `pq://`)

No IANA URI scheme is registered by Wilkerson 2009 (`0q-` is a non-URI literal prefix) or IETF
`draft-rayner-proquint-11`. Under RFC 3986, two complementary forms are defined:

- **`pq:<name>`** (non-hierarchical identifier URI, analogous to `did:` / `urn:`): compact bare
  reference, e.g. `pq:babad-lusab`, `pq:vital.babad-lusab`.
- **`pq://<name>[/path][?query][#fragment]`** (hierarchical locator URI with authority,
  analogous to `https://` / `ipfs://`): compatible with standard URL parsers (`host = <name>`),
  e.g. `pq://babad-lusab/avatar`, `pq://vital.babad-lusab`.

IPFS Multibase prefix `p` applies to binary multiformats/CIDs and MUST NOT be conflated with URI
schemes.

### 6. Identicon SVG & `tokenURI` Schema

#### SVG (`generate(id, owner)`)

- Root `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000">` with
  `style="user-select:none;font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace"`.
- Inline `<style>` defining:
  - `text{fill:#fff;font-weight:700;text-anchor:middle;stroke:#000;stroke-width:10px;stroke-linejoin:round;paint-order:stroke fill;filter:drop-shadow(0 3px 4px #0009)}`
  - `.n{font-size:120px;text-transform:uppercase}`
  - `.i{font-size:60px;dominant-baseline:central}`
- Full-bleed square `<rect width="1000" height="1000" fill="<bgColor>"/>` (no rounded corners).
- 800×800 Blockies identicon (`LibBlockies`) inside
  `<g transform="translate(100 80) scale(100)" shape-rendering="crispEdges">`.
  `shape-rendering="crispEdges"` MUST apply to the Blockies `<g>` only.
- Hex ID (`class="i"`): `<text x="500" y="835" textLength="400" lengthAdjust="spacingAndGlyphs" class="i">0xXXXXXXXX</text>`
  where `XXXXXXXX` is 8 uppercase hex digits of `normalize(id)`.
- Label (`class="n"`): `<text x="500" y="985" textLength="805" lengthAdjust="spacingAndGlyphs" class="n">cvcvc-cvcvc</text>`
  with lowercase `encode(id)` content rendered uppercase via `.n`.

#### Byte-Level Traits

- `isPalindrome(label)`: `label[0..4] == reverse(label[6..10])` (length MUST be 11). Independent
  of `isSymmetric` (`babad-dabab` is palindrome non-symmetric; `babad-babad` is symmetric
  non-palindrome).
- `leadingZeros(id)`: count of leading `0x00` bytes in `normalize(id)` (`0..4`).
- `popcount(id)`: Hamming weight (set bits) of the 32-bit word (`0..32`).
- `distance(id)`: `uint16(lo16) - uint16(hi16)` on `normalize(id)` (`0..65535`).

#### Metadata (`tokenURI(id, owner)`)

MUST return `data:application/json;base64,<json>` with:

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

### 7. Reference Interfaces

```solidity
library LibProquint {
    error InvalidCharacter();
    error InvalidDNSName();
    error InvalidLength();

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
    function encodeBytes(bytes memory data) internal pure returns (string memory out);
    function decodeBytes(bytes memory input) internal pure returns (bytes memory out);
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

#### Off-Chain TypeScript Parity

- **Strict parity**: `encodeQuint`, `encode`, `decodeQuint`, `decode`, `encodeBytes`,
  `decodeBytes`, `isSymmetric`, `normalize`, `isPalindrome`, `leadingZeros`, `popcount`,
  `distance`, `traits`, `generate`, and `tokenURI` MUST match Solidity byte-for-byte.
  `decodeQuint`/`decode` MUST throw `InvalidCharacterError` on invalid input; `isValidQuint` and
  `isValidLabel` are non-throwing strict predicates.
- **DNS encoding**: `dnsEncode(name)` encodes dot-separated names into ENSIP-10 DNS wire format
  (`Uint8Array`), throwing `InvalidCharacterError` on empty labels or labels exceeding 255 UTF-8
  bytes. (`namehash`, `namehashId`, and `hashId` are Solidity-only.)
- **Unsigned 32-bit semantics**: numeric ID arguments MUST be interpreted as unsigned `uint32`.
- **Lenient mapping** (off-chain only): `coerceQuint` accepts 5 ASCII letters `[a-zA-Z]`; `coerce`
  accepts 10 ASCII letters or `xxxxx-xxxxx`, mapping consonants `0..15`, vowels masked to `0..3`,
  and out-of-alphabet letters to `0`, reporting `exact = true` iff input (case-insensitive, `-`
  optional for 10-letter `coerce`) was already canonical.
- **Dictionary helpers** (off-chain only): `WORDS_5`, `CLEAN_5`, `WORDS_10`, `isCleanWord`,
  `randomWordPair`, `randomWord10`, and `suggest`.

## Rationale

- **Base-block-only sorting**: Both `C` and `V` are strictly sorted alphabetically, so numeric
  `min(hi, lo)` order equals alphabetical order. Restricting `P1 <= P2` to the 32-bit base block
  prevents user half-swap errors while preserving ordering for sub-labels and multi-quint payloads.
- **Single-character CSS classes (`.n`, `.i`)**: Minimizes on-chain SVG byte size and gas without
  losing semantic separation between the uppercase proquint label and mixed-case `0x` hex ID.
- **Stroke & vertical centering**: `stroke-width:10px` with `paint-order:stroke fill` keeps glyphs
  legible against arbitrary Blockies palettes without scrim rectangles; `translate(100 80)` and
  `y=835`/`y=985` balance the 8×8 grid with the two text rows.
- **Hyphenated base namespace**: Keeping `-` inside `cvcvc-cvcvc` ensures compatibility with
  existing dot-delimited DNS/ENS trees and avoids collisions with `.eth` or DNSSEC TLDs.
- **Overload split (`namehashId`)**: `bytes4` implicitly widens to `bytes11`, so separating
  `namehashId(bytes4)` from overloaded `namehash(bytes11)` / `namehash(bytes)` eliminates
  ambiguity.

## Backwards Compatibility

- **Upstream proquints**: `encodeBytes`/`decodeBytes` are 100% wire-compatible with Wilkerson 2009,
  IETF `draft-rayner-proquint-11`, and IPFS Multibase `p`. `encode`/`decode` differ solely by
  canonical `P1 <= P2` sorting on the 32-bit base block.
- **Legacy LSB-first libraries**: Third-party LSB-first encoders (such as `proquint@0.0.1`) invert
  the bit order within each 16-bit quint and are NOT compatible with this specification.

## Test Cases

### Upstream IPv4 Reference Vectors

| IPv4 | Hex ID | Upstream (input order) | Canonical (`encode`) |
|------|--------|------------------------|----------------------|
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

### Normative Invariants

- `decodeQuint(encodeQuint(h)) == h` for all `h: bytes2`.
- `decode(encode(id)) == normalize(id)` and `encode(id) == encode(normalize(id))` for all `id: bytes4`.
- `decodeBytes(encodeBytes(b)) == b` for all even-length `b: bytes`.
- `normalize(id)` is idempotent, half-swap invariant, and guarantees `out[0:2] <= out[2:4]`.
- `isSymmetric(id)` iff `id[0:2] == id[2:4]` iff `distance(id) == 0`.
- `hashId(id)` equals `(encode(id), namehashId(id))`.
- All fixed-size return values MUST have zeroed unused bits.

## Security Considerations

- **Strict input rejection**: Decoders MUST reject uppercase characters, non-ASCII bytes,
  wrong-role letters, and invalid separators to prevent homoglyph or normalization-bypass
  collisions across contracts and clients.
- **Dirty upper/lower bits**: Implementations operating on raw stack words MUST mask or shift
  inputs and outputs so dirty unused bits cannot forge distinct IDs or corrupt trait calculations.
- **SVG rendering**: `generate` emits only fixed ASCII templates, decimal HSL values, uppercase
  hex digits, and strictly validated lowercase `cvcvc-cvcvc` text, preventing script/attribute
  injection.
- **Out of scope**: Resolver/wildcard policy, sub-namespace registries, and pricing logic are
  left to consuming protocols.

## Copyright

Copyright and related rights waived via `WTFPL.ETH`.
