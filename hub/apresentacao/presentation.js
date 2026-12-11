(() => {
  'use strict';
  const $ = id => document.getElementById(id), h = DeckContent.escape;
  let deck = DeckContent.validate(JSON.parse($('deck-data').textContent));
  let current = 0, mode = 'slides', notesVisible = false, dirty = false, undoStack = [], toastTimer;
  const pad = n => String(n).padStart(2,'0');
  const splitLabel = value => { const colon = value.indexOf(':'); return colon < 0 ? [value,''] : [value.slice(0,colon),value.slice(colon + 1).trim()]; };
  const point = (slide,n) => h(slide.points[n] || '');
  const visual = (slide,key,fallback) => h(slide.visual[key] ?? fallback);
  const defaults = {};
  function hydrateDefaults() { for (const slide of deck.slides) slide.visual = {...(defaults[slide.layout] || {}),...slide.visual}; }
  hydrateDefaults();
  const official=document.documentElement.dataset.mode==='official';
  const VIDEO_KEY='signalx-videos';
  function applyLocalVideoChoice(){try{const saved=JSON.parse(localStorage.getItem(VIDEO_KEY)||'{}');for(const v of deck.videos)if(typeof saved[v.id]==='boolean')v.enabled=saved[v.id];}catch{}}
  applyLocalVideoChoice();
  const slideVideos=slide=>deck.videos.filter(v=>v.enabled&&v.slide===slide.id);
  function videoButtons(slide){const list=slideVideos(slide);return list.length?`<div class="video-launch">${list.map(v=>`<button class="solid" data-video="${h(v.id)}">▶ ${h(v.label)}</button>`).join('')}</div>`:'';}
  function appendixButtons(slide){const list=deck.appendix.filter(a=>a.on===slide.id);return list.length?`<div class="appendix-links" aria-label="Team reference">${list.map(a=>`<button data-appendix="${h(a.id)}">${h(a.button||a.title)}</button>`).join('<span aria-hidden="true">·</span>')}</div>`:'';}
  // Discreet jump links: optional visual.link1/link2 as "<slide-id>|<label>"; unknown ids are ignored.
  function jumpLinks(slide){const list=['link1','link2'].map(k=>slide.visual[k]).filter(Boolean).map(v=>{const i=v.indexOf('|');const id=(i<0?v:v.slice(0,i)).trim();return {id,label:(i<0?id:v.slice(i+1)).trim()||id};}).filter(l=>l.id!==slide.id&&deck.slides.some(s=>s.id===l.id));return list.length?`<nav class="jump-links" aria-label="Reserve screens">${list.map(l=>`<a href="#${h(l.id)}">${h(l.label)}</a>`).join('')}</nav>`:'';}
  function openAppendix(id){const a=deck.appendix.find(x=>x.id===id);if(!a)return;$('appendix-body').innerHTML=`<div class="slide-eyebrow eyebrow">${h(a.chapter)}</div><h2>${h(a.title)}</h2><p class="lead">${h(a.lead)}</p><div class="stage-body">${body(a)}</div><details><summary>Assumptions and how we calculated</summary><p class="appendix-notes">${h(a.notes)}</p><p class="muted">${h(a.source)}</p></details>`;$('appendix-dialog').showModal();}
  function playVideo(id){const v=deck.videos.find(x=>x.id===id);if(!v)return;$('video-title').textContent=v.label;$('video-note').textContent=v.note;const el=$('video-el');el.src=v.src;$('video-dialog').showModal();el.play().catch(()=>{});}
  function fillVideoOptions(){$('video-options').innerHTML=deck.videos.length?deck.videos.map(v=>{const s=deck.slides.findIndex(x=>x.id===v.slide);return `<label class="check-label"><input type="checkbox" data-video-toggle="${h(v.id)}" ${v.enabled?'checked':''}> ${h(v.label)} <small>· ${s>=0?`screen ${s+1}`:'no screen'}</small></label>`;}).join(''):'<p class="muted">No videos configured.</p>';}
  function notify(message) { $('toast').textContent = message; $('toast').classList.add('visible'); clearTimeout(toastTimer); toastTimer=setTimeout(()=>$('toast').classList.remove('visible'),4200); }
  function remember(snapshot = JSON.stringify(deck)) { undoStack.push(snapshot); if (undoStack.length > 30) undoStack.shift(); }
  function markDirty() { dirty = true; $('download-button').textContent='Download HTML •'; }
  function slideHeader(slide,index) { return `<div class="slide-eyebrow eyebrow">${pad(index+1)} / ${h(slide.chapter)}</div><h2>${h(slide.title)}</h2><p class="lead">${h(slide.lead).replace(/\n/g,'<br>')}</p>`; }
  function coverArt(slide) {
    return `<svg viewBox="0 0 460 470" aria-hidden="true"><circle class="ring" cx="230" cy="235" r="175"/><circle class="ring" cx="230" cy="235" r="121"/><path class="link" d="M230 110V220M90 300L213 245M370 300L247 245"/><circle class="dot" cx="230" cy="110" r="6"/><circle class="dot" cx="90" cy="300" r="6"/><circle class="dot" cx="370" cy="300" r="6"/><circle fill="#EDF0F3" cx="230" cy="235" r="50"/><text class="big" x="230" y="252" text-anchor="middle">C</text><text class="small" x="230" y="72" text-anchor="middle">${point(slide,0)}</text><text class="small" x="115" y="342" text-anchor="middle">${point(slide,1)}</text><text class="small" x="330" y="368" text-anchor="middle">${point(slide,2)}</text></svg>`;
  }
  function demoQr() {
    if(!deck.demoUrl)return '';
    const matching=DeckContent.safeUrl(deck.demoUrl)===DeckContent.safeUrl(DemoQr.url);
    return `<aside class="demo-qr"><div class="rsa-logo" role="img" aria-label="Red Signal Alert"><span class="rsa-mark"><svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true"><path fill="#176d70" d="M7 18h2V6H7v12zm4 4h2V2h-2v20zm-8-8h2v-4H3v4zm12 4h2V6h-2v12zm4-8v4h2v-4h-2z"/></svg></span><span class="rsa-word"><strong>Red Signal Alert</strong><small>by team SignalX</small></span></div><h3>Try it live</h3>${matching?`<a class="qr-link" href="${h(deck.demoUrl)}" target="_blank" rel="noopener noreferrer" aria-label="Open Red Signal Alert to try it"><img src="${h(DemoQr.dataUrl)}" width="512" height="512" alt="QR code to open Red Signal Alert" /></a>`:'<p>The link changed. Use the address below; the QR code needs updating.</p>'}<a class="qr-address" href="${h(deck.demoUrl)}" target="_blank" rel="noopener noreferrer">${h(deck.demoUrl.replace(/^https?:\/\//,''))}</a><p>Point your phone camera here.<br>Sign in with the demo account and try the customer view.</p></aside>`;
  }
  function architecture(slide) {
    return `<div class="chain">${slide.points.map((p,i)=>{const [a,b]=splitLabel(p);return `${i?'<span class="chain-arrow" aria-hidden="true">→</span>':''}<div class="chain-node"><strong>${h(a)}</strong><small>${h(b)}</small></div>`;}).join('')}</div><p class="takeaway">${visual(slide,'caption','')}</p>`;
  }
  function body(slide) {
    switch(slide.layout) {
      case 'audience': return `<div class="split"><p class="statement">Um assunto.<br>Vários veículos.<br>Contexto para escolher.</p><div><p class="audience-label">Público inicial proposto</p><ul class="rule-list">${slide.points.map(p=>`<li>${h(p)}</li>`).join('')}</ul></div></div>`;
      case 'journey': return `<div class="journey">${slide.points.map((p,i)=>`<div class="step"><span class="step-num">${pad(i+1)}</span><div class="step-title">${h(p)}</div></div>`).join('')}</div>`;
      case 'community': return `<div class="community-paths">${slide.points.slice(0,2).map(p=>{const [a,b]=splitLabel(p);return `<div class="community-path"><h3>${h(a)}</h3><p>${h(b)}</p></div>`;}).join('')}</div><p class="private-line">${point(slide,2)}</p>`;
      case 'architecture': return architecture(slide);
      case 'worker': return `<div class="worker-grid"><ol class="pipeline-list">${slide.points.map(p=>`<li>${h(p)}</li>`).join('')}</ol><div class="cadence"><strong>${visual(slide,'cadence','3h')}</strong><span>${visual(slide,'cadenceLabel','intervalo agendado')}<br>${visual(slide,'cadenceNote','')}</span></div></div>`;
      case 'moderation': return `<div class="moderation-flow"><div><span class="status-word">01 · Pendente</span><p>${point(slide,0)}</p></div><div class="approved"><span class="status-word">02 · Decisão</span><p>${point(slide,1)}</p></div><div class="rejected"><span class="status-word">03 · Visibilidade</span><p>${point(slide,2)}</p></div></div><p class="moderation-after">${point(slide,3)}</p>`;
      case 'comparison': return `<p class="fiction">${visual(slide,'example','Exemplo fictício')}</p><div class="comparison-sources"><div class="source-excerpt"><span class="source-label">${visual(slide,'sourceA','Fonte A')}</span><strong class="value">${visual(slide,'valueA','100')}</strong><span class="unit">${visual(slide,'unit','participantes')}</span></div><div class="source-excerpt"><span class="source-label">${visual(slide,'sourceB','Fonte B')}</span><strong class="value">${visual(slide,'valueB','200')}</strong><span class="unit">${visual(slide,'unit','participantes')}</span></div></div><p class="comparison-result">${visual(slide,'conclusion','')}</p><p class="takeaway">${slide.points.map(h).join(' · ')}</p>`;
      case 'plans': return `<div class="plans-grid"><div class="plan-block"><span class="plan-name">${visual(slide,'freeName','Grátis')}</span><strong class="plan-price">${visual(slide,'freePrice','R$ 0')}</strong><p>${visual(slide,'freeQuota','')}</p></div><div class="plan-block plus"><span class="plan-name">${visual(slide,'plusName','Plus')}</span><strong class="plan-price">${visual(slide,'plusPrice','R$ 9,90')}</strong><p>${visual(slide,'plusQuota','')}</p><p class="takeaway">${point(slide,2)}</p></div><div class="cost-block"><span class="eyebrow">${visual(slide,'costLabel','')}</span><p class="formula">${visual(slide,'cost','')}<br>= ${visual(slide,'costTotal','')}</p><strong>${visual(slide,'margin','')}</strong><p>${visual(slide,'costNote','')}</p></div></div><p class="takeaway">${point(slide,3)}</p>`;
      case 'costs': return `<div class="budget-layout"><div class="budget-total"><span>${visual(slide,'label','Orçamento técnico mensal')}</span><strong>${visual(slide,'total','R$ 660')}</strong><p>${visual(slide,'perUser','≈ R$ 0,66 por usuário ativo/mês')}</p><small>${visual(slide,'status','Estimativa, não fatura nem capacidade comprovada.')}</small></div><div class="budget-lines">${slide.points.map(p=>{const [a,b]=splitLabel(p);return `<div><span>${h(a)}</span><strong>${h(b)}</strong></div>`;}).join('')}</div></div><p class="budget-assumptions">${visual(slide,'assumptions','')}</p><p class="budget-limit">${visual(slide,'limits','')}</p><p class="budget-sources">Tarifas consultadas em 03/12/2026: <a href="https://render.com/pricing" target="_blank" rel="noopener noreferrer">Render</a> · <a href="https://render.com/docs/outbound-bandwidth" target="_blank" rel="noopener noreferrer">tráfego</a> · <a href="https://neon.com/pricing" target="_blank" rel="noopener noreferrer">Neon</a>. Memória de cálculo em Notas.</p>`;
      case 'metrics': return `<div class="metric-grid">${slide.points.map(p=>{const [a,b]=splitLabel(p);return `<div class="metric"><strong>${h(a)}</strong><span>${h(b)}</span></div>`;}).join('')}</div><p class="budget-limit">${visual(slide,'note','')}</p>`;
      case 'quality': return `<div class="quality-lines">${slide.points.map((p,i)=>`<div class="quality-item"><span>${pad(i+1)}</span><p>${h(p)}</p></div>`).join('')}</div>`;
      case 'demo': return `<div class="demo-layout"><ol class="pipeline-list">${slide.points.map(p=>`<li>${h(p)}</li>`).join('')}</ol>${demoQr()}</div>`;
      case 'closing': return `<div class="closing-columns">${slide.points.map(p=>{const [a,b]=splitLabel(p);return `<div><h3>${h(a)}</h3><p>${h(b)}</p></div>`;}).join('')}</div><p class="closing-question">${visual(slide,'question','Perguntas?')}</p>`;
      default: return `<ul class="rule-list">${slide.points.map(p=>`<li>${h(p)}</li>`).join('')}</ul>`;
    }
  }
  function renderSlide(slide,index,print=false) {
    let content;
    if (slide.layout === 'cover') content=`<div><img class="cover-logo" src="${BrandLogo}" alt="SignalX — Intelligent signal and fault detection"><span class="opening-label">Detect · Group · Notify</span><h1>${h(slide.title)}</h1><p class="lead">${h(slide.lead).replace(/\n/g,'<br>')}</p><p class="team">${h(deck.team)}</p><div class="cover-route"><button class="solid" data-next>Start presentation →</button><button data-map>Explore the map</button></div></div><div class="cover-qr">${demoQr()}</div>`;
    else content=slideHeader(slide,index)+`<div class="stage-body">${body(slide)}</div>`;
    const note=print ? `<aside class="print-note"><h3>${h(slide.speaker)} · ${Math.round(slide.seconds)} s</h3><p>${h(slide.notes)}</p><p>Sources: ${h(slide.source)} · Code ${h(deck.reference)}</p></aside>` : '';
    return `<article class="slide ${slide.layout === 'cover' ? 'cover' : ''}" aria-label="Screen ${index+1}: ${h(slide.title)}">${content}${print?'':videoButtons(slide)}${print?'':appendixButtons(slide)}${print?'':jumpLinks(slide)}${note}</article>`;
  }
  const groups=[['Problem','Mass failures and ticket storms',['Problem']],['Solution','Detect, group, notify',['Solution']],['How it works','Detection, simulator, integrity, data',['How it works']],['Live demo','Panel and agents handling tickets',['Live demo']],['Closing','Reliability, CI and thanks',['Closing']],['Reserve','Results, AI use and limits',['Results','Transparency','Limits']]];
  function mapContent() {
    const positions=[[65,120],[65,310],[65,500],[940,120],[940,310],[940,500]];
    const entries=groups.map(([title,sub,chapters])=>({title,sub,index:deck.slides.findIndex(s=>chapters.includes(s.chapter))})).filter(g=>g.index>=0);
    return `<div class="map-header"><div><span class="eyebrow">THE BIG PICTURE</span><h1 id="map-title">The SignalX map</h1></div><p>Pick a branch to dive in.<br>Press M to come back to the map at any time.</p></div><svg class="mindmap" viewBox="0 0 1320 640" role="group" aria-label="Navigable SignalX map">${entries.map((e,i)=>{const [x,y]=positions[i];const left=x<600;return `<path class="branch-line" d="M660 315 C${left?470:850} 315, ${left?500:820} ${y+15}, ${left?405:915} ${y+15}"/>`;}).join('')}<circle class="hub-circle" cx="660" cy="315" r="100"/><text class="hub-title" x="660" y="318" text-anchor="middle">SignalX</text><text class="hub-sub" x="660" y="346" text-anchor="middle">Red Signal Alert</text>${entries.map((e,i)=>{const[x,y]=positions[i];return `<g role="button" tabindex="0" data-go="${e.index}" aria-label="${h(e.title)}: ${h(e.sub)}"><rect class="branch-target" x="${x-10}" y="${y-36}" width="350" height="105"/><text class="branch-num" x="${x}" y="${y-16}">${pad(i+1)}</text><text class="branch-title" x="${x}" y="${y+18}">${h(e.title)}</text><text class="branch-sub" x="${x}" y="${y+45}">${h(e.sub)}</text></g>`;}).join('')}</svg><div class="map-list">${entries.map((e,i)=>`<button data-go="${e.index}"><strong>${pad(i+1)} · ${h(e.title)}</strong><span>${h(e.sub)}</span></button>`).join('')}</div><p class="map-legend">${h(deck.team)} · Suggested route: ${Math.round(deck.slides.reduce((n,s)=>n+s.seconds,0)/60)} minutes · Arrow keys move through the screens</p>`;
  }
  function render(updateHash=true) {
    current=Math.max(0,Math.min(deck.slides.length-1,current)); const slide=deck.slides[current];
    $('slide-root').innerHTML=renderSlide(slide,current); $('slide-root').hidden=mode==='map';
    $('map-root').hidden=mode!=='map'; if(mode==='map')$('map-root').innerHTML=mapContent();
    $('map-button').setAttribute('aria-pressed',String(mode==='map'));$('route-button').setAttribute('aria-pressed',String(mode==='slides'));
    $('previous').disabled=mode==='slides'&&current===0; $('next').disabled=mode==='slides'&&current===deck.slides.length-1;
    $('counter').textContent=mode==='map' ? 'Overview' : `${pad(current+1)} / ${pad(deck.slides.length)}`;
    $('progress').style.width=`${(current+1)/deck.slides.length*100}%`;
    $('chapter-name').textContent=mode==='map' ? 'Roteiro completo' : slide.chapter;
    $('speaker-label').textContent=`Speaker: ${slide.speaker || 'Team'} · ${slide.seconds} s`;
    $('notes-copy').textContent=slide.notes; $('source-copy').textContent=`${slide.source}\nReference: ${deck.reference} · ${deck.date}`;
    $('speaker-notes').hidden=!notesVisible||mode==='map';$('notes-button').setAttribute('aria-expanded',String(notesVisible&&mode==='slides'));
    if(updateHash){try{history.replaceState(null,'',mode==='map'?'#mapa':`#${slide.id}`);}catch{}}
  }
  function go(index) { current=index;mode='slides';render();window.scrollTo(0,0); }
  function openMap() { mode='map';render();window.scrollTo(0,0); }
  function toggleNotes() { notesVisible=!notesVisible;render(false); }
  function fillEditor() {
    const slide=deck.slides[current];
    $('edit-slide').innerHTML=deck.slides.map((s,i)=>`<option value="${i}" ${i===current?'selected':''}>${pad(i+1)} · ${h(s.title)}</option>`).join('');
    for(const [field,key] of [['title','title'],['lead','lead'],['speaker','speaker'],['seconds','seconds'],['notes','notes']])$('edit-'+field).value=slide[key];
    $('edit-points').value=slide.points.join('\n');$('edit-team').value=deck.team;$('edit-url').value=deck.demoUrl;
    $('visual-inputs').innerHTML=Object.entries(slide.visual).map(([key,value])=>`<label>${h(key)}<input data-visual="${h(key)}" value="${h(value)}" maxlength="240"></label>`).join('');
    $('visual-fields').hidden=Object.keys(slide.visual).length===0;$('move-up').disabled=current===0;$('move-down').disabled=current===deck.slides.length-1;$('undo').disabled=undoStack.length===0;
  }
  function applyEdits() {
    if(!$('editor-form').reportValidity())return false;
    const points=$('edit-points').value.split('\n').map(p=>p.trim()).filter(Boolean);
    if(points.length>6||points.some(p=>p.length>190)){notify('Use up to six points of up to 190 characters.');return false;}
    const url=$('edit-url').value.trim();if(url&&!DeckContent.safeUrl(url)){notify('Use an http or https link without credentials.');return false;}
    const before = JSON.stringify(deck); const slide=deck.slides[current];
    slide.title=$('edit-title').value.trim();slide.lead=$('edit-lead').value;slide.points=points;slide.notes=$('edit-notes').value;slide.speaker=$('edit-speaker').value;slide.seconds=Math.max(0,Math.min(1800,Number($('edit-seconds').value)||0));
    for(const input of $('visual-inputs').querySelectorAll('input'))slide.visual[input.dataset.visual]=input.value;
    deck.team=$('edit-team').value;deck.demoUrl=url;if(JSON.stringify(deck)!==before){remember(before);markDirty();}render();fillEditor();$('edit-status').textContent='Applied. Download the HTML to keep and share the new version.';return true;
  }
  function download(filename,content,type) {
    const url=URL.createObjectURL(new Blob([content],{type})),a=document.createElement('a');a.href=url;a.download=filename;document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),30000);
  }
  function downloadHTML(asOfficial=false) {
    if($('editor').open&&!applyEdits())return;
    const clone=document.documentElement.cloneNode(true);
    if(asOfficial===true)clone.dataset.mode='official';else delete clone.dataset.mode;
    clone.querySelector('#deck-data').textContent=DeckContent.serialize(deck);clone.querySelector('#edit-status').textContent='';
    clone.querySelectorAll('dialog').forEach(d=>d.removeAttribute('open'));
    clone.querySelector('#download-button').textContent='Download HTML';clone.querySelector('#toast').classList.remove('visible');
    clone.querySelector('#slide-root').innerHTML='';clone.querySelector('#map-root').innerHTML='';clone.querySelector('#map-root').hidden=true;
    clone.querySelector('#speaker-notes').hidden=true;clone.classList.remove('no-print-notes');
    download(asOfficial===true?'SignalX-Presentation.html':'SignalX-Apresentacao.html','<!doctype html>\n'+clone.outerHTML,'text/html;charset=utf-8');
    if(asOfficial===true){notify('Official presentation downloaded (no editing bar).');return;}
    dirty=false;$('download-button').textContent='Download HTML';notify('HTML copy created. Check your downloads folder.');
  }
  function openOutline() {
    const total=deck.slides.reduce((n,s)=>n+s.seconds,0);$('total-time').textContent=`${deck.slides.length} screens · ${Math.floor(total/60)} min ${pad(total%60)} s of speaking time`;
    $('outline-list').innerHTML=deck.slides.map((s,i)=>`<li><button data-go="${i}"><span class="muted">${pad(i+1)}</span><span><strong>${h(s.title)}</strong><span class="outline-meta">${h(s.speaker)}</span></span><span class="outline-time">${s.seconds} s</span></button></li>`).join('');$('outline').showModal();
  }
  $('map-button').onclick=openMap;$('route-button').onclick=()=>{mode='slides';render();};$('notes-button').onclick=toggleNotes;$('close-notes').onclick=toggleNotes;
  $('previous').onclick=()=>go(current-1);$('next').onclick=()=>go(mode==='map'?0:current+1);
  $('edit-button').onclick=()=>{fillEditor();$('editor').showModal();};$('download-button').onclick=()=>downloadHTML();$('download-edited').onclick=()=>downloadHTML();$('download-official').onclick=()=>{$('options').close();downloadHTML(true);};
  $('editor-form').onsubmit=event=>{event.preventDefault();applyEdits();};$('edit-slide').onchange=()=>{current=Number($('edit-slide').value);mode='slides';render();fillEditor();$('edit-status').textContent='';};
  $('move-up').onclick=()=>{if(!applyEdits())return;remember();[deck.slides[current-1],deck.slides[current]]=[deck.slides[current],deck.slides[current-1]];current--;markDirty();render();fillEditor();};
  $('move-down').onclick=()=>{if(!applyEdits())return;remember();[deck.slides[current+1],deck.slides[current]]=[deck.slides[current],deck.slides[current+1]];current++;markDirty();render();fillEditor();};
  $('add-slide').onclick=()=>{if(deck.slides.length>=40){notify('Limit of 40 screens.');return;}remember();deck.slides.splice(current+1,0,{id:'tela-'+Date.now(),chapter:'Closing',layout:'standard',title:'New topic',lead:'The main idea of this screen.',points:['First point'],speaker:'Equipe',seconds:30,notes:'',source:'Content edited by the team.',visual:{}});current++;mode='slides';markDirty();render();fillEditor();};
  $('undo').onclick=()=>{if(!undoStack.length)return;deck=DeckContent.validate(JSON.parse(undoStack.pop()));hydrateDefaults();current=Math.min(current,deck.slides.length-1);markDirty();render();fillEditor();$('edit-status').textContent='Last change undone.';};
  $('export-json').onclick=()=>{if($('editor').open&&!applyEdits())return;download('SignalX-conteudo.json',JSON.stringify(deck,null,2),'application/json');};
  $('import-json').onchange=async event=>{const file=event.target.files[0];if(!file)return;try{if(file.size>300000)throw new Error('The JSON must be at most 300 KB.');const imported=DeckContent.validate(JSON.parse(await file.text()));remember();deck=imported;hydrateDefaults();current=0;mode='slides';markDirty();render();fillEditor();$('edit-status').textContent='Content imported. Check it and download the updated HTML.';}catch(error){notify(error.message);}finally{event.target.value='';}};
  $('outline-button').onclick=openOutline;$('more-button').onclick=()=>{fillVideoOptions();$('options').showModal();};
  $('video-options').onchange=event=>{const id=event.target.dataset.videoToggle;const v=deck.videos.find(x=>x.id===id);if(!v)return;remember();v.enabled=event.target.checked;try{const saved=JSON.parse(localStorage.getItem(VIDEO_KEY)||'{}');saved[id]=v.enabled;localStorage.setItem(VIDEO_KEY,JSON.stringify(saved));}catch{}markDirty();render(false);notify(v.enabled?`Video shown: ${v.label}`:`Video hidden: ${v.label}`);};
  $('video-dialog').addEventListener('close',()=>{const el=$('video-el');el.pause();el.removeAttribute('src');el.load();});
  document.addEventListener('click',event=>{const close=event.target.closest('[data-close]');if(close)$(close.dataset.close).close();const map=event.target.closest('[data-map]');if(map)openMap();const apx=event.target.closest('[data-appendix]');if(apx)openAppendix(apx.dataset.appendix);const vid=event.target.closest('[data-video]');if(vid)playVideo(vid.dataset.video);const next=event.target.closest('[data-next]');if(next)go(current+1);const target=event.target.closest('[data-go]');if(target){const dialog=target.closest('dialog');if(dialog)dialog.close();go(Number(target.dataset.go));}});
  document.addEventListener('keydown',event=>{const target=event.target.closest?.('[data-go]');if(target&&['Enter',' '].includes(event.key)){event.preventDefault();target.dispatchEvent(new MouseEvent('click',{bubbles:true}));return;}if(event.altKey||event.ctrlKey||event.metaKey||/INPUT|TEXTAREA|SELECT/.test(event.target.tagName)||document.querySelector('dialog[open]'))return;
    const actions={ArrowRight:()=>go(mode==='map'?0:current+1),PageDown:()=>go(mode==='map'?0:current+1),ArrowLeft:()=>go(current-1),PageUp:()=>go(current-1),Home:()=>go(0),End:()=>go(deck.slides.length-1),m:()=>mode==='map'?go(current):openMap(),n:toggleNotes,e:()=>{if(!official)$('edit-button').click();},c:()=>{const a=deck.appendix[0];if(a)openAppendix(a.id);},b:()=>{const a=deck.appendix[1];if(a)openAppendix(a.id);},o:()=>{fillVideoOptions();$('options').showModal();},f:()=>$('fullscreen').click(),v:()=>{const v=slideVideos(deck.slides[current])[0];if(v&&mode!=='map')playVideo(v.id);}};const action=actions[event.key]||actions[event.key.toLowerCase()];if(action){event.preventDefault();action();}});
  $('fullscreen').onclick=async()=>{try{$('options').close();if(document.fullscreenElement)await document.exitFullscreen();else await document.documentElement.requestFullscreen();}catch{notify('Full screen unavailable. Use F11 in the browser.');}};
  $('print').onclick=()=>{$('options').close();window.print();};
  window.addEventListener('beforeprint',()=>{document.documentElement.classList.toggle('no-print-notes',!$('print-notes').checked);$('slide-root').hidden=false;$('slide-root').innerHTML=deck.slides.map((s,i)=>renderSlide(s,i,true)).join('');});
  window.addEventListener('afterprint',()=>{document.documentElement.classList.remove('no-print-notes');render(false);});
  window.addEventListener('beforeunload',event=>{if(dirty&&!official){event.preventDefault();event.returnValue='';}});
  function fromHash() {const id=location.hash.slice(1);if(id==='mapa'){mode='map';}else{const index=deck.slides.findIndex(s=>s.id===id);if(index>=0){current=index;mode='slides';}}render(false);}
  addEventListener('hashchange',fromHash);fromHash();
})();
