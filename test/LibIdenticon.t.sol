// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {Base64} from "solady/utils/Base64.sol";
import {LibString} from "solady/utils/LibString.sol";
import {LibProquint} from "../src/LibProquint.sol";
import {LibIdenticon} from "../src/LibIdenticon.sol";

/**
 * @notice Structural checks on `LibIdenticon.generate`, `tokenURI`, and trait helpers.
 */
contract LibIdenticonTest is Test {
    using LibString for string;

    address internal constant VITALIK = 0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045;

    function test_Generate_WellFormedSvg() public pure {
        string memory svg = LibIdenticon.generate(0x00000001, VITALIK);
        assertTrue(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"'));
        assertTrue(svg.endsWith("</svg>"));
        assertTrue(svg.contains("babab-babad"), "proquint label");
        assertTrue(svg.contains("0x00000001"), "normalized hex ID");
        assertTrue(
            svg.contains('<g transform="translate(100 80) scale(100)" shape-rendering="crispEdges">'),
            "blockies group is crisp"
        );
        // crispEdges belongs on the Blockies <g> only — the root <svg> (background + text)
        // must keep default smoothing.
        assertFalse(svg.slice(0, svg.indexOf(">") + 1).contains("shape-rendering"), "root <svg> stays smooth");
        assertTrue(svg.contains('fill="hsl('), "blockies colors");
        assertTrue(svg.contains('<rect width="1000" height="1000" fill="'), "background");
        assertFalse(svg.contains('rx="75"'), "square canvas -- wallets apply their own rounding");
        assertTrue(svg.contains("filter:drop-shadow(0 3px 4px #0009)"), "text drop-shadow");
        assertFalse(svg.contains('fill="#0008"'), "no scrim rects");
        assertTrue(
            svg.contains('<text x="500" y="985" textLength="805" lengthAdjust="spacingAndGlyphs" class="n">'),
            "name text spans 8 cells"
        );
        assertTrue(
            svg.contains('<text x="500" y="835" textLength="400" lengthAdjust="spacingAndGlyphs" class="i">'),
            "hex text spans 4 cells"
        );
        assertTrue(svg.contains("<use href="), "blockies mirror");
    }

    /**
     * @dev Hex ID renders `0x` + uppercase digits; `.n` alone sets `text-transform:uppercase`.
     */
    function test_Generate_UppercaseHex() public pure {
        string memory svg = LibIdenticon.generate(0xdeadbeef, VITALIK);
        assertTrue(svg.contains("0xBEEFDEAD"), "lowercase x + uppercase hex");
        assertFalse(svg.contains("0xbeefdead"), "no lowercase hex digits");
        assertTrue(svg.contains(".n{font-size:120px;text-transform:uppercase}"));
    }

    /**
     * @dev An ID and its half-swapped form must render identically.
     */
    function testFuzz_Generate_NormalizationInvariance(bytes4 id) public pure {
        bytes4 swapped = bytes4((uint32(id) << 16) | (uint32(id) >> 16));
        assertEq(LibIdenticon.generate(id, VITALIK), LibIdenticon.generate(swapped, VITALIK));
        assertEq(LibIdenticon.tokenURI(id, VITALIK), LibIdenticon.tokenURI(swapped, VITALIK));
    }

    function test_Generate_DependsOnOwner() public pure {
        string memory a = LibIdenticon.generate(0x00000001, VITALIK);
        string memory b = LibIdenticon.generate(0x00000001, address(0));
        assertTrue(keccak256(bytes(a)) != keccak256(bytes(b)));
    }

    // --- byte-level traits ------------------------------------------------------------

    function test_IsPalindrome() public pure {
        // palindrome, non-symmetric: "babad-dabab"
        assertTrue(LibIdenticon.isPalindrome(LibProquint.encode(0x00011000)));
        // symmetric, non-palindrome: "babad-babad"
        assertFalse(LibIdenticon.isPalindrome(LibProquint.encode(0x00010001)));
        // symmetric palindrome: "babab-babab"
        assertTrue(LibIdenticon.isPalindrome(LibProquint.encode(0x00000000)));
        // symmetric non-palindrome: "damuh-damuh"
        assertFalse(LibIdenticon.isPalindrome(LibProquint.encode(0x12341234)));
        // symmetric palindrome: "zuzuz-zuzuz"
        assertTrue(LibIdenticon.isPalindrome(LibProquint.encode(0xffffffff)));
        assertFalse(LibIdenticon.isPalindrome("babab-dabab"));
        assertTrue(LibIdenticon.isPalindrome("dabab-babad"));
    }

    /**
     * @dev Oracles `isPalindrome` against reversed second quint over fuzzed IDs.
     */
    function testFuzz_IsPalindrome(bytes4 id) public pure {
        bytes11 label = LibProquint.encode(id);
        bool expected = bytes5(label) == reverse5(label);
        assertEq(LibIdenticon.isPalindrome(label), expected);
    }

    function test_LeadingZeros() public pure {
        assertEq(LibIdenticon.leadingZeros(0x00000000), 4);
        assertEq(LibIdenticon.leadingZeros(0x00000001), 3);
        assertEq(LibIdenticon.leadingZeros(0x00010000), 3); // normalizes to 0x00000001
        assertEq(LibIdenticon.leadingZeros(0x0000ffff), 2);
        assertEq(LibIdenticon.leadingZeros(0x00120000), 3); // normalizes to 0x00000012
        assertEq(LibIdenticon.leadingZeros(0x00120034), 1);
        assertEq(LibIdenticon.leadingZeros(0x12000034), 1); // normalizes to 0x00341200
        assertEq(LibIdenticon.leadingZeros(0xffffffff), 0);
    }

    function testFuzz_LeadingZeros(bytes4 id) public pure {
        bytes4 n = LibProquint.normalize(id);
        uint256 expected;
        for (uint256 k; k < 4; k++) {
            if (n[k] != 0) break;
            expected++;
        }
        assertEq(LibIdenticon.leadingZeros(id), expected);
    }

    function test_Popcount() public pure {
        _assertPopcountClean(0x00000000, 0);
        _assertPopcountClean(0xffffffff, 32);
        _assertPopcountClean(0x00000001, 1);
        _assertPopcountClean(0x80000000, 1);
        _assertPopcountClean(0x55555555, 16);
        _assertPopcountClean(0xdeadbeef, 24);
    }

    function testFuzz_Popcount(bytes4 id) public pure {
        uint32 n = uint32(id);
        uint256 expected;
        for (uint256 k; k < 32; k++) expected += (n >> k) & 1;
        _assertPopcountClean(id, expected);
    }

    /**
     * @dev Asserts numeric result and clean upper bits (`raw >> 8 == 0`).
     */
    function _assertPopcountClean(bytes4 id, uint256 expected) internal pure {
        uint8 p = LibIdenticon.popcount(id);
        uint256 raw;
        assembly ("memory-safe") {
            raw := p
        }
        assertEq(raw >> 8, 0, "popcount dirty high bits");
        assertEq(p, expected);
    }

    function test_Distance() public pure {
        assertEq(LibIdenticon.distance(0x00000000), 0);
        assertEq(LibIdenticon.distance(0x12341234), 0); // symmetric
        assertEq(LibIdenticon.distance(0x00000001), 1);
        assertEq(LibIdenticon.distance(0x00010000), 1); // normalizes to 0x00000001
        assertEq(LibIdenticon.distance(0x0000ffff), 0xffff);
        assertEq(LibIdenticon.distance(0xffff0000), 0xffff);
        assertEq(LibIdenticon.distance(0xdeadbeef), 0xdead - 0xbeef);
    }

    function testFuzz_Distance(bytes4 id) public pure {
        bytes4 n = LibProquint.normalize(id);
        uint256 expected = uint256(uint16(bytes2(n << 16))) - uint256(uint16(bytes2(n)));
        assertEq(LibIdenticon.distance(id), expected);
    }

    function test_TokenURI() public pure {
        string memory uri = LibIdenticon.tokenURI(0x00000001, VITALIK);
        assertTrue(uri.startsWith("data:application/json;base64,"));
        string memory json = string(Base64.decode(uri.slice(29)));
        assertTrue(json.contains('"name":"babab-babad"'));
        assertTrue(json.contains("pronounceable"), "typo-free description");
        assertTrue(json.contains('"trait_type":"Symmetric","value":"false"'));
        assertTrue(json.contains('"trait_type":"Palindrome","value":"false"'));
        assertTrue(json.contains('"display_type":"number","trait_type":"Leading Zeros","value":3'));
        assertTrue(json.contains('"display_type":"number","trait_type":"Popcount","value":1'));
        assertTrue(json.contains('"display_type":"number","trait_type":"Distance","value":1'));
        assertTrue(json.contains('"trait_type":"First Name","value":"babab"'));
        assertTrue(json.contains('"trait_type":"Last Name","value":"babad"'));
        assertTrue(json.contains('"trait_type":"ID","value":"0x00000001"'));

        // The embedded image must base64-decode back to `generate`'s SVG document.
        string memory marker = '"image":"data:image/svg+xml;base64,';
        uint256 start = json.indexOf(marker) + bytes(marker).length;
        uint256 end = json.indexOf('"', start);
        string memory svg = string(Base64.decode(json.slice(start, end)));
        assertEq(svg, LibIdenticon.generate(0x00000001, VITALIK));
    }

    function test_TokenURI_Symmetric() public pure {
        string memory json = string(Base64.decode(LibIdenticon.tokenURI(0x12341234, VITALIK).slice(29)));
        assertTrue(json.contains('"trait_type":"Symmetric","value":"true"'));
        assertTrue(json.contains('"trait_type":"Palindrome","value":"false"')); // "damuh" != "humad"
        assertTrue(json.contains('"name":"damuh-damuh"'));
    }

    function test_ToHexAndNumBoundaries() public pure {
        assertEq(LibIdenticon._toHex(0x00000000), "0x00000000");
        assertEq(LibIdenticon._toHex(0x01234567), "0x01234567");
        assertEq(LibIdenticon._toHex(0x89abcdef), "0x89ABCDEF");
        assertEq(LibIdenticon._toHex(0xffffffff), "0xFFFFFFFF");

        assertEq(LibIdenticon._num(0), "0");
        assertEq(LibIdenticon._num(9), "9");
        assertEq(LibIdenticon._num(10), "10");
        assertEq(LibIdenticon._num(99), "99");
        assertEq(LibIdenticon._num(100), "100");
        assertEq(LibIdenticon._num(999), "999");
        assertEq(LibIdenticon._num(1000), "1000");
        assertEq(LibIdenticon._num(9999), "9999");
        assertEq(LibIdenticon._num(10000), "10000");
        assertEq(LibIdenticon._num(65535), "65535");
    }

    /**
     * @dev Oracles `_num` against Solady `LibString.toString` across all `uint16` values.
     */
    function testFuzz_NumMatchesSolady(uint16 v) public pure {
        assertEq(LibIdenticon._num(v), LibString.toString(v));
    }

    /**
     * @dev Oracles `_toHex` against `"0x"` + uppercase Solady `toHexStringNoPrefix`.
     */
    function testFuzz_ToHexMatchesSolady(bytes4 id) public pure {
        string memory expected =
            string.concat("0x", LibString.upper(LibString.toHexStringNoPrefix(uint256(uint32(id)), 4)));
        assertEq(LibIdenticon._toHex(id), expected);
    }

    function test_DirtyLowerBitsOnTraitHelpers() public pure {
        bytes4 clean4 = 0x0000dead;
        bytes4 dirty4;
        bytes11 clean11 = "dabab-babad";
        bytes11 dirty11;
        assembly ("memory-safe") {
            dirty4 := or(clean4, shr(32, not(0)))
            dirty11 := or(clean11, shr(88, not(0)))
        }
        bool pal = LibIdenticon.isPalindrome(dirty11);
        uint8 lz = LibIdenticon.leadingZeros(dirty4);
        uint8 popVal = LibIdenticon.popcount(dirty4);
        uint16 dist = LibIdenticon.distance(dirty4);

        assertEq(pal, LibIdenticon.isPalindrome(clean11));
        assertEq(lz, LibIdenticon.leadingZeros(clean4));
        assertEq(popVal, LibIdenticon.popcount(clean4));
        assertEq(dist, LibIdenticon.distance(clean4));
        assertEq(LibIdenticon._toHex(dirty4), "0x0000DEAD");

        uint256 raw;
        assembly ("memory-safe") {
            raw := pal
        }
        assertEq(raw >> 1, 0, "isPalindrome dirty upper bits");
        assembly ("memory-safe") {
            raw := lz
        }
        assertEq(raw >> 8, 0, "leadingZeros dirty upper bits");
        assembly ("memory-safe") {
            raw := popVal
        }
        assertEq(raw >> 8, 0, "popcount dirty upper bits");
        assembly ("memory-safe") {
            raw := dist
        }
        assertEq(raw >> 16, 0, "distance dirty upper bits");
    }

    /**
     * @dev Byte-reverses the second quint for the palindrome oracle.
     */
    function reverse5(bytes11 label) internal pure returns (bytes5) {
        return bytes5(bytes.concat(label[10], label[9], label[8], label[7], label[6]));
    }
}
