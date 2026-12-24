// Keeps the agent at work: a stand-in for the model that answers slowly, and a stand-in
// for the panel that asks. No real account, nothing leaves this machine. Notes go to work.log.
//   node work.mjs            then write "offer 30" or "press 30" into work.ask: name and seconds
import fs from "node:fs"; import http from "node:http";
const note = (s) => fs.appendFileSync("work.log", `${new Date().toISOString()} ${s}\n`);
const text = (c) => (typeof c === "string" ? c : (c ?? []).map((x) => x.text ?? "").join(" "));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
http.createServer((q, r) => {
  let b = ""; q.on("data", (c) => (b += c)).on("end", async () => {
    if (!q.url.startsWith("/v1/messages") || q.url.includes("count_tokens")) { r.writeHead(404, { "content-type": "application/json" }); return r.end("{}"); }
    const j = JSON.parse(b), last = text(j.messages.filter((m) => m.role === "user").at(-1)?.content);
    const [, name, secs] = /Write the (\w+) report for (\d+) seconds/.exec(last) ?? [];
    const long = name && j.stream && j.tools?.length, msg = { id: `msg_${Date.now()}`, type: "message", role: "assistant", model: j.model, content: [], stop_reason: null, stop_sequence: null, usage: { input_tokens: 1, output_tokens: 1 } };
    if (!j.stream) { r.writeHead(200, { "content-type": "application/json" }); return r.end(JSON.stringify({ ...msg, content: [{ type: "text", text: "ok" }], stop_reason: "end_turn" })); }
    r.writeHead(200, { "content-type": "text/event-stream" });
    const e = (o) => r.write(`event: ${o.type}\ndata: ${JSON.stringify(o)}\n\n`), say = (t) => e({ type: "content_block_delta", index: 0, delta: { type: "text_delta", text: t } });
    let cut = false; r.on("close", () => { if (long && !r.writableFinished) { cut = true; note(`${name}: the agent hung up before the reply was complete`); } });
    e({ type: "message_start", message: msg }); e({ type: "content_block_start", index: 0, content_block: { type: "text", text: "" } });
    if (long) { note(`${name}: the reply began`); for (let i = 1; i <= +secs && !cut; i++) { say(`Line ${i}. `); await sleep(1000); } if (cut) return; say(`The ${name} report is complete.`); } else say("ok");
    e({ type: "content_block_stop", index: 0 }); e({ type: "message_delta", delta: { stop_reason: "end_turn", stop_sequence: null }, usage: { output_tokens: 1 } }); e({ type: "message_stop" }); r.end();
  });
}).listen(47491, "127.0.0.1");
let ws, mid = 0;
const connect = () => {
  ws = new WebSocket(`ws://127.0.0.1:${process.env.COMFYUI_MCP_BRIDGE_PORT || 9199}`);
  ws.onopen = () => { note("panel connected"); ws.send(JSON.stringify({ tab_id: "t1", type: "hello", backend: "claude", title: "test" })); };
  ws.onmessage = (m) => { const done = /The (\w+) report is complete/.exec(String(m.data)); if (done && !seen.has(done[1])) { seen.add(done[1]); note(`${done[1]}: the whole reply arrived`); } };
  ws.onclose = () => { note("panel not connected"); setTimeout(connect, 2000); }; ws.onerror = () => {};
};
const seen = new Set(); connect();
setInterval(() => {
  if (ws.readyState !== 1 || !fs.existsSync("work.ask")) return;
  const [name, secs] = fs.readFileSync("work.ask", "utf8").trim().split(" "); fs.rmSync("work.ask");
  ws.send(JSON.stringify({ tab_id: "t1", type: "user_message", mid: `m${++mid}`, text: `Write the ${name} report for ${secs} seconds` }));
}, 300);
