// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibString} from "solady/utils/LibString.sol";
import {LibProquint} from "../src/LibProquint.sol";
import {LibProquintHarness} from "./LibProquintHarness.sol";

contract LibProquintTest is Test {
    LibProquintHarness internal harness;

    function setUp() public {
        harness = new LibProquintHarness();
    }

    /**
     * @dev Pin role masks against Solady's `LibString.to7BitASCIIAllowedLookup`.
     */
    function test_MasksMatchSoladyLookup() public pure {
        assertEq(LibProquint.CONSONANT_MASK, LibString.to7BitASCIIAllowedLookup("bdfghjklmnprstvz"));
        assertEq(LibProquint.VOWEL_MASK, LibString.to7BitASCIIAllowedLookup("aiou"));
    }

    function test_KnownVectors() public view {
        assertEq(harness.encodeQuint(0x0000), bytes5("babab"));
        assertEq(harness.encodeQuint(0xffff), bytes5("zuzuz"));
        assertEq(harness.encode(0x00000000), bytes11("babab-babab"));
        assertEq(harness.encode(0x00000001), bytes11("babab-babad"), "smaller half first");
        assertEq(harness.encode(0x00010000), bytes11("babab-babad"), "auto-normalizes");
        assertEq(harness.encode(0xffffffff), bytes11("zuzuz-zuzuz"));

        assertEq(harness.decodeQuint("babab"), bytes2(0x0000));
        assertEq(harness.decodeQuint("zuzuz"), bytes2(0xffff));
        assertEq(harness.decode("babab-babad"), bytes4(0x00000001));
        assertEq(harness.decode("babad-babab"), bytes4(0x00000001), "decode auto-normalizes");

        assertTrue(harness.isSymmetric(0x00000000), "0 is symmetric");
        assertTrue(harness.isSymmetric(0x12341234));
        assertFalse(harness.isSymmetric(0x12341235));
        assertFalse(harness.isSymmetric(0x00010000));

        assertEq(harness.normalize(0x00010000), bytes4(0x00000001));
        assertEq(harness.normalize(0x00000001), bytes4(0x00000001), "already normalized");
    }

    /**
     * @dev ERC-137: `namehash("babab-babab") = keccak256(0x00*32 || keccak256(label))`.
     */
    function test_NamehashVectors() public view {
        bytes32 expected = 0x19d43c136385032645efc89c46c68e91266ce4f2a7e42fd03e26e2cfa960e6e3;
        assertEq(harness.namehash(bytes11("babab-babab")), expected);
        assertEq(harness.namehash4(0x00000000), expected);

        (bytes11 label, bytes32 node) = harness.hashId(0x00000000);
        assertEq(label, bytes11("babab-babab"));
        assertEq(node, expected);

        (label, node) = harness.hashId(0x00010000); // normalizes to 0x00000001
        assertEq(label, bytes11("babab-babad"));
        assertEq(node, harness.namehash(bytes11("babab-babad")));
    }

    function testFuzz_EncodeQuintDecodeQuintRoundTrip(bytes2 id) public view {
        assertEq(harness.decodeQuint(harness.encodeQuint(id)), id);
    }

    function testFuzz_EncodeDecodeRoundTrip(bytes4 id) public view {
        assertEq(harness.decode(harness.encode(id)), harness.normalize(id));
    }

    /**
     * @dev Encode is order-insensitive: canonical half ordering.
     */
    function testFuzz_EncodeIsCanonical(bytes4 id) public view {
        bytes4 swapped = bytes4((uint32(id) << 16) | (uint32(id) >> 16));
        assertEq(harness.encode(id), harness.encode(swapped));
        assertEq(harness.encode(id), harness.encode(harness.normalize(id)));
    }

    function testFuzz_Normalize(bytes4 id) public view {
        bytes4 n = harness.normalize(id);
        assertLe(uint16(bytes2(n)), uint16(bytes2(n << 16)), "smaller half must come first");
        assertEq(n, harness.normalize(n), "idempotent");
        bytes4 swapped = bytes4((uint32(id) << 16) | (uint32(id) >> 16));
        assertEq(n, harness.normalize(swapped), "order-insensitive");
    }

    function testFuzz_IsSymmetric(bytes2 a, bytes2 b) public view {
        bytes4 id = bytes4((uint32(uint16(a)) << 16) | uint32(uint16(b)));
        assertEq(harness.isSymmetric(id), a == b);
    }

    function testFuzz_HashId(bytes4 id) public view {
        (bytes11 label, bytes32 node) = harness.hashId(id);
        assertEq(label, harness.encode(id));
        assertEq(node, harness.namehash(label));
        assertEq(node, harness.namehash4(id));
        bytes4 swapped = bytes4((uint32(id) << 16) | (uint32(id) >> 16));
        (, bytes32 nodeSwapped) = harness.hashId(swapped);
        assertEq(node, nodeSwapped, "namehash is canonical");
    }

    /**
     * @dev Independent ERC-137 reference formula.
     */
    function testFuzz_NamehashIsERC137(bytes4 id) public view {
        bytes11 label = harness.encode(id);
        bytes32 expected = keccak256(abi.encodePacked(bytes32(0), keccak256(abi.encodePacked(label))));
        assertEq(harness.namehash(label), expected);
    }

    /**
     * @dev Verifies ENSIP-10 DNS wire-format namehash for root, 2-quint, 3-quint, and dotted names.
     */
    function test_DnsNamehash() public view {
        assertEq(harness.dnsNamehash(hex"00"), bytes32(0), "root");
        assertEq(
            harness.dnsNamehash(abi.encodePacked(uint8(11), "babad-lusab", uint8(0))),
            harness.namehash("babad-lusab"),
            "single 2-quint label"
        );

        bytes32 expected3 = keccak256(abi.encodePacked(bytes32(0), keccak256("vital-babad-lusab")));
        assertEq(
            harness.dnsNamehash(abi.encodePacked(uint8(17), "vital-babad-lusab", uint8(0))),
            expected3,
            "single 3-quint label"
        );

        bytes32 baseNode = harness.namehash("babad-lusab");
        bytes32 expectedSub = keccak256(abi.encodePacked(baseNode, keccak256("vital")));
        assertEq(
            harness.dnsNamehash(abi.encodePacked(uint8(5), "vital", uint8(11), "babad-lusab", uint8(0))),
            expectedSub,
            "wildcard sub-label"
        );

        bytes32 ethNode = keccak256(abi.encodePacked(bytes32(0), keccak256("eth")));
        bytes32 baseEthNode = keccak256(abi.encodePacked(ethNode, keccak256("babad-lusab")));
        bytes32 expectedSubEth = keccak256(abi.encodePacked(baseEthNode, keccak256("vital")));
        assertEq(
            harness.dnsNamehash(
                abi.encodePacked(uint8(5), "vital", uint8(11), "babad-lusab", uint8(3), "eth", uint8(0))
            ),
            expectedSubEth,
            "dotted sub.base.eth"
        );
        assertTrue(expected3 != expectedSub, "hyphenated 3-quint differs from dotted sub.base");

        // 4-label tree: a.b.babad-lusab.eth
        bytes32 bNode = keccak256(abi.encodePacked(baseEthNode, keccak256("b")));
        bytes32 aNode = keccak256(abi.encodePacked(bNode, keccak256("a")));
        assertEq(
            harness.dnsNamehash(
                abi.encodePacked(uint8(1), "a", uint8(1), "b", uint8(11), "babad-lusab", uint8(3), "eth", uint8(0))
            ),
            aNode,
            "4-label tree"
        );

        // max-length 255-byte label
        bytes memory maxLabel = new bytes(255);
        for (uint256 k; k < 255; k++) maxLabel[k] = "a";
        bytes32 expectedMax = keccak256(abi.encodePacked(bytes32(0), keccak256(maxLabel)));
        assertEq(harness.dnsNamehash(abi.encodePacked(uint8(255), maxLabel, uint8(0))), expectedMax, "255-byte label");
    }

    function testFuzz_DnsNamehashMatchesSingleLabel(bytes4 id) public view {
        bytes11 label = harness.encode(id);
        bytes memory dns = abi.encodePacked(uint8(11), label, uint8(0));
        assertEq(harness.dnsNamehash(dns), harness.namehash(label));
    }

    /**
     * @dev Oracles multi-label DNS wire namehash against recursive ERC-137 hashing.
     */
    function testFuzz_DnsNamehashMultiLabel(bytes4 baseId, bytes5 sub1, bytes5 sub2) public view {
        bytes11 baseLabel = harness.encode(baseId);
        bytes memory dns = abi.encodePacked(uint8(5), sub1, uint8(5), sub2, uint8(11), baseLabel, uint8(0));
        bytes32 expected = keccak256(abi.encodePacked(bytes32(0), keccak256(abi.encodePacked(baseLabel))));
        expected = keccak256(abi.encodePacked(expected, keccak256(abi.encodePacked(sub2))));
        expected = keccak256(abi.encodePacked(expected, keccak256(abi.encodePacked(sub1))));
        assertEq(harness.dnsNamehash(dns), expected);
    }

    /**
     * @dev Validates `dnsNamehash` accepts iff input is a complete, non-empty null-terminated DNS wire name.
     */
    function testFuzz_DnsNamehashValidates(bytes memory raw) public view {
        bool valid = _isValidDnsName(raw);
        (bool ok, bytes memory ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.dnsNamehash, (raw)));
        if (valid) {
            assertTrue(ok, "rejected valid DNS name");
        } else {
            assertFalse(ok, "accepted invalid DNS name");
            assertEq(ret.length, 4, "bare selector");
            assertEq(bytes4(ret), LibProquint.InvalidDNSName.selector, "wrong selector");
        }
    }

    function test_DnsNamehashRevertsInvalid() public view {
        bytes[5] memory bad = [
            bytes(""),
            bytes(hex"05766974616c"), // missing 0x00 terminator
            bytes(hex"0576697400"), // truncated label
            bytes(hex"0000"), // trailing byte after root
            bytes(hex"05766974616c0001") // trailing byte after terminator
        ];
        for (uint256 k; k < bad.length; k++) {
            (bool ok, bytes memory ret) =
                address(harness).staticcall(abi.encodeCall(LibProquintHarness.dnsNamehash, (bad[k])));
            assertFalse(ok, "should revert");
            assertEq(ret.length, 4, "bare selector");
            assertEq(bytes4(ret), LibProquint.InvalidDNSName.selector, "wrong selector");
        }
    }

    /**
     * @dev Verifies ordered `encodeBytes`/`decodeBytes` (no `P1 <= P2` sorting).
     */
    function test_EncodeDecodeBytes() public view {
        assertEq(harness.encodeBytes(""), "");
        assertEq(harness.decodeBytes(""), "");

        assertEq(harness.encodeBytes(hex"7f00"), "lusab");
        assertEq(harness.decodeBytes("lusab"), hex"7f00");

        // Unnormalized Wilkerson order preserved
        assertEq(harness.encodeBytes(hex"7f000001"), "lusab-babad");
        assertEq(harness.decodeBytes("lusab-babad"), hex"7f000001");

        // 6-byte (3-quint), 20-byte (address), and 32-byte (word) round-trips
        bytes memory b6 = hex"deadbeef1234";
        assertEq(harness.encodeBytes(b6), "tupot-ruroz-damuh");
        assertEq(harness.decodeBytes("tupot-ruroz-damuh"), b6);

        bytes memory b20 = hex"d8da6bf26964af9d7eed9e03e53415d37aa96045";
        assertEq(harness.decodeBytes(bytes(harness.encodeBytes(b20))), b20);

        bytes memory b32 = abi.encodePacked(keccak256("libproquint"));
        assertEq(harness.decodeBytes(bytes(harness.encodeBytes(b32))), b32);
    }

    function testFuzz_EncodeDecodeBytesRoundTrip(bytes memory data) public view {
        if (data.length & 1 != 0) {
            data = abi.encodePacked(data, bytes1(0));
        }
        assertEq(harness.decodeBytes(bytes(harness.encodeBytes(data))), data);
    }

    /**
     * @dev Odd-length payloads must revert with bare `InvalidLength()`.
     */
    function testFuzz_EncodeBytesOddReverts(bytes memory data) public view {
        if (data.length & 1 == 0) {
            data = abi.encodePacked(data, bytes1(0));
        }
        (bool ok, bytes memory ret) =
            address(harness).staticcall(abi.encodeCall(LibProquintHarness.encodeBytes, (data)));
        assertFalse(ok, "odd length accepted");
        assertEq(ret.length, 4, "bare selector");
        assertEq(bytes4(ret), LibProquint.InvalidLength.selector, "wrong selector");
    }

    /**
     * @dev Validates `decodeBytes` length, separator, and role checks plus ordered round-trip.
     */
    function testFuzz_DecodeBytesValidates(bytes memory input) public view {
        (bool ok, bytes memory ret) =
            address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeBytes, (input)));
        uint256 len = input.length;
        if (len == 0) {
            assertTrue(ok, "empty rejected");
            assertEq(abi.decode(ret, (bytes)).length, 0, "empty non-zero");
            return;
        }
        if ((len + 1) % 6 != 0) {
            assertFalse(ok, "bad length accepted");
            assertEq(ret.length, 4, "bare selector");
            assertEq(bytes4(ret), LibProquint.InvalidLength.selector, "wrong selector");
            return;
        }
        bool valid = true;
        uint256 words = (len + 1) / 6;
        for (uint256 i; i < words; i++) {
            uint256 off = i * 6;
            bytes5 q =
                bytes5(abi.encodePacked(input[off], input[off + 1], input[off + 2], input[off + 3], input[off + 4]));
            if (!_isValidQuint(q)) {
                valid = false;
                break;
            }
            if (i + 1 < words && input[off + 5] != bytes1("-")) {
                valid = false;
                break;
            }
        }
        if (valid) {
            assertTrue(ok, "rejected valid proquint bytes");
            bytes memory decoded = abi.decode(ret, (bytes));
            assertEq(harness.encodeBytes(decoded), string(input), "ordered round-trip mismatch");
        } else {
            assertFalse(ok, "accepted invalid proquint bytes");
            _assertInvalidCharacter(ret);
        }
    }

    function test_EncodeDecodeBytesReverts() public view {
        (bool ok, bytes memory ret) =
            address(harness).staticcall(abi.encodeCall(LibProquintHarness.encodeBytes, (hex"01")));
        assertFalse(ok);
        assertEq(bytes4(ret), LibProquint.InvalidLength.selector);

        (ok, ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeBytes, ("baba")));
        assertFalse(ok);
        assertEq(bytes4(ret), LibProquint.InvalidLength.selector);

        (ok, ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeBytes, ("babab-")));
        assertFalse(ok);
        assertEq(bytes4(ret), LibProquint.InvalidLength.selector);

        (ok, ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeBytes, ("babab_babab")));
        assertFalse(ok);
        assertEq(bytes4(ret), LibProquint.InvalidCharacter.selector);

        (ok, ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeBytes, ("aabab-babab")));
        assertFalse(ok);
        assertEq(bytes4(ret), LibProquint.InvalidCharacter.selector);
    }

    /**
     * @dev Decode succeeds iff every byte matches its role mask; otherwise reverts `InvalidCharacter`.
     */
    function testFuzz_Decode1Validates(bytes5 input) public view {
        (bool ok, bytes memory ret) =
            address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeQuint, (input)));
        if (ok) {
            assertTrue(_isValidQuint(input), "accepted invalid quint");
        } else {
            assertFalse(_isValidQuint(input), "rejected valid quint");
            _assertInvalidCharacter(ret);
        }
    }

    function testFuzz_DecodeValidates(bytes11 input) public view {
        (bool ok, bytes memory ret) = address(harness).staticcall(abi.encodeCall(LibProquintHarness.decode, (input)));
        if (ok) {
            assertTrue(_isValidLabel(input), "accepted invalid label");
        } else {
            assertFalse(_isValidLabel(input), "rejected valid label");
            _assertInvalidCharacter(ret);
        }
    }

    /**
     * @dev Rejects bytes `< 97`, `>= 128`, and out-of-alphabet lowercase letters at every slot.
     */
    function test_Decode1RejectsInvalidAtEveryPosition() public {
        bytes1[6] memory bad = [bytes1(0x00), bytes1("0"), bytes1("`"), bytes1("c"), bytes1("y"), bytes1(0xff)];
        for (uint256 p; p < 5; p++) {
            for (uint256 k; k < bad.length; k++) {
                _expectBadDecode1(_mutate5("babab", p, bad[k]));
            }
        }
    }

    /**
     * @dev Rejects vowels in consonant slots, consonants in vowel slots, and `-` in letter slots.
     */
    function test_Decode1RejectsWrongRole() public {
        _expectBadDecode1("aabab"); // vowel at 0
        _expectBadDecode1("bbbab"); // consonant at 1
        _expectBadDecode1("baaab"); // vowel at 2
        _expectBadDecode1("babbb"); // consonant at 3
        _expectBadDecode1("babaa"); // vowel at 4
        _expectBadDecode1("-abab"); // separator at 0
        _expectBadDecode1("bab-b"); // separator at 3
    }

    function test_DecodeRejectsInvalidAtEveryPosition() public {
        bytes1[6] memory bad = [bytes1(0x00), bytes1("0"), bytes1("`"), bytes1("c"), bytes1("y"), bytes1(0xff)];
        for (uint256 p; p < 11; p++) {
            if (p == 5) continue; // separator position covered below
            for (uint256 k; k < bad.length; k++) {
                _expectBadDecode(_mutate11("babab-babab", p, bad[k]));
            }
        }
    }

    function test_DecodeRejectsBadSeparator() public {
        bytes1[4] memory bad = [bytes1("a"), bytes1("0"), bytes1(0x00), bytes1("/")];
        for (uint256 k; k < bad.length; k++) {
            _expectBadDecode(_mutate11("babab-babab", 5, bad[k]));
        }
        _expectBadDecode("babab-babb"); // 10 bytes padded — pos 5 is 'b' not '-'
    }

    function test_DecodeRejectsWrongRole() public {
        _expectBadDecode("aabab-babab"); // vowel at 0
        _expectBadDecode("babab-aabab"); // vowel at 6
        _expectBadDecode("bbbab-babab"); // consonant at 1
        _expectBadDecode("babab-bbabb"); // consonant at 7
        _expectBadDecode("babab-babaa"); // vowel at 10
        _expectBadDecode("-abab-babab"); // separator at 0
        _expectBadDecode("babab-bab-b"); // separator at 9
    }

    /**
     * @dev Exhaustively checks all 256 byte values at every position of `decode1`.
     */
    function test_Decode1ExhaustiveByteValidation() public view {
        for (uint256 p; p < 5; p++) {
            uint128 mask = (p & 1) == 0 ? LibProquint.CONSONANT_MASK : LibProquint.VOWEL_MASK;
            for (uint256 b; b < 256; b++) {
                bytes5 input = _mutate5("babab", p, bytes1(uint8(b)));
                (bool ok, bytes memory ret) =
                    address(harness).staticcall(abi.encodeCall(LibProquintHarness.decodeQuint, (input)));
                if (_in(mask, bytes1(uint8(b)))) {
                    assertTrue(ok, "rejected valid byte");
                } else {
                    assertFalse(ok, "accepted invalid byte");
                    _assertInvalidCharacter(ret);
                }
            }
        }
    }

    /**
     * @dev Exhaustively checks all 256 byte values at every position of `decode` (incl. `-` at 5).
     */
    function test_DecodeExhaustiveByteValidation() public view {
        for (uint256 p; p < 11; p++) {
            for (uint256 b; b < 256; b++) {
                bytes1 ch = bytes1(uint8(b));
                bytes11 input = _mutate11("babab-babab", p, ch);
                bool expectedOk = p == 5
                    ? ch == bytes1("-")
                    : _in(
                        (p == 1 || p == 3 || p == 7 || p == 9) ? LibProquint.VOWEL_MASK : LibProquint.CONSONANT_MASK, ch
                    );
                (bool ok, bytes memory ret) =
                    address(harness).staticcall(abi.encodeCall(LibProquintHarness.decode, (input)));
                if (expectedOk) {
                    assertTrue(ok, "rejected valid byte");
                } else {
                    assertFalse(ok, "accepted invalid byte");
                    _assertInvalidCharacter(ret);
                }
            }
        }
    }

    /**
     * @dev Verifies dirty lower bits on fixed-bytes inputs are ignored and outputs are clean.
     */
    function test_DirtyLowerBitsIgnoredAndOutputsClean() public pure {
        uint256 raw;
        {
            bytes2 clean2 = 0x1234;
            bytes2 dirty2;
            assembly ("memory-safe") {
                dirty2 := or(clean2, shr(16, not(0)))
            }
            bytes5 e1 = LibProquint.encodeQuint(dirty2);
            assertEq(e1, LibProquint.encodeQuint(clean2));
            assembly ("memory-safe") {
                raw := e1
            }
            assertEq(raw << 40, 0, "encode1 dirty lower bits");
        }
        {
            bytes4 clean4 = 0xdeadbeef;
            bytes4 dirty4;
            assembly ("memory-safe") {
                dirty4 := or(clean4, shr(32, not(0)))
            }
            bytes11 e = LibProquint.encode(dirty4);
            assertEq(e, LibProquint.encode(clean4));
            assembly ("memory-safe") {
                raw := e
            }
            assertEq(raw << 88, 0, "encode dirty lower bits");

            bytes4 norm = LibProquint.normalize(dirty4);
            assertEq(norm, LibProquint.normalize(clean4));
            assembly ("memory-safe") {
                raw := norm
            }
            assertEq(raw << 32, 0, "normalize dirty lower bits");

            bool sym = LibProquint.isSymmetric(dirty4);
            assertEq(sym, LibProquint.isSymmetric(clean4));
            assembly ("memory-safe") {
                raw := sym
            }
            assertEq(raw >> 1, 0, "isSymmetric dirty upper bits");

            (bytes11 hl, bytes32 hn) = LibProquint.hashId(dirty4);
            assertEq(hl, LibProquint.encode(clean4));
            assertEq(hn, LibProquint.namehashId(clean4));
        }
        {
            bytes5 clean5 = "vital";
            bytes5 dirty5;
            assembly ("memory-safe") {
                dirty5 := or(clean5, shr(40, not(0)))
            }
            bytes2 d1 = LibProquint.decodeQuint(dirty5);
            assertEq(d1, LibProquint.decodeQuint(clean5));
            assembly ("memory-safe") {
                raw := d1
            }
            assertEq(raw << 16, 0, "decode1 dirty lower bits");
        }
        {
            bytes11 clean11 = "vital-robot";
            bytes11 dirty11;
            assembly ("memory-safe") {
                dirty11 := or(clean11, shr(88, not(0)))
            }
            bytes4 d = LibProquint.decode(dirty11);
            assertEq(d, LibProquint.decode(clean11));
            assertEq(LibProquint.namehash(dirty11), LibProquint.namehash(clean11));
            assembly ("memory-safe") {
                raw := d
            }
            assertEq(raw << 32, 0, "decode dirty lower bits");
        }
    }

    /**
     * @dev Pins normalization boundaries across half-width extremes.
     */
    function test_NormalizationBoundaries() public view {
        assertEq(harness.normalize(0x00000000), bytes4(0x00000000));
        assertEq(harness.normalize(0x00000001), bytes4(0x00000001));
        assertEq(harness.normalize(0x00010000), bytes4(0x00000001));
        assertEq(harness.normalize(0x0000ffff), bytes4(0x0000ffff));
        assertEq(harness.normalize(0xffff0000), bytes4(0x0000ffff));
        assertEq(harness.normalize(0x7fff8000), bytes4(0x7fff8000));
        assertEq(harness.normalize(0x80007fff), bytes4(0x7fff8000));
        assertEq(harness.normalize(0x80008000), bytes4(0x80008000));
        assertEq(harness.normalize(0xfffeffff), bytes4(0xfffeffff));
        assertEq(harness.normalize(0xfffffffe), bytes4(0xfffeffff));
        assertEq(harness.normalize(0xffffffff), bytes4(0xffffffff));
    }

    /**
     * @dev Pins all 10 IPv4 vectors from Wilkerson's 2009 paper (MSB-first, min half first).
     */
    function test_WilkersonSpecVectors() public view {
        assertEq(harness.encode(0x7f000001), bytes11("babad-lusab")); // 127.0.0.1: lusab-babad
        assertEq(harness.encode(0x3f54dcc1), bytes11("gutih-tugad")); // 63.84.220.193: gutih-tugad
        assertEq(harness.encode(0x3f760723), bytes11("bisog-gutuk")); // 63.118.7.35: gutuk-bisog
        assertEq(harness.encode(0x8c62c18d), bytes11("mudof-sakat")); // 140.98.193.141: mudof-sakat
        assertEq(harness.encode(0x40ff06c8), bytes11("biram-haguz")); // 64.255.6.200: haguz-biram
        assertEq(harness.encode(0x801e342d), bytes11("gibot-mabiv")); // 128.30.52.45: mabiv-gibot
        assertEq(harness.encode(0x93437702), bytes11("lisaf-natag")); // 147.67.119.2: natag-lisaf
        assertEq(harness.encode(0xd43afd44), bytes11("tibup-zujah")); // 212.58.253.68: tibup-zujah
        assertEq(harness.encode(0xd82344d7), bytes11("higil-tobog")); // 216.35.68.215: tobog-higil
        assertEq(harness.encode(0x0c6e6ecc), bytes11("budov-kuras")); // 12.110.110.204: budov-kuras
    }

    function test_Decode1AcceptsEveryValidCharacter() public view {
        string memory consonants = "bdfghjklmnprstvz";
        string memory vowels = "aiou";
        bytes memory c = bytes(consonants);
        bytes memory v = bytes(vowels);
        for (uint256 i; i < c.length; i++) {
            for (uint256 k; k < v.length; k++) {
                bytes5 quint = bytes5(
                    (uint40(uint8(c[i])) << 32) | (uint40(uint8(v[k])) << 24) | (uint40(uint8(c[i])) << 16)
                        | (uint40(uint8(v[k])) << 8) | uint40(uint8(c[i]))
                );
                harness.decodeQuint(quint); // must not revert
            }
        }
    }

    function _assertInvalidCharacter(bytes memory ret) internal pure {
        assertEq(ret.length, 4, "revert data must be a bare selector");
        assertEq(
            keccak256(ret), keccak256(abi.encodePacked(LibProquint.InvalidCharacter.selector)), "wrong revert reason"
        );
    }

    function _expectBadDecode1(bytes5 input) internal {
        vm.expectRevert(LibProquint.InvalidCharacter.selector);
        harness.decodeQuint(input);
    }

    function _expectBadDecode(bytes11 input) internal {
        vm.expectRevert(LibProquint.InvalidCharacter.selector);
        harness.decode(input);
    }

    /**
     * @dev Independent mask-membership oracle for fuzz tests.
     */
    function _isValidQuint(bytes5 q) internal pure returns (bool) {
        return _in(LibProquint.CONSONANT_MASK, q[0]) && _in(LibProquint.VOWEL_MASK, q[1])
            && _in(LibProquint.CONSONANT_MASK, q[2]) && _in(LibProquint.VOWEL_MASK, q[3])
            && _in(LibProquint.CONSONANT_MASK, q[4]);
    }

    function _isValidLabel(bytes11 l) internal pure returns (bool) {
        return _in(LibProquint.CONSONANT_MASK, l[0]) && _in(LibProquint.VOWEL_MASK, l[1])
            && _in(LibProquint.CONSONANT_MASK, l[2]) && _in(LibProquint.VOWEL_MASK, l[3])
            && _in(LibProquint.CONSONANT_MASK, l[4]) && l[5] == bytes1("-") && _in(LibProquint.CONSONANT_MASK, l[6])
            && _in(LibProquint.VOWEL_MASK, l[7]) && _in(LibProquint.CONSONANT_MASK, l[8])
            && _in(LibProquint.VOWEL_MASK, l[9]) && _in(LibProquint.CONSONANT_MASK, l[10]);
    }

    function _isValidDnsName(bytes memory raw) internal pure returns (bool) {
        if (raw.length == 0) return false;
        uint256 pos;
        while (pos < raw.length) {
            uint256 labelLen = uint8(raw[pos]);
            pos++;
            if (labelLen == 0) {
                return pos == raw.length;
            }
            if (pos + labelLen > raw.length) return false;
            pos += labelLen;
        }
        return false;
    }

    function _in(uint128 mask, bytes1 ch) internal pure returns (bool) {
        return mask & (uint128(1) << uint8(ch)) != 0;
    }

    function _mutate5(bytes5 label, uint256 pos, bytes1 ch) internal pure returns (bytes5) {
        uint256 w = uint256(uint40(label));
        uint256 shift = 8 * (4 - pos);
        w = (w & ~(uint256(0xff) << shift)) | (uint256(uint8(ch)) << shift);
        return bytes5(uint40(w));
    }

    function _mutate11(bytes11 label, uint256 pos, bytes1 ch) internal pure returns (bytes11) {
        uint256 w = uint256(uint88(label));
        uint256 shift = 8 * (10 - pos);
        w = (w & ~(uint256(0xff) << shift)) | (uint256(uint8(ch)) << shift);
        return bytes11(uint88(w));
    }
}
