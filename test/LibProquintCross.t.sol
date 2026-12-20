// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibProquintHarness} from "./LibProquintHarness.sol";

/**
 * @notice Cross-checks `src/LibProquint.sol` against `LibProquintBaseline` on values, reverts, and gas.
 */
contract LibProquintCrossTest is Test {
    LibProquintHarness internal harness;

    bytes2 internal constant HALF = 0x7a1b;
    bytes4 internal constant ID = 0x7a1bcdef;

    function setUp() public {
        harness = new LibProquintHarness();
    }

    /**
     * @dev Fuzzes all entry points; success flags and raw returndata must match byte-for-byte.
     */
    function testFuzz_Equivalence(bytes2 h, bytes4 id, bytes5 quint, bytes11 label) public view {
        _assertSame(
            "encodeQuint", abi.encodeCall(harness.encodeQuint, (h)), abi.encodeCall(harness.encode1Baseline, (h))
        );
        _assertSame("encode", abi.encodeCall(harness.encode, (id)), abi.encodeCall(harness.encodeBaseline, (id)));
        _assertSame(
            "decodeQuint",
            abi.encodeCall(harness.decodeQuint, (quint)),
            abi.encodeCall(harness.decode1Baseline, (quint))
        );
        _assertSame("decode", abi.encodeCall(harness.decode, (label)), abi.encodeCall(harness.decodeBaseline, (label)));
        _assertSame(
            "isSymmetric", abi.encodeCall(harness.isSymmetric, (id)), abi.encodeCall(harness.isSymmetricBaseline, (id))
        );
        _assertSame(
            "normalize", abi.encodeCall(harness.normalize, (id)), abi.encodeCall(harness.normalizeBaseline, (id))
        );
        _assertSame("hashId", abi.encodeCall(harness.hashId, (id)), abi.encodeCall(harness.hashIDBaseline, (id)));
        _assertSame(
            "namehash4", abi.encodeCall(harness.namehash4, (id)), abi.encodeCall(harness.namehash4Baseline, (id))
        );
        _assertSame(
            "namehash", abi.encodeCall(harness.namehash, (label)), abi.encodeCall(harness.namehashBaseline, (label))
        );
    }

    /**
     * @dev Compares gas inside one external call via `measure*`; asserts values match too.
     */
    function testFuzz_GasBeatsBaseline(bytes2 h, bytes4 id) public view {
        bytes11 label = harness.encodeBaseline(id); // a valid label for the decoders
        bytes5 quint = bytes5(label);
        uint256 o;
        uint256 b;

        {
            bytes5 a;
            bytes5 c;
            (o, b, a, c) = harness.measureEncode1(h);
            assertEq(a, c);
            _assertCheaper("encode1", o, b);
        }
        {
            bytes11 a;
            bytes11 c;
            (o, b, a, c) = harness.measureEncode(id);
            assertEq(a, c);
            _assertCheaper("encode", o, b);
        }
        {
            bytes2 a;
            bytes2 c;
            (o, b, a, c) = harness.measureDecode1(quint);
            assertEq(a, c);
            _assertCheaper("decode1", o, b);
        }
        {
            bytes4 a;
            bytes4 c;
            (o, b, a, c) = harness.measureDecode(label);
            assertEq(a, c);
            _assertCheaper("decode", o, b);
            (o, b, a, c) = harness.measureNormalize(id);
            assertEq(a, c);
            _assertCheaper("normalize", o, b);
        }
        {
            bool a;
            bool c;
            (o, b, a, c) = harness.measureIsSymmetric(id);
            assertEq(a, c);
            _assertCheaper("isSymmetric", o, b);
        }
        {
            bytes11 la;
            bytes11 lb;
            bytes32 na;
            bytes32 nb;
            (o, b, la, na, lb, nb) = harness.measureHashID(id);
            assertEq(la, lb);
            assertEq(na, nb);
            _assertCheaper("hashID", o, b);
        }
        {
            bytes32 a;
            bytes32 c;
            (o, b, a, c) = harness.measureNamehash4(id);
            assertEq(a, c);
            _assertCheaper("namehash4", o, b);
            (o, b, a, c) = harness.measureNamehash(label);
            assertEq(a, c);
            _assertCheaper("namehash", o, b);
        }
    }

    function test_Gas_OursVsBaseline() public {
        bytes11 label = harness.encodeBaseline(ID);
        bytes5 quint = bytes5(label);

        (uint256 o, uint256 b,,) = harness.measureEncode1(HALF);
        _logPair("encodeQuint", o, b);
        (o, b,,) = harness.measureEncode(ID);
        _logPair("encode   ", o, b);
        (o, b,,) = harness.measureDecode1(quint);
        _logPair("decodeQuint", o, b);
        (o, b,,) = harness.measureDecode(label);
        _logPair("decode   ", o, b);
        (o, b,,) = harness.measureIsSymmetric(ID);
        _logPair("isSymmetric", o, b);
        (o, b,,) = harness.measureNormalize(ID);
        _logPair("normalize", o, b);
        (o, b,,,,) = harness.measureHashID(ID);
        _logPair("hashId   ", o, b);
        (o, b,,) = harness.measureNamehash4(ID);
        _logPair("namehash4", o, b);
        (o, b,,) = harness.measureNamehash(label);
        _logPair("namehash ", o, b);
    }

    function _assertSame(string memory what, bytes memory ours, bytes memory baseline) internal view {
        (bool okOurs, bytes memory retOurs) = address(harness).staticcall(ours);
        (bool okBase, bytes memory retBase) = address(harness).staticcall(baseline);
        assertEq(okOurs, okBase, string.concat(what, ": revert status differs"));
        assertEq(keccak256(retOurs), keccak256(retBase), what);
    }

    function _assertCheaper(string memory what, uint256 ours, uint256 baseline) internal pure {
        assertLe(ours, baseline, string.concat(what, ": not cheaper than baseline"));
    }

    function _logPair(string memory what, uint256 ours, uint256 baseline) internal {
        emit log_named_uint(string.concat(what, " ours    "), ours);
        emit log_named_uint(string.concat(what, " baseline"), baseline);
        emit log_named_uint(string.concat(what, " saved   "), baseline > ours ? baseline - ours : 0);
        assertLe(ours, baseline, string.concat(what, ": not cheaper than baseline"));
    }
}
