// Builds index.html (single self-contained file) from conteudo.json. Run: node hub/apresentacao/build.mjs
import {readFile,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {dirname,join,resolve} from 'node:path';
import {createRequire} from 'node:module';
const root=dirname(fileURLToPath(import.meta.url));
const read=name=>readFile(join(root,name),'utf8');
const content=createRequire(import.meta.url)('./content-core.cjs');
const data=content.validate(JSON.parse(await read('conteudo.json')));
const qr=JSON.parse(await read('demo-qr.json'));
const html=(await read('template.html'))
  .replace('/*__STYLES__*/',(await read('presentation.css'))+'\n.brand-mark{padding:0;background:transparent}.brand-mark svg{display:block;width:100%;height:100%}')
  .replace('/*__BRAND__*/',(await read('brand.svg')).trim())
  .replace('/*__DATA__*/',content.serialize(data))
  .replace('/*__CODE__*/',(await read('content-core.cjs'))+'\nconst DemoQr = '+content.serialize(qr)+';\n'+(await read('presentation.js')));
const destination=process.argv[2]?resolve(process.argv[2]):join(root,'index.html');
await writeFile(destination,html,'utf8');
console.log(`${destination} · ${data.slides.length} telas · ${Buffer.byteLength(html)} bytes`);

// Script page (roteiro.html): speaker order, timing and the exact lines, generated from the same content.
const esc=content.escape;
const speaking=data.slides.filter(s=>s.seconds>0), reserve=data.slides.filter(s=>s.seconds===0);
const total=speaking.reduce((n,s)=>n+s.seconds,0);
const fmt=n=>`${Math.floor(n/60)}:${String(n%60).padStart(2,'0')}`;
let clock=0;
const split=notes=>{const m=/^FALA \(EN[^)]*\): "([\s\S]*?)"\s*/.exec(notes||'');return m?{line:m[1],rest:notes.slice(m[0].length)}:{line:'',rest:notes||''};};
const card=(s,reserveCard)=>{const {line,rest}=split(s.notes);const start=fmt(clock);if(!reserveCard)clock+=s.seconds;
  const idx=data.slides.indexOf(s)+1;
  return `<article class="card${reserveCard?' reserve':''}"><header><span class="who">${esc(s.speaker)}</span><span class="time">${reserveCard?'reserva':`${start} · ${s.seconds}s`}</span></header>
<h2><a href="index.html#${esc(s.id)}" target="_blank" rel="noopener">Tela ${idx}</a> · ${esc(s.title)}</h2>
${line?`<blockquote>${esc(line).replace(/\[([^\]]+)\]/g,'<span class="cue">[$1]</span>')}</blockquote>`:''}
${rest.trim()?`<details><summary>Notas e indicações</summary><p>${esc(rest.trim()).replace(/\n/g,'<br>')}</p></details>`:''}</article>`;};
const roteiro=`<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Roteiro · ${esc(data.title)}</title><style>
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
<p class="sub">${esc(data.team)}</p><h1>Roteiro do pitch · ${esc(data.title)}</h1>
<p class="sub">${speaking.length} falas · ~${fmt(total)} min · ${esc(data.date)} · ${esc(data.reference)}</p>
<div class="actions"><a class="primary" href="index.html" target="_blank" rel="noopener">▶ Abrir apresentação</a><a href="index.html#mapa" target="_blank" rel="noopener">Mapa das telas</a>${data.demoUrl?`<a href="${esc(data.demoUrl)}" target="_blank" rel="noopener">Painel ao vivo</a>`:''}<a href="#" onclick="print();return false">Imprimir</a></div>
<section class="box"><h3>Checklist antes de começar</h3><ol>
<li>Abrir o painel no Render 5 minutos antes (o plano grátis acorda devagar) e entrar com o usuário demo.</li>
<li>Deixar abertas as abas <b>Simulador</b>, <b>Visão do cliente</b> e <b>Triagem</b>.</li>
<li>Apresentação em tela cheia; tecla <b>N</b> mostra as notas, setas avançam.</li>
<li>Plano B: <code>docker compose up --build</code> num notebook ou o vídeo de backup.</li>
<li>No fim, mostrar o QR/URL e o usuário demo para a banca testar como cliente.</li></ol></section>
<h2 class="sec">Falas, na ordem</h2>
${speaking.map(s=>card(s,false)).join('\n')}
<h2 class="sec">Telas de reserva (só se perguntarem ou sobrar tempo)</h2>
${reserve.map(s=>card(s,true)).join('\n')}
<p class="sub">Gerado de <code>hub/apresentacao/conteudo.json</code> por <code>build.mjs</code>. Edite o JSON e rode <code>node hub/apresentacao/build.mjs</code>.</p>
</main></body></html>`;
await writeFile(join(root,'roteiro.html'),roteiro,'utf8');
console.log(`${join(root,'roteiro.html')} · ${speaking.length} falas · ${fmt(total)}`);
