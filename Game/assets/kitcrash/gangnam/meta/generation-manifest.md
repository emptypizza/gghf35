# Gangnam Crash generated art manifest

Generated on 2026-07-20 with the built-in image generation tool. The concept
established the clear-midday palette, fictional Gangnam-style architecture, and
modern pixel-inspired arcade rendering. Runtime assets intentionally contain no
people, injuries, real brands, recognizable real buildings, or baked text.

## Runtime files

- `concept.png`: composition and palette reference only; not drawn at runtime.
- `backgrounds/background-{a,b,c}.png`: opaque repeating parallax plates.
- `vehicles/taxi-orange.png`: thrown taxi, bottom aligned.
- `launcher/crane-body.png`, `launcher/crane-boom.png`: separate body and rotating boom.
- `vehicles/bus-blue.png`: internal `kit` collision target.
- `vehicles/delivery-van-red.png`: internal `rainbow` collision target.
- `vehicles/traffic-gray.png`: internal `wet` collision target.
- `fx/explosion-sheet.png`: 512x768 RGBA, 2 columns by 3 rows, six frames.
- `fx/smoke-sheet.png`: 512x512 RGBA, 2 columns by 2 rows, four frames.

## Source and processing metadata

The exact per-asset prompts are stored as `*-prompt.txt`. Vehicle, launcher, and
FX processor settings are stored as `*-pipeline.json`. Sprite sources were
generated on solid `#FF00FF`, then processed with the repository
`generate2dsprite.py` chroma-key pipeline. Vehicle and launcher sprites use
bottom alignment; FX use centered frames.

QC covered transparent corners, residual magenta, visible-frame bounds, frame
edge contact, and animation-size stability. The first explosion generation was
rejected because frame 3 touched its cell edge; `explosion-sheet.png` is the
regenerated wider-margin version. `explosion-preview.gif` and
`smoke-preview.gif` are retained as animation review evidence.

Generated output IDs retained for provenance:

- Concept: `call_0HCrBqwRc41FwIm0C4RQNBWc`
- Taxi: `call_wsfLiElK2681aHZ4RTqy1KzT`
- Crane body: `call_vQvJiiJLI8ego41eu7qC2BWC`
- Crane boom: `call_Pe9VVq22dqkCouSSL2NcQWFU`
- Bus: `call_Efnaq0Bqu5snoJPxuHJlYe2B`
- Delivery van: `call_4mwICNfMDX7OsjSlc5RjrFbx`
- Gray traffic: `call_3UvYSVGCLUnfbgWNKJYd2ND2`
- Explosion (accepted): `call_aItD77Z6Zzh6UZaizYmCGZJF`
- Smoke: `call_nf2eWtQrIkzTO7ymfZJe3c7Y`
- Background A/B/C: `call_MiQHBoqklYFAcLDzApdz5BYb`,
  `call_0EoLesdZyixsUH7tvkngbyT5`, `call_oIcU8zv9Mo7W1xMaQHEf86do`
