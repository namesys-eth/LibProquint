# AGENTS.md

Guidance for agents working in this repository.

## Project

`LibProquint` is a Foundry project implementing MSB-first proquint encoding/decoding, ERC-137
namehash (`src/LibProquint.sol`), an SVG badge/`tokenURI` library (`src/LibIdenticon.sol`), and
a byte-matching TypeScript port (`ts/`). Modeled on `lib/LibBlockies`. Spec: `SPECS.md`.

## Commands

```shell
forge fmt --check && forge lint && forge build --sizes && forge test  # Solidity
(cd ts && npm ci && npm run build && npm test)                        # TypeScript
forge test --match-path test/LibProquintArtifacts.t.sol               # regenerate test/data/
forge coverage --ir-minimum --no-match-test Gas                       # coverage (viaIR-lite)
```

Definition of done:
`forge fmt --check && forge lint && forge build --sizes && forge test && (cd ts && npm ci && npm run build && npm test)`.

## Layout

```
src/LibProquint.sol                    # encode/decode/hashId/overloaded namehash (zero deps)
src/LibIdenticon.sol                   # SVG badge + tokenURI + traits (solady Base64 + LibBlockies)
ts/src/index.ts                        # barrel export
ts/src/proquint.ts                     # core port + isValid*/coerce*/random*/dnsEncode helpers
ts/src/identicon.ts                    # identicon port (imports lib/LibBlockies/ts/blockies.ts)
ts/src/dictionary.ts                   # word helpers on ts/src/data/dict.json
ts/src/build-dict.ts                   # generates ts/src/data/dict.json from dwyl/english-words
ts/src/data/dict.json                  # committed word lists (words5, clean5, words10)
ts/test/*.test.ts                      # node:test suites (proquint, identicon, dictionary)
ts/dist/                               # tsc output (gitignored)
test/LibProquint.t.sol                 # vectors, mask pins, 256-byte validation, dirty-bit tests
test/LibProquintCross.t.sol            # equivalence vs baseline + gas pairs
test/LibIdenticon.t.sol                # SVG/tokenURI/traits/_toHex/_num tests
test/LibProquintArtifacts.t.sol        # writes all test/data/ artifacts
test/LibProquintHarness.sol            # external boundary + `measure*` gas pairs
test/reference/LibProquintBaseline.sol # unoptimized MSB-first baseline (benchmark only)
test/data/                             # generated vectors.json, identicons.json, 12 *.svg
lib/                                   # forge-std, solady, LibBlockies (submodules)
```

## Conventions

- Solidity `^0.8.30`, `solc 0.8.34`, `evm_version = "osaka"` (`clz`), 4-space indent,
  `forge fmt` authoritative, concise `/** ... */` block NatSpec (no `///` in `src/` or our
  `test/` files).
- `src/LibProquint.sol` has zero external dependencies. `src/LibIdenticon.sol` imports only
  `solady/utils/Base64.sol` (`_toHex`/`_num` replace `LibString`) and `LibBlockies`.
- Bind `bytes32` lookup constants once (`let a := DECODE_LOOKUP`); indexing a constant per
  `byte(i, CONST)` triggers repeated `codecopy`.
- Keep validation fused inside `decodeQuint`/`decode` (one quint at a time to stay on stack).
  `if gt` won in `encode`/`decode`; branchless `xor`-masked swap won in `normalize`.
- `CONSONANT_MASK`/`VOWEL_MASK` are pinned against `LibString.to7BitASCIIAllowedLookup` in
  `test/LibProquint.t.sol`.
- Measure gas via `LibProquintHarness.measure*` (both variants inside one call bracketed by
  `gasleft()`); never assert exact gas.
- TS: erasable syntax, `.ts` import extensions, zero runtime deps, `proquint@0.0.1`
  (`deoxxa/proquint`) is a test-only `devDependency` (legacy LSB-first outlier, cross-checked
  reversed per-quint).
- `ts/src/identicon.ts` imports `renderData` directly from `lib/LibBlockies/ts/blockies.ts`
  (no reimplementation); keep CI `submodules: recursive`.
- After editing `src/`, regenerate `test/data/` (`forge test --match-path
  test/LibProquintArtifacts.t.sol`); CI checks `git diff --exit-code -- test/data`.
- Keep `shape-rendering="crispEdges"` on the Blockies `<g>` only, `text-transform:uppercase`
  on `.nm` only, and the 9 `tokenURI` attributes synced across `src/LibIdenticon.sol`,
  `ts/src/identicon.ts`, and `test/data/identicons.json`.

## Notes

- `forge coverage` requires `--ir-minimum` (unoptimized `decode` hits stack-too-deep); skip
  the two gas tests (`--no-match-test Gas`) under coverage instrumentation.
- `test/reference/LibProquintBaseline.sol` keeps `isTwin` (pre-rename name) for the harness;
  leave it as-is.
- `ts/src/data/dict.json` tests pin `source` and validity/round-trips only, never word counts.
- `test/LibIdenticon.t.sol` avoids naming Yul variables `pc` or `pop` (reserved builtins).
