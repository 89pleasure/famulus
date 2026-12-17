# Website and CurseForge gallery

Run the following from the repository root with Node 22.12+ and npm. Install
the pinned image processor once per checkout. It runs locally and adds no
dependencies to the website or addon.

```sh
npm ci --prefix tools/gallery
npm test --prefix tools/gallery
```

## Capture order

Run `/fam demo` and then `/reload` on the same character. Open Famulus with
`/fam`. The isolated session fills all five views, including aliases and
sample inventory. Set the desired language, font and accent inside the demo.
After the last capture, `/reload` returns to the original data. See
[the demo checklist](../testing.md#isolated-demo-mode).

Use the modern window, preferably at 3840 × 2160 with a 1770 × 1200 window.
Keep the entire outer border visible. Use an English game client and addon
for the international listing. Check for private names, chat and tooltips.

| Order | Feature | Suggested view |
|---|---|---|
| 01 | chronicle | Populated timeline, weekly statistics and friends |
| 02 | exchange | Requests, offers, matches and backpack counts |
| 03 | readiness | Dungeon plans, roles and shared quests |
| 04 | campfire | Nearby friends, plans and zones |
| 05 | aliases | Character names and their private nicknames |

Take these five in sequence, with no unrelated captures in between. The tool
maps them by capture time in the WoW filename, oldest first. It detects the
frame, not the feature or language. Preview the result before using it.

```sh
node tools/gallery --latest "D:/Games/World of Warcraft/_forever_/Screenshots"
```

Alternatively, pass five explicit paths in the same order, or update individual
features by name. Any paths containing spaces need quotes.

```sh
node tools/gallery chronicle.jpg exchange.jpg readiness.jpg campfire.jpg aliases.jpg
node tools/gallery readiness=plan.jpg
node tools/gallery aliases=names.jpg --crop aliases=944,206,1770,1200
```

Automatic detection looks for four continuous two-pixel edges in the modern
1180:800 proportions. If the scale, frame or aspect differs, supply a measured
`--crop feature=left,top,width,height` in original pixels. A crop must fit the
source, resemble a Famulus window and be at least 1593 pixels wide. No upscaling.
An unreadable image or an uncertain frame stops the batch before output.

## Review and apply

Every run writes a fresh `dist/gallery/batch-*/` directory. The originals stay intact.

- `preview.jpg` shows the crops in gallery order, left to right and top to bottom.
- `captures.json` records source filenames and rectangles for reproducibility.
- `website/` contains three lossless WebPs per feature. The 560 and 1118 pixel
  previews use Lanczos3 and gentle sharpening. The full image preserves the
  decoded source crop pixel for pixel. Use a 1770 pixel wide window for the
  current responsive image descriptors. If you change that capture width,
  update the full-size width descriptors in website/index.html and website/main.js.
- `curseforge/images/` contains the numbered full-crop JPEGs.
- `curseforge/{en,de,fr,es,it}/gallery.txt` contains the matching titles and
  captions from the website translations. A partial batch includes only its entries.

Repeat the command with `--apply` to replace the selected files in
`website/assets/shots/`. Use explicit filenames if new screenshots have been
taken since review. Check the five tabs and full-window view at `#shots`.
Update the temporary language note and any changed captions or alt text in
`website/index.html` and `website/i18n/` when the final captures arrive.
Upload the reviewed JPEGs and captions separately in the CurseForge dashboard.
The gallery command never uploads, publishes or changes an existing release archive.

## Release 1.0.0 captures

Prefer Windows PNGs for fine text and coloured edges. Pass explicit paths
because `--latest` only recognises WoW filenames. The English demo captures
in gallery order are `Screenshot 2026-12-17 155009.png`, `154710`, `154707`,
`154704` and `154714`. All five 3840 × 2160 images have a 1770 × 1200
window at (1035, 450). Only the window crop belongs in public assets.
