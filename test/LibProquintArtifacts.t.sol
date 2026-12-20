// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibString} from "solady/utils/LibString.sol";
import {LibProquint} from "../src/LibProquint.sol";
import {LibProquintHarness} from "./LibProquintHarness.sol";
import {LibIdenticon} from "../src/LibIdenticon.sol";

/**
 * @notice Generates all `test/data/` artifacts (`vectors.json`, `identicons.json`, 12 `*.svg` files).
 * @dev Regenerate with `forge test --match-path test/LibProquintArtifacts.t.sol`.
 */
contract LibProquintArtifactsTest is Test {
    using LibString for bytes;

    string internal constant DIR = "test/data";

    LibProquintHarness internal harness;

    function setUp() public {
        harness = new LibProquintHarness();
        vm.createDir(DIR, true);
    }

    function test_WriteVectors() public {
        uint16[10] memory halves =
            [uint16(0x0000), 0x0001, 0x0010, 0x0100, 0x1000, 0x7f00, 0xdead, 0xbeef, 0x1234, 0xffff];
        uint32[11] memory ids = [
            uint32(0x00000000),
            0x00000001,
            0x00010000,
            0x7f000001,
            0x00017f00,
            0xdeadbeef,
            0xbeefdead,
            0x12341234,
            0xffffffff,
            0x0000ffff,
            0xffff0000
        ];

        string memory json = '{\n  "quints": [';
        for (uint256 k; k < halves.length; k++) {
            bytes2 h = bytes2(halves[k]);
            json = string.concat(
                json,
                k == 0 ? "\n    " : ",\n    ",
                '{ "id": "',
                abi.encodePacked(h).toHexString(),
                '", "quint": "',
                string(abi.encodePacked(harness.encodeQuint(h))),
                '" }'
            );
        }
        json = string.concat(json, '\n  ],\n  "ids": [');
        for (uint256 k; k < ids.length; k++) {
            bytes4 id = bytes4(ids[k]);
            (bytes11 label, bytes32 node) = harness.hashId(id);
            json = string.concat(
                json,
                k == 0 ? "\n    " : ",\n    ",
                '{ "id": "',
                abi.encodePacked(id).toHexString(),
                '", "normalized": "',
                abi.encodePacked(harness.normalize(id)).toHexString(),
                '", "isSymmetric": ',
                harness.isSymmetric(id) ? "true" : "false",
                ', "label": "',
                string(abi.encodePacked(label)),
                '", "node": "',
                abi.encodePacked(node).toHexString(),
                '" }'
            );
        }
        json = string.concat(json, "\n  ]\n}\n");
        vm.writeFile(string.concat(DIR, "/vectors.json"), json);
    }

    /**
     * @dev Writes 12 showcase `*.svg` badges and `identicons.json` with traits + `tokenURI`.
     */
    function test_WriteIdenticonArtifacts() public {
        string memory json = "[";
        json = _fixture(
            json, "vitalik", LibProquint.decode("robot-vital"), 0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045, true
        );
        json = _fixture(
            json, "deposit", LibProquint.decode("honor-valor"), 0x00000000219ab540356cBB839Cbe05303d7705Fa, false
        );
        json = _fixture(json, "dead", 0x0000DEAD, 0x000000000000000000000000000000000000dEaD, false);
        json = _fixture(json, "zero", 0x00000000, address(0), false);
        json = _fixture(
            json, "weth", LibProquint.decode("radar-radar"), 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2, false
        );
        json = _fixture(
            json, "usdc", LibProquint.decode("human-robot"), 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48, false
        );
        json =
            _fixture(json, "ens", LibProquint.decode("rotor-rotor"), 0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e, false);
        json = _fixture(
            json, "uniswap", LibProquint.decode("nomad-pilot"), 0x1F98431c8aD98523631AE4a59f267346ea31F984, false
        );
        json = _fixture(
            json, "aave", LibProquint.decode("lotus-titan"), 0x87870Bca3F3fD6335C3F4ce8392D69350B4fA4E2, false
        );
        json =
            _fixture(json, "dai", LibProquint.decode("robin-solar"), 0x6B175474E89094C44Da98b954EedeAC495271d0F, false);
        json = _fixture(json, "usdt", 0x00011000, 0xdAC17F958D2ee523a2206206994597C13D831ec7, false);
        json = _fixture(json, "safe", 0xFFFFFFFF, 0xd9Db270c1B5E3Bd161E8c8503c55cEABeE709552, false);
        json = string.concat(json, "\n]\n");
        vm.writeFile(string.concat(DIR, "/identicons.json"), json);
    }

    /**
     * @dev Appends one fixture entry to `json` and writes `<name>.svg`.
     */
    function _fixture(string memory json, string memory name, bytes4 id, address owner, bool first)
        internal
        returns (string memory)
    {
        vm.writeFile(string.concat(DIR, "/", name, ".svg"), LibIdenticon.generate(id, owner));
        bytes4 n = LibProquint.normalize(id);
        bytes11 label = LibProquint.encode(n);
        // forge-lint: disable-next-line(unsafe-typecast) — truncates to the first quint.
        string memory p1 = string(abi.encodePacked(bytes5(label)));
        // forge-lint: disable-next-line(unsafe-typecast) — shifts out `quint-`, keeps quint2.
        string memory p2 = string(abi.encodePacked(bytes5(label << 48)));
        string memory traits = string.concat(
            '{ "name": "',
            string(abi.encodePacked(label)),
            '", "id": "',
            LibIdenticon._toHex(n),
            '", "symmetric": ',
            LibProquint.isSymmetric(n) ? "true" : "false",
            ', "palindrome": ',
            LibIdenticon.isPalindrome(label) ? "true" : "false",
            ', "leadingZeros": ',
            LibIdenticon._num(LibIdenticon.leadingZeros(n)),
            ', "popcount": ',
            LibIdenticon._num(LibIdenticon.popcount(n)),
            ', "distance": ',
            LibIdenticon._num(LibIdenticon.distance(n)),
            ', "firstName": "',
            p1,
            '", "lastName": "',
            p2,
            '" }'
        );
        return string.concat(
            json,
            first ? "\n  " : ",\n  ",
            '{ "name": "',
            name,
            '", "id": "',
            LibIdenticon._toHex(id),
            '", "owner": "',
            LibString.toHexString(owner),
            '", "traits": ',
            traits,
            ', "tokenURI": "',
            LibIdenticon.tokenURI(id, owner),
            '" }'
        );
    }
}
