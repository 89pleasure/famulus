# Update screen on a shared splash frame (2026-12-02)

## Intent

After an update, the live feed's news card ("3 new things", button "View") opens the About page,
where the news is a card at the top. The owner wants a proper update screen instead, in the style
of the welcome page, and wants both pages to share layout and structure.

## Goals

- An update screen that lies over the window like the welcome page: the release, a heading, a
  lead, one row per piece of news; pointing at a row shows its picture on the stage at the right.
- One shared frame both pages are built on, so the look stays the same and neither copies code.
- The welcome page behaves exactly as before.

## Non-goals / anti-goals

- **Never opens by itself** (the owner, 2026-12-02: too many addons update at once, players click
  everything away). Only the news card's "View" button opens it. The decision "no window after an
  update" of 2026-11-28 stands.
- No change to when the news card comes: already 8 s after login, also after `/reload`
  (`PLAYER_LOGIN`), once per release per account.
- No new settings.

## Approaches

- **A, shared frame (chosen by the owner):** move what has nothing to do with features out of
  `UI/Window/Welcome.lua` into `UI/Window/Splash.lua`; welcome and update page both build on it.
- B, update screen as another view inside `Welcome.lua`: smallest diff, but the file grows past
  900 lines and mixes two jobs; no real abstraction.
- C, update screen without a stage, a centred list like the welcome page's end: simplest, but
  shares only ground and overlay and reads like today's card, only larger.

## Design

- **`UI/Window/Splash.lua` (`UI.Splash`)** holds what both pages share, taken from `Welcome.lua`
  unchanged in look:
  - the overlay below the window's head (frame level, mouse, drag moves the window, hidden at
    start, `OnHide` reset hook),
  - the ground (`window` rect, dusk shade, embers as `page.embers`),
  - the stage at the right (`UI.Previews.Stage`, placed at a given top),
  - the column head: logo with halo, eyebrow, title, lede,
  - the row list: a row with badge/icon, name, line, the chosen one on a card with the accent mark;
    pointing at a row chooses it and shows its picture,
  - the foot: divider line and foot buttons.
- **`UI/Window/Welcome.lua`** keeps its logic (features, steps, switching on, the end, the look
  chooser) and builds start and step views from `UI.Splash`.
- **`UI/Window/NewsPage.lua` (`UI.NewsPage`)**: one view. Eyebrow "NEW IN 0.6.0"
  (`ui_news_title`), heading "What changed" (`ui_news_heading`), a short lead, a row per piece
  of news, the stage with the chosen row's picture. After the first look in game (2026-12-02) every row shows its kind as a pill, its title and
  a short line; the whole text stands at the right below the picture, or in its place when
  there is none. A click chooses the row, pointing does not. Foot: one primary button that closes the screen
  and leaves the window on the page it shows.
- **`Core/NewsService.lua`**: `News.ICONS` becomes `News.ITEMS = { { icon = "help", preview =
  "feed", focus = "death" }, { icon = "sparkle", preview = "skin" }, { icon = "people", preview = "famulus" } }`
  (`preview` and `focus` optional; a row without a picture hides the stage). Corrected in review:
  `feed` alone shows a level and a boss card, not the help offer (pointed at `death` it does);
  `nearby` shows the cards of "Nearby", not the logo in "Readiness"; after the first look in
  game (2026-12-02: a row without a picture leaves the right half empty) the scene `famulus`
  shows it, so all three have one.
  The pictures are chosen anew with each release's texts. `Model()`
  passes `preview` on. The news card's button keeps calling `ns:ShowNews()`, which now opens
  the news page instead of About; the card of a
  **newer release** (`UpdateStory`) keeps opening About, where the row "Updates" names CurseForge
  and Wago.
- **`UI/Window/Options.lua`**: `ns:ShowNews()` opens the window with the update page over it
  (wins over the welcome page, as `ns:ShowNews` does today) and marks the news read
  (`NewsService.MarkRead`). The About page keeps its news card, to look things up later.
- **Texts**: new keys `ui_news_lede` and `ui_news_done` in all locale files; the card's
  `ui_news_card_detail` ("Under “About” in the window") becomes "One click shows what's new"
  (no placeholder). The news texts `ui_news_<n>_t`, `ui_news_<n>` and the minimap's line (About
  keeps its card, so it stays true) stay as they are.
- **Names**: everything about this page is "news" (`NewsPage`, `ShowNews`); "update" stays
  reserved for a newer release (`ui_update_card`, `UpdateStory`).
- **Docs**: `docs/window.md` (welcome page, what is new), `docs/release.md` ("Course of a
  release" names `ICONS`; it becomes `ITEMS` with icon and picture).
- Built on `main` after #190–#192 (campfire, `friends`).

## The assistant's calls

- One button in the update screen's foot, no "Later" (it opens only on request).
- The newer-release card stays on About.
- `ITEMS` instead of a second list parallel to `ICONS`.
- File names `Splash.lua` and `NewsPage.lua`; "news", not "update", in names.
- The accordion rows and choosing by click on the news page.

## Left to the builder

- The exact API of `UI.Splash` (what is a parameter, what the page fills itself).
- The update screen's text wording in the seven languages.
- The tests in `tests/run.lua` for the new page and the moved code; the feature count stays 13.
