// Separate deployment and secrets from the public avatar allowlist.
const utf8 = new TextEncoder();
const headers = {"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"};
const deny = () => new Response(null, {status: 403, headers});
const bytes = text => utf8.encode(text);
const hex = data => Array.from(new Uint8Array(data), b => b.toString(16).padStart(2, "0")).join("");

export default {
  async fetch(request, env) {
    const hash = env.PACK_HASH;
    if (!/^[a-f0-9]{64}$/.test(hash) || !env.ISSUER || !env.SIGNING_KEY) return deny();
    const path = new URL(request.url).pathname;
    const auth = request.headers.get("Authorization") || "";
    const now = Math.floor(Date.now() / 1000);
    const key = () => crypto.subtle.importKey("raw", bytes(env.SIGNING_KEY),
      {name: "HMAC", hash: "SHA-256"}, false, ["sign", "verify"]);
    if ((path === "/grant" || path === "/unlock") && request.method === "POST") {
      if (request.headers.get("Content-Length") !== "64" || await request.text() !== hash) return deny();
      if (path === "/unlock") {
        if (!env.UNLOCK_SHA256 || !/^Bearer [A-Z2-9]{16}$/.test(auth)) return deny();
        const digest = await crypto.subtle.digest("SHA-256", bytes(auth.slice(7)));
        if (hex(digest) !== env.UNLOCK_SHA256) return deny();
      } else if (auth !== "Bearer " + env.ISSUER) return deny();
      const grant = (now + 300) + "." + hex(crypto.getRandomValues(new Uint8Array(16)));
      const mac = await crypto.subtle.sign("HMAC", await key(), bytes(hash + "." + grant));
      return new Response(grant + "." + hex(mac), {headers});
    }
    if (path !== "/packs/" + hash || request.method !== "GET") return deny();
    const match = /^Bearer (([0-9]{10})\.[a-f0-9]{32})\.([a-f0-9]{64})$/.exec(auth);
    if (!match || Number(match[2]) <= now || Number(match[2]) > now + 300) return deny();
    const mac = Uint8Array.from(match[3].match(/../g), b => parseInt(b, 16));
    if (!await crypto.subtle.verify("HMAC", await key(), mac, bytes(hash + "." + match[1]))) return deny();
    const object = await env.AVATARS.get("private/" + hash + ".pck");
    if (!object) return new Response(null, {status: 404, headers});
    return new Response(object.body, {headers: {...headers,
      "Content-Type": "application/octet-stream", "Content-Length": String(object.size)}});
  },
};
