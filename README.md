# Csend

Rétegelt, élő hangkép-generátor alváshoz és fókuszhoz.

- Specifikáció: https://claude.ai/artifact/Sd7kg1dpwpcMggVBkrN7j4
- Design: https://claude.ai/artifact/GcDfTfoXJTiGboPZEdQTox

## prototypes/noise

A kódból generált zajok (fehér, rózsaszín, barna, szél, ventilátor, távoli eső) referencia-implementációja, függőség nélkül, hogy 1:1 átírható legyen az appba.

```
node prototypes/noise/render.mjs 60
```

Kimenet: `prototypes/noise/out/*.wav` (1 mp S-görbés felúsztatás, limiter, a végén 5 mp leúsztatás).
