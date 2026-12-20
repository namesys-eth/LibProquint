# LibProquint

Gas-optimized Solidity library for [proquint](https://arxiv.org/html/0901.4016) identifiers:
pronounceable `cvcvc-cvcvc` labels for 32-bit IDs, ERC-137 namehash, an on-chain SVG
badge/`tokenURI` library (`LibIdenticon`), and a byte-matching TypeScript port (`ts/`).
See [`SPECS.md`](SPECS.md) for the specification.

## Examples

Generated into `test/data/`:

| vitalik.eth `robot-vital` | Eth2 Deposit `honor-valor` | Burn `0x0000DEAD` `babab-tupot` | `0x0` `babab-babab` |
|:-------------------------:|:--------------------------:|:-----------------------------:|:------------------:|
| <img src="test/data/vitalik.svg" width="160" height="160" alt="vitalik"> | <img src="test/data/deposit.svg" width="160" height="160" alt="deposit"> | <img src="test/data/dead.svg" width="160" height="160" alt="dead"> | <img src="test/data/zero.svg" width="160" height="160" alt="zero"> |

| WETH `radar-radar` | USDC `human-robot` | ENS `rotor-rotor` | Uniswap V3 `nomad-pilot` |
|:------------------:|:------------------:|:-----------------:|:-----------------------:|
| <img src="test/data/weth.svg" width="160" height="160" alt="weth"> | <img src="test/data/usdc.svg" width="160" height="160" alt="usdc"> | <img src="test/data/ens.svg" width="160" height="160" alt="ens"> | <img src="test/data/uniswap.svg" width="160" height="160" alt="uniswap"> |

| Aave V3 `lotus-titan` | DAI `robin-solar` | USDT `0x00011000` `babad-dabab` | Safe `0xFFFFFFFF` `zuzuz-zuzuz` |
|:--------------------:|:-----------------:|:-----------------------------:|:-----------------------------:|
| <img src="test/data/aave.svg" width="160" height="160" alt="aave"> | <img src="test/data/dai.svg" width="160" height="160" alt="dai"> | <img src="test/data/usdt.svg" width="160" height="160" alt="usdt"> | <img src="test/data/safe.svg" width="160" height="160" alt="safe"> |

## Usage

### Solidity

```solidity
import {LibProquint} from "./LibProquint.sol";
import {LibIdenticon} from "./LibIdenticon.sol";

bytes11 label = LibProquint.encode(0x00000001);               // "babab-babad"
bytes4 id = LibProquint.decode("babab-babad");                // 0x00000001
bytes32 node = LibProquint.namehash(label);                   // ERC-137 namehash
(bytes11 l, bytes32 n) = LibProquint.hashID(id);              // encode + namehash

string memory svg = LibIdenticon.generate(0x00000001, owner); // 1000x1000 SVG
string memory uri = LibIdenticon.tokenURI(0x00000001, owner); // data:application/json;base64,…
```

`LibProquint` is `internal pure` with zero dependencies. All encoding/decoding auto-normalizes
(smaller 16-bit half first) and reverts `InvalidCharacter()` on invalid bytes.

### TypeScript (`ts/`)

```ts
import { encode, decode, coerce, isCleanWord, generate, tokenURI } from "./ts/dist/ts/src/index.js";

encode(0x00000001);                                           // "babab-babad"
coerce("hello-world");                                        // { label, id, exact: false }
isCleanWord("robot-vital");                                   // true
generate(0x00000001, "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045");
```

| | `ts/` (`proquint-ts`) | `proquint@0.0.1` (`deoxxa/proquint`) | Wilkerson 2009 / IETF / IPFS |
|---|---|---|---|
| Bit order | **MSB-first** | LSB-first (reversed quint) | **MSB-first** |
| `0x7f000001` (`127.0.0.1`) | `babad-lusab` | `basul-dabab` | `lusab-babad` |
| Canonical half order | yes (min & alphabetical first) | no | no |
| Strict validation | yes (`InvalidCharacterError`) | no | spec-defined |
| Runtime deps | zero | zero (deprecated `new Buffer`) | — |
| Extras | `coerce`, `suggest`, dict, SVG/`tokenURI` | `encode`/`decode` only | spec |

## Gas

Solc 0.8.34, `evm_version = "osaka"`, `optimizer = true`, `runs = 200`:

| Function | `src/LibProquint.sol` | Baseline (`test/reference`) | Saved |
|----------|--------------------:|----------------------------:|------:|
| `encode1` | **222** | 245 | 23 |
| `encode` | **415** | 456 | 41 |
| `decode1` | **335** | 404 | 69 |
| `decode` | **657** | 718 | 61 |
| `isSymmetric` | **39** | 69 | 30 |
| `normalize` | **107** | 154 | 47 |
| `hashID` | **591** | 627 | 36 |
| `namehash4` | **585** | 615 | 30 |
| `namehash` | **128** | 143 | 15 |

## Commands

```shell
forge fmt --check && forge lint && forge build --sizes && forge test
(cd ts && npm ci && npm run build && npm test)
forge test --match-path test/LibProquintArtifacts.t.sol   # regenerate test/data/
node ts/src/build-dict.ts                                 # refresh ts/src/data/dict.json
```

## References & license

- [`SPECS.md`](SPECS.md) — formal encoding, validation, identicon, and TS contract.
- [arXiv:0901.4016](https://arxiv.org/html/0901.4016) ([dsw/proquint](https://github.com/dsw/proquint)),
  IETF [`draft-rayner-proquint-11`](https://www.ietf.org/archive/id/draft-rayner-proquint-11.txt),
  [IPFS Multibase `p`](https://github.com/multiformats/multibase/blob/master/multibase.csv),
  ERC-137.
- `LibIdenticon` depends on [LibBlockies](lib/LibBlockies) and [solady](https://github.com/Vectorized/solady) `Base64`; `LibProquint` has zero dependencies.
- License: `WTFPL.ETH`.
