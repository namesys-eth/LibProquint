// SPDX-License-Identifier: WTFPL.ETH
//
// Byte-for-byte cross-checks of the TS identicon port against Solidity artifacts written by
// test/LibProquintArtifacts.t.sol: `*.svg` for `generate`, `identicons.json` for `tokenURI`.
// Regenerate with `forge test --match-path test/LibProquintArtifacts.t.sol`.

import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { encode, isSymmetric, isValidLabel, normalize } from "../src/proquint.ts";
import { distance, generate, isPalindrome, leadingZeros, popcount, tokenURI, traits } from "../src/identicon.ts";

const here = dirname(fileURLToPath(import.meta.url));
const dataDir = join(here, "..", "..", "test", "data");
const identicons = JSON.parse(readFileSync(join(dataDir, "identicons.json"), "utf8"));

test("generate matches Solidity byte-for-byte", () => {
  for (const { name, id, owner } of identicons) {
    const expected = readFileSync(join(dataDir, `${name}.svg`), "utf8");
    assert.equal(generate(Number(id), owner), expected, `generate(${id}, ${owner})`);
  }
});

test("tokenURI matches Solidity byte-for-byte", () => {
  for (const { name, id, owner, tokenURI: expected } of identicons) {
    assert.equal(tokenURI(Number(id), owner), expected, `tokenURI(${id}, ${owner})`);
  }
});

test("crispEdges on the Blockies <g> only, not the root <svg>", () => {
  const { id, owner } = identicons[0];
  const svg = generate(Number(id), owner);
  assert.ok(svg.includes('<g transform="translate(100 80) scale(100)" shape-rendering="crispEdges">'));
  // The root <svg> tag (background rect + text) must keep default smoothing.
  assert.ok(!svg.slice(0, svg.indexOf(">")).includes("shape-rendering"));
});

test("drop-shadow text, no scrim rects, lowercase-x uppercase hex ID", () => {
  const { owner } = identicons[0];
  const svg = generate(0xdeadbeef, owner);
  assert.ok(svg.includes("filter:drop-shadow(0 3px 4px #0009)"), "text drop-shadow");
  assert.ok(!svg.includes('fill="#0008"'), "no scrim rects");
  assert.ok(svg.includes("0xBEEFDEAD"), "lowercase x, uppercase hex");
  assert.ok(!svg.includes("0xbeefdead"), "no lowercase hex digits");
});

// --- byte-level traits -----------------------------------------------------------------------

test("isPalindrome: label mirrored around the separator", () => {
  assert.ok(isPalindrome(encode(0x00000000)), "babab-babab: symmetric palindrome");
  assert.ok(isPalindrome(encode(0x00011000)), "babad-dabab: non-symmetric palindrome");
  assert.ok(!isPalindrome(encode(0x00010001)), "babad-babad: symmetric non-palindrome");
  assert.ok(!isPalindrome(encode(0x12341234)), "damuh-damuh: symmetric non-palindrome");
  assert.ok(isPalindrome(encode(0xffffffff)), "zuzuz-zuzuz");
  assert.ok(!isPalindrome("babab-dabab"));
  assert.ok(isPalindrome("dabab-babad"));
  assert.ok(!isPalindrome(""));
  assert.ok(!isPalindrome("babab"));
  assert.ok(!isPalindrome("babab-bababX"));
});

test("leadingZeros pins", () => {
  assert.equal(leadingZeros(0x00000000), 4);
  assert.equal(leadingZeros(0x00000001), 3);
  assert.equal(leadingZeros(0x00010000), 3); // normalizes to 0x00000001
  assert.equal(leadingZeros(0x0000ffff), 2);
  assert.equal(leadingZeros(0x00120000), 3); // normalizes to 0x00000012
  assert.equal(leadingZeros(0x00120034), 1);
  assert.equal(leadingZeros(0x12000034), 1); // normalizes to 0x00341200
  assert.equal(leadingZeros(0xffffffff), 0);
});

test("popcount pins and fuzz vs naive bit count", () => {
  assert.equal(popcount(0x00000000), 0);
  assert.equal(popcount(0xffffffff), 32);
  assert.equal(popcount(0x00000001), 1);
  assert.equal(popcount(0x80000000), 1);
  assert.equal(popcount(0x55555555), 16);
  assert.equal(popcount(0xdeadbeef), 24);
  for (let k = 0; k < 65536; k++) {
    const id = (k * 0x9e3779b1) >>> 0;
    let expected = 0;
    for (let b = 0; b < 32; b++) expected += (id >>> b) & 1;
    assert.equal(popcount(id), expected, `popcount(0x${id.toString(16)})`);
  }
});

