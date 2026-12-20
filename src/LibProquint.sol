// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

/**
 * @title LibProquint
 * @notice Proquint encode/decode and ERC-137 namehash for 32-bit IDs.
 * @dev Decoding validates each byte against its role's 128-bit mask (consonant, vowel, or `-`)
 *      before indexing `DECODE_LOOKUP`; without validation, out-of-range/underflowing indices
 *      and wrong-role letters silently alias to `0` (`b` / `a`).
 */
library LibProquint {
    error InvalidCharacter();
    error InvalidDNSName();
    error InvalidLength();

    bytes32 private constant CONSONANT_LOOKUP = 0x62646667686A6B6C6D6E70727374767A00000000000000000000000000000000;
    bytes32 private constant VOWEL_LOOKUP = 0x61696F7500000000000000000000000000000000000000000000000000000000;
    bytes32 private constant DECODE_LOOKUP = 0x0000000100020304010506070809020a000b0c0d030e0000000f000000000000;

    /**
     * @dev 128-bit allowed-character masks pinned to `LibString.to7BitASCIIAllowedLookup` in tests.
     *      Consonants: `bdfghjklmnprstvz`. Vowels: `aiou`. Separator: `-`.
     */
    uint128 internal constant CONSONANT_MASK = 0x045d7dd4000000000000000000000000;
    uint128 internal constant VOWEL_MASK = 0x00208202000000000000000000000000;

    /**
     * @notice Encode a 2-byte half into a 5-character proquint quint (CVCVC pattern).
     * @param id 2-byte input (one half of a proquint ID).
     * @return out 5-byte ASCII quint (e.g. `babab`).
     */
    function encodeQuint(bytes2 id) internal pure returns (bytes5 out) {
        assembly ("memory-safe") {
            let c := CONSONANT_LOOKUP
            let v := VOWEL_LOOKUP
            let n := shr(240, id)
            out := shl(
                216,
                or(
                    shl(32, byte(shr(12, n), c)),
                    or(
                        shl(24, byte(and(shr(10, n), 0x03), v)),
                        or(
                            shl(16, byte(and(shr(6, n), 0x0f), c)),
                            or(shl(8, byte(and(shr(4, n), 0x03), v)), byte(and(n, 0x0f), c))
                        )
                    )
                )
            )
        }
    }

    /**
     * @notice Encode a 4-byte proquint ID into an 11-byte label (`quint-quint`).
     * @dev Auto-normalizes: the smaller half comes first. Separator is `-` (0x2d).
     * @param id Raw 4-byte proquint ID.
     * @return out 11-byte ASCII label (e.g. `babab-babad`).
     */
    function encode(bytes4 id) internal pure returns (bytes11 out) {
        assembly ("memory-safe") {
            let c := CONSONANT_LOOKUP
            let v := VOWEL_LOOKUP
            let i := shr(240, id)
            let j := and(shr(224, id), 0xffff)
            if gt(i, j) {
                let t := i
                i := j
                j := t
            }
            out := shl(
                168,
                or(
                    shl(80, byte(shr(12, i), c)),
                    or(
                        shl(72, byte(and(shr(10, i), 0x03), v)),
                        or(
                            shl(64, byte(and(shr(6, i), 0x0f), c)),
                            or(
                                shl(56, byte(and(shr(4, i), 0x03), v)),
                                or(
                                    shl(48, byte(and(i, 0x0f), c)),
                                    or(
                                        shl(40, 0x2d),
                                        or(
                                            shl(32, byte(shr(12, j), c)),
                                            or(
                                                shl(24, byte(and(shr(10, j), 0x03), v)),
                                                or(
                                                    shl(16, byte(and(shr(6, j), 0x0f), c)),
                                                    or(shl(8, byte(and(shr(4, j), 0x03), v)), byte(and(j, 0x0f), c))
                                                )
                                            )
                                        )
                                    )
                                )
                            )
                        )
                    )
                )
            )
        }
    }

    /**
     * @notice Decode a 5-byte `cvcvc` quint into 2 bytes.
     * @dev Reverts `InvalidCharacter` on any non-ASCII, out-of-alphabet, or wrong-role byte.
     * @param input 5-byte ASCII quint.
     * @return out Decoded 2-byte value.
     */
    function decodeQuint(bytes5 input) internal pure returns (bytes2 out) {
        assembly ("memory-safe") {
            let b0 := byte(0, input)
            let b1 := byte(1, input)
            let b2 := byte(2, input)
            let b3 := byte(3, input)
            let b4 := byte(4, input)
            let c := CONSONANT_MASK
            let v := VOWEL_MASK
            if iszero(and(1, and(and(shr(b0, c), and(shr(b2, c), shr(b4, c))), and(shr(b1, v), shr(b3, v))))) {
                mstore(0x00, 0x312a9f56) // `InvalidCharacter()`
                revert(0x1c, 0x04)
            }
            let a := DECODE_LOOKUP
            out := shl(
                240,
                add(
                    add(shl(12, byte(sub(b0, 97), a)), shl(10, byte(sub(b1, 97), a))),
                    add(shl(6, byte(sub(b2, 97), a)), add(shl(4, byte(sub(b3, 97), a)), byte(sub(b4, 97), a)))
                )
            )
        }
    }

    /**
     * @notice Decode an 11-byte `cvcvc-cvcvc` label into a normalized 4-byte ID.
     * @dev Auto-normalizes (smaller half first). Validates one quint at a time to stay on stack.
     * @param input 11-byte ASCII label (e.g. `babab-babad`).
     * @return out Normalized 4-byte ID.
     */
    function decode(bytes11 input) internal pure returns (bytes4 out) {
        assembly ("memory-safe") {
            let c := CONSONANT_MASK
            let v := VOWEL_MASK
            let b0 := byte(0, input)
            let b1 := byte(1, input)
            let b2 := byte(2, input)
            let b3 := byte(3, input)
            let b4 := byte(4, input)
            if iszero(and(1, and(and(shr(b0, c), and(shr(b2, c), shr(b4, c))), and(shr(b1, v), shr(b3, v))))) {
                mstore(0x00, 0x312a9f56) // `InvalidCharacter()`
                revert(0x1c, 0x04)
            }
            let a := DECODE_LOOKUP
            let i :=
                add(
                    add(shl(12, byte(sub(b0, 97), a)), shl(10, byte(sub(b1, 97), a))),
                    add(shl(6, byte(sub(b2, 97), a)), add(shl(4, byte(sub(b3, 97), a)), byte(sub(b4, 97), a)))
                )
            let b5 := byte(5, input)
            let b6 := byte(6, input)
            let b7 := byte(7, input)
            let b8 := byte(8, input)
            let b9 := byte(9, input)
            let b10 := byte(10, input)
            if iszero(
                and(
                    1,
                    and(eq(b5, 0x2d), and(and(shr(b6, c), and(shr(b8, c), shr(b10, c))), and(shr(b7, v), shr(b9, v))))
                )
            ) {
                mstore(0x00, 0x312a9f56) // `InvalidCharacter()`
                revert(0x1c, 0x04)
            }
            let j :=
                add(
                    add(shl(12, byte(sub(b6, 97), a)), shl(10, byte(sub(b7, 97), a))),
                    add(shl(6, byte(sub(b8, 97), a)), add(shl(4, byte(sub(b9, 97), a)), byte(sub(b10, 97), a)))
                )
            if gt(i, j) {
                let t := i
                i := j
                j := t
            }
            out := shl(224, or(shl(16, i), j))
        }
    }

    /**
     * @notice Check if a proquint ID is symmetric (both 2-byte halves are identical, e.g. `damuh-damuh`).
     * @param id Raw 4-byte proquint ID.
     * @return out True if `id[0:2] == id[2:4]`.
     */
    function isSymmetric(bytes4 id) internal pure returns (bool out) {
        assembly ("memory-safe") {
            out := iszero(shr(240, xor(id, shl(16, id))))
        }
    }

    /**
     * @notice Normalize a proquint ID so the smaller 2-byte half comes first.
     * @dev Canonical form ensures `encode(normalize(id))` always produces the same label.
     * @param id Raw 4-byte proquint ID.
     * @return out Normalized ID with `out[0:2] <= out[2:4]`.
     */
    function normalize(bytes4 id) internal pure returns (bytes4 out) {
        assembly ("memory-safe") {
            let i := shr(240, id)
            let j := and(shr(224, id), 0xffff)
            let m := sub(0, gt(i, j))
            let d := and(m, xor(i, j))
            i := xor(i, d)
            j := xor(j, d)
            out := shl(224, or(shl(16, i), j))
        }
    }

    /**
     * @notice Encode + compute the ERC-137 namehash for a proquint ID.
     * @dev Normalizes the ID, encodes to label, then computes `keccak256(0x00..00 || keccak256(label))`.
     * @param id Raw 4-byte proquint ID.
     * @return label 11-byte ASCII label.
     * @return node ERC-137 namehash (bytes32).
     */
    function hashId(bytes4 id) internal pure returns (bytes11 label, bytes32 node) {
        label = encode(id);
        node = namehash(label);
    }

    /**
     * @notice Compute the ERC-137 namehash for a proquint ID (normalized).
     * @param id Raw 4-byte proquint ID (auto-normalized).
     * @return node ERC-137 namehash (bytes32).
     */
    function namehashId(bytes4 id) internal pure returns (bytes32 node) {
        node = namehash(encode(id));
    }

    /**
     * @notice Compute the ERC-137 namehash from a pre-encoded 11-byte label.
     * @param label 11-byte ASCII proquint label.
     * @return node ERC-137 namehash (bytes32).
     */
    function namehash(bytes11 label) internal pure returns (bytes32 node) {
        assembly ("memory-safe") {
            mstore(0x00, label)
            let labelhash := keccak256(0x00, 0x0b)
            mstore(0x00, 0)
            mstore(0x20, labelhash)
            node := keccak256(0x00, 0x40)
        }
    }

    /**
     * @notice Compute the ERC-137 namehash from an ENSIP-10 DNS wire-format name.
     * @dev Iterative single-pass assembly: validates every label forward into scratch memory
     *      above `0x40` (packed `(ptr << 8) | len`), then folds backward in `0x00..0x3f`.
     *      Supports `cvcvc-cvcvc`, `cvcvc-cvcvc-cvcvc`, and dotted sub-namespaces.
     * @param dns DNS wire-format name (length-prefixed labels terminated by `0x00`).
     * @return node ERC-137 namehash (`bytes32(0)` for root `hex"00"`).
     */
    function namehash(bytes memory dns) internal pure returns (bytes32 node) {
        assembly ("memory-safe") {
            let total := mload(dns)
            let ok := 0
            if total {
                let base := add(dns, 0x20)
                let end := add(base, total)
                let ptr := base
                let scratch := mload(0x40)
                let sp := scratch
                for {} 1 {} {
                    let len := byte(0, mload(ptr))
                    ptr := add(ptr, 1)
                    if iszero(len) {
                        ok := eq(ptr, end)
                        break
                    }
                    let next := add(ptr, len)
                    if iszero(lt(next, end)) { break }
                    mstore(sp, or(shl(8, ptr), len))
                    sp := add(sp, 0x20)
                    ptr := next
                }
                if ok {
                    for {} gt(sp, scratch) {} {
                        sp := sub(sp, 0x20)
                        let entry := mload(sp)
                        let labelhash := keccak256(shr(8, entry), and(entry, 0xff))
                        mstore(0x00, node)
                        mstore(0x20, labelhash)
                        node := keccak256(0x00, 0x40)
                    }
                }
            }
            if iszero(ok) {
                mstore(0x00, 0x759445e1) // `InvalidDNSName()`
                revert(0x1c, 0x04)
            }
        }
    }

    /**
     * @notice Encode arbitrary even-length bytes into an ordered MSB-first proquint string.
     * @dev No `P1 <= P2` sorting — strictly preserves input word order (matches Wilkerson 2009,
     *      IETF `draft-rayner-proquint-11`, and IPFS Multibase `p`). Reverts `InvalidLength` on
     *      odd byte length.
     * @param data Even-length byte payload.
     * @return out Hyphen-separated proquint string (`""` for empty input).
     */
    function encodeBytes(bytes memory data) internal pure returns (string memory out) {
        assembly ("memory-safe") {
            let len := mload(data)
            if and(len, 1) {
                mstore(0x00, 0x947d5a84) // `InvalidLength()`
                revert(0x1c, 0x04)
            }
            out := mload(0x40)
            if iszero(len) {
                mstore(out, 0)
                mstore(0x40, add(out, 0x20))
            }
            if len {
                let words := shr(1, len)
                let outLen := sub(mul(words, 6), 1)
                mstore(out, outLen)
                mstore(0x40, add(out, and(add(outLen, 0x3f), not(0x1f))))
                let c := CONSONANT_LOOKUP
                let v := VOWEL_LOOKUP
                let src := add(data, 0x20)
                let end := add(src, len)
                let dst := add(out, 0x20)
                for {} lt(src, end) {
                    src := add(src, 2)
                    dst := add(dst, 6)
                } {
                    let n := shr(240, mload(src))
                    mstore(
                        dst,
                        shl(
                            208,
                            or(
                                shl(40, byte(shr(12, n), c)),
                                or(
                                    shl(32, byte(and(shr(10, n), 0x03), v)),
                                    or(
                                        shl(24, byte(and(shr(6, n), 0x0f), c)),
                                        or(
                                            shl(16, byte(and(shr(4, n), 0x03), v)),
                                            or(shl(8, byte(and(n, 0x0f), c)), 0x2d)
                                        )
                                    )
                                )
                            )
                        )
                    )
                }
                mstore8(add(add(out, 0x20), outLen), 0)
            }
        }
    }

    /**
     * @notice Decode an ordered hyphen-separated proquint string back into raw bytes.
     * @dev Inverse of `encodeBytes` (no `P1 <= P2` sorting). Reverts `InvalidLength` when
     *      non-empty and `(len + 1) % 6 != 0`; reverts `InvalidCharacter` on any bad byte or
     *      separator.
     * @param input ASCII proquint bytes (`""` for empty output).
     * @return out Decoded even-length bytes.
     */
    function decodeBytes(bytes memory input) internal pure returns (bytes memory out) {
        assembly ("memory-safe") {
            let len := mload(input)
            out := mload(0x40)
            if iszero(len) {
                mstore(out, 0)
                mstore(0x40, add(out, 0x20))
            }
            if len {
                let adj := add(len, 1)
                if mod(adj, 6) {
                    mstore(0x00, 0x947d5a84) // `InvalidLength()`
                    revert(0x1c, 0x04)
                }
                let outLen := shl(1, div(adj, 6))
                mstore(out, outLen)
                mstore(0x40, add(out, and(add(outLen, 0x3f), not(0x1f))))
                let c := CONSONANT_MASK
                let v := VOWEL_MASK
                let a := DECODE_LOOKUP
                let src := add(input, 0x20)
                let dst := add(out, 0x20)
                let dstEnd := add(dst, outLen)
                let ok := 1
                for {} lt(dst, dstEnd) {
                    src := add(src, 6)
                    dst := add(dst, 2)
                } {
                    let w := mload(src)
                    let b0 := byte(0, w)
                    let b1 := byte(1, w)
                    let b2 := byte(2, w)
                    let b3 := byte(3, w)
                    let b4 := byte(4, w)
                    let sepOk := or(eq(add(dst, 2), dstEnd), eq(byte(5, w), 0x2d))
                    if iszero(
                        and(
                            1,
                            and(sepOk, and(and(shr(b0, c), and(shr(b2, c), shr(b4, c))), and(shr(b1, v), shr(b3, v))))
                        )
                    ) {
                        ok := 0
                        break
                    }
                    let h :=
                        add(
                            add(shl(12, byte(sub(b0, 97), a)), shl(10, byte(sub(b1, 97), a))),
                            add(shl(6, byte(sub(b2, 97), a)), add(shl(4, byte(sub(b3, 97), a)), byte(sub(b4, 97), a)))
                        )
                    mstore8(dst, shr(8, h))
                    mstore8(add(dst, 1), h)
                }
                if iszero(ok) {
                    mstore(0x00, 0x312a9f56) // `InvalidCharacter()`
                    revert(0x1c, 0x04)
                }
            }
        }
    }
}
