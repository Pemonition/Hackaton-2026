# Presentation videos

Both videos are optional. In the presentation, open ••• → Videos to show or hide each one; the
choice is kept on that device. The team default is the `enabled` flag of each entry in
`videos` in `../conteudo.json` (then run `node hub/apresentacao/build.mjs`).

| File | Screen | What it is |
|---|---|---|
| `signalx-opening.mp4` | Problem (Alex) | 36 s explainer, no audio: fiber cut → ticket storm → one incident + SMS → grouping by root cause → one action closes the group. Made with [HyperFrames](https://github.com/heygen-com/hyperframes). |
| `signalx-demo.mp4` | Live demo (Hugo) | 1:50 recorded walkthrough of the live panel, no audio. Plan B if Render or the network fails. |

To edit the opening video: change `opening-source/index.html`, then from that folder run
`npx hyperframes@0.10.33 check` and `npx hyperframes@0.10.33 render -o ../signalx-opening.mp4`.
Numbers on screen come from our own runs (detection 6 s; 5,000 calls → 151 work fronts on Render).
The third group label (Equipment · OLT-02) is illustrative.
