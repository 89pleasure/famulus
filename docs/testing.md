# Checks and tests

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

## Tests against the mock

- **UI regression checks (2026-12-16)**. After visiting each sidebar page,
  repeating the route and changing exchange filters across all five schemes
  must allocate no new mock widgets (including textures, font strings and
  animation groups). The demo checks both font families and all offered
  locales. A burst of 25 bag events must produce one board layout and one
  bank-inclusive query for Silk Cloth. A 1,000-member roster with one status
  change must reuse 999 exchange records. A separate 1,000-post model with
  two distinct requests checks inventory call counts without drawing 1,000
  cards. These measure work counts, not client frame times or heap size.
  In game, check rapid page changes, Alt+Z, loading strips, Escape with
  unsaved changes and bank updates while the board is filtered.

- `luajit tests/run.lua` loads the addon against a simulated client API (`tests/wowmock.lua`)
  and checks every feature, the window and the translations. Must be green before every commit.
  What it checks of the languages is in docs/languages.md ("Checks").
- The mock proves our own logic, not the client's behaviour. For that there is the self-test
  in game, see "Testing in game".
- **The mock runs LuaJIT, the client Lua 5.1.** Where the two differ, the mock cannot show a
  bug. Known: the length of a table whose first slot is empty. `local t = {} t[2] = a t[3] = b`
  has `#t == 3` in LuaJIT and `#t == 0` in Lua 5.1 (four or more such entries count again). A
  loop `for i = 2, #t` over the arrows of a chapter's route never ran in the client and left
  old arrows standing (found by reading, 2026-11-28). Never take `#` of a table that is not
  filled from 1; walk it with `pairs`.
- **What the client measures:** `FontString:GetStringWidth()` is the width of the text as
  shown, so no wider than a width set before; the mock's is unbounded. Set the width to 0
  before measuring a string that is used again (`Feed.lua`, `Fellows.lua`).
- Secret values in the mock: `mock.SECRET` refuses indexing, arithmetic, comparison and
  concatenation. A true/false check (`not x`) cannot be intercepted in Lua; so the test checks in
  the source that `ns.IsSecret(x)` comes before every test of `x`.
- Sizes in the mock: `SetWidth`/`SetHeight`/`SetSize` store their value in `mockWidth`/`mockHeight`,
  not in `width`/`height`. In the client `SetWidth` sets no field on the frame; whoever reads a
  width as a field must set it themselves (`book.width`). Before, the mock hid such a bug
  (see "Bug 2026-11-24"). Tests read the size via `GetWidth()`. The width of a text is its
  letters times 6.5, not its bytes (since 2026-11-26: Cyrillic has two bytes a letter).
- Fonts in the mock (since 2026-11-27): `SetText` on a font string without a font (no `SetFont`
  that succeeded, no template in `CreateFontString`) fails as in the client with
  "FontString:SetText(): Font not set". Found in game: since #75 the live feed's crest number
  got its font only in the layout, after `Fill` had written the number, so the first card with
  a number (`/fam feed test`, level 21) broke. The number now gets its font when it is made.

## State of checks in game

- **UX review follow-up (2026-12-04, `8087802`, client 1.60.1 build 71139, deDE):**
  `/fam test` passed 150 checks with no warnings or failures. In Chronicle → My journey,
  All characters showed the 30 November chapter with 22 events and no combined route or
  level range. The weekly totals matched the saved entries (16 level-ups, 2 deaths,
  10 zone discoveries, 4 profession and milestone events), and the rail showed no live
  level or profession bars in this view. The same date showed 17 events for the logged-in
  character and 3 for the other selected character, each with its own route and weekly
  totals. Only the logged-in character showed its live level and profession bars.
  Selecting a friend on Everyone hid the player's weekly card and narrowed the book
  to that friend's events. With sharing off, opening the chronicle directly from
  Welcome left the sharing switch off in Chronicle settings. The sharing setup step
  offered an explicit opt-in and a continue-without-sharing action while sharing was
  off, and an action to switch it off and continue while sharing was on. Continuing
  without sharing and moving through the friend tracking step left sharing off.
  With the Chronicle category off, opening it from Welcome showed the category's
  off notice and left it paused. With sharing saved on and the category paused,
  declining sharing and enabling friend tracking resumed the Chronicle while leaving
  sharing off. In the German setup, the text beside the opt-in button named the
  recipients, previously recorded milestones and character stats. With sharing off,
  the live feed step disabled the reactions control and explained why. After a reload,
  the revised German live feed introduction fit and distinguished friends-list level-ups
  from shared events. The owner confirmed the settings order with WoW friend tracking
  below the live feed. A German Modern screenshot with the Chronicle category off
  confirmed the pause reason in the settings list and the saved on choice for journey
  recording in its detail pane. The new sharing label fit in the list. Re-enabling the
  category resumed journey recording and kept explicitly disabled friend tracking off.
  In French with Forever bronze, both Welcome channel labels fit. They showed sharing
  and party announcements on with the Chronicle enabled and off with it paused, while
  the two saved preferences were on in Settings. The French paused settings screenshot
  showed the complete pause reason and saved choice; both channel labels also fit in
  English with the Modern skin.
