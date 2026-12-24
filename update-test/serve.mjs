// Stands in for github.com on this throwaway runner: the public app asks its fixed
// address for latest.json and gets the test build's files. Also a ComfyUI on 8188.
//   node serve.mjs <dir with files> <cert> <key>
import fs from "node:fs"; import http from "node:http"; import https from "node:https"; import { basename, join } from "node:path";
const [, , dir, cert, key] = process.argv;
const log = (s) => fs.appendFileSync("served.log", `${new Date().toISOString()} ${s}\n`);
https.createServer({ cert: fs.readFileSync(cert), key: fs.readFileSync(key) }, (q, r) => {
  const m = /^\/artokun\/comfyui-mcp\/releases\/download\/(desktop-latest|desktop-v[\d.]+)\/([\w.-]+)$/.exec(q.url);
  const file = m && join(dir, basename(m[2]));
  if (!file || !fs.existsSync(file)) { log(`404 ${q.url}`); r.statusCode = 404; return r.end(); }
  log(`200 ${q.url}`); r.setHeader("content-length", fs.statSync(file).size); fs.createReadStream(file).pipe(r);
}).listen(443, "127.0.0.1");
const j = { "/system_stats": { system: { os: "posix", comfyui_version: "0.3.70" }, devices: [] }, "/queue": { queue_running: [], queue_pending: [] }, "/extensions": ["/extensions/p/comfyui-mcp-panel.js"], "/object_info": {} };
http.createServer((q, r) => { const a = j[q.url.split("?")[0]]; r.writeHead(a ? 200 : 404, { "content-type": "application/json" }); r.end(JSON.stringify(a ?? {})); }).listen(8188, "127.0.0.1");
