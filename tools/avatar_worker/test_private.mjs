import assert from "node:assert/strict";
import worker from "./private.mjs";

const hash = "a".repeat(64);
let reads = 0;
const env = {PACK_HASH: hash, ISSUER: "test", SIGNING_KEY: "local-test-only",
  AVATARS: {get(key) {
    assert.equal(key, "private/" + hash + ".pck");
    reads++;
    return {body: "abc", size: 3};
  }}};
function call(path, token, body) {
  const headers = {Authorization: "Bearer " + token};
  if (body) headers["Content-Length"] = String(body.length);
  return worker.fetch(new Request("https://example.org/" + path,
    {method: body ? "POST" : "GET", headers, body}), env);
}
const path = "packs/" + hash;
assert.equal((await call("grant", "bad", hash)).status, 403);
assert.equal((await call("grant", env.ISSUER, "b".repeat(64))).status, 403);
const code = "ABCDEFGH23456789";
assert.equal((await call("unlock", code, hash)).status, 403);
env.UNLOCK_SHA256 = Buffer.from(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(code))).toString("hex");
for (const bad of ["", env.ISSUER, "0003", "A".repeat(16), env.UNLOCK_SHA256])
  assert.equal((await call("unlock", bad, hash)).status, 403);
assert.equal((await call("grant", code, hash)).status, 403);
assert.equal((await call("unlock", code, "b".repeat(64))).status, 403);
const unlock = await (await call("unlock", code, hash)).text();
assert.equal(unlock.length, 108);
assert.notEqual(await (await call("unlock", code, hash)).text(), unlock);
const ticket = await (await call("grant", env.ISSUER, hash)).text();
assert.equal((await call(path, "")).status, 403);
assert.equal((await call(path, ticket.slice(0,-1) + (ticket.endsWith("0") ? "1" : "0"))).status, 403);
assert.equal((await call("packs/other", ticket)).status, 403);
assert.equal(reads, 0);
assert.equal((await call(path, unlock)).status, 200);
const result = await call(path, ticket);
assert.equal(result.headers.get("Cache-Control"), "private, no-store");
assert.equal(await result.text(), "abc");
Date.now = () => Number(ticket.split(".")[0]) * 1000;
assert.equal((await call(path, ticket)).status, 403);
assert.equal(reads, 2);
console.log("PASS private grant, scope, integrity and expiry");