- **Memory in game (2026-11-27, client 1.60.1 build 71139, deDE, 10 of 11 features, developer
  mode on, `/fam report`):** 2960 KB eight seconds after `/reload` without the window, 9158 KB
  after the window had been opened (on 2026-11-26 9263 KB). The mock with the owner's saved data
  estimates about 1.8 MB held before and 9.2 MB with every page and picture (see "Memory" in
  `docs/window.md`); the figure in game also counts garbage not yet collected, and right after a
  login that is the loading itself and the self-test, so the 2960 are not all held. The shared
  paint records and spans since then are checked against the mock only. To tell held memory from
  garbage in game: `/run collectgarbage("collect") UpdateAddOnMemoryUsage()
  print(GetAddOnMemoryUsage("Famulus"))` (not yet tried; the client may refuse it to addons).
- **Bug 2026-11-24 (found and fixed in game, fix confirmed in game):** The window opened without
  content and with almost no text; after a click on "Fellows" everything came back, a
  click on "Chronicle" left the fellows highlighted and cut them off at 600 px. Cause:
  the chapter head with route (`LayRoute` in `UI/Book/Layout.lua`) computed with `head.width`, which only
  the mock knew. The error aborted `Render` after the content area had already been set to book
  width and before the sidebar, header and tabs were labelled. Found via the game's error display
  (see "Testing in game"). After the fix the owner opened the window in game: "Works".
- **First self-test in game on 2026-11-16** (client 1.60.1, build 70938, deDE): 54 checks ok,
  1 warning, 0 failed; no blocked actions, no Lua warnings. Confirmed:
  - The addon loads, the window opens, settings and window position are saved.
  - All 16 features find the API they need.
  - The four TGA textures load (`SetTexture` returns true) and look right in the window
    (screenshot checked).
  - `Texture:SetGradient("VERTICAL", CreateColor(...), CreateColor(...))` works; the
    window frame shows the gradient.
  - Memory: 360 KB with 6 active features and 5 game events.
- **Play session 2026-11-16:** mainly checked the QoL features that have since been removed. What
  holds in general: closing Blizzard's panels from addon code carries a taint risk; the built-in
  history of the chat input (up/down) does not react in Forever; the EventRegistry signal
  `ChatFrame.OnEditBoxFocusLost` fires before Blizzard closes an empty input and resets the
  chat type.
- **Aliases (2026-11-16, checked against the mock only, not yet in game):** category `aliases` with
  three features and the alias list, see "Aliases" below.
- **Aliases in game (2026-11-18):** The alias appears in the normal chat and in Guildy (confirmed).
- **Aliases in online and offline notices (2026-11-25, checked against the mock only, not yet in
  game):** see "Online and offline notices" under "Aliases". Open in game: whether the alias
  shows in "[Name] has come online." for friends and guild members and in "Name has gone
  offline.", and what `/fam test` reports under "online notices".
