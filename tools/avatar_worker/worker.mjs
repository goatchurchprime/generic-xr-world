// Only reviewed packs, including the original desktop Test-Kun for older clients. Never turn an arbitrary path into an R2 key.
const allowed = new Set([
  "31fc8681db88634693d1b895bf534871efb28b97dd0f72d1ed774643ba7c943d.pck",
  "08a9a8c139bd35b9e347451b704f0857977508dff80b7ccbd321b270f5594e1c.pck",
  "35c434b5fb98d2af6e0e48848a421aaafcf1157f336c59f2b63e709f201f5de1.pck",
]);

export default {
  async fetch(request, env) {
    const key = new URL(request.url).pathname.slice(1);
    if (!allowed.has(key)) return new Response(null, { status: 404 });
    if (!["GET", "HEAD"].includes(request.method)) {
      return new Response(null, { status: 405, headers: { Allow: "GET, HEAD" } });
    }
    const object = request.method === "HEAD" ? await env.AVATARS.head(key) : await env.AVATARS.get(key);
    if (!object) return new Response(null, { status: 404 });
    return new Response(object.body ?? null, { headers: {
      "Content-Type": "application/octet-stream",
      "Content-Length": String(object.size),
      "Cache-Control": "public, max-age=31536000, immutable",
      "X-Content-Type-Options": "nosniff",
      ETag: object.httpEtag,
    } });
  },
};
