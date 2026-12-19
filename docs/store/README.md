# App Store assets

**Screenshots** — version 1.1.0, in English (`app-store/en/`) and German (`app-store/de/`), the same six
screens in three sizes each:

- `iphone-6.3/` — 1206 × 2622, what App Store Connect asks for under "iPhone with Dynamic Island
  (medium display)" (accepted sizes there: 2556 × 1179, 1179 × 2556, 2622 × 1206, 1206 × 2622).
- `iphone-6.9/` — 1320 × 2868, the larger class, also accepted.
- `ipad-13/` — 2064 × 2752, required because the app ships `TARGETED_DEVICE_FAMILY = 1,2`.

The six screens: home, check-in, body map, insights, explore (scatter), companions.

They are the full-resolution attachments from `StoreScreenshotTour`, not the 900 px web copies in
`docs/screenshots/`. To take them again:

```bash
scripts/store-screenshots.sh
```

That runs the tour on the three simulators in both languages, with the light appearance and a 9:41
status bar, and leaves every screen the tour photographs in `build/store-shots/<lang>/<class>/`. The
six above are copied from there by hand.

The report preview is photographed by the tour but not in the set: on the iOS 26.5 simulator the trend
chart in the PDF is drawn upside down over the symptom table.

Copy for the listing (name, subtitle, description, keywords, promotional text, what's new) is in
`app-store-copy.md`. Privacy policy URL: https://hansur94.github.io/endo-app/privacy
