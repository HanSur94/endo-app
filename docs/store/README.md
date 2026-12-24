# App Store assets

**Screenshots** — in English (`app-store/en/`) and German (`app-store/de/`), the same six
screens in three sizes each:

- `iphone-6.3/` — 1206 × 2622, what App Store Connect asks for under "iPhone with Dynamic Island
  (medium display)" (accepted sizes there: 2556 × 1179, 1179 × 2556, 2622 × 1206, 1206 × 2622).
- `iphone-6.9/` — 1320 × 2868, the larger class, also accepted.
- `ipad-13/` — 2064 × 2752, required because the app ships `TARGETED_DEVICE_FAMILY = 1,2`.

The six screens: home, check-in, body map, insights, explore (scatter), companions.

The iPhone sets show version 1.1.0. The iPad set was retaken on 2026-12-24 with the sidebar layout
(issue #49); the check-in in the iPhone sets still has the older "Cancel" button and title.

They are the full-resolution attachments from `StoreScreenshotTour`, not the 900 px web copies in
`docs/screenshots/`. To take them again:

```bash
scripts/store-screenshots.sh
```

That runs the tour on the three simulators in both languages, with the light appearance and a 9:41
status bar, and leaves every screen the tour photographs in `build/store-shots/<lang>/<class>/`. The
six above are copied from there by hand.

The report preview is photographed by the tour (`07-report`) but is not in the set.

The date in the iPad status bar follows the language of the simulator, not of the app: set the
simulator to English before taking an English set if that matters.

Copy for the listing (name, subtitle, description, keywords, promotional text, what's new) is in
`app-store-copy.md`. Privacy policy URL: https://hansur94.github.io/endo-app/privacy