- **Reactions in the chronicle (2026-11-25, checked against the mock only, not yet in game):**
  see "Reactions" under "Chronicle" and under "Sharing". Seen in game (screenshot from the owner,
  2026-11-25): the reaction at the foot of a friend's card, in the accent; at 15 px the clapping
  hands did not read, reworked since (see "Look" there). Open in game: whether the six icons (since 2026-11-27 also `heart`, `fire`)
  load (`/fam test`, group `media`) and read well at 18 px in the foot of a card, whether the
  game's tooltip on a card looks right, and, with two accounts, whether a reaction arrives at
  once and one to someone offline at their next login. With one account the sample entries
  (`/fam chronicle demo`) show the look: reactions received on the level 40, one given on
  Borin's boss. The button on a friend's card in the live feed: with one account
  `/fam feed test` shows it (it lights up, the card closes, nothing is sent). Tried in game
  (2026-11-25): works. Not yet seen in game: the card closing after a reaction, and clicking it
  in combat. The bar to choose a reaction (2026-11-27, see "A set per kind" under "Chronicle"):
  tried in game with one account (`/fam chronicle demo`, `/fam feed test`), the owner: works.
  Open with two accounts: whether a changed reaction arrives, and that the live feed shows a
  person's reaction to an entry only once.
- **Sound of the live feed (2026-11-25, checked against the mock only, not yet in game):** see
  "Sound" under "Live feed". Open in game: whether `click.ogg` plays after a `/reload`
  (`/fam feed test`), whether it is too loud or too quiet next to the game's sounds.
- **Live feed: waiting, sliding, keeping the last three (2026-11-27, checked against the mock
  only, not yet in game):** see "Sliding in, waiting its turn, keeping the last three" under
  "Live feed". Open in game: whether the cards glide and shrink to rows smoothly (`SetPoint` and
  `SetSize` on every frame for 0.4 s), how the stack's edges and its badge look above the top
  card, whether a resting row (content at 0.6) is still readable. With one account, `/fam feed
  test` shows a burst of five sample cards: the waiting, the stack, the rows and a bundle of
  two; with "Keep cards" on Delayed or Always, the cards stay and rest. A first version (three large cards, the whole card faded
  to 0.72 at rest) was seen in game: the translucent cards took on too much of the accent.
- **Settings tabs (2026-11-25, checked against the mock only, not yet in game):** see "Settings
  tabs" in `docs/window.md`. Open in game: whether the list and the detail scroll by the mouse
  wheel, whether the switch in an entry and the one beside the name react (each has a hit area of
  its own), how pills and chips look, whether long names are cut off cleanly.
- **Time and date format (2026-11-26, checked against the mock only, not yet in game):** see
  "Time and date format" in `docs/window.md`. Open in game: the 12-hour clock in the strips of the
  chronicle's cards and its chapter headings, the two new icons (`/fam test`, group `media`: `clock`,
  `calendar`).
- **Data version (2026-11-26, checked against the mock only, not yet in game):** `FamulusDB` and
  every `FamulusCharDB` carry `dataVersion` (see "Saved data" in AGENTS.md). In game: after the
  first login with this version both files have `dataVersion = 1` and `FamulusDB.journal` is gone
  (`/dump FamulusDB.dataVersion, FamulusCharDB.dataVersion`).
- **Class abilities in the chronicle (2026-11-27, checked against the mock only, not yet in
  game):** see "Class abilities" under "Chronicle". In game: `/fam test`, group `chronicle`,
  names every spell and item ID the client does not know; a druid, paladin or warlock learning
  one of them shows whether the entry and its name come.
- **Milestones from statistics (2026-11-29, first seen in game):** see "Milestones from the
  game's statistics" under "Chronicle". `/fam test` found all 22 statistics; a real milestone
  (25 quests given up) was written and shared. Open: the money milestones with the coin letters
  (check "coins G S K" and the numbers in "milestone statistics"), an emote milestone.
- **News page (2026-12-02, checked against the mock only, not yet in game):** see "What is new"
  in `docs/window.md`. In game: `/run FamulusDB.news.read = nil`, then `/fam news` and its button
  "View"; open: how the pictures look there, whether a row's click and "Got it" behave.
- **Welcome page (2026-11-26, checked against the mock only, not yet in game):** see "Welcome
  page" in `docs/window.md`. To see it again in game: "About" › "Show welcome page"; as a new
  player would, with `/run FamulusDB.welcome = nil` and the four main features off.
