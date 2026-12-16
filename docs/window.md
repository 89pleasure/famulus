# The window

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

**Redesign 2026-11-18** at the owner's request: the aliases brought the first larger feature; the
window should stay clear as more main features are added. Requirements: main features
in the sidebar with a layout of their own per feature, modern and
plain like Polestar, light and dark design (the light one has been removed again since 2026-11-19,
see "Colours"), round corners (sharp since 2026-11-30, see "Shape"), a font of its own. The owner left a free hand;
layout, colours and font are the assistant's decisions and not yet confirmed.

- **Layout (since 2026-11-23, the owner's request following the example of OneForAll, confirmed
  on an HTML mockup):** The features are at the top, their sub-areas on the left.
  - **New layout (2026-11-24, the owner's request after the first look at the fellows
    without a sidebar):** Navigation is back in the sidebar, the same on all pages.
    In between, on the same day, there was briefly a header with tabs, search and icons and a page
    without a sidebar (`page.sidebar = false`); both are removed again.
  - **Page introduction (2026-12-15):** the 76-unit header repeats the sidebar icon
    in a 44-unit tile beside a 20-unit heading and a 12-unit introduction. Each
    feature keeps its heading across tabs, including its settings. Settings and
    About use the same symbols as their sidebar entries. Search replaces the
    introduction with a magnifying glass, the search title and the result count.
    The welcome and news screens cover the full window and keep their own titles.
    The close button stays in the upper right. Checked in the mock only.
  - **Sidebar:** below the 28-unit search field, five 48-high cards with 8-unit gaps
    open Chronicle, Campfire, Readiness, Exchange and Aliases.
    Each has a 26-unit game icon tile, grey until selected, and
    a title that can wrap. Navigation and tabs use Regular in both states. The modern skin gives the active feature a muted accent edge and
    a gradient from 14% to 4% opacity over a near-sidebar ground. The settings and welcome pages keep their line icons.
    Readiness and Exchange each open on Overview and have their own
    settings tab and master switch. The sidebar online list was removed
    on 2026-12-15. Campfire opens Nearby by default, with Fellows as its second tab.
    Chronicle's sparkle counts unread events and opens Friends filtered to new events.
    Readiness's flame counts other players with plans. Exchange's backpack counts
    guildmates the player can help and opens the “I can help” filter. The shortcuts
    hide at zero and explain the count on hover. Aliases shows its total in muted text.
    A disabled category shows an OFF pill on each of its cards. Settings and About
    remain at the bottom. The five-card layout has been checked against the mock only.
  - **Content:** below the page introduction, the content tabs (`window.tabs`, 48 high, stroke with
    gradient under the selected one). A tab may carry a number beside
    its name (`tab.count`, in the accent, hidden at 0). Content tabs stay on the
    left. The gear and Settings label form a single tab anchored to the right.
    Reset appears to its left when the selected tab has settings.
    From 2026-11-29 the tabs stood for a few hours as rows in the sidebar, inside the chosen
    area's card (PR #135); back in the content at the owner's request, since the sidebar moved
    too much when cards opened and closed. A page with only one sub-area ("About")
    shows no tabs and, since 2026-12-02 (the owner's request: more room for the content), no line
    below them either; its content starts 12 units below the introduction. During a search there are no tabs. In a fellow's story the way back
    (`window.tabs.back`) stands in place of the tabs. Title and
    description of the sub-area are no longer shown above the content (their texts,
    `ui_tab_*_desc`, left the locale files on 2026-11-28; git has them). The sidebar's ground lies on the window itself
    (`Ground` in `UI/Window/Sidebar.lua`), so that the grain runs over it as over the content.
    The assistant's decisions in detail, not yet seen in game.
  - In the code the areas are still called "pages" (`pages`, buttons `navButtons`) and the
    sub-areas "tabs" (`page.tabs`, `window.tabs`, texts `ui_tab_<id>`); where the project notes
    say "tabs" of an area, they mean the entries of the sidebar. The tab row in the
    content (`UI.Tabs`) with a sliding marker and the heading "Features" are gone.
  - **Window size:** 1180 × 800 at a preferred 90% scale. The standard content
    starts at 132 (tabs start at 64, followed by 48 for tabs and 20 for spacing).
    The tab row sits 12 units higher while the introduction and sidebar stay in place.
    On opening, changing the setting or resizing the game UI, the window uses
    the smaller of the preferred scale and what fits inside UIParent with 24
    units of spare width and height. This limit never changes the saved preference.
    Mock tests cover short and narrow screens and restoring the preferred size.
- **Areas (`ns.areas`, `Core/Features.lua`):** Every category belongs to exactly one area (the
  test checks this). Order since 2026-12-15: Chronicle, Campfire, Readiness, Exchange, Aliases (see
  "Requirements"); `ns.categories` follows it, so that the master switches are in the same order.
  Each area has a layout of its own (`layouts.<area>` in
  `UI/Window/Areas/<Area>.lua`): it returns the page's views and its own Settings tab.
  The first page on opening is the first in the sidebar,
  so since 2026-11-24 the chronicle (before that the aliases).
- **Settings (2026-12-15):** the sidebar Settings page contains General, Appearance
  and Language & time. Each main area ends with its own Settings tab. Clicking
  the area in the sidebar returns to the last content tab. The settings list
  remembers its chosen entry separately for each area. The layout reserves
  room for the Reset button and measures labels in the current
  font. Campfire settings refresh the cleanup count on data changes.
- **Profile migration 7:** on account and character profiles where Campfire was
  off, both new switches start off too. The individual feature choices stay saved.
  Otherwise both category switches default to on. Sharing plans and exchanging
  requests remain opt-in.
- **Master switch** (since 2026-11-24, the owner's decision: "Only the master switches"):
  the first entry on the feature's Settings tab (`CategoryItem`, texts
  `area_<id>` and `area_<id>_desc`), above the switches of its features. That tab has no
  `category`, so it stays whole while the category is off. If a category is off, its entry in
  the sidebar is greyed out and carries "OFF", its tabs are greyed out, and instead of the
  content its page shows a notice with the button "Open settings" (`window.offNotice`),
  which opens the category's own Settings tab. Groups links to Campfire settings.
- **Welcome page (`UI/Window/Welcome.lua`, since 2026-11-26, issue #46; set up step by step since
  2026-11-27, the owner's request, chosen on the mockup "Famulus-Einrichtung in Schritten", claude.ai
  artifact `BhZh9kh6ZaBWSaaX84Rxxi`):** With the defaults a new player sees only the journey
  (`ownJourney`, on from the start since 2026-11-27, the owner's decision: it is the core), so the
  window opens on a page that says what Famulus does, in the website's words, and walks through
  the four main features that stay off by default. The rule for defaults stays as it is.
  - **When:** until the player chooses (`FamulusDB.welcome`, account-wide) and only while none of
    the four in `Welcome.FEATURES` (friends, sharing, rememberFellows, nearbyFriends) is on;
    whoever switched one on never gets it. Closing (X, Escape) is no choice and starts it again
    from the beginning. Opening the chronicle or finishing setup records the choice. An alias asked for from a
    player's menu (`ns:EditAlias`) opens the aliases page instead, without choosing. Again from
    "About" (row "Welcome", button "Show welcome page").
  - **Opens by itself (since 2026-12-01, the owner's request):** three seconds after the first
    login on an account (`ns:Fire("LOGIN", first)`, no `FamulusDB.seen` yet) the window opens on
    the welcome page, once. A new guild member had waited for something to happen after
    installing and never typed `/fam`, so sharing stayed off. Not in combat (then only the chat
    line names `/fam`); a later login never opens it. Checked against the mock only.
  - **Splash frame (`UI/Window/Splash.lua`, since 2026-12-02):** what has nothing to do with
    features (the page over the window, its ground and sparks, the stage at the right, the
    column's head, the rows, the foot) is `UI.Splash`, which the news page shares (see "What is
    new"); the welcome page keeps its logic.
  - **Look:** an opaque page of its own over the whole window (frame level +100, since 2026-12-07;
    until then below the head, which kept logo and close), only Close above it (+110); the search's title is hidden
    (`window.area`). It draws the window's ground itself (grain, dusk, sparks of its own; while it
    is shown only they move). Three views:
    - **Start (built like a step since 2026-12-01, the owner's choice "C" on the mockup
      "Famulus Willkommen Layout", claude.ai artifact `FHFQ4iiSzEtVxZwRaXYwCs`: with the row
      for the look the page, until then one centred stack, had grown too full):** at the left,
      as wide as a step's text, the logo with glow beside "Welcome to Famulus", the website's
      title ("For everyone you play with."), a lead of its own since 2026-12-01 (one sentence
      on why to use Famulus, the owner's choice; the website keeps its longer one) and the website's four parts as rows
      one below the other (chronicle, fellows, live feed, aliases; "Already on" on
      what runs). Pointing at a row (or clicking it) chooses it: it lies on a card with the
      accent mark, as an entry of a settings tab, and the stage at the right shows its picture
      (`book`, `campfire`, `feed`, `chat`; the chronicle at first). Start and step share the
      one stage (`page.stage`), placed by each. Below the picture one row to choose the look
      (a chip per skin the client can draw, the owner's choice "B" on the mockup
      "Famulus Willkommen Aussehen", claude.ai artifact `FDV1DewJ2VVGQHjEaBacKe`, 2026-12-01)
      and beside it the colour scheme as swatches (`UI.Swatches`, the owner's request,
      2026-11-27), the scheme only in a look without colours of its own, on a second line
      where both do not fit under the picture (French); the window follows at once. The footer
      offers "Open chronicle" and "Set up social features". Beside them are the effective states of
      sharing through Famulus and of party chat announcements. Opening the chronicle keeps all settings.
    - **A step** per feature in `Welcome.STEPS` the client can run, five: the four and, after
      sharing, the live feed with the reactions (the owner's request after the first look in game,
      2026-11-27). "Step 2 of 5" with a bar per step, the area, the
      feature's name (since 2026-11-27 in the owner's wording "Record my fellows", German
      "Gefährten aufzeichnen", and "Nearby", German "In der Nähe"), "Only for you" or, for
      sharing, "Goes to friends and guild members who use Famulus" (`shareInk`), a lead and two points (`ui_welcome_<id>_lede`, `_p1_t`, `_p1`,
      `_p2_t`, `_p2`), and the one option worth deciding at once (`option` in `Welcome.STEPS`,
      `owner` if it belongs to another feature: the reactions are sharing's, with a shorter text
      of their own here, `desc`; friends and guild
      only, include the guild) as a row with its switch, which works
      at once; pointing at it focuses the picture. On the right the feature's picture from the
      settings (`feature.preview`, `UI.Previews`) on a larger stage (340 high), lit
      (`stage.lit`): it shows the feature as if it were on. At the foot "Back", "Skip" and "Switch
      on and continue" (on the last "Switch on and finish"). A step that is on already says
      "Continue" and "Switch off and continue" instead (the owner found no way to skip sharing
      when it was on): skipping always leaves the feature off. "On" is whether it runs
      (`feature.enabled`), as the buttons act on: with its own switch on but its area's off it is
      offered to be switched on. Sharing comes first. Its buttons name the sharing decision,
      with the recipients, past milestones and character stats beside them. Declining a paused
      sharing preference also clears its saved switch so another step cannot resume it.
      A step that would resume saved party chat announcements mentions this before the click.
      The feed step identifies the recipient of reactions when sharing is active. With sharing
      off, it explains the dependency and disables the reaction control.
    - **End:** "All done.", what runs now in two columns (the journey "From the start", the steps,
      skipped ones marked, the aliases "Already running"), "Get started" (German "Jetzt loslegen", the owner's wording; it opens the chronicle), "Back".
  - **Switching:** a step switches its feature and the master switch of its area on at once
    (`Welcome.Enable`). One chat line (`msg_welcome_on`) says how many (what a step
    switched on and a later one off again is not counted, and closing the page starts the count
    anew), and the end opens Chronicle › Everyone. An empty book says "Your chronicle is running" (`c_empty_on`).
  - Rejected on the first mockup ("Famulus-Willkommensseite", claude.ai artifact
    `4QWBiRsCVYusMxfEbDAmn8`): the three areas as cards with every switch, and one question "with
    friends / only for me / decide myself". Replaced on 2026-11-27: the one big button with a list
    "What exactly?" and "Choose myself".
  - The start seen in game in English, Modern and Forever bronze (2026-12-01, the screenshot
    `welcome` on the website, CurseForge and Wago). Open in game: how the pictures look on the
    larger stage (the book and the tiles are made smaller to fit only when needed, the sharing
    scene centres itself in the height), whether the text column fits in French (the mock says the
    tallest step ended at 480 of 568 before the page grew by the head, 76, and its column moved down by 36), whether dragging the page moves the window.
- **What is new (`Core/NewsService.lua`, since 2026-11-28, the owner's request):** no window
  after an update (most addons open one at login, and several updated at once pile up). Instead:
  - **Once per account a card in the live feed**, eight seconds after login (not under the
    loading screen): the logo as its crest (`news` in `UI.BookPictures`), "Famulus 0.2.0",
    "3 new things", "One click shows what's new", and in the slot of a reaction a button (`info`
    and the text "View", `ui_news_view`, since 2026-11-29; a friend's reaction button stays an
    icon) that opens the news page (`ns:ShowNews`, wins over the welcome page; until 2026-12-02 it
    opened About). 12 seconds, the
    feed's sound. Also with the live feed off (the owner's request, 2026-11-29): the card is
    Famulus's own, no friend's event, so the feed's options do not apply then ("keep" is set only
    while it runs); only its sound switch is asked.
  - **A newer release (issue #151, since 2026-11-29; checked against the mock only):** the
    client cannot reach the internet, so friends and guild members with Famulus tell it: both
    greetings of sharing carry their release (see "Messages" in docs/sharing.md), so it needs
    `sharing` on both sides. `NewsService.Heard` announces a release once two different players
    tell the same one (the owner's decision: a single changed addon cannot claim one; no hash or
    signature, the code is public), once per release per account (`FamulusDB.news.update`), 8 s
    later and not in combat. Only plain releases (`%d+.%d+.%d+`) count, compared as numbers; a
    release is newer than its own alphas and betas (`NewsService.IsNewer`); a reported alpha,
    beta or `dev` is never announced, and a player on `dev` gets no card. The card: the logo,
    "Famulus 0.5.0", "A newer version is out", the installed version and where to get it
    ("You have 0.4.0. Get it from CurseForge or Wago"), without a button (since 2026-12-02,
    when the rows "Updates" and "Idea" left About at the owner's request; until then its button
    opened About, whose row "Updates" named CurseForge and Wago). The chat line at login still
    names the newer release (`msg_login_newer`). No restart notice: `/reload` is enough (docs/testing.md).
  - **Until the news is seen**, a glowing dot on the minimap button (with a line in its tooltip)
    and on "About" in the sidebar (`page.dot`). Seen means: the news page was in front of the
    player (`ns:ShowNews` calls `NewsService.MarkRead`, signal `NEWS_READ`); until 2026-12-02
    About itself, which showed the news.
  - **The news page (`UI/Window/NewsPage.lua`, since 2026-12-02, the owner's request: a proper
    update screen in the welcome page's style; approach A of the spec
    `docs/superpowers/specs/2026-12-02-update-screen-design.md`):** over the window on the splash
    frame, like the welcome page: "NEW IN v0.6.0" (the version as the website names it), "What changed", a lede, a row per piece of news
    with its icon lit, its kind as a pill ("New", "Improved", "Fixed": `kind` in
    `NewsService.ITEMS`, `ui_news_kind_<kind>`), its title and a short line (`ui_news_<n>_s`), to
    skim (the owner after the first look in game, 2026-12-02: the whole texts under the titles
    were too long). A click chooses one (pointing does not); at the right its picture
    (`preview`, `focus`) with the whole text (`ui_news_<n>`) below it, or without a picture its
    title and text in the picture's place. One button at the foot, "Got it", leaves the window on the page it
    showed. **Never opens by itself** (the owner: too many addons update at once, players click
    everything away); only the news card's button and the row under About open it, and it marks
    the news read. Closing
    the window ends it; the next opening shows the window (or the welcome page, if still wanted).
    Checked against the mock only, not yet seen in game.
  - **Again from About (since 2026-12-02, the owner's request):** a row "What's new" ("See
    what's new in Famulus v0.6.0.") with the button "Show what's new" (`about_news`), as the row
    "Welcome" opens the welcome page.
    From 2026-11-28 to 2026-12-02 About showed the news itself, as a card at its top
    (`UI.NewsCard` in `UI/Window/News.lua`, the owner's choice B on the mockup "Famulus:
    Neuigkeiten auf „Über“", claude.ai artifact `3nybWdTPGmUZpyvd9jANag`); git has it. The texts (`ui_news_<n>_t`,
    `ui_news_<n>`) and icons are written anew for a release that brings news (see "Course of a
    release" in docs/release.md); `RELEASE` names the version they belong to, so a release without
    news keeps the old ones and shows nothing new. The 0.8.0 highlights cover quests in
    common, new events from friends and a chapter for each group.
  - Saved in `FamulusDB.news = { card = release, read = release }`. A new install has seen it all
    (the welcome page tells it); a build by hand (`dev`) shows nothing by itself. `/fam news`
    shows the card anyway, to see it in game.
  - The assistant's decisions: the delay, the wording, the dot's place. Checked against the mock
    only, not yet seen in game.
- **Bug report (`UI/Window/Report.lua`, since 2026-11-26, issue #47):** a small window of its own above
  the main one (640 × 500, strata `DIALOG`, the window's card, shadow and scale), from
  `/fam report` or About › "Copy bug report". What it shows and why: see "Bug report" in
  docs/testing.md.
- **Reset** acts on the tab (features of the whole section, addon options only their
  key; on a main feature's tab also its master switch). A shared confirmation dialog
  identifies the affected tab. The button is greyed out on
  default values; not present without settings (list of aliases, "About") and on a
  switched-off page.
- **Search:** in the header, across all pages and tabs, hits grouped per tab in cards ("Aliases ·
  Settings"); no tabs in the results view. It leaves out an area's views while it is switched
  off; its settings, master switch included, are still found (greyed out). On a page without a sidebar the
  hits take the full width. A person (an alias, a fellow) is found by what their own
  row says, not by the name of the page or tab ("f" would find all 500 fellows
  through the tab "Fellows"), and a tab shows at most 60 of them (`FELLOW_ROWS`), the rest as "N more" at the
  card's right: rows are never freed. A tab whose content is a book has a `search` that returns
  nothing; without one the search asks for its cards and built the book with every key.
- **Drawing again (since 2026-11-28; checked against the mock only):** data signals
  (`CHRONICLE_CHANGED`, `ALIASES_CHANGED`, `FELLOWS_CHANGED`, `SOCIAL_CHANGED`) lay the window
  out anew only on an area's page, a settings tab marked `live` or during a search; elsewhere on "Settings" and on "About" they refresh
  numbers and switches (`RequestRefresh("state")`). `Render` closes an open dropdown unless the
  same settings tab is drawn again, so news that comes in does not take the menu away. What a
  tab's cards, book and rail all need is built once per drawing and kept in `window.drawn`
  (emptied when `Render` begins and on close): the chronicle's book, the groups' data and book.
- **Refresh cost (2026-12-16, mock)**. Changes in one frame share a queued
  refresh. Navigating before it runs consumes the pending work. A single
  badge update refreshes that sidebar entry only. Chronicle events leave
  Nearby, Readiness, Exchange and the alias list in place. Fellow changes
  still refresh bond progress on Nearby and Readiness. Search and live
  settings retain their full refresh. Hidden windows skip queued updates.
  Cancelling the final tween stops the driver immediately. A replacement
  reuses its slot. Hiding the UI pauses sparks, including on the welcome
  and news pages. Reopening restores the effects for the current page.
  Readiness and Exchange share `UI.StartBoard`, `UI.BoardSlot`, crest size
  and header measurements. Each keeps its own column offsets across draws.
- **Files (split on 2026-12-01, the owner's request: `Options.lua` had grown to 4456 lines,
  near Lua's limit of 200 locals in a file's top-level chunk):** `UI/Window/` holds the window
  in parts, loaded in this order: `Shared.lua` (measures, the shared tables `pages`, `rows`,
  `cards` ..., `CurrentTab`, `AreaOn`, `ResetViews`), `Items.lua` (items and the Settings page's
  tabs), `Rows.lua` (rows and cards), `Settings.lua` (the settings tabs, list and detail), the
  areas `Areas/Aliases.lua`, `Areas/Chronicle.lua`, `Areas/Campfire.lua` (overview, story, tidying
  up) with the chronicle's tab `Areas/Groups.lua` and the campfire's `Areas/Nearby.lua` and `Areas/Readiness.lua`, `Sidebar.lua`, then
  `Options.lua` (pages, search, `Render`, head, tabs, reset, building, keeping in sync). They share one internal table,
  `UI.Options` (`O` in each file), no global. State more than one file reads is a field of it
  (`O.window`, `O.currentPage`, `O.searchText`, `O.chronicleWho`, `O.fellowStory`,
  `O.tidyArmed` ...), never a local copy (only `Options.lua`, which builds the window, also keeps
  it as `window`). What an area's view is narrowed to is forgotten in one place,
  `O.ResetViews()`, on another page or tab and when the window closes: new view state goes there. A file hands on what others need as `O.<Name>` at
  its end, and a later file takes it as a local at its top; what `Options.lua` defines
  (`Render`, `SelectPage`, `RefreshState`) the others call as `O.Render()` at run time. The
  areas draw their own parts of `Render`: `O.ChronicleBars` (the filters above the book) and
  `O.DrawFellows` (a story or the overview). A new file goes into the `.toc` before
  `Options.lua`, after what it takes at load time; the areas take only from the files before
  them, never from each other, except the chronicle's tab `Areas/Groups.lua` and the campfire's
  `Areas/Nearby.lua`, which take from `Areas/Campfire.lua`, and `Areas/Readiness.lua`, which takes
  from `Areas/Nearby.lua`.
- **Time and date format (since 2026-11-26):** Settings › Language & time, below the language.
  The three have a tab of their own, so that General keeps how the addon
  behaves, and resetting General no longer resets the language.
  `general.timeFormat`: `"24h"` (default, 21:40) or `"12h"` (9:40 PM; midnight 12 AM, noon
  12 PM; `g_timeFormat_am`/`_pm`). `general.dateFormat`: `"auto"` (default, the language's order,
  `c_date`: enUS 2026-11-19, deDE 19.11.2026) or one of `ns.DATE_FORMATS` (`{y}-{m}-{d}`,
  `{d}.{m}.{y}`, `{m}/{d}/{y}`, `{d}/{m}/{y}`); an unknown saved value falls back to the language.
  The dropdowns name each choice by an example (today at 21:40, today's date). Every time and
  date the window writes (chronicle, fellows) goes through `ns.FormatTime(t)` and
  `ns.FormatDate(year, month, day)` in `Core/Locale.lua`; never `date("%H:%M")` in the UI. Only the
  logs keep ISO with seconds (self-test, `devLog`, the sharing trace). A change redraws the open
  window (`RequestRefresh("layout")`). Why the clock has no "automatic": the game's clock has a
  24-hour switch (CVar `timeMgrUseMilitaryTime`, read by `GameTime_GetFormattedTime` in
  `Blizzard_FrameXMLUtil/GameTimeUtil.lua` on the `forever` branch), but its default in Forever is
  unknown; following it could switch players who never touched it to 12 hours. Checked against the
  mock only, not yet in game; open: how much of a long name "7:05 PM – 9:40 PM" leaves in the
  strip of a bundled card in the chronicle (the name is cut off with "...", the time never; the
  chapter's lines make room by themselves).
- **Colours (reworked 2026-11-18, evening):** The owner found the first version (neutral
  greys, accent only as a fill) too arbitrary. Role models for colour concept, accents and effects:
  Polestar Guide and Mastercraft, without copying them. On an HTML mockup the owner chose the concept
  **"Lemon"**: petrol surfaces, lemon-yellow accent. Since then a colour scheme (`general.accent`,
  list `UI.accents`) is a whole concept and no longer just an accent colour: it tints
  all surfaces with its hue (`hue`, `saturation`; the brightness ladder `ladder`) and brings
  an accent as a colour pair (`accent` → `accent2`) for gradients. Available: `lemon` (default),
  `mint`, `rose`, `lilac`, `amber`. Seen and confirmed in game by the owner is `lemon`;
  the other four come from the mockup.
- **Classes and factions in colour (2026-11-27, the owner's request):** A class or faction named
  in a line stands in its colour, muted so that none outshines the accent: the game's colours at
  about half their saturation and of like lightness (tokens `class<FILE>` for all nine classes,
  `factionHorde`, `factionAlliance` in `UI/Theme.lua`; the priest's white would be the text's,
  so ivory). Of two palettes on a canvas in the chat the owner chose A, "gedeckt" (B kept more of
  the saturation). Only the word is coloured, not the line or the name: `UI.Colored(token,
  text)` wraps it in the game's colour code, so it suits words within a line but does not
  follow a change of scheme (these tokens are the same in every scheme). Where: the fellow
  travellers' tiles and list ("Level 41 Mage"), the rows of "Nearby" and its cards, the faction
  of someone out of reach. Not in what the search reads (`FellowDesc`), which would find the
  colour code. Names stay white. The pictures of the settings show the game and keep its own
  colours (`gameClass<FILE>`). Seen in game by the owner ("Passt", 2026-11-27). The website's
  demos follow (see "Demos" in docs/website.md).
- **Lines and edges as the website's window (since 2026-11-30, the owner's request: the window
  rebuilt in the website's aliases section looked better):** head and sidebar are one dark
  ground without a line between them; only the content has an edge, since 2026-12-07 only down its left side (until then also a line along its top
  from the sidebar's edge to the right, below the head that is gone), and the line below the tabs
  and the one above "Settings" now share `mainDivider` with the sidebar edge
  (13% accent mixed into `divider`). Lines are lighter than the grounds they part,
  with reduced saturation on card borders, controls and dividers since 2026-12-15.

  | Token | Lightness | Where |
  |---|---|---|
  | `sidebar` | 0.050 | sidebar ground |
  | `window` | 0.072 | main content ground |
  | `card` | 0.112 | cards above the content |
  | `control` | 0.145 | secondary controls |
  | `cardBorder` | 0.168 | card borders, menus |
  | `controlBorder` | 0.235 | base for button edges, pictures in the book, crests in the feed |
  | `fieldBorder` | 0.160 | the plates in book and fellows |
  | `divider` | 0.152 | lines inside a card and base for structural dividers |
  | `windowBorder` | 0.018 | outer edge of the main window and bug report |

  The modern skin draws a dark outline, a muted metal edge tinted with the current
  accent, a recessed line and a fine inner highlight. A mouse-transparent frame above
  the grain holds the trim and four reflections of the same split-flame bracket
  (`corner.tga`, generated by `tools/make_media.py`). Each 32-unit corner casts a small
  shadow. The close button sits 24 units from the right edge to clear the ornament.
  The skin draws the top highlight on card surfaces, including their hidden state.
  Checked against the mock only. From 2026-11-25 to 2026-11-30 the lines were a
  little darker than the grounds (`cardBorder` 0.074, `controlBorder` 0.105, `fieldBorder`
  0.045, `divider` 0.090, the owner then: the light ones were "too bright"; git has them), and a
  line ran below the whole head. Checked against the mock only, not yet seen in game.
- **Lists and panels (2026-12-16)**. Lists sit directly on their host with one-pixel
  dividers, a faint hover wash and an accent tint for selected rows. List headings
  use `listHeading`, 22% of the way from dim to regular text. A fixed one-pixel
  `mainDivider` runs from the tabs to the bottom trim when the right rail is
  visible. It sits eight units before the rail, clear of the main scrollbar.
  Both skins
  share the `panel` surface. Its default `infoPanel` fill darkens the window by
  22%. A pooled panel uses `none` for a plain list or `chosen` for a selection.
  Independent posts and fellow tiles use `board = true` for a subtle edge and
  a fill 55% of the way from window to card. Chronicle and feed cards retain
  their original colours. The Exchange board uses a right-aligned search field
  up to 320 units wide. Search hits use `accentSoft` behind the icon, item name
  and stock count, preserving item quality colours. Checked against the mock.
  Verify contrast and scrolling in the client.
- **Empty and loading states (2026-12-16)**. `UI/Widgets/Status.lua` draws a
  centered icon, title, explanation and optional action directly on the window.
  `UI.SetStatus` reuses a list row or a standalone `UI.Status` frame. Normal
  rows restore their alignment and drop the previous action. Empty searches
  offer to clear the query, empty books can reset filters, and an empty alias
  list focuses the name field. `O.OpenSetting` selects the named switch or its
  disabled category without changing the saved choice.
  `UI.LoadingStrip` uses a clipped native animation while shown. Missing player
  lists use one eight-second deadline per visible wait. A timeout ends the
  animation and leaves a notice until the existing list events supply data.
  This includes the Campfire cleanup preview, where removal stays disabled.
  Tested in the mock across colour schemes and locales. Verify wrapping,
  clipping and timing in the game.
- **Disabled areas and feedback (2026-12-16)**. A disabled area names the
  feature and its state in one heading. Its explanation and settings shortcut
  sit with it in the upper third of the content.
  `UI.Feedback(kind, key, count, undo, name)` reuses a single panel
  centered 24 units above the content bottom. Only the optional Undo button
  receives clicks. It stays available for ten seconds after removing an alias
  unless replaced by another message or the window closes. The icon shows success in green
  (3 seconds), information in the current accent (4), warnings in gold (5)
  and errors in red (6). A new message replaces the previous one. Closing
  the window cancels the timer and fade. Only the fades use the shared
  animation driver. A language change updates the visible text and width.
  Reserve messages for action results. Filters and switches show their own
  state. Field errors stay inline. Feedback adds no sound or chat output.
  Checked in the mock. Verify placement and contrast in game.
- **Keyboard and drafts (2026-12-16)**. Tab and Shift+Tab cycle through a
  form's visible fields. Opening the main window never focuses a field.
  Explicit editing focuses the relevant field. Saving returns input to the
  game and validation focuses the first error. No window-wide key listener
  runs. The active text field or popup handles Escape first. For Escape
  through `UISpecialFrames`, the window restores itself when the search,
  an editor or a pending confirmation needs to handle the key.
  Navigation, settings tabs and search preserve editor state for the window
  session. The close button and toggle check all three editors. A single
  lazy `UI.ConfirmPrompt` lists the changed areas. Only a deliberate discard
  closes with changes. Escape keeps the drafts. Nothing is written to
  SavedVariables until the player saves. Check Escape ordering, tab focus
  and the prompt in the client. The mock simulates these interactions.
- **Confirmations (2026-12-16)**. One dialog inside the window handles
  drafts, resetting a settings tab, forgetting a fellow, tidying the list
  and withdrawing a whole Exchange post. Escape cancels. Enter never
  confirms. Only a click on the red action commits. Removing individual
  items from a draft and ending a readiness plan stay immediate.
- **Overflow (2026-12-16)**. `UI.OverflowTip` checks visible labels on
  hover. A single delayed tooltip includes all truncated labels in order.
  Explicit help and item tooltips retain priority. The mock checks the
  interaction and layout with both families. Verify actual glyph metrics
  and wrapping in the game client.
- **Search and filters (2026-12-16)**. Every global search group after
  the first reuses a one-pixel accent line at 15% opacity in the existing gap.
  Both search fields update their lens
  and clear button immediately. Typed changes share an 80 ms delay per field.
  Enter applies pending text and Escape clears it. Programmatic changes take
  effect immediately. The sidebar keeps the folded query and marks literal
  partial matches in headings and result rows. Repaint inline colours on a
  theme change. Skip strings containing game markup. Keep the existing limit
  on people drawn and avoid building chronicle books during a search.
  Search headings omit repeated tab names. Results have eight units less
  space between groups than regular lists. Readiness and Exchange place the
  reset after their `UI.FilterChip` controls with member counts. Active
  filters expose `UI.ResetFilter`. Verified against the mock. Check line
  breaks and the timing of fast input in the client.
- **Tooltips and menus (2026-12-16)**. Icon names appear immediately.
  Explanations and clipped labels wait 180 ms on a single cancellable timer.
  `UI.OverflowTip` checks the current font strings on hover. `UI.ShowTip`
  wraps the heading and note at 294 units, uses the owner's scale and flips
  below the control near the top edge. Native item and spell tooltips retain
  their own layout. The quest card retains its reward and objective rows.
  Disabled controls can explain the prerequisite without becoming clickable.
  `UI.OpenMenu` and `UI.ContextMenu` share a lazily created popup, pooled
  rows and the window's scroll widget. Menus fit the longest label up to
  420 units, choose the side with room and scroll to the current choice.
  Entries support an icon, a separator before a group and a danger tone.
  An outside press dismisses the menu. Escape closes a popup independently
  outside combat. Menus opened during combat leave keyboard input to the
  client. No polling is required. Test actual input propagation, edge
  clamping and text clipping in game. The mock covers geometry, simulated
  truncation, timer cancellation, combat and reuse across colour schemes.
- **Spacing (2026-12-16)**. `UI.space` in `UI/Theme.lua` defines text (4),
  action (8), card (12), panel (16) and section (24) gaps in UI units.
  Use `UI.RowDivider` for inset list rules. The first row skips its rule.
  Structural dividers follow `mainDivider`. Board headers share
  `UI.FitCampfireHeader` and center the crest and measured text block.
  Standard controls use the action gap. Keep dedicated dimensions for
  decorative artwork, timeline geometry and large featured actions.
- **Controls (2026-12-16)** use `UI.controlHeight` (28) for standard single-line
  buttons, chips, inputs and dropdowns. Compact reactions, multi-line choices and
  larger featured actions keep their own sizes. `UI.ControlFeedback` darkens the
  face while pressed and preserves the current selection. The modern skin uses
  a softer `primaryFace` to `primaryEnd` gradient and a lighter `secondaryInk`
  with `secondaryEdge` for secondary buttons. Destructive actions use neutral
  colours until hovered. Pass the confirmation flag to `SetTone("danger", true)`
  to keep a pending confirmation red. Bronze keeps its native button art.
  The mock composites translucent layers before measuring sRGB contrast in
  all five schemes. Targets are 4.5:1 for normal text and primary gradient
  labels, 3:1 for large headings, key icons and disabled controls. Tests
  cover selected rows, hover, input hints, matched stock and nearby metadata.
  No luminance calculations run in the client. Mint uses lime for success,
  rose uses coral for danger and amber uses yellow for warnings.
- **Viewport fit (2026-12-16)**. The main window and standalone report use
  UI.FitWindow on opening and when their available space or preference changes.
  UIParent already includes game scaling. Leave 12 units per side when
  centred and keep the saved percentage. Recompute existing horizontal and
  vertical rule thickness only when the rounded window pixel changes.
  The mock checks five resolutions from 720p through 4K, seven window sizes
  and three simulated UI scales. Check pixel alignment in the client.
  Verify rendering and pointer feedback in the client.
- **Icons and feedback (2026-12-16)**. Use `UI.iconSize` for inline (14), action
  (16) and item (20) icons, `UI.iconGap` (8) for labels and `UI.disabledAlpha`
  (0.78) for unavailable controls. `UI.ItemIconEdge` uses one physical pixel of
  `controlBorder`. Hide it on loading placeholders and objective checkmarks.
  Navigation and header artwork keep their game colours.
  `UI.CardFeedback` shares a faint accent wash across a board card and its
  interactive children. Buttons, sidebar entries, filters, dropdowns and
  toggles use short transitions on the shared `UI.Tween` driver. The modern
  tab underline moves both ends over 160 ms within a page. Bronze keeps its
  native tabs and fades the checkbox mark. The driver rests after transitions.
  Reversals, skin changes and accent coverage are mock-tested. Check visual
  weight and timing in the client.
- **Forms (2026-12-16)**. The player's readiness plan and exchange post, including
  their editors, and the alias editor sit directly on the window. A single
  `UI.FormDivider` in `mainDivider` spans the content width with `UI.formGap`
  (16 units) on each side vertically. It follows the taller column, suggestions,
  replies and validation errors. Other players' board cards keep their edges.
- **Fields** share the field surface across both skins. Searches, the scrollable
  report and the alias and exchange editors use `input` on the window.
  Dropdowns on recessed panels use `inputCard`.
  Dropdowns use the matching fill and keep focus until the menu closes. A tint and
  check identify the current choice. Mix window and board fills with 40% and 48%
  black respectively and their one-pixel borders with 13% white. Keep fields above their backing
  card in the frame hierarchy. Hover raises the border and fill. Focus adds the
  accent ring and a light tint. A valid item cursor over an exchange field takes
  priority with a stronger tint. Invalid fields show a red border and a localized
  message directly below. Checked against the mock. Confirm contrast and drag
  feedback in both skins in game.
- **No light mode (the owner's decision, 2026-11-19):** The window is always dark.
  Removed are the light palette, the option `general.theme`, the button at the top right, the icons
  sun and moon, and the toggle control built only for it (`UI.Segmented`, row type `segment`).
  Do not build it back in without asking. The signal is still called `THEME_CHANGED` and fires on
  a change of colour scheme.
- **Accents and effects:** Accent, gradient and glow stand only for "active / here": switch on
  (gradient, glow), selected tab (stroke with gradient and glow), selected area in the
  sidebar (fading gradient, glowing bar, counter on an accent badge), the chosen entry of a
  settings tab (card, mark on the left; until 2026-11-25 the card of a running feature with a
  fine accent border), a lit chip, the pill "On", field with focus (ring), logo. In addition,
  as a signature, a soft glow in the accent colour behind the logo. Depth via a highlight edge at the
  top of window and cards and recessed containers (the options in a settings tab). Hover fades in
  and out (`Shape:Fade`).
  The owner's decisions on the mockup: **one** line between sidebar and content, the
  window border runs uniformly around everything; the
  main button ("Save") has a horizontal gradient, a darker border, a light line
  inside and a shadow, but no top-to-bottom gradient (it looked "plasticky"). Also decided then
  and gone with the settings tabs (2026-11-25): option rows below their feature with a dot and a
  line from card edge to card edge.
- **Header lighting (2026-12-16):** A top-down wash blends the scheme's control
  and accent colours and fades only its alpha. A soft spot in the brighter
  tone lights the engraving on the right. The sidebar and tabs use fine
  dividers without inner shadows. The modern window shadow uses
  40% opacity and active elements use a 25% glow.
  `tools/make_media.py` draws eight engravings in `headers.tga`. Keep the cells
  in sync with `HEADER_ART` in `Window/Options.lua`. One texture changes its crop
  by page, keeping the feature motif in local settings. Search and About have
  shorter headers. The art dims for long descriptions and Reset.
  The bronze skin clears these effects. The main window has ten extra moving
  sparks and thirteen still points of light near the engraving. Both use
  `ember.tga` and the same Appearance switch. Only moving sparks use animation
  groups, with three stages of drift. Checked against
  the mock and the generated atlas only. Verify the glow and motion in game.
- **Background (2026-11-19, the owner's request):** A fine grain (`grain.tga`, pure
  noise, one texel per screen pixel via `SetTexCoord`, `UI.Grain`) lies as a band across the
  full window width, sidebar and content alike, as high as the header (`GRAIN_BAND`), and
  fades out below the tabs. The owner's decisions after looks in game: a first
  version with a cloudy layer looked blotchy; the same everywhere, the grain was too much; from five
  switchable variants the owner chose "sidebar and header", but as one continuous band at
  header height. The selection in the window is removed again. **Since 2026-11-30 (the owner's
  request: finer, as on the website, over the whole window)** the grain is one even layer over
  the whole window, cards and the welcome page included (a frame without mouse at the window's
  level +250, `UI.Grain(..., even)`), like the website's `body::after`; `GRAIN_BAND` and the
  welcome page's own band are gone. Every grain texture is drawn with `"NEAREST"` (the fourth
  argument of `SetTexture`), so a texel stays one sharp pixel; filtered, neighbours blurred into
  coarser specks. One texel is one **screen** pixel (`UI.ScreenPixel`:
  `PixelUtil.GetPixelToUIUnitFactor()` over the effective scale), not `UI.Pixel`, which rounds a
  whole UI unit to pixels for lines: at 4K that made every grain 3 × 3 pixels (seen in game on
  2026-11-30, "too coarse"). `grain:Fit()` sets it again when the window's scale changes and on
  every opening (the game's UI scale). Checked against the mock only, not yet seen in game. The content gets slightly darker
  towards the bottom. In addition, small embers rise (`UI.Embers`): textures with the client's
  animations (`AnimationGroup`, `Alpha` and `Translation`), so without `OnUpdate` and without Lua
  per frame. They run only while the window is open and lie behind cards and entries. Can be
  switched off under Settings › Appearance (`general.embers`, default on). Confirmed in game: grain
  and embers run.
- **Settings tabs (since 2026-11-25, the owner's decision, chosen on the HTML mockup
  "Famulus-Einstellungen", claude.ai artifact `LFwDhswccJYQ5APKWMd3bA`: variant B "Feature +
  detail"):** Trigger: the owner found the settings a plain list and wanted them clearer, with
  room for pictures of what an option does later. The owner's own idea was a narrow list with a
  fixed panel that follows the mouse (variant A, the assistant's recommendation); also rejected:
  C (tiles, options in a drawer) and D (a list that unfolds, explanations as tooltips). Every tab
  with settings (`tab.split`: each local Settings tab and all three global tabs) shows, instead of cards of rows (`Render` → `RenderSplit`):
  - **On the left the entries** (`LIST_W` 296 px, scrolls on its own): one per item that is no
    option of another (features, master switches, the addon's own options, tidying up), at least
    56 units tall. Titles wrap and summaries have room for two lines. Selectors,
    swatches and Campfire cleanup use a localized `summaryKey` in the list.
    Switches keep their state and option count. Warnings take priority. The list
    repositions following entries when measured heights change. The full
    description remains in the detail pane. Groups use a 20-unit gap in both
    panes. Each entry shows its icon on a small tile (30 px, lit in the accent while a switch is on), the name,
    below it "On · 11 options" for a switch (a group of chips counts as one, since 2026-11-29:
    the live feed's 14 kinds made it "20 options"), what it does for the other kinds, or why it cannot
    run. A saved-on feature with its area off shows “Paused” and the area's name in the list
    and detail; the detail labels the saved choice. At the right the switch (with a hit area of its own), the chosen value of a select or the
    colour scheme's dot. A block's title ("Features", "Display", "Tidy up") stands as
    a heading above its entries. The chosen entry has a subtle `settingSelected` tint and a mark at its left;
    a click on another one chooses it. The choice is kept per tab (`chosenEntries`), at first the
    first entry.
  - **On the right the chosen entry in full** (a recessed panel of 584 px, scrolls on its own): its
    picture if it has one, above the name the page's name ("Settings"; added on 2026-11-25 after
    the owner's first look in game, as in the mockup), the name with its control at the right
    (switch, dropdown, swatches or
    button), pills with the state ("On" in the accent) and the default ("Default: on",
    `UI.Pill`), the whole text, then its options: plain ones as rows with their help text
    below "Options", or, for options that name a `heading` (since 2026-11-29, the
    owner's choice over sub-entries in the list on the left: no fourth level), one list per
    heading (`o_<feature>_<heading>`, in the order the options come; `NewOptionsBox`; so far the
    live feed's "Display" and "Whose events"); the options of a group (`option.group`) as chips (`UI.Chip`,
    three per line, an icon in front, `option.icon`, lit while on) below the group's heading
    (`o_<feature>_<group>`) with "8 of 9 on"; pointing at a chip explains it in the line below
    them (`o_<feature>_<group>_desc` while nothing is pointed at). So far only the live feed's
    kinds of events form a group ("kinds"; the kinds' own drawings, `ICONS` in `LiveFeed.lua`:
    skull, swords, star, chest and so on, flag for level-ups and horseshoe for abilities, so that
    they differ; reactions show `cheer`).
  - **Options of a switched-off feature** stay in full but greyed out, with "Switch on "…" to
    change its options." The folding of option rows (`compact`), their dot and recessed ground,
    `FeatureBlocks` and the accent mark on feature cards are gone.
  - **Pictures (since 2026-11-25):** live scenes drawn from the addon's own building blocks.
    `UI/Previews/Stage.lua` manages the stage. Scene definitions live in `UI/Previews/` by area,
    with common drawing helpers in `Shared.lua`. Every entry names its scene
    (`preview = "feed"` on a feature, `GENERAL_PREVIEWS` for the addon's own settings,
    `"areas"` for the master switches, `"tidy"`); the detail shows it above the name on a stage
    of 536 × 196 px inside the padding (`UI.Previews.Stage`, clips its scenes). A scene is built
    the first time it is shown and kept, and drawn again whenever the detail refreshes (a setting
    changed, `UI.Previews.Refresh`). It uses the addon's own building blocks and the samples'
    people, so it follows switches, options, colour scheme and language. Pointing at a chip or an
    option row focuses it on that option (`UI.Previews.Focus`, the option's key,
    `item.optionKey`). What moves does so by the client's animations (or `UI.Embers`), stopped
    while the scene is hidden. What is switched off is drawn faint (0.38).
    - **Samples:** `ChronicleService.SamplePeople`, `Sample(kind, own)` (one unsaved entry of the
      chronicle's samples), `SampleClass(name)` and `entry.sampleAlias` (a sample shows under that
      alias); `FellowService.SamplePerson(index)` (a stored person as the samples would have
      written them). The scenes' own words are `ui_preview_*`.
    - **Two grounds:** scenes of the game stand on the website's night sky (`World`, after
      `website/scene.js` and `styles.css`: a rounded gradient `skyTop` into `skyLow`, a dusk with a
      little accent; 46 seeded stars, about a fifth twinkling; Azeroth's two moons, a large one at
      the right with rim, brighter top left and glow, a small blue one at the top left; tokens
      `sky*`, `star`, `moon*` follow the colour scheme). Scenes of the window stand on its ground
      (`window` into `sidebar` with its hairline). Stars and glows stay inside the stage. The game's places are drawn in its fonts
      (`UI.SetGameFont` with `ChatFontNormal`, `GameTooltipText`, `GameFontNormal` ...) and default
      colours (tokens `chat*`, `tooltip*`, `menuTitle`, `bnet*`, `guildy*`, `minimap*`,
      `class<FILE>`). What a setting changes is framed in the accent (`Outline`).
    - **Chronicle:** `book` (Record my journey), `friends` (Follow my friends) and `names`
      (character name behind the alias) are the chronicle's own book (`UI.ZigzagBook` with
      `UI.ChronicleChapter`, which builds the cards as the chronicle does, without click, tooltip
      and route), made smaller to fit (`Fit`). `share`: the player's crest and Mira's, news
      travelling both ways between them. `feed`: the live feed's own cards (`UI.Feed.Card`,
      `UI.Feed.Fill`; never on screen), their running-out line looping over the duration, a
      friend's card with its button to react while reactions are on (it catches no mouse there); pointed
      at a kind, a card of that kind (reactions via `liveFeed.ReactionStory`), at "own" one of the
      player's. The older card is a slim row, as on screen (`UI.Feed.Fill(card, story, true)`);
      while cards stay (`keep`), it rests (`card.body` at `UI.Feed.REST`) and the
      caption says how long a card is new (`ui_preview_feed_keep`).
    - **Fellows:** `fellows`: the tiles of the tab "Fellows" (`UI.FellowTile`,
      `UI.FillFellowTile`, the person from `UI.FellowSample`); pointed at "raids" a list of which
      groups count, at "friendsOnly" whom it remembers. `tidy`: who stays, who goes (struck out).
      `nearby` (Who is nearby): the feature's own cards on the feed's place
      (`nearbyFriends.Story`, the same layout as `feed`): friends and guild where the player
      arrives, and one who came; pointed at "guild" with or without the guild, at "cities" a
      card in a city, faint while it would not come. `famulus` (only on the news page, since
      2026-12-02): rows of Campfire › Nearby as the tab draws them (`UI.NearbyList`), the
      logo lit for two who answered and faint for the third, framed in the accent.
    - **Aliases:** `chat` (four lines of chat, Borin under the alias as `AliasService.Format`
      writes it, also in the online notice), `tooltip` (the line `TooltipAliases` adds), `menu`
      (the entry `AliasMenu` adds), `bnet` (a Battle.net friend under the alias, with three
      characters), `guildy` (Guildy's list). Switched off, the alias is missing.
    - **Settings:** `areas` (the five settings categories, a switched-off one with "OFF"), `lang`
      (every language by its own name, the one shown chosen, and the tagline in it), `time` (both clocks on an evening of
      play, 19:05 to 21:40, the chosen one in the accent), `date` (the four orders with today's
      date, each named in the language's letters, "YYYY-MM-DD" or "TT.MM.JJJJ"; while it follows
      the language, the language's order says so), `chatfam` (the addon's own chat line
      among others), `minimap` (the button at the saved angle, drawn as `UI/MinimapButton.lua`
      draws it), `profile` (all characters or this one), `accent` (every scheme as a small window;
      tokens `scheme*_<id>` for all schemes at once), `embers` (`UI.Embers`), `scale` (the window
      at a few sizes).
    - The chat's three texts of a line meet top to top: anchored by their middles, an empty text
      in front (the online notice starts with the name) pulled the name into the line above.
    - Open in game: whether the book, the tiles and the game's fonts read well made smaller,
      whether the moving parts run.
  - **Icons of the entries** (added on 2026-11-25 after the owner's first look in game: "the
    icons are missing"): a feature names its own (`icon` in `ns:NewFeature`, a name from
    `UI.media`; the test checks that every feature has one the window knows), the addon's own
    settings theirs in `GENERAL_ICONS` (`UI/Window/Items.lua`), the master switches the area's icon,
    tidying up `trash`. Thirteen new line icons, drawn like the others in `tools/make_media.py`
    (`ICONS` there): share, bell, chat, shield (Guildy), tooltip, menu, link (Battle.net), trash,
    globe (language), compass (minimap), person (character profile), drop (colour scheme), resize.
    The Windows machine has no Python; the TGAs were written by a temporary port of the drawing to
    LuaJIT (not in the repo), which redraws `tag`, `people` and `reset` byte for byte as the
    Python script wrote them. Shapes and choice of icons: the assistant's decisions. Since
    2026-11-26 also clock (time format) and calendar (date format), written by a temporary port
    to Node of `stroke` and `write_tga` that redraws `globe` and `compass` byte for byte.
  - Unchanged: the search (rows in cards, grouped per tab), reset per tab, the notice of a
    switched-off area, the tabs without settings.
  - The assistant's decisions within variant B: sizes, the wording of pills and of the line below
    an entry, that Settings › General and Appearance are shown the same way (as in the mockup),
    the chips' icons. Checked against the mock only, not yet seen in game. The website's rebuilt
    window still shows the old list (see "Window" in `docs/website.md`).
- **Cards:** Tabs without settings (the alias list, "About", empty books) and the search show
  cards of rows; the search groups them per tab.
- **Technique for this:** `UI.Shade(texture, direction, from, to)` for gradients (`SetGradient`,
  follows the theme like `UI.Paint`); `Shape:SetGradient` shades a shape from one colour into another. Glow needs no new texture: `UI.Shadow` with an
  accent colour name instead of `shadow`, `UI.Halo` and the glow behind the logo use `shadow.tga`.
  The glowing dot in the accent (the book's line, the head of a live feed card) is a widget since
  2026-11-27, the owner's request: `UI.GlowDot(parent, size, layer)` gives the dot with its glow
  (`accentGlow`, three times as large, a layer below), `UI.SetDot(dot, size, shown)` changes
  size or visibility of both. Use it wherever such a dot is wanted. The live feed and the
  chronicle's book share the reaction button and its picker in `UI/Widgets/Reactions.lua`.
  `UI.ReactionButton(parent, size, iconSize)` draws a square with a muted or lit icon
  (`accentDeep`, accent icon). `button:Set(icon, lit, count, second)` widens it for a count
  and draws a second icon half behind the first. The owner sets `button.over` and calls
  `button:Paint()` for the hover tint. A button that shows only its icon names
  itself in a tooltip under the mouse (since 2026-11-27; since 2026-11-30 the addon's own,
  the owner's request: a small card with an accent border, `accentEdge`, 6 px from the
  button, an optional fainter second line that wraps, `UI.ShowTip(button, note)` in
  `UI/Widgets/Base.lua`; Blizzard's `GameTooltip` is shared by the game and every addon and is
  used for game items and spells. Multiline reactions use Famulus. `UI.HideTip` hides
  either): `UI.Button(...,
  variant, icon)` plus `button:SetIconOnly(size, iconSize)` before `SetLabel` (a square; the label becomes
  the tooltip, `button.tip`), or `UI.IconButton` with `button.tip` set by its owner. The tooltip
  goes when the mouse leaves or the button hides.
  **Every action button has a border** (since 2026-11-29, the owner's request: like the
  reactions and the buttons on a fellow's card): `UI.IconButton` draws the control's
  card unless `bare` is given, and actions in the content use `"secondary"`, not `"ghost"`.
  Bare and ghost stay only for Reset in the head and the search's clear; Close (window and bug
  report) and the welcome page's "Later", "Back" and "Skip" are framed as well. Checked against the mock only.
  All checked against the mock only; open in game are above all `SetGradient` on image textures
  (button, logo), horizontal gradients and the strength of the glow effects.
- **Shape: sharp corners (since 2026-11-30, the owner's request; seen in game).** A shape is one texture (`UI.Rect`), a card two
  (`UI.Card`: the border's colour under a fill one pixel inside). The modern switch is an exception
  since 2026-12-16. A 34 by 17 pill and a 13-unit circular knob sit inside the
  original 34 by 20 control. `UI.ImageShape` tints the two track layers.
  A 15-unit circle in `knobEdge` behind the knob adds a one-unit outline
  without a glow. Its anchor follows the knob without a separate tween. The
  glowing dot stays square (`UI.GlowDot`: a square of the accent, its glow soft and round;
  the owner, 2026-11-30, the same on the website). Avatars, crests, the online dot and the
  minimap button stay round: they are circles, not rounded corners, and WoW's portraits are
  round as well (the owner). **Lines and borders stay `UI.Pixel`, a UI unit rounded to whole
  pixels** (2 pixels at 4K with a UI scale of 0.53). One screen pixel was tried on 2026-11-30 and
  taken back: the client rounds each texture's place and size on its own, so on small frames
  that are no whole number of pixels (the news card's icon tiles) a border of one pixel lost a
  side; four separate one-pixel lines per card did not help in game either. **Instead the window
  is drawn at 90 % by default** (`windowScale` 90, before 100; the owner, seen in game): at 4K
  with a UI scale of 0.53 a unit is then 1.35 pixels and rounds to one, so lines are as fine as
  the website's and borders stay whole, because sizes are still whole pixels. Polestar does the
  same: its `Theme.Pixel` is `GetNearestPixelSize(1, scale, 1)` too, and its settings window is
  drawn at 0.92 of its scale (`SETTINGS_SCALE_BASE`, read in its source on 2026-11-30). On other
  screens and scales the rounding may still give 2 pixels. Until 2026-11-30 corners were quarter circles of `circle.tga` plus three
  rectangles (`UI.Round`, seven textures; window 12, cards 10, controls 6–8); git has them. Soft
  shadow around window and menus (`UI.Shadow(frame, spread, drop, token)`, `shadow.tga`); its
  corner pieces reach `drop` into the frame, or a strip below it stays without shadow (seen in
  game when the corners first went square). The former gradient frame (`UI.GradientFrame`) is
  gone.
- **Skins (since 2026-12-01, the owner's request: some players want the game's own look, as
  FlareUI and Polestar offer it):** the window's parts are surfaces of a fixed kind
  (`UI.Surface(frame, kind, opts)` in `UI/Widgets/Base.lua`; kinds in `UI.SURFACE_KINDS`:
  `window`, `card`, `panel`, `inset`, `control`, `field`, `tab`, `close`, `toggle`, `scrollbar`) instead
  of a pair of colour tokens, and a state instead of a colour (`surface:Set("chosen")`; `"on"`
  for a switch, `"focus"` for a field, `"none"` for an entry's card while it is not chosen). The
  skin in use (`UI.skin`) draws them: `UI.skins.<id>[kind]` gives `Draw(frame, opts)`, which
  returns a look with its regions in `parts`, and `Set(look, state, animate)`. Today's look is
  `UI/Skins/Modern.lua`. `UI.SetSkin(id)` hides every surface's old look and shows the new one,
  drawn the first time it is needed, so no `/reload`; a window never switched costs nothing more.
  **A skin changes only the look, never where things stand or how large they are.** Only the
  window is made of surfaces (frame, sidebar's cards and tiles, rows' cards, the settings'
  entries, detail and options box, the rail's cards, the bug report, and the
  widgets in `Base.lua`); the chronicle's cards, the live feed, the welcome page's own cards,
  the fellows and the pictures of the settings keep `UI.Card` and follow only the
  colours. Head and sidebar are a colour, no surface. No skins from other addons (no API, no
  global).
  **Changing the window needs no change to a skin** (the owner's aim, 2026-12-01): a skin
  draws kinds, not places, so a new card, button or switch anywhere in the window is drawn by
  every skin at once. A skin lives entirely in its file: its drawers, its scheme
  (`UI.schemes.<id>`, composed like the others, so a new colour token reaches it without a
  change; only its `fixed` tokens are its own), its place in `UI.SKINS` (the option's choices,
  the picture and `/fam test` read that list) and its name `g_skin_<id>`. What does need every
  skin: a new kind of surface, or a new state a part must show. The test holds this: every skin
  draws every kind; in `UI/Window/` no `UI.Card` (unless the line says `colours only`) and no
  `border:SetColor`; no file outside `UI/Skins/` and `Locales/` names a skin but `modern`; and,
  last of all tests, every page and tab, the search and the bug report are drawn first in bronze,
  then every one of the ~300 surfaces must show the look in use and no other, in bronze and back
  in modern.
  **Forever bronze (`UI/Skins/Bronze.lua`, the owner's choice of the mockup "Famulus
  Klassisch-Skin", claude.ai artifact `W3KQtp5n1LUqWBgQx1kxS7`, over the vanilla files; also
  chosen there: colours of its own, check boxes):** the window in the client's own art, nothing
  bundled. Frame, cards and the options box are laid out by the client's `NineSliceUtil` with its
  layouts (`ButtonFrameTemplateNoPortrait`, the metal of its big windows, reaching past the
  window with its title bar above it, Polestar's offsets; `TooltipDefaultLayout`, gold while
  chosen; `InsetFrameTemplate`); buttons are `UIPanelButtonTemplate`'s pieces of
  `UI-Panel-Button-Up`; chips and icon buttons use `common-dropdown-c-button`; tabs
  `Options_Tab_*`, a little taller while chosen, at the foot of the tab, the label on the art (a
  tab's skin places its label, `opts.label`); switches
  `checkbox-minimal`; close `RedButton-Exit` over the icon, `RedButton-Highlight` under the mouse,
  24 square in the metal's top right corner as in the client's windows (a close button's skin
  places it, `UI.PlaceClose`; the window gives its own place to `UI.CloseButton`);
  cards the tooltip border darkened by `gameEdge`; the scroll thumb
  `minimal-scrollbar-small-thumb-*`; fields keep the colours. A skin may bring a scheme of its own
  (`scheme`, here `UI.schemes.bronze`, not offered as a scheme: near black, the game's gold,
  `fixed` tokens with no alpha for grain, sheen, glow and sparks), the game's font for every
  text (`gameFont`; `UI.SetFont` keeps one shared record per size and weight, so
  `UI.RefreshFonts` sets them again) and no sparks (`still`). Headings in the text's colour take
  `title` (gold in bronze). Option `general.skin` (`"modern"`, `"bronze"`), Settings › Appearance
  › "Look", offered only where the client has `NineSliceUtil` and `C_Texture.GetAtlasInfo`;
  colour scheme and sparks are hidden there (`item.hidden`), and keep their value. Its
  picture (`skin`) shows both looks, each drawn by its own skin. `/fam test`, group `skin`,
  names any atlas or layout the client lacks. Checked against the mock only, not yet in game.
  Open in game: whether the metal sits right around the window and its empty title bar looks
  fine, whether the atlases cut cleanly at our sizes (cards, chips, the 26 px tiles), how the
  tabs sit under their labels, whether Friz Quadrata, wider than Inter, cuts labels off
  (French above all).
- **Memory (measured 2026-11-27 against the mock, with the owner's saved data; the client figures
  are estimates for Lua 5.1, about ±30 %):** Before the window opens Famulus holds about 1.8 MB
  (code ~0.9, the seven languages ~0.5, features and data). The window is the rest, and it only
  grows: frames and textures cannot be freed in WoW, so every pool stays at the largest content it
  ever showed until `/reload` (no leak: showing the same pages again costs nothing). Most of it
  is textures: then a rounded shape was 7, a card 14, a card of the chronicle's book about 57
  (since 2026-11-30 a shape is 1 and a card 2, so a book card has about 40 fewer; not measured); with 80 entries the first page of the chronicle draws 50 such cards. Each texture
  costs its own Lua table, and whatever the addon keeps per texture multiplies by thousands.
  Hence, since 2026-11-27: `UI.Paint`/`Tint`/`Ink`/`Swipe` keep one shared record per mode, token
  and alpha (a region points to it; a fading level is kept apart, only while it is not 1) instead
  of a table per region. With the owner's data that took the
  window with every page and picture from about 9.2 to 5.3 MB (first page alone 4.4 to 3.1). Keep
  it that way: nothing per texture that can be shared. Building every page makes about 3 MB of
  garbage, every picture of the settings another 4.7; the game's memory figure counts it until
  the collector runs. The tab "Groups" makes most per click (about 3.5 MB at 100 groups, 10 MB at
  400), because `GroupsData` builds every subset of a group's people as a table (measured when
  it still ran three times per drawing; once since 2026-11-28, see "Drawing again"). Further lever, not done: building the rarely seen parts of a book card only when needed.
- **Font (2026-12-16)**. Settings > Appearance > Font switches the modern
  window between Open Sans (default) and Inter. The profile stores only a
  non-default `general.font`. Both families ship as static Regular, Medium and
  SemiBold subsets under SIL OFL 1.1. `tools/make_fonts.py` builds Open Sans
  from the Google Fonts variable TTF. Changing family reuses the tracked
  text regions and their weights. A batch of delayed font loads triggers a
  layout pass to measure the final widths. Skins and clients that require
  game fonts hide the selector and keep the preference. Headings take the
  game's own font, Friz Quadrata (weight `"heading"`: read from `GameFontNormal`, so a Russian
  client gets `FRIZQT___CYR.TTF`; it ships with the client and is not ours to bundle). Headings
  are the window's wordmark and page title, settings detail
  titles, the bug report's title and the titles of the welcome and news pages; the
  chronicle keeps its storybook font (`UI.SetDisplayFont`). Friz has one weight and lacks Polish
  letters, so headings are a reason more why Polish stays unoffered. On koKR/zhCN/zhTW clients the
  game font stays for everything. The three subset Inter files and their licence come from
  the revision before 739c9d2. `UI.fontSize` in `UI/Theme.lua` defines sizes by role.
  The wordmark is 22 units, page titles 20 and descriptions 12. Navigation starts at
  13 and tabs at 12. Both can fit down to 11. Card titles use Medium at 12 or 13,
  section headings use SemiBold and body text stays at 12. The modern skin uses
  warm off-white headings and text with cooler muted details. The client's own
  preview fonts and decorative chapter lettering keep their original sizes.
  Checked against the mock. Check widths and outlines in the client after changing fonts.
  **How the client loads fonts (cleared up 2026-11-25, from FlareUI's source code, comment
  above `ns.FontRedraw` in `Core.lua`; learned there from players' bug reports):** A
  font file only loads once a **visible** FontString **with text** asks for it. Until then
  `SetFont` returns false and the string keeps its old font (a new one has none, and
  `SetText` then throws); once the file is there, it switches by itself. A hidden or empty
  string loads nothing. Text drawn before the load can stay empty; setting the same
  font again does not help, changing the size and back redraws it. Consequences:
  - The `font …` warnings in the self-test (2026-11-19 and 2026-11-24) were false alarms: it checked
    on a hidden, empty string. The request at login (hidden frame, without
    text) also loaded nothing and is removed. Proven by the screenshot in the website's header
    (Windows, 2026-11-24): the window shows Inter in two weights, not Friz Quadrata.
  - Inter appeared despite the old fallback to the game font because the client keeps the first
    request and switches the string later without redrawing it. That probably explains
    the empty tab "Chronicle" and the missing counter of 2026-11-24 (the tab's name
    stayed empty across page changes, width and counter were right; after `/reload` everything was
    there).
  - Since 2026-11-25 (`ApplyFont` in `UI/Widgets/Base.lua`, like `SetFontRaw` in FlareUI): if
    `SetFont` returns false, the string gets the game font, asks for the selected family again and goes on
    a list; a ticker (0.5 s, only while someone is waiting, at most one minute, restarted on opening
    the window) asks again, and as soon as the client says yes, the string is redrawn with size+1
    and back. The self-test reads `UI.fontLoaded` and only warns if the window
    asked for the font and it did not come; before the first opening it reports "not used yet".
  - Not taken over from FlareUI: redrawing all strings 2 and 10 s after every loading screen
    (there against strings that said yes right away and still stayed empty). If text stays empty
    after a loading screen, that is the next step.
  - **If it happens again (the owner's decision, 2026-11-25):** Inter stays
    for now. If text stays empty despite the loading fix, the window switches to a font of the
    game that is loaded from the start, namely **Arial Narrow** (`Fonts\ARIALN.TTF`),
    not Friz Quadrata. Polestar shows the game font in its default look; Inter is there
    only an option, with the same plain fallback we used to have. A font family of its own
    (`CreateFontFamily`, as in FlareUI) does not help against the loading: it picks
    the file per text by alphabet (against boxes for Korean or Chinese
    names), but Inter in it has to load just the same.
  - Not checked in game. What you would see: on the first opening after login at most half a
    second of game font, then Inter, no empty text; `/fam test` after opening reports
    `font …` as ok.
  **Also 2026-11-24, unexplained:** After a death (23:44) the chronicle showed it in the book, the
  card "This week" next to it did not count it (5 instead of 6); the window was closed at the death
  and opened afterwards. Book and rail are created in the same `Render` from the same entries.
  At the next death the number was right again (7), BugGrabber had no error, and the mock
  also counts correctly with the owner's saved data. A test in game (loading the samples
  while the window is open) gave "11 11" for `/run local c=FamulusOptionsFrame.rail.cards[1]
  print(c.spec.stats[2].value, c.cells[2].value:GetText())`: computed and set (whether
  the window also showed 11 at the time, the owner did not say explicitly). If it happens again,
  enter this line right away: if it shows the new number but the window the old one, the client
  is not redrawing the text (as above).
- **Scrollbars:** `UI.Scroll` provides a 16-unit mouse target around the slim thumb
  in both skins. Clicking the track centres the thumb at the pointer. Dragging
  keeps the original grab point and accounts for the effective UI scale. The
  wheel works over both the content and the track. The thumb takes the current
  accent on hover and throughout a drag, even outside the track. Only a drag runs a frame
  update, cancelled on release or hide. Checked against the mock only.
- Unchanged since 2026-11-16: fixed window height, longer pages scroll; the page for the
  addon's own settings is called "Settings" (internally `general`); tagline and
  tab description say what the player finds there, no technical notes. Options of a feature
  (`child`) sat indented below it and folded while the feature was off; since 2026-11-25 they
  belong to its entry in a settings tab (see "Settings tabs"); the search shows them in full.
