# SignalX — Demo Day presentation

`index.html` is a single self-contained file (styles, data, code and demo QR inlined). It works offline and
is served at `/hub/apresentacao/`. Engine adapted from the Coreletter team presentation.

- **Mapa** (M): six branches. **Apresentar**: 11 screens, ~8 min of suggested speech. **Notas** (N): speaker notes.
- **Editar** (E) → Aplicar → **Baixar HTML**: saves a new copy with the edits. JSON export/import is also available.
- ••• → full screen, print / save PDF (notes optional).

## Maintaining it

Edit `conteudo.json`, then rebuild and commit both files:

```powershell
node hub/apresentacao/build.mjs
```

`template.html`, `presentation.css`, `presentation.js` and `content-core.cjs` hold structure, look and behavior.
`demo-qr.json` holds the QR for the Render URL (regenerate it if the URL changes). Speaker names on each
screen are suggestions for rehearsal; numbers on the results screen must be re-measured on `main` before Demo Day.
