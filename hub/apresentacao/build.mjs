// Builds index.html (single self-contained file) from conteudo.json. Run: node hub/apresentacao/build.mjs
import {readFile,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {dirname,join,resolve} from 'node:path';
import {createRequire} from 'node:module';
const root=dirname(fileURLToPath(import.meta.url));
const read=name=>readFile(join(root,name),'utf8');
const content=createRequire(import.meta.url)('./content-core.cjs');
const data=content.validate(JSON.parse(await read('conteudo.json')));
for(const s of data.slides)for(const k of ['link1','link2'])if(s.visual[k]){const id=s.visual[k].split('|')[0].trim();if(!data.slides.some(x=>x.id===id))throw new Error(`Screen "${s.id}": visual.${k} points to unknown screen "${id}"`);}
const qr=JSON.parse(await read('demo-qr.json'));
const dataUri=async(file,type)=>`data:${type};base64,${(await readFile(join(root,'..','brand',file))).toString('base64')}`;
const brand={mark:await dataUri('signalx-mark.png','image/png'),logo:await dataUri('signalx-logo.jpg','image/jpeg'),favicon:await dataUri('favicon-64.png','image/png')};
const html=(await read('template.html'))
  .replace('/*__STYLES__*/',(await read('presentation.css'))+'\n.brand-mark{padding:0;background:transparent}.brand-mark svg,.brand-mark img{display:block;width:100%;height:100%;border-radius:7px}.cover-logo{display:block;height:clamp(120px,16vh,190px);width:auto;border-radius:16px;margin-bottom:22px;box-shadow:0 18px 50px #0d1b2a40}')
  .replace('/*__BRAND__*/',`<img src="${brand.mark}" alt="">`)
  .replace('/*__FAVICON__*/',brand.favicon)
  .replace('/*__DATA__*/',content.serialize(data))
  .replace('/*__CODE__*/',(await read('content-core.cjs'))+'\nconst DemoQr = '+content.serialize(qr)+';\nconst BrandLogo = '+JSON.stringify(brand.logo)+';\n'+(await read('presentation.js')));
const destination=process.argv[2]?resolve(process.argv[2]):join(root,'index.html');
await writeFile(destination,html,'utf8');
console.log(`${destination} · ${data.slides.length} telas · ${Buffer.byteLength(html)} bytes`);
// Official presentation: same deck, no editing bar (used to present on Demo Day).
if(!process.argv[2]){const official=html.replace('<html lang="en">','<html lang="en" data-mode="official">');if(official===html)throw new Error('template <html> tag changed');await writeFile(join(root,'presentation.html'),official,'utf8');console.log(`${join(root,'presentation.html')} · official (no editing bar)`);}

// Script page (roteiro.html): speaker order, timing and the exact lines, generated from the same content.
const esc=content.escape;
const speaking=data.slides.filter(s=>s.seconds>0), reserve=data.slides.filter(s=>s.seconds===0);
const total=speaking.reduce((n,s)=>n+s.seconds,0);
const fmt=n=>`${Math.floor(n/60)}:${String(n%60).padStart(2,'0')}`;
let clock=0;
const split=notes=>{const m=/^LINE[^:]*: ("?)([\s\S]*?)\1(?:\n\n|$)/.exec(notes||'');return m?{line:m[2],rest:notes.slice(m[0].length)}:{line:'',rest:notes||''};};
const card=(s,reserveCard)=>{const {line,rest}=split(s.notes);const start=fmt(clock);if(!reserveCard)clock+=s.seconds;
  const idx=data.slides.indexOf(s)+1;
  return `<article class="card${reserveCard?' reserve':''}"><header><span class="who">${esc(s.speaker)}</span><span class="time">${reserveCard?'reserve':`${start} · ${s.seconds}s`}</span></header>
<h2><a href="presentation.html#${esc(s.id)}" target="_blank" rel="noopener">Screen ${idx}</a> · ${esc(s.title)}</h2>
${line?`<blockquote>${esc(line).replace(/\[([^\]]+)\]/g,'<span class="cue">[$1]</span>')}</blockquote>`:''}
${rest.trim()?`<details><summary>Notes and stage directions</summary><p>${esc(rest.trim()).replace(/\n/g,'<br>')}</p></details>`:''}</article>`;};
const roteiro=`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Script · ${esc(data.title)}</title><link rel="icon" type="image/png" href="../brand/favicon-64.png"><style>
:root{--ink:#25313b;--muted:#687580;--line:#dce2e7;--accent:#176d70;--bg:#f3f5f7;--card:#fff;--warn:#a9521b}
@media (prefers-color-scheme:dark){:root{--ink:#e6edf2;--muted:#9fb0bc;--line:#2c3a44;--accent:#4fb3b6;--bg:#11181d;--card:#182229;--warn:#e0915a}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
main{max-width:860px;margin:0 auto;padding:24px 16px 64px}h1{margin:.2em 0 0;font-size:1.9rem}.sub{color:var(--muted);margin:.2em 0 1em}
.actions{display:flex;flex-wrap:wrap;gap:8px;margin:12px 0 20px}.actions a{padding:9px 14px;border-radius:8px;border:1px solid var(--line);color:var(--ink);text-decoration:none;background:var(--card);font-weight:600}
.actions a.primary{background:var(--accent);border-color:var(--accent);color:#fff}
.box{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px 16px;margin:0 0 16px}.box h3{margin:0 0 6px;font-size:1rem}.box ol{margin:0;padding-left:20px}
.card{background:var(--card);border:1px solid var(--line);border-left:4px solid var(--accent);border-radius:10px;padding:12px 16px;margin:0 0 12px}
.card.reserve{border-left-color:var(--muted);opacity:.85}.card header{display:flex;justify-content:space-between;gap:8px;font-size:.85rem}
.who{font-weight:700;color:var(--accent)}.time{color:var(--muted);font-variant-numeric:tabular-nums}.card h2{font-size:1rem;margin:4px 0 8px}.card h2 a{color:inherit}
blockquote{margin:0;padding:0 0 0 12px;border-left:2px solid var(--line);font-size:1.02rem}.cue{color:var(--warn);font-weight:600;font-size:.9rem}
details{margin-top:8px;color:var(--muted);font-size:.9rem}summary{cursor:pointer}h2.sec{font-size:1.1rem;margin:28px 0 10px}
@media print{.actions,details{display:none}body{background:#fff}.card{break-inside:avoid}}
</style></head><body><main>
<img src="../brand/signalx-mark.png" alt="SignalX" width="64" height="64" style="border-radius:12px;float:right"><p class="sub">${esc(data.team)}</p><h1>Pitch script · ${esc(data.title)}</h1>
<p class="sub">${speaking.length} speaking parts · ~${fmt(total)} min · ${esc(data.date)} · ${esc(data.reference)}</p>
<div class="actions"><a class="primary" href="presentation.html" target="_blank" rel="noopener">▶ Open presentation</a><a href="index.html" target="_blank" rel="noopener">Edit version</a><a href="presentation.html#mapa" target="_blank" rel="noopener">Screen map</a>${data.demoUrl?`<a href="${esc(data.demoUrl)}" target="_blank" rel="noopener">Live panel</a>`:''}<a href="#" onclick="print();return false">Print</a></div>
<section class="box"><h3>Checklist before starting</h3><ol>
<li>Open the panel on Render 5 minutes early (the free plan wakes up slowly) and sign in with the demo account.</li>
<li>Keep the <b>Simulador</b>, <b>Visão do cliente</b> and <b>Triagem</b> tabs open.</li>
<li>Presentation in full screen; <b>N</b> shows the notes, arrow keys move on.</li>
<li>Plan B: <code>docker compose up --build</code> on a laptop, or the backup video.</li>
<li>At the end, show the QR/URL and the demo account so the jury can try it as a customer.</li></ol></section>
<section class="box"><h3>Hidden team reference (only if asked)</h3><p>Costs and business model are not on any screen. On the last screen (Team), bottom right, there are two faint links: <b>costs · business model</b>. Keys: <b>C</b> = costs, <b>B</b> = business model. Do not bring them up yourselves; open them only if the jury asks.</p></section>
<h2 class="sec">Speaking parts, in order</h2>
${speaking.map(s=>card(s,false)).join('\n')}
<h2 class="sec">Reserve screens (only if asked or time allows)</h2>
${reserve.map(s=>card(s,true)).join('\n')}
<p class="sub">Generated from <code>hub/apresentacao/conteudo.json</code> by <code>build.mjs</code>. Edit the JSON and run <code>node hub/apresentacao/build.mjs</code>.</p>
</main></body></html>`;
await writeFile(join(root,'roteiro.html'),roteiro,'utf8');
console.log(`${join(root,'roteiro.html')} · ${speaking.length} parts · ${fmt(total)}`);
