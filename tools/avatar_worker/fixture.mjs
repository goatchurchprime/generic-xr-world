import { createServer } from "node:http";
import { createReadStream, statSync } from "node:fs";
import { Readable } from "node:stream";
import worker from "./worker.mjs";

const store = {
  get(key) {
    if (process.argv.includes("--reject")) return { size: 3, body: "bad", httpEtag: '"bad"' };
    const file = new URL("../../exports/avatar_demo/http/" + key, import.meta.url);
    return { size: statSync(file).size, body: Readable.toWeb(createReadStream(file)), httpEtag: '"' + key + '"' };
  },
};
createServer(async (req, res) => {
  if (process.argv.includes("--delay")) await new Promise(resolve => setTimeout(resolve, 1500));
  const response = await worker.fetch(new Request("http://localhost" + req.url), { AVATARS: store });
  console.log(req.url, response.status);
  res.writeHead(response.status, Object.fromEntries(response.headers));
  if (response.body) Readable.fromWeb(response.body).pipe(res);
  else res.end();
}).listen(18765, "127.0.0.1", () => console.log("READY"));
