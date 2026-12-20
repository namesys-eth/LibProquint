// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Base64} from "solady/utils/Base64.sol";
import {LibProquint} from "./LibProquint.sol";
import {LibBlockies} from "LibBlockies/LibBlockies.sol";

/**
 * @title LibIdenticon
 * @notice Renders a proquint ID as a 1000x1000 SVG badge and ERC-721 `tokenURI` with traits.
 * @dev Blockies identicon centered at `translate(100 75) scale(100)` (`crispEdges` on `<g>`
 *      only), normalized `0x` + uppercase hex ID at y=825, uppercase label at y=975.
 */
library LibIdenticon {
    bytes32 private constant HEX_LOOKUP = "0123456789ABCDEF";

    /**
     * @notice True iff `label[0..4] == reverse(label[6..10])` (e.g. `babad-dabab`).
     * @param label 11-byte `cvcvc-cvcvc` label.
     * @return out Mirror symmetry around `-`.
     */
    function isPalindrome(bytes11 label) internal pure returns (bool out) {
        assembly ("memory-safe") {
            out := and(
                eq(byte(0, label), byte(10, label)),
                and(
                    eq(byte(1, label), byte(9, label)),
                    and(
                        eq(byte(2, label), byte(8, label)),
                        and(eq(byte(3, label), byte(7, label)), eq(byte(4, label), byte(6, label)))
                    )
                )
            )
        }
    }

    /**
     * @notice Count leading `0x00` bytes (0..4) of `normalize(id)`.
     * @dev Uses EIP-7939 `clz` (Osaka).
     * @param id Raw 4-byte ID (normalized internally).
     * @return out Leading zero byte count.
     */
    function leadingZeros(bytes4 id) internal pure returns (uint8 out) {
        return _leadingZeros(LibProquint.normalize(id));
    }

    /**
     * @dev Counts leading `0x00` bytes on an already-normalized `bytes4`.
     */
    function _leadingZeros(bytes4 n) private pure returns (uint8 out) {
        assembly ("memory-safe") {
            out := shr(3, clz(or(n, shr(32, not(0)))))
        }
    }

    /**
     * @notice Count the set bits (Hamming weight, 0..32) of a proquint ID.
     * @dev Classic SWAR bitcount on the 32-bit word.
     * @param id Raw 4-byte proquint ID.
     * @return out Number of set bits.
     */
    function popcount(bytes4 id) internal pure returns (uint8 out) {
        assembly ("memory-safe") {
            let n := shr(224, id)
            n := sub(n, and(shr(1, n), 0x55555555))
            n := add(and(n, 0x33333333), and(shr(2, n), 0x33333333))
            n := and(add(n, shr(4, n)), 0x0f0f0f0f)
            out := byte(28, mul(n, 0x01010101))
        }
    }

    /**
     * @notice Gap between the two halves of a proquint ID: `uint16(lo16) - uint16(hi16)` on the
     *         canonical form — always non-negative, `0` iff `isSymmetric`.
     * @param id Raw 4-byte proquint ID (normalized internally).
     * @return out Difference between the two 16-bit halves (0..65535).
     */
    function distance(bytes4 id) internal pure returns (uint16 out) {
        return _distance(LibProquint.normalize(id));
    }

    /**
     * @dev Half-gap on an already-normalized `bytes4`.
     */
    function _distance(bytes4 n) private pure returns (uint16 out) {
        assembly ("memory-safe") {
            out := sub(and(shr(224, n), 0xffff), shr(240, n))
        }
    }

    /**
     * @notice Generate a complete, self-contained proquint identicon SVG document.
     * @param id Raw 4-byte proquint ID (normalized internally).
     * @param owner Address whose Blockies identicon is drawn.
     * @return svg Full `<svg>` document.
     */
    function generate(bytes4 id, address owner) internal pure returns (string memory) {
        id = LibProquint.normalize(id);
        return _svg(_str(LibProquint.encode(id), 11), _toHex(id), owner);
    }

    /**
     * @notice Build a fully on-chain ERC-721 metadata JSON URI for a proquint ID.
     * @param id Raw 4-byte proquint ID (normalized internally).
     * @param owner Address whose Blockies identicon is drawn in the image.
     * @return `data:application/json;base64,...` URI with a base64 SVG `image` and traits.
     */
    function tokenURI(bytes4 id, address owner) internal pure returns (string memory) {
        id = LibProquint.normalize(id);
        bytes11 label = LibProquint.encode(id);
        string memory fullName = _str(label, 11);
        string memory hexId = _toHex(id);
        // Quints are the first and last 5 bytes of the `cvcvc-cvcvc` label — no re-encode.
        string memory p1 = _str(bytes32(label), 5);
        string memory p2 = _str(bytes32(label << 48), 5);

        string memory attributes = string.concat(
            '[{"trait_type":"Name","value":"',
            fullName,
            '"},{"trait_type":"ID","value":"',
            hexId,
            '"},{"trait_type":"Symmetric","value":"',
            LibProquint.isSymmetric(id) ? "true" : "false",
            '"},{"trait_type":"Palindrome","value":"',
            isPalindrome(label) ? "true" : "false",
            '"},{"display_type":"number","trait_type":"Leading Zeros","value":',
            _num(_leadingZeros(id)),
            "}"
        );
        attributes = string.concat(
            attributes,
            ',{"display_type":"number","trait_type":"Popcount","value":',
            _num(popcount(id)),
            '},{"display_type":"number","trait_type":"Distance","value":',
            _num(_distance(id)),
            '},{"trait_type":"First Name","value":"',
            p1,
            '"},{"trait_type":"Last Name","value":"',
            p2,
            '"}]'
        );
        string memory json = string.concat(
            '{"name":"',
            fullName,
            '","description":"Proquint - human-readable pronounceable identifier","image":"data:image/svg+xml;base64,',
            Base64.encode(bytes(_svg(fullName, hexId, owner))),
            '","attributes":',
            attributes,
            "}"
        );
        return string.concat("data:application/json;base64,", Base64.encode(bytes(json)));
    }

    /**
     * @dev Shared SVG builder for `generate` and `tokenURI`.
     */
    function _svg(string memory fullName, string memory hexId, address owner) private pure returns (string memory) {
        (string memory blockies, string memory bgColor) = LibBlockies.generateFragment(owner);
        return string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" style="user-select:none;font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace">',
            "<style>text{fill:#fff;font-weight:700;text-anchor:middle;stroke:#000;stroke-width:6px;stroke-linejoin:round;paint-order:stroke fill;filter:drop-shadow(0 3px 4px #0009)}",
            ".nm{font-size:120px;text-transform:uppercase}.id{font-size:60px;dominant-baseline:central}</style>",
            '<rect width="1000" height="1000" fill="',
            bgColor,
            '"/>',
            '<g transform="translate(100 75) scale(100)" shape-rendering="crispEdges">',
            blockies,
            "</g>",
            '<text x="500" y="825" textLength="400" lengthAdjust="spacingAndGlyphs" class="id">',
            hexId,
            "</text>",
            '<text x="500" y="975" textLength="808" lengthAdjust="spacingAndGlyphs" class="nm">',
            fullName,
            "</text></svg>"
        );
    }

    /**
     * @dev `"0x"` + 8 uppercase hex chars (`0xBEEFDEAD`), word-packed in one `mstore`.
     */
    function _toHex(bytes4 id) internal pure returns (string memory s) {
        assembly ("memory-safe") {
            let h := HEX_LOOKUP
            let n := shr(224, id)
            let w :=
                or(
                    shl(64, 0x3078),
                    or(
                        shl(56, byte(shr(28, n), h)),
                        or(
                            shl(48, byte(and(shr(24, n), 0x0f), h)),
                            or(
                                shl(40, byte(and(shr(20, n), 0x0f), h)),
                                or(
                                    shl(32, byte(and(shr(16, n), 0x0f), h)),
                                    or(
                                        shl(24, byte(and(shr(12, n), 0x0f), h)),
                                        or(
                                            shl(16, byte(and(shr(8, n), 0x0f), h)),
                                            or(shl(8, byte(and(shr(4, n), 0x0f), h)), byte(and(n, 0x0f), h))
                                        )
                                    )
                                )
                            )
                        )
                    )
                )
            s := mload(0x40)
            mstore(0x40, add(s, 0x40))
            mstore(s, 10)
            mstore(add(s, 0x20), shl(176, w))
        }
    }

    /**
     * @dev Materializes a fixed left-aligned `bytes32` slice of length `len <= 32` as a `string`.
     */
    function _str(bytes32 data, uint256 len) private pure returns (string memory s) {
        assembly ("memory-safe") {
            s := mload(0x40)
            mstore(0x40, add(s, 0x40))
            mstore(s, len)
            mstore(add(s, 0x20), data)
        }
    }

    /**
     * @dev Decimal string for `v <= 65535` (max 5 digits), written backward into scratch memory.
     */
    function _num(uint256 v) internal pure returns (string memory s) {
        assembly ("memory-safe") {
            let scratch := mload(0x40)
            mstore(0x40, add(scratch, 0x40))
            let e := add(scratch, 0x40)
            for {} 1 {} {
                e := sub(e, 1)
                mstore8(e, add(48, mod(v, 10)))
                v := div(v, 10)
                if iszero(v) { break }
            }
            s := sub(e, 0x20)
            mstore(s, sub(add(scratch, 0x40), e))
        }
    }
}
