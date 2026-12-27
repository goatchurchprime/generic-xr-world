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
const ticket = await (await call("grant", env.ISSUER, hash)).text();
assert.equal((await call(path, "")).status, 403);
assert.equal((await call(path, ticket.slice(0,-1) + (ticket.endsWith("0") ? "1" : "0"))).status, 403);
assert.equal((await call("packs/other", ticket)).status, 403);
assert.equal(reads, 0);
const result = await call(path, ticket);
assert.equal(result.headers.get("Cache-Control"), "private, no-store");
assert.equal(await result.text(), "abc");
Date.now = () => Number(ticket.split(".")[0]) * 1000;
assert.equal((await call(path, ticket)).status, 403);
assert.equal(reads, 1);
console.log("PASS private grant, scope, integrity and expiry");
