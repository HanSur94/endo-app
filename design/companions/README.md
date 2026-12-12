# Companion artwork

The companions shown in the app (`Avatar`, `Assets.xcassets/Companions`).

- `svg/` holds the vector masters, one per companion, 176 × 176, transparent background.
- The app bundles PNG renders of the same artwork at 528 × 528 (`companion-<raw>.imageset`).
- The artwork was generated on a pen.dev board ("Open Endo · Companions"), one SVG generation per
  animal, then the white background path of each drawing was removed.

## Style prompt

Every animal uses the same prompt with three slots, so the set stays one family:

> A cute kawaii {animal} mascot character sticker. {features}. Sitting upright and facing the viewer,
> chibi proportions: an oversized round head, a small rounded body, short stubby legs. Face: two small
> solid oval eyes in dark plum #3A1830 set wide apart, each with one tiny white highlight, round rosy
> cheek blush #F4A6B8, a tiny gentle smile. Style: flat vector illustration, soft rounded simple
> shapes, a thin even dark plum outline #4A1338 around the whole character and its main parts, no
> gradients, no shadow, no ground, no background, no text, no frame. Colors: {colors}. The whole
> character is centered and fills about 90 percent of the square canvas.

## Waiting for artwork

Seven tiles on the board have a queued generation and no drawing yet. Their rungs on the unlock
ladder are kept free in `Avatar.requirement`.

| Companion | Unlock | Features | Colors |
|-----------|--------|----------|--------|
| Squirrel | 5 days in a row | a huge curled fluffy tail rising behind the body, small pointed ears, holding an acorn | warm rust fur #D9824F, cream belly and tail tip #FFF1DC, brown acorn #8A5A3C |
| Pig | 21 logged days | a round snout with two nostrils, small triangular folded ears, a curly tail | soft pink #F9C3CF, deeper pink snout and ear insides #EF93A8 |
| Donkey | 60 logged days | very long upright ears, a pale muzzle, a short tufted mane | soft grey coat #B9B3C2, cream muzzle and belly #FFF1DC, darker grey mane #7E768C |
| Otter | 75 logged days | lying upright with tiny paws held together on the belly, small round ears, a broad whiskered muzzle, a thick tail | warm brown fur #A9765A, cream muzzle and belly #FFF1DC |
| Alpaca | 30 days in a row | a long fluffy neck, a big fluffy puff of wool on top of the head, small upright ears | creamy fluffy wool #FFF1DC, soft beige face #EBCBB0, a small rose scarf #EF6E8E |
| Capybara | 105 logged days | a big blocky rounded head with a wide flat muzzle, tiny ears, sitting calmly with a small orange on top of its head | warm sandy brown fur #C9966B, darker muzzle #A9765A, orange fruit #F59A4A |
| Unicorn | 180 logged days | a small spiral horn, a wavy mane and tail, small upright ears | white coat #FFFFFF with a very light lilac shadow #EFE6F5, golden horn #F7B544, mane and tail in rose #EF6E8E and soft lilac #C9A7E0 |

To add one: generate it on the board, delete its full-size background path, export the art frame as
SVG and as PNG at 3×, add the image set, then add the case, name and requirement to `Avatar`.
