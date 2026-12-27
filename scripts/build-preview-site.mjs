#!/usr/bin/env node
// Adds one branch's screenshots to the published site:
//   node scripts/build-preview-site.mjs <site folder> [results folder] [branch] [commit]
// The default branch goes to the root, others to previews/<slug>/. Previews of
// branches that no longer exist are removed. The rest of the site is kept.
import { execFileSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const [site, results, branch, commit = ""] = process.argv.slice(2);
if (!site) throw Error("usage: build-preview-site.mjs <site> [results] [branch] [commit]");
const root = process.env.ROOT_BRANCH || "main";
const slugify = b => b.replace(/\//g, "--").replace(/[^A-Za-z0-9._-]/g, "-");
const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const page = (title, body) => `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(title)}</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#e9edf2;color:#1b2430;font:16px/1.6 system-ui,sans-serif}
main{max-width:76rem;margin:auto;padding:3rem 1.25rem 4rem}h1{font-size:2.2rem;line-height:1.15;margin:0 0 .5rem}
h2{font-size:1.25rem;margin:2.5rem 0 .75rem}p,li{max-width:44rem}a{color:#0b5cad}
.shots{display:grid;gap:1.5rem;grid-template-columns:repeat(auto-fit,minmax(min(100%,20rem),1fr));margin:2rem 0}
figure{margin:0}img{display:block;width:100%;height:auto;border-radius:4px}figcaption{margin-top:.5rem;color:#4c5a6b}
ul.checks{list-style:none;padding:0}ul.checks b{display:inline-block;width:4rem}.no b{color:#b3261e}.yes b{color:#1c6b3a}
</style></head><body><main>${body}</main></body></html>
`;

mkdirSync(join(site, "previews"), { recursive: true });
if (results) {
  const dest = branch === root ? site : join(site, "previews", slugify(branch));
  mkdirSync(dest, { recursive: true });
  const checks = JSON.parse(readFileSync(join(results, "results.json"), "utf8"));
  const shots = [["1-start", "When it opens"], ["2-chosen", "After choosing a PDF"], ["3-finished", "After extracting"]];
  for (const [f] of shots) cpSync(join(results, f + ".png"), join(dest, f + ".png"));
  const date = new Date().toISOString().slice(0, 10);
  writeFileSync(join(dest, "meta.json"), JSON.stringify({ branch, commit, date }));
  writeFileSync(join(dest, "index.html"), page("rodriextract", `<h1>rodriextract</h1>
<p>A Windows app that saves the pictures inside PDF files at their original quality. It needs no installation.</p>
<p><a href="https://github.com/circuitos/rodriextract/releases">Download it</a> or <a href="https://github.com/circuitos/rodriextract">see the code</a>.</p>
<div class="shots">${shots.map(([f, c]) => `<figure><img src="${f}.png" alt="${c}: the rodriextract window"><figcaption>${c}</figcaption></figure>`).join("")}</div>
<h2>Checks on this version</h2>
<ul class="checks">${checks.map(c => `<li class="${c.ok ? "yes" : "no"}"><b>${c.ok ? "Pass" : "Fail"}</b>${esc(c.name)}</li>`).join("")}</ul>
<p>The screenshots and checks come from a real run on Windows on ${date}, for <code>${esc(branch)}</code> at <code>${esc(commit.slice(0, 7))}</code>.</p>`));
}

const live = new Set(execFileSync("git", ["ls-remote", "--heads", "origin"], { encoding: "utf8" })
  .split("\n").filter(Boolean).map(l => slugify(l.split("refs/heads/")[1])));
const rows = [];
for (const e of readdirSync(join(site, "previews"), { withFileTypes: true })) if (e.isDirectory()) {
  const dir = join(site, "previews", e.name);
  if (live.has(e.name)) rows.push([`./${e.name}/`, JSON.parse(readFileSync(join(dir, "meta.json"), "utf8"))]);
  else rmSync(dir, { recursive: true });
}
if (existsSync(join(site, "meta.json"))) rows.unshift(["../", JSON.parse(readFileSync(join(site, "meta.json"), "utf8"))]);
writeFileSync(join(site, "previews", "index.html"), page("rodriextract previews", `<h1>rodriextract previews</h1>
<p>The first entry is the live page. Every other branch has its own copy.</p>
<ul>${rows.map(([h, m]) => `<li><a href="${esc(h)}">${esc(m.branch)}</a> (${m.date})</li>`).join("")}</ul>`));
writeFileSync(join(site, ".nojekyll"), "");
console.log(`Site has ${rows.length} branch(es)`);