- **New window (2026-11-18, checked against the mock only, not yet in game):** see "The
  window" below. The Inter fonts load (see "Font"). Open in game: whether rounded corners, shadows and hairlines look clean, switching
  the colour schemes, the sliding tab marker, gradients and glow effects.
- **Fellows (2026-11-23, checked against the mock only, not yet in game):** its own area,
  see "Fellows" below.
- **Fellows with friends and guild only, cleanup (2026-11-24, checked against the mock
  only, not yet in game):** see "Friends and guild only, cleanup" under "Fellows".
- **New frame and fellows overview (2026-11-24, checked against the mock only, not yet in
  game):** see "The window" and "Fellows". Open in game: ring around the crest (`/fam test`,
  group `media`, check `ring`), class icons (check `class icons`), the page without
  sidebar, the continuous background of header and sidebar. Visible on a screenshot from
  2026-11-24 (sample data): ring with progress and class icon (warrior) on the crest
  in a person's story.
- **Friends, stats and "Your story" (2026-11-24):** Seen in game with the sample data (screenshots from the owner, 2026-11-24):
  tab and rail "Friends", the stats cards, the filter row with "Show all" and "Your
  story" on one line, on the person's card "Set alias" and "In the chronicle"
  side by side, bosses with names as cards of their own, no entries from the chronicle in "Your
  story". Open in game: which way of the boss service (`/fam dev`, `devLog` lines `BOSS`) tells
  a boss in a real group, and whether it delivers the boss name the way the cards show it
  (`BOSS_KILL` does not come in Forever's dungeons, seen 2026-11-29). Also open (issue #146):
  whether `/fam test` finds every boss kill count ("boss kill counts"), and whether a dungeon
  cleared the first time says "for the first time" and a second clear does not.
- **Class icon and character name in the chronicle (2026-11-24, checked against the mock only, not
  yet in game):** see "Class and name" under "Chronicle". Open in game: whether the class icons
  in the rail (30 px) look clean (in the book's strip they are gone since 2026-11-27: at 18 px
  hardly more than a dark speck), whether `className` from the
  friends list in Forever matches `LOCALIZED_CLASS_NAMES_MALE`/`_FEMALE`.
- **Fellows' groups (2026-11-24, checked against the mock only, not yet in game):**
  see "Groups" under "Fellows". Open in game: whether a group stays together across
  `/reload` and disconnects, whether `ZONE_CHANGED_NEW_AREA` delivers a group's zones
  completely, how crests and name plates look in the book.
- **Not yet checked in game:** the remaining aliases (context menu, tooltip, input row in the window),
  in the window the dropdown, the search and scrolling, behaviour in combat (secret values, taint).
- **Self-test 2026-11-19** (client 1.60.1, build 70959, deDE): 80 ok, 3 warnings, 0 failed;
  629 KB with 8 active features and 4 game events.
  - The three Inter fonts do not load (`SetFont` returns false); the window uses the
    game font. Cause (checked via `/run`): the client loads a font file in the background on the
    first `SetFont`; this first call returns false, a later one true. Symlink and
    trimming the files are not the cause (Polestar's untrimmed Inter behaved the same).
    Requesting them at login did not help (self-test 2026-11-24 still false); the explanation
    has been under "Font" since 2026-11-25: the warning was a false alarm, Inter is drawn.
  - The button under Options › AddOns › Famulus closed Blizzard's settings window with
    `SettingsPanel:Close()` from addon code. The game then reported "Famulus wurde blockiert …"
    (German client). Cause: without an argument, `Close` returns to the game menu via
    `TransitionBackOpeningPanel` and in doing so calls the protected `ToggleGameMenu`. Now
    `SettingsPanel:Close(true)` as in FlareUI (Polestar: `HideUIPanel`); confirmed in game (no
    message, Famulus in front). Leaving it open does not work: Famulus
    then sits behind Blizzard's window (both `HIGH`).
  - `devLog` did record the blocks after all (on first reading it was still empty, probably
    read before saving): at 12:13 and 12:15 one `ADDON_ACTION_FORBIDDEN` each for
    `SpellStopCasting()`, `SpellStopTargeting()` and `UNKNOWN()`, at the time of the tests with the
    old `Close()`. Since `Close(true)` no more entries (report 16:39).

## Testing in game

WoW Forever is installed on the development machine: `/Applications/World of Warcraft/_forever_`.
`Interface/AddOns/Famulus` there is a symlink to this repo's `Famulus/` folder, so every
change is in the game after `/reload`. On the Windows machine (since 2026-11-18) the game is
at `D:\Games\World of Warcraft\_forever_`, the repo at `E:\Develop\wow\famulus`;
`Interface\AddOns\Famulus` there is a directory junction to `Famulus\`.

- **An update needs no restart, `/reload` is enough** (checked in game on 2026-11-29, Windows):
  `/reload` reads the `.toc` again (a changed `## Version` shows in `GetAddOnMetadata`), loads a
  Lua file newly listed there and shows a newly added `.tga`. Unlike retail, where addons such as
  DBM and WeakAuras ask for a restart after an update, Famulus therefore has no restart notice.
  Not checked: new fonts and sounds; check that when a release adds one.
- `/fam test` checks against the real client: the API each feature needs, the uncertain spots
  named above (textures, camera zoom, popup names, map, error text globals) and the assumptions from
  "WoW Forever: what you need to know". The report ends up in `FamulusDB.selfTest`.
- `/fam dev` toggles developer mode: the self-test then runs three seconds after every
  login, and blocked actions (`ADDON_ACTION_BLOCKED`/`_FORBIDDEN`) as well as the addon's
  `LUA_WARNING` are collected in `FamulusDB.devLog`. The warning text is the event's only
  payload argument (fixed and checked against the mock on 2026-11-29). Since 2026-11-25 sharing also
  writes every step of the exchange into `FamulusDB.devTrace` (see "Trace" under "Sharing"). Off by
  default, then it costs nothing. Switching it off clears log and trace.
- **Group Finder levels (2026-12-15):** Three deDE snapshots at level 26 on
  build 71346 showed the same 80 activities. Group Finder was already loaded
  before the first measurement. Category 116 returned 40 zone recommendations
  with continent IDs 0/1. Category 2 returned 34 activities across 27 instance
  IDs, including nine Forever additions but no Ragefire Chasm. Replaying these
  74 entries locally matched all 40 zones and 27 instances. The temporary
  command was removed and migration 6 drops its snapshots. In game, check
  Duskwood (18–34), The Barrens (8–30), Winterspring (53–60 after capping)
  and the new dungeons in the editor and on cards.
- **Zone levels (2026-12-15):** On Forever 1.60.1.71346 (deDE),
  `C_Map.GetMapLevels` returned four numeric zeros for all 50 zone maps tested,
  including Duskwood (1431). Both player and pet ranges were zero. The temporary
  developer probe has been removed. The mock also covers positive and secret values.
- **Readiness quests (2026-12-14):** Four snapshots on Forever 1.60.1.71346 (deDE)
  showed the same 25 IDs, eight headings and completion flags through folding and
  travel. In Duskwood the map reported eight of nine quests under its heading.
  In Stormwind the sole map match belonged to Redridge. Use log headings for plans.
  The temporary zone command has been removed. The separate party probe below remains.
  To check with two clients, save Duskwood and The Stockade together with some
  shared and some different quests. Check the two lists, local titles, completion
  updates and withdrawal on switching to open destinations or another character.
- **Quest probe (since 2026-11-29, temporary):** in developer mode the trace also gets lines of
  kind `QUEST`, by unit token and quest ID only: `UNIT_QUEST_LOG_CHANGED` of a party member with
  which of the player's quests it gained or lost (`C_QuestLog.IsUnitOnQuest`, also for a quest the
  player already turned in), whether the member is visible (`UnitIsVisible`) and online; the
  player's own `QUEST_ACCEPTED` and `QUEST_TURNED_IN` with who of the party is on the quest,
  `QUEST_WATCH_UPDATE` and `QUEST_REMOVED`. Question: can the groups (German "Gruppen") list quests done
  together? Open: does the event fire for every bit of a member's progress or only on accepting
  and turning in, and does `IsUnitOnQuest` hold for a member far away or in another zone. Test
  with a second player: accept a quest together, make progress (once close, once apart), turn it
  in one after the other. Remove the probe (`Core/SelfTest.lua`) once the answer is in
  docs/campfire.md.
- **Bug report (since 2026-11-26, issue #47; copying confirmed in game on 2026-11-26):**
  `/fam report` or About › "Copy bug report" runs the self-test quietly (`ns:RunSelfTest(true)`)
  and shows `ns:BugReport()` (`Core/SelfTest.lua`) in a small window of its own (`UI/Window/Report.lua`,
  strata `DIALOG`, built on first use, no global name): a multi-line edit box with the text
  selected, so the player copies it with Ctrl+C (`CopyToClipboard` is protected). Typing changes
  nothing, a click selects it all again, Escape closes it. The text, in English for whoever
  reads the issue: version, client, languages, data version, profile, developer mode; which
  features run, are off or cannot run, areas switched off; idle cost; with sharing on its counts
  (`sharing.Status()`: linked, online, waiting messages); the self-test (failures first, at most
  40 checks that are not ok); in developer mode the whole `devLog` and the newest 80 lines of the
  trace. No names (the log and trace hold tags only), and no "|", which an edit box takes as the
  start of a code. Without developer mode the window's hint asks to turn it on and repeat the
  problem. The GitHub issue form `.github/ISSUE_TEMPLATE/bug_report.yml` has a field for the
  text. Open: the sentence on CurseForge and the website (issues #49 and #50). Players without a
  GitHub account can paste it into a comment on CurseForge. In game (2026-11-26, deDE): the
  window opens and Ctrl+C copies the whole text; the owner's first report showed 9263 KB of
  memory and guildyAliases as a failed check, because the regular Guildy (then without the API) had replaced the fork
  (see "guildyAliases" in docs/aliases.md; since then no failure). Not seen yet: how a long text
  (developer mode with a full trace) scrolls.
- At startup the game sets all files in the addon folder to mode 777, and through the symlink
  also in the repo. That is why `git config core.fileMode false` is set locally here; set it again
  after a fresh clone, otherwise all files show up as changed.
- The game only writes the data to disk on `/reload` or on logout. After that
  `luajit tools/read_selftest.lua` reads the report (with `--all` also the passed checks), the
  `devLog` and the trace. On the Windows machine pass the game folder:
  `luajit tools/read_selftest.lua "D:/Games/World of Warcraft/_forever_"`. Until 2026-11-25 the
  tool found nothing on Windows (it ran `ls` and `grep` through `cmd.exe`); now PowerShell finds
  the newest file there and `findstr` the client logs.
- Course of a round: the owner starts the game, logs in and does `/reload`; the
  assistant reads the report. The assistant cannot operate the game itself, and automating input
  into the game is off limits (terms of use).
- Lua errors are written by Blizzard's error handling via `C_Log.LogErrorMessage` to the client logs
  under `_forever_/Logs/`; which file is not yet confirmed. `AddLuaErrorHandler` is only for
  secure code (`assert(issecure())`), we do not replace `seterrorhandler`.
- **Lua errors are only visible in game with `/console scriptErrors 1`** (then `/reload`). On the
  Windows machine the display was off (no `scriptErrors` in `WTF/Config.wtf`), and the bug from
  2026-11-24 was in no file under `Logs/`. If the window looks half built, ask about this
  first; the message with stack and line then appears as a window in game.
- **BugGrabber and BugSack** are installed on the Windows machine (as of 2026-11-24, plus
  `scriptErrors 1` in `WTF/Account/<account>/config-cache.wtf`). They catch Lua errors before
  the game shows them as a window; in game only BugSack then reports. The errors are saved
  after `/reload` in `SavedVariables/!BugGrabber.lua` (`BugGrabberDB.errors`, with stack).
  Look there first before ruling out an error.
- Screenshots of the game are in `_forever_/Screenshots/` and are the basis for
  layout work.
- What the self-test does not cover: whether the chronicle records the right events and whether
  sharing between players arrives. Only playing itself shows that (for sharing, with two
  accounts).
