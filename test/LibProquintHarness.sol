// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {LibProquint} from "../src/LibProquint.sol";
import {LibProquintBaseline} from "./reference/LibProquintBaseline.sol";

/**
 * @dev External call wrapper for `LibProquint` and `LibProquintBaseline` gas measurements.
 */
contract LibProquintHarness {
    function encodeQuint(bytes2 id) external pure returns (bytes5) {
        return LibProquint.encodeQuint(id);
    }

    function encode1Baseline(bytes2 id) external pure returns (bytes5) {
        return LibProquintBaseline.encode1(id);
    }

    function encode(bytes4 id) external pure returns (bytes11) {
        return LibProquint.encode(id);
    }

    function encodeBaseline(bytes4 id) external pure returns (bytes11) {
        return LibProquintBaseline.encode(id);
    }

    function decodeQuint(bytes5 input) external pure returns (bytes2) {
        return LibProquint.decodeQuint(input);
    }

    function decode1Baseline(bytes5 input) external pure returns (bytes2) {
        return LibProquintBaseline.decode1(input);
    }

    function decode(bytes11 input) external pure returns (bytes4) {
        return LibProquint.decode(input);
    }

    function decodeBaseline(bytes11 input) external pure returns (bytes4) {
        return LibProquintBaseline.decode(input);
    }

    function isSymmetric(bytes4 id) external pure returns (bool) {
        return LibProquint.isSymmetric(id);
    }

    function isSymmetricBaseline(bytes4 id) external pure returns (bool) {
        return LibProquintBaseline.isTwin(id);
    }

    function normalize(bytes4 id) external pure returns (bytes4) {
        return LibProquint.normalize(id);
    }

    function normalizeBaseline(bytes4 id) external pure returns (bytes4) {
        return LibProquintBaseline.normalize(id);
    }

    function hashId(bytes4 id) external pure returns (bytes11 label, bytes32 node) {
        return LibProquint.hashId(id);
    }

    function hashIDBaseline(bytes4 id) external pure returns (bytes11 label, bytes32 node) {
        return LibProquintBaseline.hashID(id);
    }

    function namehash4(bytes4 id) external pure returns (bytes32) {
        return LibProquint.namehashId(id);
    }

    function namehash4Baseline(bytes4 id) external pure returns (bytes32) {
        return LibProquintBaseline.namehash4(id);
    }

    function namehash(bytes11 label) external pure returns (bytes32) {
        return LibProquint.namehash(label);
    }

    function dnsNamehash(bytes memory dns) external pure returns (bytes32) {
        return LibProquint.namehash(dns);
    }

    function encodeBytes(bytes memory data) external pure returns (string memory) {
        return LibProquint.encodeBytes(data);
    }

    function decodeBytes(bytes memory input) external pure returns (bytes memory) {
        return LibProquint.decodeBytes(input);
    }

    function namehashBaseline(bytes11 label) external pure returns (bytes32) {
        return LibProquintBaseline.namehash(label);
    }

    /**
     * @dev Brackets both variants with `gasleft()` inside one call for equal ABI overhead.
     */
    function measureEncode1(bytes2 id) external view returns (uint256 ours, uint256 baseline, bytes5 a, bytes5 b) {
        uint256 before = gasleft();
        a = LibProquint.encodeQuint(id);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.encode1(id);
        baseline = before - gasleft();
    }

    function measureEncode(bytes4 id) external view returns (uint256 ours, uint256 baseline, bytes11 a, bytes11 b) {
        uint256 before = gasleft();
        a = LibProquint.encode(id);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.encode(id);
        baseline = before - gasleft();
    }

    function measureDecode1(bytes5 input) external view returns (uint256 ours, uint256 baseline, bytes2 a, bytes2 b) {
        uint256 before = gasleft();
        a = LibProquint.decodeQuint(input);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.decode1(input);
        baseline = before - gasleft();
    }

    function measureDecode(bytes11 input) external view returns (uint256 ours, uint256 baseline, bytes4 a, bytes4 b) {
        uint256 before = gasleft();
        a = LibProquint.decode(input);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.decode(input);
        baseline = before - gasleft();
    }

    function measureIsSymmetric(bytes4 id) external view returns (uint256 ours, uint256 baseline, bool a, bool b) {
        uint256 before = gasleft();
        a = LibProquint.isSymmetric(id);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.isTwin(id);
        baseline = before - gasleft();
    }

    function measureNormalize(bytes4 id) external view returns (uint256 ours, uint256 baseline, bytes4 a, bytes4 b) {
        uint256 before = gasleft();
        a = LibProquint.normalize(id);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.normalize(id);
        baseline = before - gasleft();
    }

    function measureHashID(bytes4 id)
        external
        view
        returns (uint256 ours, uint256 baseline, bytes11 labelA, bytes32 nodeA, bytes11 labelB, bytes32 nodeB)
    {
        uint256 before = gasleft();
        (labelA, nodeA) = LibProquint.hashId(id);
        ours = before - gasleft();
        before = gasleft();
        (labelB, nodeB) = LibProquintBaseline.hashID(id);
        baseline = before - gasleft();
    }

    function measureNamehash4(bytes4 id) external view returns (uint256 ours, uint256 baseline, bytes32 a, bytes32 b) {
        uint256 before = gasleft();
        a = LibProquint.namehashId(id);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.namehash4(id);
        baseline = before - gasleft();
    }

    function measureNamehash(bytes11 label)
        external
        view
        returns (uint256 ours, uint256 baseline, bytes32 a, bytes32 b)
    {
        uint256 before = gasleft();
        a = LibProquint.namehash(label);
        ours = before - gasleft();
        before = gasleft();
        b = LibProquintBaseline.namehash(label);
        baseline = before - gasleft();
    }
}
