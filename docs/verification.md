# Public beta verification

**101 / 101 scenarios passed** · 2084 assertions · 467 screenshots captured

KOReader v2026.07.1 · Linux ARM64 · SDL · isolated Docker containers with networking disabled.
The plugin was extracted from the release archive. The test library is synthetic.
Assistant 1.22 uses local responses. The suite includes startup without Assistant.

These results cover software behavior. They do not certify a physical screen, frontlight, battery life, Wi-Fi pairing, Bluetooth, actual suspend or a live AI provider. Screen captures are diagnostic outputs, not pixel-perfect assertions.

[Reproduce the tests](../CONTRIBUTING.md) and then run
`python3 scripts/verification.py .work/full/results.json`.

Archive SHA-256 · `0abf3ed783f400bd62e86fbe45e0d47ca0fe128c1e5eac9f96668cadb97ac571`

## Drag updates

Largest requested update area for each control in the emulator, as a fraction of the panel. This measures requests to KOReader. Display firmware chooses the waveform.

| Control | Requests | Largest region |
| --- | ---: | ---: |
| brightness | 6 | 3.05% |
| warmth | 8 | 2.95% |
| settings | 6 | 2.17% |
| themes | 3 | 2.19% |
| stepper | 6 | 3.98% |
| skim | 4 | 5.75% |

## Passing scenarios

| Case | Screen | Checks | Captures |
| --- | --- | ---: | ---: |
| aianalysis | 1272×1696 | 19 | 1 |
| aiarticle | 1272×1696 | 16 | 5 |
| aiattachment | 1272×1696 | 11 | 1 |
| aiauto | 1272×1696 | 10 | 2 |
| aibounds | 1272×1696 | 18 | 0 |
| aicards | 1272×1696 | 16 | 4 |
| aichat | 1272×1696 | 16 | 6 |
| aicommands | 1272×1696 | 39 | 0 |
| aicontext | 1272×1696 | 13 | 3 |
| aieditors | 1272×1696 | 22 | 8 |
| aifeatures | 1272×1696 | 16 | 5 |
| aifile | 1272×1696 | 10 | 2 |
| aigeneral | 1272×1696 | 12 | 4 |
| aihelp | 1272×1696 | 16 | 5 |
| aihistory | 1272×1696 | 19 | 4 |
| aiinstalled | 1272×1696 | 27 | 0 |
| aiinventory | 1272×1696 | 43 | 0 |
| aiload | 1272×1696 | 9 | 0 |
| aimenu | 1272×1696 | 22 | 12 |
| aimissing | 1272×1696 | 4 | 1 |
| ainavigation | 1272×1696 | 21 | 2 |
| ainotebook | 1272×1696 | 15 | 5 |
| aionline | 1272×1696 | 13 | 0 |
| aipdf | 1272×1696 | 9 | 1 |
| aipin | 1272×1696 | 19 | 6 |
| aiprompt | 1272×1696 | 25 | 3 |
| aisessions | 1272×1696 | 35 | 4 |
| aistream | 1272×1696 | 39 | 3 |
| aitranslate | 1272×1696 | 10 | 2 |
| aiword | 1272×1696 | 11 | 3 |
| alerts | 1272×1696 | 18 | 4 |
| archive | 1272×1696 | 10 | 2 |
| assistantoriginal | 1272×1696 | 8 | 0 |
| basic | 1272×1696 | 21 | 2 |
| bluetooth | 1272×1696 | 10 | 0 |
| bookstats | 1272×1696 | 8 | 2 |
| catalog | 1272×1696 | 18 | 4 |
| chapters | 1272×1696 | 10 | 2 |
| classic | 1272×1696 | 6 | 0 |
| commands | 1272×1696 | 18 | 8 |
| contacts | 1272×1696 | 22 | 1 |
| control | 1272×1696 | 28 | 7 |
| css | 1272×1696 | 102 | 0 |
| damage | 1272×1696 | 18 | 0 |
| damagepdf | 1272×1696 | 4 | 0 |
| dictionary | 1272×1696 | 21 | 5 |
| disabled | 1272×1696 | 3 | 0 |
| extension | 1272×1696 | 13 | 1 |
| files | 1272×1696 | 33 | 10 |
| find | 1272×1696 | 17 | 3 |
| finish | 1272×1696 | 10 | 2 |
| formats | 1272×1696 | 22 | 5 |
| fresh | 1272×1696 | 4 | 2 |
| gestures | 1272×1696 | 14 | 5 |
| guide | 1272×1696 | 7 | 3 |
| indicators | 1272×1696 | 15 | 4 |
| ink | 1272×1696 | 27 | 5 |
| installed | 1272×1696 | 9 | 0 |
| inventory | 1272×1696 | 40 | 8 |
| library | 1272×1696 | 32 | 26 |
| light | 1272×1696 | 4 | 2 |
| links | 1272×1696 | 8 | 3 |
| lookups | 1272×1696 | 22 | 8 |
| medium | 768×1024 | 7 | 14 |
| menus | 1272×1696 | 33 | 30 |
| metadata | 1272×1696 | 15 | 5 |
| navigation | 1272×1696 | 37 | 16 |
| notebook | 1272×1696 | 22 | 5 |
| organize | 1272×1696 | 10 | 4 |
| pdf | 1272×1696 | 51 | 12 |
| pdftext | 1272×1696 | 29 | 2 |
| prompt | 1272×1696 | 25 | 1 |
| providers | 1272×1696 | 27 | 7 |
| qr | 1272×1696 | 5 | 2 |
| rapid | 1272×1696 | 18 | 5 |
| raster | 1272×1696 | 18 | 0 |
| reader | 1272×1696 | 26 | 10 |
| readertools | 1272×1696 | 46 | 3 |
| redirects | 1272×1696 | 51 | 0 |
| restore | 1272×1696 | 19 | 4 |
| selection | 1272×1696 | 28 | 10 |
| services | 1272×1696 | 39 | 15 |
| shelf | 1272×1696 | 13 | 2 |
| sleep | 1272×1696 | 11 | 5 |
| sleepalbum | 1272×1696 | 34 | 5 |
| sleepcover | 1272×1696 | 35 | 5 |
| sleepfiles | 1272×1696 | 25 | 4 |
| small | 600×800 | 7 | 14 |
| stats | 1272×1696 | 38 | 12 |
| sync | 1272×1696 | 23 | 6 |
| themes | 1272×1696 | 29 | 17 |
| timer | 1272×1696 | 10 | 2 |
| touch | 1272×1696 | 52 | 5 |
| touchpdf | 1272×1696 | 51 | 5 |
| transfer | 1272×1696 | 17 | 5 |
| update | 1272×1696 | 6 | 0 |
| welcome | 1272×1696 | 11 | 5 |
| wifi | 1272×1696 | 10 | 4 |
| wifireader | 1272×1696 | 22 | 3 |
| wifistatus | 1272×1696 | 14 | 5 |
| words | 1272×1696 | 13 | 2 |
