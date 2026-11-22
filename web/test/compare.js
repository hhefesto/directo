// The Bend pages beside the Reflex ones, in one headless browser: each case
// opens both (same origin: /reflex/ and /bend/ on one server) in frames,
// lets them settle, does the same clicks and typing in both, and compares
// what they show. JavaScript because it drives the DOM; it is the test's
// eyes, not the app (web/test/pages.sh runs it).
//
// What is compared: the elements shown (tag, attributes, children in
// order), the texts (an empty or blank text node, as Reflex's dyn leaves,
// is not), inputs' values and checked boxes. Left out: what Reflex keeps
// mounted but hidden (style display:none: the other views, the other
// tabs), scripts, and the Bend page's root div (bend-frp mounts one
// element). It runs in real time (drive.mjs): a Reflex page applies some DOM
// changes on animation frames, which Chrome's virtual time does not give it.

const wait = (ms) => new Promise((r) => setTimeout(r, ms));

const norm = (n, out) => {
  if (n.nodeType === 3) {
    if (n.nodeValue.trim() !== "") out.push(JSON.stringify(n.nodeValue));
    return;
  }
  if (n.nodeType !== 1) return;
  const tag = n.tagName.toLowerCase();
  if (tag === "script" || tag === "noscript") return;
  if ((n.getAttribute("style") || "").includes("display:none")) return;
  const attrs = [...n.attributes]
    .filter((a) => a.name !== "style" || a.value !== "")
    .map((a) => a.name + "=" + JSON.stringify(a.name === "disabled" ? "" : a.value))
    .sort();
  if ("value" in n && tag !== "button" && tag !== "li") attrs.push("value:=" + JSON.stringify(n.value));
  if (n.type === "checkbox") attrs.push("checked:=" + n.checked);
  if (tag === "button" && n.disabled && !n.hasAttribute("disabled")) attrs.push('disabled=""');
  out.push("<" + tag + (attrs.length ? " " + [...new Set(attrs)].sort().join(" ") : "") + ">");
  for (const k of n.childNodes) norm(k, out);
  out.push("</" + tag + ">");
};

// what a page shows: the body's elements (the Bend page's root div opened),
// or only the last element shown that a case's scope selects
const shown = (doc, bend, scope) => {
  const out = [];
  if (scope) {
    const all = [...doc.querySelectorAll(scope)].filter((e) => e.closest("[style*=\"display:none\"]") === null);
    if (all.length) norm(all[all.length - 1], out);
    return out;
  }
  let kids = [...doc.body.childNodes];
  if (bend) {
    const root = kids.find((k) => k.nodeType === 1 && k.tagName === "DIV");
    kids = root ? [...root.childNodes] : kids;
  }
  for (const k of kids) norm(k, out);
  return out;
};

const frame = (src) =>
  new Promise((res) => {
    const f = document.createElement("iframe");
    f.style.width = "1200px";
    f.style.height = "900px";
    f.onload = () => res(f);
    f.src = src;
    document.body.appendChild(f);
  });

// settled: nothing changed in the shown DOM for a second (first, two: a
// Reflex page that has just built its DOM may not take events yet)
const settle = async (f, bend, first = 0) => {
  await wait(first);
  let last = "", same = 0;
  for (let i = 0; i < 200 && same < 4; i++) {
    await wait(250);
    const now = shown(f.contentDocument, bend).join("\n");
    same = now === last ? same + 1 : 0;
    last = now;
  }
};

// Steps a case may take, in both pages alike
const act = async (f, step) => {
  const d = f.contentDocument;
  const [kind, sel, arg] = step;
  // only what is shown: Reflex keeps the other views mounted, hidden
  const hidden = (e) => e.closest("[style*=\"display:none\"]") !== null;
  const els = [...d.querySelectorAll(sel)].filter((e) => !hidden(e));
  const el = typeof arg === "number" ? els[arg] : els.find((e) => arg === undefined || e.textContent.trim() === arg) ?? els[0];
  if (!el) return "missing " + sel + " " + (arg ?? "");
  if (kind === "click") el.click();
  if (kind === "type") {
    el.value = step[3];
    el.dispatchEvent(new Event("input", { bubbles: true }));
  }
  if (kind === "pick") {
    el.value = step[3];
    el.dispatchEvent(new Event("change", { bubbles: true }));
  }
  return "";
};

const where = (d) => { const v = [...d.querySelectorAll(".vista")].find((e) => !(e.getAttribute("style") || "").includes("display:none")); const h = v && v.querySelector("h1, h2, .eyebrow"); return (h ? h.textContent.trim() : "?") + " " + d.location.hash; };

const mask = (lines) => lines.map((l) => l.replace(/DIR-\d{8}-\d{4,}/g, "DIR-<ref>"));

const diff = (a, b) => {
  const n = Math.max(a.length, b.length);
  for (let i = 0; i < n; i++) if (a[i] !== b[i]) return i;
  return -1;
};

const run = async (c) => {
  const notes = [];
  const fs = [];
  if (c.prep) await c.prep();
  for (const [base, bend] of [["/reflex/", false], ["/bend/", true]]) {
    if (c.store !== undefined) localStorage.setItem("directo-cart", c.store);
    else localStorage.removeItem("directo-cart");
    if (c.before) await c.before();
    const f = await frame(base + (c.page ?? "") + (c.hash ?? ""));
    await settle(f, bend, 1500);
    for (const step of c.steps ?? []) {
      const m = await act(f, step);
      if (m) notes.push((bend ? "bend: " : "reflex: ") + m);
      await settle(f, bend);
      if (c.trace) notes.push((bend ? "bend" : "reflex") + " after " + step.join(" ") + ": " + where(f.contentDocument));
    }
    fs.push(mask(shown(f.contentDocument, bend, c.scope)));
    if (c.after) await c.after();
    if (c.cart) notes.push((bend ? "bend" : "reflex") + " cart " + f.contentWindow.localStorage.getItem("directo-cart"));
    f.remove();
  }
  const [a, b] = fs;
  const at = diff(a, b);
  const carts = notes.filter((n) => n.includes(" cart "));
  const sameCart = carts.length < 2 || carts[0].replace(/^\w+ /, "") === carts[1].replace(/^\w+ /, "");
  if (at < 0 && sameCart && notes.every((n) => n.includes(" cart ") || n.includes(" after "))) return "SAME " + c.name + " (" + a.length + " nodes)";
  const lines = ["DIFF " + c.name + (at >= 0 ? " at node " + at : "")];
  if (at >= 0) {
    lines.push("  reflex: " + a.slice(Math.max(0, at - 3), at + 4).join(" "));
    lines.push("  bend:   " + b.slice(Math.max(0, at - 3), at + 4).join(" "));
  }
  for (const n of notes) lines.push("  " + n);
  return lines.join("\n");
};

export async function main(cases) {
  const report = [];
  for (const [i, c] of cases.entries()) {
    document.title = (i + 1) + "/" + cases.length + " " + c.name;
    try {
      report.push(await run(c));
    } catch (e) {
      report.push("ERROR " + c.name + ": " + e);
    }
  }
  const same = report.filter((r) => r.startsWith("SAME")).length;
  report.push(cases.length + " cases: " + same + " same, " + (cases.length - same) + " differ");
  const pre = document.createElement("pre");
  pre.id = "report";
  pre.textContent = report.join("\n");
  document.body.appendChild(pre);
}
