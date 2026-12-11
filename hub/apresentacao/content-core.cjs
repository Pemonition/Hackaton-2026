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
    if (!raw || !Array.isArray(raw.slides) || raw.slides.length < 1 || raw.slides.length > 40) throw new Error('The content needs 1 to 40 screens.');
    const ids = new Set();
    const slide1 = (slide, index, seen) => {
      if (!slide || !slide.title || typeof slide.title !== 'string') throw new Error(`Screen ${index + 1} needs a title.`);
      const id = /^[a-z0-9-]{1,70}$/.test(slide.id) ? slide.id : `tela-${index + 1}`;
      if (seen.has(id)) throw new Error('Each screen needs a different id.');
      seen.add(id);
      const visual = {};
      if (slide.visual && typeof slide.visual === 'object') {
        for (const [key, value] of Object.entries(slide.visual)) if (/^[a-zA-Z][a-zA-Z0-9]{0,35}$/.test(key) && typeof value === 'string' && Object.keys(visual).length < 16) visual[key] = text(value, 240);
      }
      return {id, chapter:text(slide.chapter,70), layout:layouts.has(slide.layout) ? slide.layout : 'standard', title:text(slide.title,120), lead:text(slide.lead,260), points:Array.isArray(slide.points) ? slide.points.filter(p => typeof p === 'string').slice(0,6).map(p => text(p,190)) : [], speaker:text(slide.speaker,80), seconds:Math.max(0,Math.min(1800,Number(slide.seconds) || 0)), notes:text(slide.notes,6500), source:text(slide.source,1800), visual};
    };
    const slides = raw.slides.map((slide, index) => slide1(slide, index, ids));
    const appendix = Array.isArray(raw.appendix) ? raw.appendix.slice(0, 4).map((item, index) => ({...slide1(item, index, ids), button:text(item && item.button, 40), on:text(item && item.on, 70)})) : [];
    const videos = Array.isArray(raw.videos) ? raw.videos.slice(0, 6).filter(v => v && typeof v === 'object').map(v => ({id:/^[a-z0-9-]{1,40}$/.test(v.id) ? v.id : '', label:text(v.label,120), note:text(v.note,260), src:/^videos\/[A-Za-z0-9._-]{1,80}\.(mp4|webm)$/.test(v.src) ? v.src : '', slide:text(v.slide,70), enabled:v.enabled === true})).filter(v => v.id && v.src) : [];
    return {title:text(raw.title,120) || 'SignalX', subtitle:text(raw.subtitle,260), team:text(raw.team,220), reference:text(raw.reference,80), date:text(raw.date,80), demoUrl:safeUrl(raw.demoUrl), videos, slides, appendix};
  }
  return {escape,serialize,safeUrl,validate};
})();
if (typeof module !== 'undefined' && module.exports) module.exports = DeckContent;
