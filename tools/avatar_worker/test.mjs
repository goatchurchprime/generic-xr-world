import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import worker from "./worker.mjs";

const packs = JSON.parse(readFileSync(new URL("./packs.json", import.meta.url)));
const fetch = (key, method, store) => worker.fetch(
  new Request("https://example.org/" + key, { method }), { AVATARS: store });
for (const key of ["", "pins.tres", "private/unlisted.pck", "0".repeat(64)+".pck", "packs.json"]) {
  assert.equal((await fetch(key, "GET")).status, 404);
}
const standard = JSON.parse(readFileSync(new URL("../../desktop_avatars.json", import.meta.url)));
assert.deepEqual(standard.packs.filter(p => !p.scene.startsWith("res://avatars/private/")), packs);
const privatePack = standard.packs.find(p => p.name === "Freakhound");
assert.equal((await fetch(privatePack.sha256 + ".pck", "GET")).status, 404);
const legacy = { sha256: "08a9a8c139bd35b9e347451b704f0857977508dff80b7ccbd321b270f5594e1c" };
for (const { sha256 } of [...packs, legacy]) {
  const key = sha256 + ".pck";
  const head = k => {
    assert.equal(k, key);
    return { size: 3, httpEtag: '"tag"' };
  };
  const store = { head, get: k => ({ ...head(k), body: "abc" }) };
  assert.equal((await fetch(key, "HEAD", store)).body, null);
  assert.equal(await (await fetch(key, "GET", store)).text(), "abc");
  assert.equal((await fetch(key, "GET", { get: () => null })).status, 404);
  for (const method of ["PUT", "DELETE", "POST"]) assert.equal((await fetch(key, method)).status, 405);
}
console.log("PASS Worker access and catalogue");
