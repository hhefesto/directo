// Opens a page in headless Chrome over the DevTools protocol, in real time
// (a Reflex page applies its DOM changes on animation frames, which
// Chrome's virtual time does not give it), waits until the page writes its
// report (an element #report) and prints the report's text. After
// mugen-app's web/test/side.mjs.
//
//   node drive.mjs URL [SECONDS]
import { spawn } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const [url, secs = "900"] = process.argv.slice(2);
const profile = mkdtempSync(join(tmpdir(), "directo-drive-"));
const chrome = spawn(process.env.CHROME || "google-chrome-stable", [
  "--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`,
  "--no-first-run", "--no-default-browser-check", "--window-size=1300,1000", "about:blank",
], { stdio: ["ignore", "ignore", "pipe"] });

const wsUrl = await new Promise((ok, no) => {
  let err = "";
  chrome.stderr.on("data", (d) => {
    err += d;
    const m = err.match(/DevTools listening on (ws:\/\/\S+)/);
    if (m) ok(m[1]);
  });
  chrome.on("exit", () => no(new Error("chrome ended: " + err)));
});

const ws = new WebSocket(wsUrl);
await new Promise((ok) => ws.addEventListener("open", ok));
let id = 0;
const waiting = new Map();
ws.addEventListener("message", (e) => {
  const m = JSON.parse(e.data);
  if (m.id && waiting.has(m.id)) {
    const { ok, no } = waiting.get(m.id);
    waiting.delete(m.id);
    m.error ? no(new Error(JSON.stringify(m.error))) : ok(m.result);
  }
});
const call = (method, params = {}, sessionId) => new Promise((ok, no) => {
  const n = ++id;
  waiting.set(n, { ok, no });
  ws.send(JSON.stringify({ id: n, method, params, sessionId }));
});
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));

let report = "no report";
try {
  const { targetId } = await call("Target.createTarget", { url: "about:blank" });
  const { sessionId } = await call("Target.attachToTarget", { targetId, flatten: true });
  const on = (m, p) => call(m, p, sessionId);
  await on("Runtime.enable");
  await on("Page.navigate", { url });
  for (let t = 0; t < Number(secs) * 2; t++) {
    await sleep(500);
    const r = await on("Runtime.evaluate", { expression: "document.getElementById('report')?.textContent ?? null", returnByValue: true });
    if (r.result.value !== null && r.result.value !== undefined) { report = r.result.value; break; }
    if (t % 60 === 59) {
      const ti = await on("Runtime.evaluate", { expression: "document.title", returnByValue: true });
      console.error("at " + ti.result.value);
    }
  }
} finally {
  ws.close();
  chrome.kill();
  await sleep(300);
  rmSync(profile, { recursive: true, force: true });
}
console.log(report);
