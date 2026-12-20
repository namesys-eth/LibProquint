# LibProquint

Gas-optimized Solidity and TypeScript libraries for [proquint](https://arxiv.org/html/0901.4016)
identifiers: MSB-first `cvcvc-cvcvc` labels for 32-bit IDs, ERC-137 namehash, and optional
on-chain SVG badges (`LibIdenticon`). See [`SPECS.md`](SPECS.md) for the specification.

## Examples

| vitalik.eth `robot-vital` | Eth2 Deposit `honor-valor` | Burn `0x0000DEAD` `babab-tupot` | `0x0` `babab-babab` |
|:-------------------------:|:--------------------------:|:-----------------------------:|:------------------:|
| <img src="test/data/vitalik.svg" width="160" height="160" alt="vitalik"> | <img src="test/data/deposit.svg" width="160" height="160" alt="deposit"> | <img src="test/data/dead.svg" width="160" height="160" alt="dead"> | <img src="test/data/zero.svg" width="160" height="160" alt="zero"> |

| WETH `radar-radar` | USDC `human-robot` | ENS `rotor-rotor` | Uniswap V3 `nomad-pilot` |
|:------------------:|:------------------:|:-----------------:|:-----------------------:|
| <img src="test/data/weth.svg" width="160" height="160" alt="weth"> | <img src="test/data/usdc.svg" width="160" height="160" alt="usdc"> | <img src="test/data/ens.svg" width="160" height="160" alt="ens"> | <img src="test/data/uniswap.svg" width="160" height="160" alt="uniswap"> |

| Aave V3 `lotus-titan` | DAI `robin-solar` | USDT `0x00011000` `babad-dabab` | Safe `0xFFFFFFFF` `zuzuz-zuzuz` |
|:--------------------:|:-----------------:|:-----------------------------:|:-----------------------------:|
| <img src="test/data/aave.svg" width="160" height="160" alt="aave"> | <img src="test/data/dai.svg" width="160" height="160" alt="dai"> | <img src="test/data/usdt.svg" width="160" height="160" alt="usdt"> | <img src="test/data/safe.svg" width="160" height="160" alt="safe"> |

## Canonical Form

Halves are unordered: `p2-p1` and `p1-p2` normalize to the same `P1 <= P2` ID
(`decode("vital-robot") == decode("robot-vital")`). `encode`, `decode`, `hashId`, `namehashId`,
and `LibIdenticon` auto-normalize; `namehash(bytes11)` and `namehash(bytes)` expect canonical
input. Normalize once at contract ingress (`LibProquint.normalize(raw)`), use `hashId(id)` when
both `(label, node)` are needed, and `namehash(label)` when holding a canonical `bytes11`.

Bit order is MSB-first (Wilkerson 2009, IETF `draft-rayner-proquint-11`, IPFS Multibase `p`).
Canonical `P1 <= P2` sorting is the only difference (`0x7f000001` → `babad-lusab`, vs upstream
`lusab-babad`).

## Usage

### Solidity

```solidity
import {LibProquint} from "./LibProquint.sol";     // zero dependencies
import {LibIdenticon} from "./LibIdenticon.sol";   // optional: SVG badge + tokenURI

bytes11 label = LibProquint.encode(0x00000001);               // "babab-babad"
bytes4 id = LibProquint.decode("babab-babad");                // 0x00000001 (strict)
(bytes11 l, bytes32 node) = LibProquint.hashId(id);           // encode + ERC-137 namehash
bytes32 sub = LibProquint.namehash(hex"05766974616c0b62616261642d6c7573616200"); // ENSIP-10
string memory raw = LibProquint.encodeBytes(hex"7f000001");     // "lusab-babad" (ordered, no sort)

string memory svg = LibIdenticon.generate(0x00000001, owner); // 1000x1000 SVG
string memory uri = LibIdenticon.tokenURI(0x00000001, owner); // data:application/json;base64,…
```

### TypeScript (`ts/`)

Modular subpath exports (`./proquint`, `./identicon`, `./dictionary`), zero runtime deps:

```ts
import { encode, decode, coerce, dnsEncode, encodeBytes, decodeBytes } from "./ts/dist/ts/src/proquint.js";
import { generate, tokenURI } from "./ts/dist/ts/src/identicon.js";
import { isCleanWord, suggest } from "./ts/dist/ts/src/dictionary.js";

encode(0x00000001);                                           // "babab-babad"
decode("vital-robot");                                        // strict -> same ID as "robot-vital"
coerce("hello-world");                                        // lenient -> { label, id, exact: false }
isCleanWord("robot-vital");                                   // true
generate(0x00000001, "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045");
dnsEncode("vital.babad-lusab");                               // ENSIP-10 wire format
encodeBytes(new Uint8Array([0x7f, 0x00, 0x00, 0x01]));        // "lusab-babad" (ordered)
```

- **Strict** (`decode`, `decodeQuint`, `isValid*`): accepts lowercase `cvcvc` / `cvcvc-cvcvc` only.
- **Lenient** (`coerce`, `coerceQuint`, `suggest`): maps any `[a-zA-Z]` 5-letter half to a canonical
  proquint (`exact: true` iff already canonical, ignoring case and optional `-`).

## Gas

Solc 0.8.34, `evm_version = "osaka"`, `optimizer = true`, `runs = 200`:

| Function | `src/LibProquint.sol` | Baseline (`test/reference`) | Saved |
|----------|--------------------:|----------------------------:|------:|
| `encodeQuint` | **222** | 245 | 23 |
| `encode` | **415** | 456 | 41 |
| `decodeQuint` | **358** | 427 | 69 |
| `decode` | **680** | 741 | 61 |
| `isSymmetric` | **39** | 69 | 30 |
| `normalize` | **107** | 154 | 47 |
| `hashId` | **591** | 627 | 36 |
| `namehashId` | **585** | 615 | 30 |
| `namehash(bytes11)` | **128** | 143 | 15 |

## Commands

```shell
forge fmt --check && forge lint && forge build --sizes && forge test
(cd ts && npm ci && npm run build && npm test)
forge test --match-path test/LibProquintArtifacts.t.sol   # regenerate test/data/
node ts/src/build-dict.ts                                 # refresh ts/src/data/dict.json
```

## References & License

- [`SPECS.md`](SPECS.md) · [arXiv:0901.4016](https://arxiv.org/html/0901.4016) ·
  [`draft-rayner-proquint-11`](https://www.ietf.org/archive/id/draft-rayner-proquint-11.txt) ·
  [IPFS Multibase `p`](https://github.com/multiformats/multibase/blob/master/multibase.csv) · ERC-137
- `LibIdenticon` uses [LibBlockies](lib/LibBlockies) and [solady](https://github.com/Vectorized/solady) `Base64`.
- License: `WTFPL.ETH`.
