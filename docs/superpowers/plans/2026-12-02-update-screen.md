# News Page on a Shared Splash Frame Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The live feed's news card opens a news page over the window, built like the welcome page, on a frame both pages share.

**Architecture:** Move the feature-free parts of `UI/Window/Welcome.lua` (overlay, ground, stage, column head, rows, foot) into `UI/Window/Splash.lua` (`UI.Splash`). `Welcome.lua` keeps its logic on top of it; the new `UI/Window/NewsPage.lua` (`UI.NewsPage`) is one view on top of it. `ns:ShowNews()` in `UI/Window/Options.lua` opens the news page instead of About.

**Tech Stack:** Lua 5.1 (WoW Forever client), tests in LuaJIT against `tests/wowmock.lua`.

**Spec:** `docs/superpowers/specs/2026-12-02-update-screen-design.md`

## Global Constraints

- Code, comments, commit messages in English; texts only via `ns.L`, read at run time, every new key in all seven files under `Famulus/Locales/` with the same placeholders.
- Colours only via `UI.Paint`/`UI.Tint`/`UI.Ink`/`UI.Surface`; a card in `UI/Window/` that keeps its colours says `-- colours only: <why>`; no skin named outside `UI/Skins/` but `modern`.
- New Lua files go in `Famulus/Famulus.toc`: `UI\Window\Splash.lua` right before `UI\Window\Welcome.lua`, `UI\Window\NewsPage.lua` right after `UI\Window\News.lua`.
- Pages are built on first show; loading still creates two frames; nothing runs per frame while idle.
- The news page never opens by itself; only `ns:ShowNews()` (the news card's button) opens it. The card of a newer release (`UpdateStory`) keeps opening About.
- "news" in all names of this page; "update" stays for a newer release.
- `luajit tests/run.lua` green before every commit. Commits as `89pleasure`, no attribution lines, only when the owner asks.

## Review Focus

- French and the other long languages: the news page's column (head + three rows, one open) must end above the foot (`PAGE_H - 76 - 8`), as the welcome start is checked today. Test in Task 2.
- A row without `preview` (a later release may have one): the stage hides, the row still opens. Test in Task 2.
- `ns:ShowNews()` while the welcome page is wanted (a player who updated but never chose on the welcome page): the news page wins, the welcome page comes again at the next opening. Test in Task 3.
- The card of a newer release shares the card builder with the news card: it must keep opening About. Test in Task 3.
- Closing the window while the news page shows: the next opening shows the window normally, not the news page. Test in Task 3.
- Switching the language or the look while the page shows: texts and layout follow (`LOCALE_CHANGED` → `Render`). Test in Task 3.

---

### Task 1: Extract `UI.Splash` from the welcome page

Pure refactor: the welcome page looks and behaves exactly as before. The existing welcome checks in `tests/run.lua` (lines ~836–930, ~1691–1930) are the safety net and must pass unchanged.

**Files:**
- Create: `Famulus/UI/Window/Splash.lua`
- Modify: `Famulus/UI/Window/Welcome.lua` (lines 115–126 constants, 146–191 rows, 234–318 page/ground/stage/foot, 330–346 head)
- Modify: `Famulus/Famulus.toc`
- Test: `tests/run.lua`

**Interfaces:**
- Produces (all on `UI.Splash`):
  - constants `SIDE = 48`, `TEXT_W = 440`, `STAGE_GAP = 40`, `STAGE_H = 340`, `START_TOP = 40`, `STEP_TOP = 64`, `FOOT_H = 76`, `FOOT_BUTTON = 40`, `LOGO = 36`
  - `Splash.Build(window, size) -> page` — size `{ width, height, head }`; the overlay frame (hidden), with `page.width`, `page.height`, `page.embers`, `page.stage` (lit `UI.Previews.Stage`, `width - SIDE*2 - TEXT_W - STAGE_GAP` × `STAGE_H`), `page:PlaceStage(top)`, `page.foot` (divider line `FOOT_H` above the bottom). Drag moves the window.
  - `Splash.Head(parent) -> head` — `head.logo` (with halo at `SIDE, -START_TOP`), `head.eyebrow`, `head.title` (30, `TEXT_W`), `head.lede` (14, `TEXT_W`, spacing 4), placed as the welcome start places them today.
  - `Splash.Row(parent, choose, hover) -> row` — today's `CreateRow`; `hover` false means only `OnClick` chooses.
  - `Splash.FillRow(row, { icon, name, line, lit, pill }) -> height` — sets badge/icon colours (`lit`: `accentSoft`/`accent`, else `control`/`textMuted`), the pill when `pill` is a text, name and line (`line = nil` hides it), sets and returns the height (today's `FillArea` arithmetic).
  - `Splash.Choose(rows, index)` — the chosen row on its card with the accent mark, the others plain.
  - `Splash.FootButton(parent, onClick, variant, padding) -> button`
- `Welcome.Build(window, size, actions)` keeps its signature and every field the tests read (`page.start`, `page.areas`, `page.stage`, `page.title`, `page.eyebrow`, `page.lede`, `page.setup`, …).

- [ ] **Step 1: Write the failing test** — after the first welcome block (`tests/run.lua` ~line 930):

```lua
check(ns.UI.Splash and ns.UI.Splash.Build and ns.UI.Splash.Row and ns.UI.Splash.FillRow
    and ns.UI.Splash.TEXT_W == 440 and ns.UI.Splash.FOOT_H == 76,
    "the welcome page stands on a shared splash frame")
```

- [ ] **Step 2: Run** `luajit tests/run.lua 2>&1 | tail -3` — expected: 1 failed (the new check), all else passes.
- [ ] **Step 3: Create `Splash.lua` and rebuild `Welcome.lua` on it.** Move code, do not rewrite it: the frame level `+100`, the dusk at `size.height * 0.45 - size.head`, the embers `UI.Embers(page, 16, 0, width, height, 37)`, and the drag handlers keep their values. `BigButton`, `Centered`, `Stack`, `SumHeight`, `AREAS`, steps and the end stay in `Welcome.lua`. Add `UI\Window\Splash.lua` to the `.toc` before `Welcome.lua`. Update the file comments of both (what each holds).
- [ ] **Step 4: Run** `luajit tests/run.lua 2>&1 | tail -1` — expected: `… checks passed, 0 failed`, the count one higher than before.
- [ ] **Step 5: Commit** `Move the welcome page's frame into a shared splash frame`.

### Task 2: The news page

**Files:**
- Create: `Famulus/UI/Window/NewsPage.lua`
- Modify: `Famulus/Core/NewsService.lua:13-15,38-45` (`ICONS` → `ITEMS`, `Model`)
- Modify: `Famulus/Famulus.toc`, all seven `Famulus/Locales/*.lua`
- Modify: `docs/release.md:30` ("Course of a release": `ITEMS` with icon and picture)
- Test: `tests/run.lua` (section "What is new", ~line 7395)

**Interfaces:**
- Consumes: everything `UI.Splash` produces (Task 1).
- Produces:
  - `NewsService.ITEMS = { { icon = "help", preview = "feed", focus = "death" }, { icon = "sparkle", preview = "skin" }, { icon = "people" } }` (see the spec: the pictures must show what the news says); `NewsService.COUNT = #NewsService.ITEMS`; `Model().items[i] = { icon, title, text, preview, focus }`.
  - `UI.NewsPage.Build(window, size, actions) -> page` — `actions.done()`; `page:Refresh()` lays it out anew from `NewsService.Model()`; fields `page.eyebrow`, `page.title`, `page.lede`, `page.rows` (one `Splash.Row` per item, `hover = false`), `page.chosen` (index, starts at 1, back to 1 on hide), `page.stage`, `page.embers`, `page.done` (primary foot button at the right, `ui_news_done`), `page.newsRows = true` (marker for the test).
  - Locale keys: `ui_news_lede`, `ui_news_done`. English: `"A short look at what this version brings. Click a row to see it."`, `"Got it"`; German: `"Ein kurzer Blick auf das, was diese Version bringt. Klick auf eine Zeile, um sie zu sehen."`, `"Alles klar"`. The other five languages per `docs/languages.md`.

Layout: head from `Splash.Head` (eyebrow `ns.Upper(L.ui_news_title:format(model.release))`, title `L.ui_news_heading`, lede `L.ui_news_lede`), rows below the lede (gap 22, then 4), each `FillRow(row, { icon = item.icon, name = item.title, line = index == page.chosen and item.text or nil, lit = true })`. Stage at `START_TOP`, `UI.Previews.Show(stage, item.preview)` for the chosen row, then `UI.Previews.Focus(stage, item.focus)`. A click on a row sets `page.chosen` and refreshes.

- [ ] **Step 1: Write the failing tests** (in "What is new", before the newer-release part; build the page directly, wiring comes in Task 3):

```lua
check(News.ITEMS[1].preview == "feed" and News.ITEMS[2].preview == "skin" and News.ITEMS[3].preview == "nearby"
    and News.Model().items[2].preview == "skin", "each piece of news names its picture")
local window = FamulusOptionsFrame
local O = ns.UI.Options
local page = ns.UI.NewsPage.Build(window, { width = O.WIDTH, height = O.HEIGHT, head = O.HEAD }, { done = function() end })
page:Refresh()
page:Show()
check(page.eyebrow:GetText() == ns.Upper(ns.L.ui_news_title:format(News.RELEASE)) and page.title:GetText() == ns.L.ui_news_heading
    and #page.rows == News.COUNT and page.rows[1].line:IsShown() and not page.rows[2].line:IsShown()
    and page.stage:IsShown() and page.stage.current == "feed" and page.done.label:GetText() == ns.L.ui_news_done,
    "the news page: release and heading, a row each, the first open with its picture")
mock.Click(page.rows[2])
check(page.chosen == 2 and page.rows[2].line:IsShown() and not page.rows[1].line:IsShown() and page.stage.current == "skin",
    "a click opens another row and shows its picture")
local saved = News.ITEMS[3].preview
News.ITEMS[3].preview = nil
mock.Click(page.rows[3])
check(page.rows[3].line:IsShown() and not page.stage:IsShown(), "a row without a picture opens all the same, the stage goes")
News.ITEMS[3].preview = saved
for _, language in ipairs(ns:GetLocaleCodes()) do
    ns:SetOption("general", "language", language)
    for index = 1, News.COUNT do
        page.chosen = index
        page:Refresh()
        local column = 40 + 36 + 16 + page.title:GetStringHeight() + 10 + page.lede:GetStringHeight() + 22 + (News.COUNT - 1) * 4
        for _, row in ipairs(page.rows) do
            column = column + row:GetHeight()
        end
        check(column <= page:GetHeight() - 76 - 8, "the news page fits above its foot in " .. language .. " with row " .. index .. " open")
    end
end
ns:SetOption("general", "language", "enUS")
page:Hide()
```

- [ ] **Step 2: Run** `luajit tests/run.lua 2>&1 | tail -3` — expected: fails at `News.ITEMS` / `UI.NewsPage` (nil).
- [ ] **Step 3: Implement** `ITEMS`/`Model` in `NewsService.lua`, `UI.NewsPage.Build` in `NewsPage.lua` (with its `OnHide` resetting `page.chosen = 1`), the two keys in all seven locale files, the `.toc` line, and `docs/release.md`.
- [ ] **Step 4: Run** `luajit tests/run.lua 2>&1 | tail -1` — expected: `0 failed`. If a language does not fit, shorten its lede, not the layout.
- [ ] **Step 5: Commit** `Add a news page on the splash frame`.

### Task 3: The news card opens the news page

**Files:**
- Modify: `Famulus/UI/Window/Options.lua` (state ~line 46, `PlayEmbers` ~720, `Render` ~376, `OnShow`/`OnHide` ~849–870, `ns:ShowNews` ~888)
- Modify: `Famulus/Core/NewsService.lua:56-76` (`Card` takes the button's action; `Story`: detail without placeholder; `UpdateStory` opens About)
- Modify: all seven `Famulus/Locales/*.lua` (`ui_news_card_detail`)
- Modify: `docs/window.md` ("What is new", "Welcome page" mention of the shared frame), `docs/testing.md` (a line under "State of checks in game": news page, checked against the mock only)
- Test: `tests/run.lua` (~lines 7435–7450)

**Interfaces:**
- Consumes: `UI.NewsPage.Build(window, size, actions)`, `page:Refresh()`, `page.embers` (Task 2).
- Produces: `ns:ShowAbout()` — today's body of `ns:ShowNews` (window on About, wins over the welcome page), used by the newer-release card. `ns:ShowNews()` — opens the window with the news page over it, marks the news read (`NewsService.MarkRead()`), wins over the welcome page (`holdWelcome` as today). Local state in `Options.lua`: `newsShown`, `newsPage`, mirroring `welcoming`/`welcomePage`.
- `Card(release, title, detail, open)` in `NewsService.lua`: `open` is the button's action; `Story` passes `ns:ShowNews`, `UpdateStory` passes `ns:ShowAbout`.
- `ui_news_card_detail`: English `"One click shows what's new"`, German `"Ein Klick zeigt, was neu ist"`, no `%s`; `News.Story` passes it without `format`.

Behaviour: `Render` shows the news page (and hides `window.area`) while `newsShown`, before the welcome check; `PlayEmbers` plays `newsPage.embers` while it shows and the window's own embers not; the page's button (`actions.done`) sets `newsShown = false`, plays the embers and renders the window on the page it had; `OnHide` of the window sets `newsShown = false`.

- [ ] **Step 1: Rewrite the tests** at `tests/run.lua` ~7438–7450 (the block after `FamulusDB.news.read = nil` / `ns:ShowNews()`):

```lua
ns:ShowNews()
local page = welcomePage(true) -- welcomePage(news): the frame with .newsRows (no new local: the main chunk is near 200)
check(window:IsShown() and page and page:IsShown() and not window.area:IsShown() and not News.Unread()
    and not FamulusMinimapButton.dot:IsShown() and not about.dot:IsShown() and page.embers.playing,
    "the card's button opens the news page over the window, and the dots go")
check(News.Story().detail == ns.L.ui_news_card_detail, "the card says a click shows what is new")
window:Hide()
News.UpdateStory("9.9.9").reaction.give()
check(window:IsShown() and not welcomePage(true):IsShown() and window.area.name:GetText() == ns.L.cat_about,
    "the card of a newer release still opens About, where CurseForge and Wago stand")
window:Hide()
chronicle:GetScript("OnClick")() -- (the newer release's card left the window on About)
ns:ShowNews()
mock.Click(page.done)
check(not page:IsShown() and window.area:IsShown() and window.area.name:GetText() == ns.L.area_chronicle,
    "its button leaves the window on the page it showed")
ns:ShowNews()
window:Hide()
window:Show()
check(not welcomePage(true):IsShown() and window.area:IsShown(), "closed with the window, it does not come back by itself")
navButton(ns.L.cat_about):GetScript("OnClick")()
check(window.news and window.news:IsShown(), "About keeps the news as a card, to look up later")
```

Keep the existing About-card checks (rows, eyebrow, width ≤ 600) after the last line. In the welcome section (~line 1691 onwards, where the welcome page is wanted again), add:

```lua
ns:ShowNews()
check(welcomePage(true):IsShown() and not welcomePage():IsShown(), "asked for, the news page wins over the welcome page")
window:Hide()
window:Show()
check(welcomePage():IsShown(), "and the welcome page comes again at the next opening")
```

and in the news block, while the page shows: `ns:SetOption("general", "language", "deDE")`, `mock.Advance(0.1)`, check `page.title:GetText() == "Was sich geändert hat"`, back to `"enUS"`.

- [ ] **Step 2: Run** `luajit tests/run.lua 2>&1 | tail -3` — expected: the new checks fail (About opens, no news page).
- [ ] **Step 3: Implement** the state, `Render`, `PlayEmbers`, `OnShow`/`OnHide` and `ns:ShowNews` in `Options.lua`; `News.Story` and `ui_news_card_detail` in all seven locale files; the docs.
- [ ] **Step 4: Run** `luajit tests/run.lua 2>&1 | tail -1` — expected: `0 failed`.
- [ ] **Step 5: Commit** `Open the news page from the news card`.