test("distance pins and fuzz vs normalized halves", () => {
  assert.equal(distance(0x00000000), 0);
  assert.equal(distance(0x12341234), 0);
  assert.equal(distance(0x00000001), 1);
  assert.equal(distance(0x00010000), 1); // normalizes to 0x00000001
  assert.equal(distance(0x0000ffff), 0xffff);
  assert.equal(distance(0xffff0000), 0xffff);
  assert.equal(distance(0xdeadbeef), 0xdead - 0xbeef);
  for (let k = 0; k < 65536; k++) {
    const id = (k * 0x01234567) >>> 0;
    const n = normalize(id);
    assert.equal(distance(id), (n & 0xffff) - (n >>> 16), `distance(0x${id.toString(16)})`);
    assert.equal(distance(id) === 0, isSymmetric(id), "distance==0 iff symmetric");
  }
});

test("traits(0x00000001)", () => {
  assert.deepEqual(traits(0x00000001), {
    name: "babab-babad",
    id: "0x00000001",
    symmetric: false,
    palindrome: false,
    leadingZeros: 3,
    popcount: 1,
    distance: 1,
    firstName: "babab",
    lastName: "babad",
  });
  assert.equal(traits(0xdeadbeef).id, "0xBEEFDEAD");
});

test("traits match the Solidity-computed traits for all fixtures", () => {
  for (const { id, traits: expected } of identicons) {
    assert.deepEqual(traits(Number(id)), expected, `traits(${id})`);
  }
});

test("tokenURI decodes to metadata with embedded SVG", () => {
  const { id, owner } = identicons[0];
  const uri = tokenURI(Number(id), owner);
  assert.ok(uri.startsWith("data:application/json;base64,"));
  const json = JSON.parse(Buffer.from(uri.slice(29), "base64").toString("utf8"));
  assert.equal(json.name, traits(Number(id)).name);
  assert.equal(json.description, "Proquint - human-readable pronounceable identifier");
  assert.ok(json.image.startsWith("data:image/svg+xml;base64,"));
  const svg = Buffer.from(json.image.slice(26), "base64").toString("utf8");
  assert.equal(svg, generate(Number(id), owner));
  assert.deepEqual(
    json.attributes.map((a: { trait_type: string }) => a.trait_type),
    ["Name", "ID", "Symmetric", "Palindrome", "Leading Zeros", "Popcount", "Distance", "First Name", "Last Name"],
  );
});

// --- trait invariants + tokenURI round-trips over fuzz ------------------------------------------

test("traits invariants over 10k random ids", () => {
  for (let k = 0; k < 10000; k++) {
    const id = crypto.getRandomValues(new Uint32Array(1))[0];
    const t = traits(id);
    assert.equal(t.symmetric, t.distance === 0, `symmetric==distance0 0x${id.toString(16)}`);
    const rev = t.name.split("").reverse().join("");
    assert.equal(t.palindrome, t.name === rev, `palindrome==reverse ${t.name}`);
    assert.ok(t.leadingZeros >= 0 && t.leadingZeros <= 4);
    assert.ok(t.popcount >= 0 && t.popcount <= 32);
    assert.ok(t.distance >= 0 && t.distance <= 0xffff);
    assert.match(t.id, /^0x[0-9A-F]{8}$/);
    assert.ok(isValidLabel(t.name));
    // traits are defined on the canonical form: half-swap invariance.
    const swapped = (((id & 0xffff) << 16) | (id >>> 16)) >>> 0;
    assert.deepEqual(traits(swapped), t);
  }
});

test("generate and tokenURI accept bigint, unprefixed uppercase owners, and negative int32 ids", () => {
  const owner = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045";
  const ownerBigInt = 0xd8da6bf26964af9d7eed9e03e53415d37aa96045n;
  const ownerRawUpper = "D8DA6BF26964AF9D7EED9E03E53415D37AA96045";
  assert.equal(generate(0x00000001, ownerBigInt), generate(0x00000001, owner));
  assert.equal(generate(0x00000001, ownerRawUpper), generate(0x00000001, owner));
  assert.equal(tokenURI(0x00000001, ownerBigInt), tokenURI(0x00000001, owner));
  assert.equal(generate(-1, owner), generate(0xffffffff, owner));
  assert.equal(tokenURI(-1, owner), tokenURI(0xffffffff, owner));
  assert.equal(generate(0, 0n), generate(0, "0x0000000000000000000000000000000000000000"));
});

test("tokenURI JSON + base64-SVG round-trip on 50 random (id, owner)", () => {
  for (let k = 0; k < 50; k++) {
    const id = crypto.getRandomValues(new Uint32Array(1))[0];
    const owner = "0x" + Buffer.from(crypto.getRandomValues(new Uint8Array(20))).toString("hex");
    const uri = tokenURI(id, owner);
    assert.ok(uri.startsWith("data:application/json;base64,"));
    const json = JSON.parse(Buffer.from(uri.slice(29), "base64").toString("utf8"));
    assert.equal(json.name, traits(id).name);
    assert.ok(json.image.startsWith("data:image/svg+xml;base64,"));
    assert.equal(Buffer.from(json.image.slice(26), "base64").toString("utf8"), generate(id, owner));
    assert.equal(json.attributes.length, 9);
  }
});
