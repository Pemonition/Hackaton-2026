/* Shared by the standalone file and Node verification. No HTML from imported data is trusted. */
const DeckContent = (() => {
  const layouts = new Set(['cover','audience','journey','community','architecture','worker','moderation','comparison','plans','costs','quality','demo','closing','metrics','standard']);
  const text = (value, max) => typeof value === 'string' ? value.slice(0, max) : '';
  const escape = value => String(value ?? '').replace(/[&<>"']/g, character => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[character]));
  const serialize = data => JSON.stringify(data, null, 2).replace(/</g, '\\u003c').replace(/\u2028/g, '\\u2028').replace(/\u2029/g, '\\u2029');
  const safeUrl = value => {
    try { const url = new URL(value); return ['https:','http:'].includes(url.protocol) && !url.username && !url.password ? url.href : ''; }
    catch { return ''; }
  };
  function validate(raw) {
    if (!raw || !Array.isArray(raw.slides) || raw.slides.length < 1 || raw.slides.length > 40) throw new Error('O conteúdo precisa ter de 1 a 40 telas.');
    const ids = new Set();
    const slides = raw.slides.map((slide, index) => {
      if (!slide || !slide.title || typeof slide.title !== 'string') throw new Error(`A tela ${index + 1} precisa de um título.`);
      const id = /^[a-z0-9-]{1,70}$/.test(slide.id) ? slide.id : `tela-${index + 1}`;
      if (ids.has(id)) throw new Error('Cada tela precisa de um identificador diferente.');
      ids.add(id);
      const visual = {};
      if (slide.visual && typeof slide.visual === 'object') {
        for (const [key, value] of Object.entries(slide.visual)) if (/^[a-zA-Z][a-zA-Z0-9]{0,35}$/.test(key) && typeof value === 'string' && Object.keys(visual).length < 16) visual[key] = text(value, 240);
      }
      return {id, chapter:text(slide.chapter,70), layout:layouts.has(slide.layout) ? slide.layout : 'standard', title:text(slide.title,120), lead:text(slide.lead,260), points:Array.isArray(slide.points) ? slide.points.filter(p => typeof p === 'string').slice(0,6).map(p => text(p,190)) : [], speaker:text(slide.speaker,80), seconds:Math.max(0,Math.min(1800,Number(slide.seconds) || 0)), notes:text(slide.notes,6500), source:text(slide.source,1800), visual};
    });
    return {title:text(raw.title,120) || 'SignalX', subtitle:text(raw.subtitle,260), team:text(raw.team,220), reference:text(raw.reference,80), date:text(raw.date,80), demoUrl:safeUrl(raw.demoUrl), slides};
  }
  return {escape,serialize,safeUrl,validate};
})();
if (typeof module !== 'undefined' && module.exports) module.exports = DeckContent;
