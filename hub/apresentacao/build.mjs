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
