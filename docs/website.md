# Website

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

The owner's request (2026-11-23): a website for the addon, modern, minimalist but stylish, dark
with light text, showing the features as well as possible, with modern effects such as parallax;
as background, artwork from WoW or generated artwork. The first version (2026-11-24) is in
`website/`. Structure, texts and look are the assistant's decisions and not yet confirmed by the
owner.

- **Technology:** a static page without a build step and without libraries: `index.html`,
  `styles.css`, `i18n/` (texts, one file per language), `scene.js` (landscape, parallax), `main.js` (language,
  demos), `legal.html` with `legal.js` (privacy, copyright), `pick.js` (the dropdown for scene
  and language, on both pages), `assets/` (logo as SVG from the outlines in `tools/make_media.py`; Commissioner copied from
  `Famulus/Media/Fonts`, including its licence; Inter until 2026-11-30). The page makes no requests to third-party
  servers (no web fonts, no tracking). Preview: `python3 -m http.server 4173 --directory website`
  (as `website` in `.claude/launch.json`). The Windows machine has no `python3`; there
  `website-node` in the same file starts a small Node server without packages (since
  2026-11-24).
- **Fade-in only for heads (2026-11-30, the owner picked it from the list of what still looked
  generic, then chose "only the sections' heads" of three ways):** the hero's words, buttons and
  facts and the window below them fade in on loading, and each section's head (area line,
  title, lead) when scrolled to (`.reveal`, one after another by `--i`). Demos, the book's
  chapters and cards, points, steps and help stand there at once; before, they faded in too
  (the cards sliding in from the side), and a fast scroll showed half-empty sections. Checked
  at 1440 px: a section jumped to shows its demo at once while its head fades in, no console
  messages.
- **Sharp corners and Commissioner (2026-11-30, with the addon):** every `border-radius` is 0
  except circles (`50%`) and `inherit`; the small glowing dots are square too since the same
  day, as in the addon (the hero's mark, the book's line, the live feed card's head, the chosen
  menu entry, the footer's version), while avatars, crests, sparks and snow stay round; the text is Commissioner instead of Inter. Headings stay
  Commissioner: the addon's Friz Quadrata is Blizzard's and not ours to put on a web page. The
  rebuilt window's outline is the darker accent, as in the addon
  (`color-mix(in srgb, var(--accent) 62%, #000)`). The pictures for CurseForge and Wago
  (`tools/make_curseforge_art.js`) have square frames, heads and icon tiles too; the tool sets
  its own `border-radius` and does not take it from the page. Checked at 1440 px in all five
  languages (title on two lines, fact chips on one row) and at 375 px; no horizontal scrolling,
  no console messages.
- **Section heads without the landing-page template (2026-11-30, the owner's request to look
  less like AI slop; the assistant's design, not yet seen by the owner):** no numbered eyebrow
  ("01 —— CHRONICLE") any more. A section of one of the addon's parts names it as the window's
  sidebar does (`.area`: its icon on a tile, then its name; the live feed takes `#i-bell`, the
  addon's icon for it); Screenshots, Installation and Help have no label. The titles are Commissioner
  at weight 500 (before 600, tighter) and tell a moment from the demo below them instead of a
  slogan (the chronicle's book font for them was tried the same day; the owner did not like it): "Yesterday: Uldaman, three deaths, one Archaedas." (the book's yesterday),
  "Nine bosses with Lena, seven with Jonas." (the tiles), "Across the map, Lena just learned to
  ride." (before: "Your adventures, chapter by chapter.", "Remember who was there.", "Be there
  when it happens."). Change the sample data and these titles together. The live feed's head
  has two columns (`.section__head--split`), so not every section opens alike. The three points
  below a demo are rows (title on the left, text on the right) instead of three
  columns with an accent stub. `.eyebrow__num` stays in `styles.css` only for
  `tools/make_curseforge_art.js`, whose heads still carry the numbered eyebrow. Checked at 1440, 1024 and
  375 px in all five languages: the feed's title takes three lines at 1440 px in every language
  but English, no horizontal scrolling, no console messages.
- **The look follows the addon:** the brightness ladder and the colour schemes from
  `UI/Theme.lua` as CSS variables (`--h`, `--s`, `--accent`, `--accent2`), accent and glow only for
  "active / here", grain, embers. All colours, including those of the landscape, hang on these
  variables; the scheme comes with the world of the header (see "Worlds of the header"), Lemon
  for the moonlit night. The page remembers the language and the scene of the header in the browser
  (`localStorage`: `famulus-lang`, `famulus-scene`). Not in a cookie (the owner asked whether
  a cookie would be best; the assistant's decision): the privacy policy promises no cookies, and
  a cookie would go to GitHub with every request, while local storage stays on the device.
- **"Under the hood" removed (2026-11-24, the owner's decision: "Not important for now"):** the
  section with the numbers (0 game events, 0 lines per frame, 0 libraries, 2 languages), the four
  principles and the choice of the five colour schemes, together with its entry in the
  navigation. With it, the other four colour schemes have disappeared from the page
  (`:root[data-scheme]` in `styles.css`, `setScheme` in `main.js`); the page does not need a
  colour scheme choice (owner, 2026-11-24). For reference: Git history up to commit `a750f8d`.
  Do not build it back in without asking. The schemes themselves are back since 2026-11-27,
  one per world of the header, still without a choice of their own (see "Worlds of the
  header").
- **The artwork is generated, not from Blizzard** (the assistant's decision): `scene.js`
  draws a night landscape of mountain ranges, forests, two moons and a camp by the fire
  (see "Campfire in the header") as SVG layers, from a fixed seed, so it is the same on every
  visit. Reasons: Blizzard's artwork is protected by
  copyright, and a landscape of our own follows the colour scheme. Parallax: layers with
  `data-depth` follow scrolling and the mouse pointer (drawing happens only on change and only
  while the header is visible), elements with `data-parallax` drift while scrolling. Since
  2026-11-30 the scroll part (layers and the hero's text) is a CSS scroll-driven animation
  (`hero-depth`, `hero-copy` on `translate`, `--depth` and `--hero-h` set by `scene.js`) where the
  browser has `animation-timeline: scroll()`; the pointer stays in `transform`, scroll events only
  in browsers without it (Firefox). Driven from scroll events it stuttered on the owner's iPhone
  while the header was in view: iOS scrolls outside the page's thread, so the layers lagged
  behind (Safari runs scroll-driven animations with the scroll since 26.3/26.4). Checked in
  Chromium: the same offsets as before at 375 and 1024 px; not yet seen on an iPhone. The embers
  are CSS animations. `prefers-reduced-motion` switches off all motion.
- **Structure (since 2026-11-24, aliases last, see "Requirements"):** header (landscape, live
  feed cards beside the title) → the addon's window as a screenshot (see "Window in the header") →
  01 Chronicle (the picture book with the tabs Everyone, My journey, Friends) →
  02 Campfire → 03 Live feed (can be triggered, position can be moved) → 04 Aliases (the
  window rebuilt and usable, below it chat and tooltip "in game") → 05 Screenshots ("What Famulus
  looks like in the game", since 2026-11-27, see "Gallery") → 06 Installation → 07 Help (see
  "Help") → footer (see "Footer and legal page"). A tinted background (`section--tinted`:
  Campfire, Aliases, Screenshots, Installation) alternates with the plain ground; the
  screenshots are tinted since 2026-12-01 (the owner: it needs a change of ground and the
  light like the others), so they and the installation follow each other tinted, which works
  because a tinted ground runs out into the plain one at 70 %. Since 2026-11-30 (the
  owner's idea, seen by the owner: "sieht richtig gut aus") only a tinted section has light: a
  soft half circle of the accent hanging from its top edge, where the ground changes
  (`.section--tinted::before`, 8 % accent, at most 560 px deep); the round glows that drifted
  behind five sections (`.glow`, `data-parallax`) are gone from the main page, only
  `legal.html` keeps one. The change from the hero to the first section has only the hairline,
  across the page behind the window's screenshot (`.shot::after`, at the hero's foot, `--lift`
  below the window's top); a half circle there was tried and taken back. Tried and rejected the
  same day: the area's icon as a large engraved
  relief and as an emblem plate beside the head, and a breathing two-light glow. The campfire of the foot (`section--last`,
  `#scene-foot`) stands behind the last section, since 2026-11-27 the help instead of the
  installation. The skip link and "What it does" lead to the chronicle (the arrow in the
  header has been gone since the window in the header).
  Before: 01 Aliases, 02 Chronicle, 03 Fellows, 04 Live feed. The demos show invented
  people and the samples from `/fam chronicle demo`, with our own drawings instead of
  game icons. An alias from the aliases demo also appears in the picture book, in the
  live feed banners and in the fellows.
- **Campfire section (2026-11-24, the owner's request; structure, texts and data decided by the
  assistant, not yet seen by the owner):** Like the tab "Fellows" in the addon
  (`UI/Fellows.lua`), but without a window frame, so that the section does not depend on the
  rebuilt window: three tiles "Closest fellows" (rank, crest with ring, name in the
  book font, bond, numbers, footer), below them "Everyone else" with a choice of
  sort order and a list. A click opens "Your story": on the left the profile card with the ladder
  of the bond, on the right the book of the days together ("Together on the road", bosses, "You
  are now …", "Met"). `main.js` computes tiers and milestones like
  `FellowService.Tier` and `Milestones`. The crest shows the initial in the
  class colour instead of a class icon (no graphics from Blizzard). "Set alias"
  fills in the aliases window, "In the chronicle" (only for Mira and Borin, who have entries)
  filters the chronicle's book. The people: Mira, Borin, Kaelric (Papa) and Yorick
  from the page, plus Lysa and Ena from `/fam fellows demo`; times and days match the page's
  chronicle. Difference from the addon: the card says "last …" only once (in the addon it is
  under the name and once more at the bottom).
- **Adapted to the new window structure (2026-11-24, the owner's request; the details of the
  implementation were decided by the assistant, not yet seen by the owner):**
  - **Window:** as in the addon, a header with the logo, the three areas as tabs with a counter
    (Chronicle, Campfire, Aliases; only Aliases usable), "Settings" and "About" on the
    right; sidebar with search, name and description of the aliases, master switch, the
    sub-areas "Names" and "Settings" and "x of 10 active"; in the content the title of the
    sub-area and "Reset" with a confirmation (only on "Settings"). Because the header needs width,
    the window spans the full page width and the game view (chat on the left, tooltip on the
    right) sits as a strip below it, no longer beside it. Narrower: below 1080 px only icons for
    "Settings" and "About", below 900 px one column (sidebar as a strip below the header), below
    680 px only the selected area with its name. The limits 900 and 680 are chosen so that the
    header fits into the window in English and German (measured 2026-11-24).
  - **The window lagged behind the addon (2026-11-24 to 2026-11-27):** it showed the
    intermediate state with tabs in the header, master switch in the sidebar and "x of 10
    active"; the owner's decision then: only catch up once the window in the addon has settled.
    Caught up on 2026-11-27 (the owner: go on with the steps of #50), see "Aliases window"
    below.
  - **Chronicle:** chapter head on one line, repetitions bundled (for that, yesterday's sample
    data has three deaths in Uldaman and two levels for Borin), beside it the rail as in the
    addon (Everyone: week and friends; My journey: week and professions; Friends:
    stats). A click on a friend filters the book, in one column as in the addon (`.is-single`); My journey and "Your story" read in one column too (since 2026-11-29). Below 980 px the rail sits between the
    tabs and the book. The chapter head is built as in the addon (`TitleChapter`) from the shown
    events (`chapterHead` in `main.js`): zone of the most events, levels only from your own.
- **Review 2026-11-24** (a pass in the browser and in the code, released by the owner to be
  worked through): fixed are the chapter heads when filtering, two wordings for the same
  find, contradictory sample data (Mira was already 40 yesterday; the level in the live feed
  banner now belongs to Kaelric), the principle "Errors stay small" (only an error while
  enabling switches a feature off) and step 2 of the installation (restart instead of `/reload`,
  because a new addon folder might otherwise not be found; not checked in game, the README has
  said the same since 2026-11-24). Also: live feed banners and embers only run while they are
  visible; "reduced motion" also takes effect when it is switched on only during the visit; tabs
  with arrow keys; focus stays when deleting an alias and on "Show all"; the position of the
  live feed banner can be moved with the arrow keys; triggered banners are read
  aloud (`#feed-said`); `color-scheme: dark`. Left open (taste, not changed):
  336 px spacing between two sections.
- **Campfire in the header (2026-11-24, the owner's request):** Forever has a new
  game element: players sit down together at a campfire and get buffs. That is now the
  motif of the header image, in the previous style (drawn, not a screenshot). Out of four variants
  ("Distant embers", "By the fire", "Against the moon", "By the lake") the owner chose
  **"Against the moon"**: a group on a hilltop as a silhouette against a large moon. The other
  three and the switcher bar were removed again (never committed). The owner's criticism of the first
  version: too little WoW character, too little flora and fauna, the figures looked like
  jointed mannequins (they were built from joints with strokes of equal thickness). Reworked; the
  details of the implementation were decided by the assistant, the owner has seen them and had
  them committed (2026-11-24):
  - **Figures** are drawn silhouettes made of parts (`FIGURES` in `scene.js`: smooth
    outlines, tapering limbs, heads in profile): a group of four with a pet,
    recognisable by their gear, not by their race, so that no faction is left out (Horde and
    Alliance do not play together in Forever). Mage (pointed hat, beard, staff with a glowing
    crystal, standing), warrior (horned helmet, spiked pauldron, beard, tankard towards the fire,
    axe in the ground), huntress (long ears, hair, bow and quiver on her back) with a wolf,
    rogue (hood, cloak). **Tent, horse and stag removed (2026-11-27, the owner: "then it looks a
    little calmer")**; their drawings are in the Git history up to commit `1bd2635`.
  - **Level campsite (the owner's criticism):** Tent and horse stood tilted on the slope. The
    hilltop is exactly level between `plateau.from` and `plateau.to` and only rounds off after
    that (`edge`). Everything that stands there must stay within this range.
  - **Flora and fauna:** an old broadleaf tree next to the moon, with an owl with glowing eyes
    sitting on its branch. **The owl blinks** (the owner's request, 2026-11-25: both eyes, not a
    wink with one; the rhythm is the assistant's decision): both eyes shut to a slit of light for
    about a third of a second, in a 12-second cycle once and, about 6 seconds later, twice in a
    row (`.blink` in `styles.css`; in `scene.js` a `glow` can carry a class as its fifth field).
    The first blink comes about 2.5 seconds after loading; it pauses with the other motion while
    the header is out of sight. Checked in headless Chrome at 1440 and 375 px (open, single blink,
    both blinks of the double; off with reduced motion).
    Broadleaf trees between the pines (`trees.broad`), bushes (`bushes`),
    tufts of grass (`grass`), bats flying across the moon, fireflies.
    Two moons, a large white one and a small blue one, as on Azeroth.
  - **Fire:** the logo's flame, flickering via CSS; highlight edge on the figures towards the fire.
    Motion only via CSS (flame, bats, fireflies, embers), `prefers-reduced-motion`
    stops everything.
  - **Narrow screens** (one column, up to 980 px): The drawing becomes smaller, sits below
    the text (its own space, `padding-bottom` on the header) and is shifted so that the camp is
    centred (`FamulusScene.pan`). Otherwise it lay off to the right and the moon behind the
    buttons.
  - **Live feed cards above the moon (since 2026-11-27, the owner's request):** in the hero's
    second column (`.hero__feed`), top-aligned with the title, the cards left-aligned as in the
    game (centred they looked wrong to the owner) in a box of 340 px (the widest card) in the
    middle of the column; the stack grows down towards the moon. The column's middle lies about
    over the moon's
    (measured at 1440 × 900: 1058 against 1063 px; three cards end at about 346, the moon
    starts at 375; at 1280 × 720 the third card touches the moon's top). Hidden in one column
    (up to 980 px). From 2026-11-24 to 2026-11-27 they lay over the window's screenshot, where
    they looked out of place.
  - Checked in the built-in browser and with headless Chrome at 375, 768, 1280, 1440 and
    1920 px width, German and English; no messages in the console. Not checked: Safari,
    Firefox, real mobile devices.
- **Worlds of the header (2026-11-27, the owner's request: more fantasy, "keep them all", a
  small switcher, a world by chance on every visit; motifs and drawings the assistant's
  decisions):** five worlds around the same camp (`WORLDS` in `main.js`): `night` (the moonlit
  night above), `arcane` (a wizard's tower beside the moon with lit windows and a beam,
  floating islands with a waterfall, violet northern lights), `dusk` (a setting sun instead
  of the moon, a castle with pennants, clouds lit from below, a dragon gliding across, a
  waterfall far off on the left), `forest` (a world tree on the horizon, a moonwell with a
  beam, glowing mushrooms, wisps instead of fireflies, mist) and `frost` (snowy peaks, green
  northern lights, a mountain hold with braziers, snow falling). The camp, the oak with the
  owl and the moon's place stay, so the live feed cards above the moon fit every world.
  - **The owner's corrections after the first look (2026-11-27):** the castle and the hold
    floated in the air; they now stand on a rock that reaches far down (any slope), filled with
    the ridge's own haze (a gradient per figure in its own units, so the rock runs into the
    slope without a seam), the castle lower and larger. The tower's ring of runes is gone; its
    three top windows flash instead, each in a rhythm of its own, now and then with a burst of
    light in the chamber ("as if a circle of mages cast spells there"; `.spell` in
    `styles.css`, a `lit` can carry a class as its fifth field). The northern lights showed hard
    horizontal lines on wide windows, mostly just after loading: the drawing's top is cut
    there, and while a curtain swayed (`scaleY` below 1) or the parallax moved it down, the cut
    edge of its `<svg>` came into view. The sky's sheets now draw past their box
    (`.world .ridge { overflow: visible }`). Later the same day: the world tree showed the
    lower edge of its foot where the ridge fell away beside the trunk; a giant now stands
    where the ground under its foot is lowest, and foot and roots reach far below it.
  - **Drawing:** the parts are in `scene.js`: `FIGURES` `tower`, `keep`, `hold`, `isle`,
    `rock`, `cascade`, `shrooms`, `well`; trees `ancient` and `worldtree` (`giants` in
    `trees`); on a ridge `cast` (now with its lights), `float` (bobbing), `mist`, `snow`
    (snowcaps); in the sky `aurora` and `clouds` (sheets between the moon and the ridges);
    `dragons` beside `bats` in `moon()`; `snow()` for snowfall. Lights of figures: `fire`
    (`--fire`, `--fire2`) or `magic` (`--magic`, `--magic2`, per world). Tone 5 stays `--bg`,
    so every world runs into the page. Motion only via CSS, paused with the header out of
    sight, off with reduced motion (snowfall hidden then, like the embers).
  - **Colours per world (2026-11-27, the owner's request: "the accent changes with the
    scene", no choice of its own; the pairs proposed by the assistant, Sunset and Frost peaks
    swapped by the owner):** the world's key
    stands on the root (`:root[data-world]` in `styles.css`) and brings one of the addon's five
    schemes (`accents` in `UI/Theme.lua`: `--h`, `--s`, `--accent`, `--accent2`,
    `--on-accent`) together with its sky and ridges, so the whole page follows: buttons,
    title, demos, cards, the foot and the small scenes in the demos. Night: Lemon; Arcane
    tower: Lilac; Sunset: Rose (as its clouds lit from below); World tree: Mint; Frost peaks:
    Amber (warm against the cold, as the braziers). **The fire keeps its own colours**
    (`--fire`, `--fire2`, Lemon's pair; Amber's in the sunset and the frost): the campfire, sparks, the
    glow, lit windows, braziers, fireflies and the moon's warmth would otherwise burn green
    in Mint or pink in Rose. The small blue moon follows the scheme's hue (`--moon-blue`, as
    `moonBlue` in the addon). The script in the head of `index.html` settles the world before
    the first paint (`?world=`, `famulus-scene` or chance; its list of keys must match
    `WORLDS`), otherwise the page would show Lemon for a moment; `legal.html` takes the
    remembered world's colours the same way, without one Lemon. The window's screenshot below
    the header follows the scheme too (see "Window in the header"); the gallery stays Lemon.
  - **Choice:** a world picked by the reader is remembered like the language
    (`famulus-scene`, the owner's request); without one, a world by chance on every visit
    (`Math.random`). `?world=<key>` shows one without changing what is remembered (for links
    and screenshots). The switcher is a button in the navigation, left of the language (the
    owner's request; at first it was a row of dots below the fact chips): the shown world's
    small picture (sky, moon or sun, hill in its colours; `.worlds__dot--<key>`) and a chevron.
    It opens a menu: first "Random" (`world_random`, five skies as slices; it
    forgets the remembered world and shows another one by chance; the assistant's addition, so
    that the chance can come back), below a line the five worlds, picture and name. The chosen
    entry carries a glowing dot at its end. The button's name and title say "Scene: <world>".
    Names `world_<key>`, menu `world_pick`. Switching fades the scene out, draws the new world
    and fades it in (0.3 s; at once with reduced motion), then finds the sparks and the
    parallax layers anew (`parallax()` returns `refresh`).
  - **The dropdown (`pick.js`, `.pick` in `styles.css`)** serves the scene and, since the same
    day, the language on both pages (the owner's request; before, the language was two buttons
    "DE" and "EN" side by side). A menu button with `menuitemradio`: it opens on the chosen
    entry, arrow keys, Home and End move, Escape closes and returns to the button, Tab or a click
    elsewhere closes it. The language's button shows the code ("DE"), the menu the codes and
    the languages' own names (Deutsch, English; since the same day also Español, Français,
    Italiano, see "Languages"); its name says "Language: <name>".
  - The foot (`#scene-foot`) and the small scenes of the demos take the world's colours but
    keep their own drawing (no tower or northern lights there). Since 2026-11-30 the live
    feed's demo (`#scene-feed`, `FEED_SCENE` in `main.js`) is a scene of its own instead of
    plain ridges with grey placeholder boxes where a unit frame, the minimap and the action bar
    would be (`.hud`, gone; the owner picked it from the list of what still looked generic):
    a keep with lit windows on a far ridge at the left, and on a hill at the right a hunter
    kneeling with her wolf, looking towards it, while a friend's card comes in over the scene.
    No camp, which stays the hero's. On a phone the drawing is cut to its middle, so only the
    ridges show there. Checked at 1440 px (night, dusk) and 375 px, no console messages. The foot's fire shows
    no flame, only its light behind the hill and its sparks, so there `--fire` and `--fire2`
    are the accent (`.scene--foot` in `styles.css`; until then a yellow glow stood in every
    world, the owner noticed).
  - Checked in the built-in browser at 1440, 1024 and 375 px and with headless Chrome at 1440,
    1900 and 1920, English and German: every world with its scheme (header, demos, foot); the
    menu by click, arrow keys, End, Escape and a click outside; the names after a change of
    language; a picked world and language come back after reloading, "Random"
    removes `famulus-scene`; the accent changes with a switch; the language menu and the
    remembered world's colours on the legal page; at 375 px both menus stay on screen; no
    horizontal scrolling, no console messages. Not checked: reduced motion, Safari, Firefox,
    real phones.
- **Window in the header (2026-11-24, the owner's request, modelled on polestar.guide):**
  Below the campfire there is a screenshot of the addon window (`figure.shot`, first element in
  `<main>`). It reaches up into the header from below (below 980 px only 40 px, because there the
  camp sits below the text) and fades out towards the bottom (mask on `.shot__frame`).
  - **Pulled higher (2026-11-24, the owner's request):** The header text sits at the top,
    72 px below the navigation (`padding-top: 140px`), instead of centred (before about 65 px at
    1440 × 900; 36 px was too little for the owner). The window reaches as far into the header as
    `--lift` says (`clamp(150px, 22svh, 240px)`); the text keeps `--lift` plus 40 px
    free below it, so that the window never covers it. The owner did not want the background
    touched. Measured at 1440 × 900: in both languages the window starts at 702
    instead of 756 px, at 1920 × 1080 at 842 instead of 912 px. 60 to 95 px remain to the fire.
  - **The title has two lines in every language** (the owner's requirement, 2026-11-24). The
    line break is in the text (`<br>` in `hero_title`: "For everyone / you play with.", German
    "Für alle, mit denen / du spielst."; before the `<br>` there is a space, otherwise screen
    readers read "denendu"), and the font shrinks until the longer line fits into the
    text column: `font-size: min(<as before>, var(--title-fit))`, with `--title-fit` per
    language in container units (`cqi`, the text column is the container): English 15.5cqi
    (never applies, the lines fit anyway), German 11.9cqi ("Für alle, mit denen" is 8.2 em
    wide), Spanish 13.8cqi ("juegan contigo." 7.0 em), French 10.6cqi ("avec qui vous jouez."
    9.1 em, so French is the smallest: 68 px at 1440 × 900), Italian 14.8cqi ("con cui
    giochi." 6.5 em). A new title or a new language needs its own value, about 97 divided
    by the width of the longer line in em. Before, the German title broke onto
    three lines at 1440 px and stretched the header to 941 px. Checked from 320 to 1920 px width
    in both languages: two lines, nothing overflows. German is smaller as a result (76 instead of
    90 px at 1440 × 900, 40 instead of 43 px on a phone).
  - **Hero lead (`hero_lead`, since 2026-11-27):** the core of Famulus, not its features: it
    takes up what WoW Forever is about, spending time in Azeroth together. Since the copy pass of
    2026-11-29 it tells a scene ("One quick dungeon, you said. Hours later, you're still talking
    around the campfire. Famulus is for those nights in Azeroth."). The sections below show the
    features; a copy pass should not turn the lead back into a feature list. The meta description
    no longer repeats the lead; it names the three areas.
  - **Copy pass (2026-11-29, the owner's request, with the skills `copy-editing` and
    `ux-writing`):** all five languages, `legal.html` included; shorter sentences, buttons and hints
    say what happens. The last fact chip (`fact_free`, before 2026-11-30 `fact_libs`, "Share with
    friends") says "Free download"; longer wordings such as "Free on CurseForge and Wago" break the
    chips onto two rows at 1024 px in every language. Feature names stay the
    addon's; the demo's descriptions of the alias features are the page's own shorter texts.
  - **Screenshot instead of a rebuild** (the assistant's recommendation, chosen by the owner): It
    is the real addon, and an image is quickly swapped while the window is still changing;
    Polestar shows screenshots there too. Consequence: game icons and the game's book font
    are visible in the image; until then the page showed no graphics from Blizzard.
  - **Chronicle screenshots in the header and Modern preview.** Each colour scheme has
    two widths, `assets/shots/window-<lemon|lilac|rose|mint|amber>-<1180|1593>.webp`.
    Since 2026-12-14 the German page uses `window-de-<scheme>-<width>.webp`.
    Other languages use the English captures. The gallery stays in English and Lemon.
    The scheme comes from
    `--shot` of the world (`:root[data-world]` in `styles.css`). A small script right behind
    the `<img>` in `index.html` sets its `srcset`, so that only the shown world's picture is
    loaded. The script sets the initial language from `?lang=`, the saved language or English,
    in that order. On a change of world or language, `showShot()` in `main.js` decodes
    the next picture before swapping it in. Without scripts a `<noscript>` shows English Lemon.
  - **Current captures (2026-12-14).** The owner's 3840 × 2160 screenshots show the window
    without its old header (`window-without-header`, PR #215). Use `WoWScrnShot_121426_<time>.jpg`
    with `tools/make_shot.js`, widths `1180 1593`. Modern crops are 1770 × 1095 at (1044, 347).
    Chronicle › Friends in Lemon, Mint, Rose, Lilac and Amber respectively comes from
    `163758`, `163754`, `163748`, `163742`, `163734` in English and
    `163346`, `163355`, `163404`, `163336`, `163413` in German.
    Forever bronze (Everyone, `163816`) includes the metal frame, 1778 × 1137 at (1040, 310).
    Groups `163836`, Fellows `163849`, Arisa's story `163915`, Aliases `163937` and
    Welcome `163946` complete the set. The feed keeps its 2026-11-30 capture.
    These show real characters and aliases. Some game names are German even in the English
    UI. The long third chapter title in Groups is clipped in the game itself.
    The framed screenshots for both project descriptions use the English set.
    For the separate gallery uploads see [gallery.md](curseforge/gallery.md).
  - **Producing it:** `node tools/make_shot.js <screenshot> <x> <y> <width> <height>
    website/assets/shots/window-<scheme>` cuts out the window from its outer hairline
    and writes WebP at full width and at 1180; headless Chrome decodes, scales and
    encodes, otherwise only Node is needed. The edges can be found at the hairline (brightness
    about 48 against 10 to 20 next to it; on the Windows machine measured via PowerShell with
    `System.Drawing`). Capture in 4K, then the window is about 1770 px wide.
  - **For the capture:** client and Famulus in English (otherwise item and class names stay
    German, see "Sample entries"), then `/fam chronicle demo` and
    `/fam fellows demo`.
  - **Earlier captures (2026-11-30, sample data only):** the owner's saved data
    was backed up (`_forever_/WTF/Famulus-Sicherung-2026-11-30/`) and removed, so the window
    held only `/fam chronicle demo` and `/fam fellows demo` (the rail's friends and "Online now"
    still read the real friends list). Screenshots `WoWScrnShot_113026_1042xx`–`1043xx`, 3840 ×
    2160, English, Lemon, the window at 90 %: 1593 × 986 at x 1131, y 356 in all of them
    (hairline measured with `System.Drawing`). **Every picture is now 1593 and 1180 wide, never
    scaled up** (`<name>-1593.webp`, `1593w`; before `-1770`): `104251` → `window-lemon`,
    `104228` → `welcome`, `104259` → `fellows`, `104311` → `story`, `104323` → `groups`;
    `104745` (`/fam feed test` over the park in Stormwind: Mira's card above two rows, the
    player's own character below) → `feed`, 2068 × 1280 at x 894, y 120, chat, quests, minimap
    and player frame outside (its alt text `sh_feed_alt` rewritten in all five languages). The
    old ones not yet taken again were scaled down from 1770 to 1593. **The window below the
    hero is shown at 1062 px** (`.shot`, its `sizes`; before 1180), so at a screen scale of
    150 % it stands at its own 1593 pixels, not enlarged (the owner: it looked zoomed and soft).
    `make_curseforge_art.js` reads the 1593 pictures (`SHOT_WIDTH`; the feed's crop anew);
    `make_shot.js` reads WebP too. `105653` (Settings › Aliases, "Aliases in chat" with its
    picture, two aliases set by hand for the sidebar's count) → `aliases`. The header in all five
    schemes, Chronicle › Friends without the sparks (`general.embers` off): `105746` Lemon,
    `105755` Mint, `105800` Rose, `105805` Lilac, `105810` Amber → `window-<scheme>` (they
    replace `104251`). Real friends' entries in it (Stray Blackthorn, Deethra Leuchtmoos, "via
    Rhodea Glimmerhut") name their zones in German, as the friends' clients wrote them.
    The pictures for CurseForge and Wago are drawn anew from them, with square frames and heads;
    the heads keep the numbered eyebrow.
    **The welcome page again (2026-12-01, its start laid out like a step):**
    `WoWScrnShot_120126_181315` (English, Lemon, Modern, the chronicle chosen; the book's
    picture names the owner's character), 1593 × 986 at x 1158, y 385 →
    `welcome`, its alt text `sh_welcome_alt` rewritten in all five languages, and only
    `shot-welcome` redrawn for CurseForge and Wago (`make_curseforge_art.js <dir> shot-welcome`;
    the banner comes out a little different on every run, so it is left alone).
    **Updated on 2026-12-04:** `WoWScrnShot_120426_154915` (English, Lemon, Modern, Chronicle
    preview) shows the guild introduction and the separate channel statuses and actions.
    Crop: 1770 × 1095 at x 826, y 306. Checked the 1180 and 1593 website variants in Chrome
    and regenerated `shot-welcome` for CurseForge and Wago.
    **Forever bronze (2026-12-01, the window's second look, see "Skins" in docs/window.md; the
    owner chose the chronicle over the welcome page):** `WoWScrnShot_120126_181201` (English,
    Chronicle › Everyone, real friends and their German zone names as their clients wrote
    them) → `bronze`, shown in the section "Looks" (see there). The metal frame reaches past
    the Modern window: 1601 × 1023 at x 1154, y 352 with its dark outline, the close button
    inside it; cut there, 1593 × 1018 and 1180 × 754. A first cut kept 26 px of the game world
    left and right for the others' 1593 : 986; the owner found the strips ugly. CurseForge and
    Wago: a paragraph "Forever bronze" and `shot-bronze` below the welcome page in "Getting
    started".
  - **State (since 2026-11-27, evening):** Chronicle › Everyone in the five schemes, from the
    owner's screenshots on Windows (`_forever_/Screenshots/WoWScrnShot_112726_1845xx.jpg`,
    3840 × 2160: `184543` Lemon, `184615` Mint, `184622` Rose, `184629` Lilac, `184641` Amber;
    `184605` is a second Lemon). The window is 1770 × 1095 at x 1077, y 474 in all of them
    (hairline measured with `System.Drawing`), written at 1770 and 1180. Visible in it: the
    owner's character "Kip Blütensturm", "This evening" and "Yesterday evening", and **real
    data, not samples**: friends with their character names in the rail and on the cards
    (Ori Schattenflut, Rhodea …, Arisa Werkatz and others). The owner: the names may stand on
    the public page (2026-11-27). New views for the page are still taken after
    `/fam chronicle demo` unless the owner says otherwise. Before: one Lemon picture from the Mac
    (`Bildschirmfoto 2026-11-27 um 15.35.00.png`, sample data, window 2832 × 1752 at x 1170,
    y 410; in the Git history up to commit `1bd2635`), and before that
    `WoWScrnShot_112426_221759.jpg` of 2026-11-24.
  - **Taking screenshots on the Mac:** the game's own key writes nothing there
    (`_forever_/Screenshots` does not exist); the owner uses macOS's own (Cmd+Shift+3), which
    lands on the desktop as `Bildschirmfoto <date> um <time>.png`. The window stood at the same
    place in every shot of 2026-11-27, so one frame fits them all.
  - Nothing lies over the window (the live feed cards stand above the moon, see "Campfire in the
    header").
  - Checked in the built-in browser at 1440, 1024 and 375 px, German and English; no
    horizontal scrolling. Structure in detail: the assistant's decisions, not yet seen by the
    owner.
  - The interactive demos use the English names of the addon's samples in every language
    (Mira Stormfeather, Borin Ironbeard, Lysa Morningdew, Ena Silverbrook).
    Kaelric, Thessa and Yorick exist only on the page.
- **Gallery "Screenshots" (2026-11-27, the owner's request: "header and gallery"; layout and
  captions the assistant's decisions, not yet seen by the owner):** section 05 between the
  aliases and the installation, two columns (one below 760 px), each picture a link to its
  large version in a new tab, a caption below (`sh_<name>`) and its own alt text
  (`sh_<name>_alt`). Pictures (`assets/shots/<name>-<width>.webp`, cut with
  `tools/make_shot.js` from the same screenshots): `fellows` (tab "Fellows", 15.35.04), `story`
  (Mira, 15.35.17), `groups` (15.36.03), `feed` (`/fam feed test` over the game world, 15.44.25,
  2233 × 1380 at x 1418, y 60, the window's shape and about the same scale as the window shots;
  the first crop, 1110 × 687 at x 1980, y 230, was blown up past its size in the slider and the
  cards looked too large, the owner noticed), `welcome`
  (expanded, 15.37.59), `aliases` (Aliases › Settings with the chat picture, 15.38.29); all at
  1180 and 1770, about 40 to 100 KB each, loaded lazily. Not used:
  "Nearby" and Chronicle › Friends filtered to one person, because they show real Battle.net
  friends; the game world around the window, because it shows other players' names. No entry in
  the navigation. Checked at 1056 and 375 px, English and German: all six load, no horizontal
  scrolling, no console messages (a `figure` keeps the browser's margin of 40 px unless set to
  0; it did at first).
  - **A slider instead of the grid (2026-11-27, the owner's request: "one screen and an
    auto-scroll slider, then the picture can be larger"; details the assistant's decisions):**
    one screenshot at a time at the full width of the page (up to 1180 px, the 1770 version on
    sharp screens), its caption below it inside the frame. It moves on by itself every six
    seconds (`EVERY` in `main.js`); the shown dot fills up over that time. It stands still with
    reduced motion (and the pause button is hidden then), while paused by the button, while the
    mouse or the focus is on the slider, while it is less than 40 % on screen and while the tab
    is in the background. Two large arrows left and right of the picture, outside the content's
    width in the page's margin (the owner's request after two versions: small ones below, then
    on the picture's edges), level with the picture's middle through container units on
    `.slider` (`30.9cqw`); below 1400 px, where the margin is too small, they sit on the
    picture's edges. The dots and pause below, the arrow keys and a sideways swipe move it too;
    a slide
    chosen by the reader is read out (`aria-live` polite), one that moves on by itself is not.
    The other slides are `inert`. No link to the large picture any more (the picture is large
    now, and a link would fight the swipe). Checked at 1440 and 375 px, English and German:
    moves on after six seconds, arrows, dots and pause, no horizontal scrolling, no console
    messages.
- **Looks (2026-12-01, the owner's idea: a section of its own for the window's looks, with
  Forever bronze as the example; texts the assistant's):** in the screenshots' section below
  the slider (`#looks`, the owner's request: below the slider, with a smaller, less present
  title; first it was a section of its own between the aliases and the screenshots), under a
  small head (`h3`, 1.25 to 1.5 rem, weight 500) and a paragraph in the body size instead of
  a section's title and lead ("The choice is yours." / "Du hast die Wahl.", the owner's words; `lk_title`, `lk_lead`); no entry
  in the navigation. **One row per look (the owner's design, after tabs with one large
  picture and then two pictures side by side, which looked bleak):** the picture on the left
  (7 : 5 of the width), on the right the look's name in its own colours and two sentences
  (`.look`, `lk_modern`/`lk_modern_d`, `lk_bronze`/`lk_bronze_d`); below 760 px the text
  under the picture. The names are the owner's: "Fabuluz (Modern)" (a play on "fabulous") in
  a rainbow of the five schemes' accents, "Forever (Classic)" / "Forever (Klassisch)" in the
  game's gold `#ffd100` and the page's serif (`--serif`, the stand-in for the game's book
  font; Friz Quadrata is Blizzard's and not ours to put on the page). Behind each picture a
  soft glow in its colour (the world's accent, the gold). No frame around the pictures
  (bronze has its own metal), only a shadow. Modern is the header's picture in the world's
  colour scheme (`showShot()` sets both, its alt text `shot_alt`), Forever bronze `bronze`
  (`lk_bronze_alt`). A new skin is a row here. The scheme word as the addon's `g_accent`
  ("Farbwelten", "esquemas de color", "palettes de couleurs", "schemi di colori"). Checked at
  1440 and 375 px in all five languages: the rainbow across the whole name, the names on one
  line on a phone, a change of world changes Modern's picture, no horizontal scrolling, no
  console messages.
- **Help (07, since 2026-11-27):** "Questions around the campfire": on the left ten questions
  as an accordion (`details`, keys `hp_q_*`/`hp_a_*`), grouped under Getting started, Friends &
  privacy and In the game; on the right a panel that stays in view while they scroll past
  (`position: sticky`; below 980 px it follows the questions): three steps to `/fam report`, the
  main button to a new issue with the template `bug_report.yml` (no hint on `/fam dev` below it:
  the page does not advertise developer mode), and links to an idea, a question (new issue with the label `enhancement` or
  `question`) and the open issues. No number of open issues: the page asks no other server.
  **Open:** GitHub only sets a label from the link for people who may label issues, so a
  stranger's idea or question arrives without one; templates of their own (like
  `bug_report.yml`) would fix that. The answers come from the code and the docs, not from the
  game; what they name (commands, languages, what is sent, the game version) has to follow the
  addon. They name no commands for sample data (`/fam … demo`, `/fam feed test`), and the
  answer on friends says that Famulus is at its best when friends use it too, with the live
  feed as the reason. Not in the navigation. Links inside running text get a line (`.release p a`, `.faq__a a`); the
  page's links are bare otherwise, so the issue link in the release box looked like plain text
  until then. Built from three variants (accordion with cards below; this one; topics as tabs
  with the links in a larger footer). Checked at 1440, 820 and 375 px in English and German: no
  horizontal scrolling, no console messages, every key in both languages.
- **Footer and legal page (2026-11-27, the owner's request: GitHub, a future Discord server,
  CurseForge, the current version, licence and "legal stuff", modelled on polestar.guide;
  layout and texts the assistant's decisions, not yet seen by the owner):**
  - **Footer:** on top the brand (logo, name, tagline, one sentence on what Famulus is) with the
    current version as a pill ("v<x> · What's new", to `CHANGELOG.md` on GitHub, because
    there are no GitHub releases), beside it three columns: Explore (the four areas,
    Screenshots, Help & FAQ), Community (GitHub, Discord, CurseForge, Wago since 2026-11-29, Report a bug) and Legal
    (Privacy, Copyright & trademarks, Licence = `LICENSE` on GitHub). Below a line the notice on Blizzard's
    trademarks (now also: the screenshots show game content © Blizzard) and "© 2026 89pleasure.
    All rights reserved." Discord links the server's permanent invite
    (`discord.gg/JbrGAadyA4`, since 2026-11-28; before, a muted "Soon" pill). Below 980 px the columns go under the brand, below
    560 px two columns. Polestar has the links in one row and a creator line; Famulus has
    neither.
  - **Legal page `legal.html`** with `legal.js` (language as on the main page, `?lang=`,
    remembered or English; no demos): privacy policy (`#privacy`) and copyright and trademarks
    (`#rights`, with "tell me in an issue and I take it down", like Polestar's takedown page)
    on one page, the same navigation bar (stuck, with "Back to Famulus") and footer. The legal
    texts stand in the HTML in every language (`data-only="<code>"`), so the main page does not
    load them with `i18n/`; navigation and footer take their keys from `i18n/` (`lg_*`,
    `ft_*`). The GitHub links in them lead to GitHub's docs in the reader's language where
    GitHub has one (not in Italian).
  - **No legal notice, no personal data (the owner's decision, 2026-11-27):** "I know a legal
    notice with name and address is mandatory in Germany, but I don't want that"; like
    polestar.guide. Responsible is "89pleasure, the developer of Famulus", with the email
    `89pleasure@proton.me` (the owner's address for this, 2026-11-27) and GitHub as a second,
    public way. The email also stands under "No accounts, nothing to delete" and for takedowns
    in `#rights`. Polestar names a first name, the country and a project address
    (`privacy@polestar.guide`); Famulus names only the address. Do not ask for more data or
    build a legal notice back in.
  - **No accounts, nothing to delete (the owner, 2026-11-27):** neither the website nor the
    addon stores personal data, there are no accounts and no registration, so the policy has
    no list of rights to access or erasure; instead it says there is nothing to look up or
    delete, points requests about the server logs to GitHub and keeps the right to complain to
    a supervisory authority. "The addon" adds that what Famulus remembers stays in the game
    folder on the player's computer. If accounts, a newsletter or anything stored on a server
    ever come, this section needs the rights again.
    Facts in the privacy policy, read 2026-11-27: GitHub Pages logs the visitor's IP address for
    security (GitHub's docs, "Data collection"); GitHub, Inc. is certified under the EU-U.S. DPF
    and its Swiss and UK counterparts (GitHub Privacy Statement of 2026-04-27); the page stores
    only `famulus-lang` and `famulus-scene` in local storage (the scene since 2026-11-27; both
    the short version and "Stored in your browser" name it), sets no cookies and loads nothing
    from other servers.
    Draft by the assistant, not legal advice; the texts use "I" (one owner, as the changelog).
  - Checked at 1440 and 375 px, English and German: footer and legal page without horizontal
    scrolling, the language switch shows the right legal texts, `#privacy` and `#rights` land
    below the bar, no console messages.
- **Languages:** the languages the addon offers (the owner's request, 2026-11-27; until then
  English and German): English, German, Spanish, French and Italian. English is in the HTML
  (`data-i18n="key"`), every other language in its file `i18n/<code>.js` (like `Locales/` in the
  addon; until 2026-11-27 one file `i18n.js`); `i18n/en.js` holds only what scripts put together,
  the others every key. Both pages load all five files (about 20 KB each, under 8 KB gzipped).
  **English is the default** (the owner's request, 2026-11-25; before that the page followed the
  browser's language, so a German browser got German). Another language only comes up when the
  reader switches to it (remembered in `localStorage`) or with `?lang=<code>`. If a language lacks
  a key, the console warns.
  - **The switch** is the dropdown of `pick.js` (see "The dropdown"); its menu lists the five
    codes and names (Deutsch, English, Español, Français, Italiano).
  - **Spanish, French and Italian** (2026-11-27) were written by the assistant from the English
    and, wherever the page names what the addon names (areas, tabs, features, bond tiers, times of
    day, the chronicle's sentences), in the addon's words from `Locales/`. French addresses the
    reader with "vous", Spanish and Italian informally, as in the addon. Not read by a native
    speaker. Zones and bosses keep the page's English names in every language (the addon's
    samples would name them as the client of the language does), and so do the people.
    Details: the navigation names the live feed short ("En directo", "En direct", "Eventi live"),
    its section in the addon's words; French writes a no-break space (` `, `&nbsp;` in
    `legal.html`) before `? ! : ;` and inside « »; `chat_whispers` carries the message as `%s`, so
    French can write "chuchote : …"; the legal page's heading avoids "Mentions légales" and
    "Aviso legal", which name the legal notice the page does not have.
  - Checked at 1440, 1024, 768 and 375 px in all five languages: the hero's title on two lines,
    the aliases' title on one line from 768 px up, the fact chips in one row at 1440 px, no
    horizontal scrolling; text cut with "…" only where English cuts it too (the slim live feed
    rows, the fellows' list), plus the Spanish and French boss row in the header's
    feed ("Victoria sobre Archaedas"). After the scenes of #92 again at 1440, 1024 and 375 px:
    the navigation with both dropdowns keeps room (at least 161 px between links and buttons at
    1024 px, French); the language menu switches all five; the scene names translated; the legal
    page in French, Italian and Spanish. No console messages.
  - **Dates and numbers** follow the language (`toLocaleDateString`, `toLocaleString`; English as
    `en-GB` and `en-US`).
  - **A new language** is its file in `i18n/` (every key of `de.js`, in the same order), a
    `<script>` in both pages, a button in both menus, its blocks in `legal.html`, `hreflang` and
    `og:locale:alternate` in `index.html`, its `--title-fit` (see "Window in the header") and a
    check of the places measured for English and German (fact chips, the window's header).
    Polish and Ukrainian are translated in the addon but not offered (see docs/languages.md), so
    the page leaves them out too.
- **Hosting (2026-11-24):** The owner's request: straight from GitHub, without a server of our own
  and without manual work, with a custom domain. Because the repo is public, GitHub Pages (free):
  `.github/workflows/website.yml` publishes the folder `website/` unchanged as soon as a
  push to `main` changes something in it; manually via Actions › Website › Run workflow. Once per
  repository: Settings › Pages › Source "GitHub Actions". The page is live at
  **`https://famulus.camp/`** (since 2026-11-27): the domain is entered under Settings › Pages ›
  Custom domain (with the workflow no `CNAME` file is needed), and at the DNS provider A and AAAA
  records point to GitHub for the domain without `www`, a CNAME to `89pleasure.github.io` for
  `www`. HTTPS is enforced; `http://`, `www.famulus.camp` and `89pleasure.github.io/famulus/`
  redirect (301) to `https://famulus.camp/`. All paths in the page stay relative. GitHub sees the
  visitors' IP addresses; the privacy policy says so (see "Footer and legal page"). Since
  2026-11-25 two jobs, build
  and deploy, as in GitHub's own Pages workflow: in one job `deploy-pages` twice looked for the
  artifact before GitHub listed it ("Found 0 artifact(s)"), and re-running the failed job uploaded
  a second one ("Multiple artifacts"). If a run fails, re-run the whole workflow or start it by
  hand, not only the failed job.
- **Version on the page (2026-11-25, the owner's request: "should show the current release
  version"):** `fact_version` and `in_rel_d` name the tag as "v<x>" in every language (since 2026-12-01, the
  owner's request; before "Version <x>", "Versión <x>", "Versione <x>"), and so does the footer (in `index.html` and
  `legal.html`, no text key: it is the same in every language). When
  publishing, `website.yml` replaces every "v<x.y.z[-alpha|beta.n]>" in
  `index.html`, `i18n/*.js` and `legal.html` with the newest release tag by version, wherever it sits (`git tag --sort=-v:refname`
  with `versionsort.suffix=-`, so alpha and beta come before their release),
  and fails if a file then does not name it (`i18n/en.js` names none). Until 2026-11-25 it took the newest tag on `main`
  (`git describe --tags`); `v0.1.0-alpha.4` was set on the branch of its pull request instead of
  the squash merge, so the page went on showing alpha.3 after the release (since then the Release
  workflow also refuses a tag that is not on `main`, see "Publishing on CurseForge"). The workflow
  also runs after every release that succeeded and uploaded (`workflow_run` of "Release", event
  `push`; dry runs by hand do not count) and then
  publishes `main`. Until 2026-11-25 it ran on the tag itself; that would have failed, because the
  environment `github-pages` lets only the branch `main` deploy (read from the repo settings).
  In the repo the texts carry the last release by hand
  (`v0.4.0` since 2026-11-30), only so that the local preview is right. A new text with the version must
  keep the form "v<x>". The assistant's decision; the replacement ran on GitHub on
  2026-11-25 ("Version 0.1.0-alpha.2") and after the release of `v0.1.0` on 2026-11-27 (the page
  showed "Version 0.1.0").
- **Download (2026-11-25, the owner's request):** The buttons in the navigation and the header
  say "Download" instead of "Install"/"Installation" and scroll down to the section
  "Installation" (the owner's request, 2026-11-25; before that they led straight to CurseForge).
  Only the button in the release box there leads to `www.curseforge.com/wow/addons/famulus`, in a
  new tab (project verified on CurseForge, not yet listed publicly as of 2026-11-25). The project page,
  not a direct file link (the assistant's recommendation, the owner agreed): it always shows the
  newest file, offers the CurseForge app as well as the zip, and a file link would change with
  every upload. Since 2026-11-29 a second, ghost button beside it leads to Wago
  (`addons.wago.io/addons/famulus`, `in_rel_btn_wago`; see "Wago" in docs/release.md), and the
  texts `in_s1_d` and `in_rel_d` name both; the two buttons sit in `.release__btns` and wrap
  when the box gets narrow. Each shows its store's mark before the text (the owner's request,
  2026-11-29): `#i-curseforge` (Simple Icons, CC0) in the text's colour, `#i-wago` (Wago's own
  logo from `addons.wago.io/images/wago-logo.svg`) in the text's colour with its red quarter;
  filled symbols in the sprite, so the text sits in a `<span data-i18n>` of its own.
- **Head and link previews (2026-11-25, the owner's request to check the metadata; details the
  assistant's decisions):** The description is at most about 155 characters in both languages
  (Google cuts longer ones). Open Graph and `twitter:card` (`summary`) tags make a card in
  Discord, Reddit and messengers; their crawlers run no scripts, so these tags stay English while
  title and description switch with the language. `favicon.ico` (32 px, for browsers without SVG
  icons) and `apple-touch-icon.png` (180 px) lie at the root of `website/`, scaled with `sips`
  from `docs/curseforge/logo.png`; the SVG logo stays the main icon. `<meta name="color-scheme">`
  keeps the page dark before the CSS loads. URLs in the head are absolute, on `famulus.camp`:
  `index.html` has `<link rel="canonical" href="https://famulus.camp/">`, the same `og:url`
  and `hreflang` alternates `en` and `x-default` (`https://famulus.camp/`) and `de`, `es`, `fr`,
  `it` (`https://famulus.camp/?lang=<code>`), as `og:locale:alternate` too; `legal.html` only its
  canonical (`https://famulus.camp/legal.html`). The HTML is the same for every language, so
  `?lang=de` also names the English page as canonical; search engines may treat it as a duplicate and
  index only the English page. Still missing: `og:image` (an absolute URL to a preview image of
  1200 × 630).
- **Pictures for CurseForge (`assets/curseforge/`, since 2026-11-27):** the banner, the areas'
  heads and the framed screenshots of the CurseForge description, drawn from this page by
  `tools/make_curseforge_art.js` (see "Description with pictures" in docs/release.md). The page
  itself does not use them; it only publishes them, so the description can load them from
  famulus.camp. Redraw them when a screenshot here or an area's title changes. The same pictures
  on Wago's page colour lie in `assets/wago/` (since 2026-11-29, see "Wago" in docs/release.md).
- **Deliberately not included yet:** a preview image
  for shared links (see "Head and link previews"), WOFF2 fonts (the TTFs from the addon are
  loaded, ~100 KB each).
- **Checked** in the app's built-in browser (Chromium): at 1440 and 375 px width all
  sections, at 1024 and 680 px by spot checks; German and English; the colour schemes Lemon,
  Mint, Rose and Lilac; the three demos used; no messages in the console. Not checked:
  Safari, Firefox, real mobile devices, the reduced motion setting. After the adaptation to
  the new window structure (2026-11-24) again at 1440, 1024, 768 and 375 px: window and chronicle
  used (sub-area, switches, Reset, master switch off, chronicle tabs, filter),
  German and English, no messages in the console; colour schemes not this time. After the
  review (2026-11-24): window header re-measured at 375 to 1081 px in both languages, tabs via
  keyboard, focus, reading aloud and moving checked by script. "Reduced motion" could not be
  switched on in the app's browser and is still unchecked. The fellows (2026-11-24) at
  1440, 1024, 768 and 375 px in both languages: tiles, list, sort order, opening
  and closing the story (focus returns), "Set alias", "In the chronicle"; no messages in the
  console, no horizontal scrolling.
- **Texts brought up to date (2026-11-27, issue #50, first step; the owner chose "texts first"):**
  the chronicle's people are "Friends" (tab, rail, texts), a chapter is a play session, reactions
  in the chronicle and the live feed, "Who is nearby" and whispering in the fellows' lead,
  the welcome page in step 3 of the installation. The release box no longer says "alpha" or "beta"
  (the owner's choice: a wording true before and after `v0.1.0`, because the page goes live with
  every merge) and points to `/fam report` and the GitHub issues. Still behind the addon then:
  the demos (since caught up, see "Demos" below, except the aliases window) and the screenshot in
  the header (the owner sends a new one). Installation names
  the CurseForge app since the copy review the same day (see below).
- **Copy review (2026-11-27, the owner's request: a review "as an experienced marketing guru"
  by a subagent; the owner had everything applied):** the hero lead told what Famulus does in
  concrete terms (since replaced, see "Hero lead"); the fact chips say "Addon in five languages" (then the page itself had only EN/DE)
  and "Friends & guild only" instead of "No libraries" (shortened so the chips stay on one row
  at 1440 px); chronicle point 1 "Shared with your friends" instead of "Famulus talks to
  Famulus", with friends without Famulus showing up via "Follow my friends"; point 2 says that a
  mutual friend's Famulus passes on news of a friend who is offline (as `docs/sharing.md`); point 3
  ends on privacy instead of aliases; the fellows' second point is "Who is nearby"
  (the old "Your story together" repeated the lead); the aliases open with a scene ("Grimtusk"
  is Tom); "Famulus adds to Blizzard's interface without replacing anything" instead of
  "Blizzard's interface stays untouched"; installation names the CurseForge app first (the
  owner: fine before `v0.1.0`, nobody knows the page yet); German nav "Live-Einblendung" like the
  section; meta descriptions 150 (EN, also `og:description`) and 148 (DE) characters. The
  CurseForge description got the same pass. Not taken: the search label in the window demo
  stays "Search settings" / "Suchen", as in the addon. Checked at 1440 and 375 px in both
  languages: no horizontal scrolling, no console messages; on a phone the chips wrap to two rows
  as before.
- **Demos (2026-11-27, issue #50, second step; the owner: "go on with the demos"; details the
  assistant's decisions, not yet seen by the owner):**
  - **Chronicle:** a chapter is a play session: on the left from when to when, the title by the
    time of day (`sessionTitle`, as `SessionTitle`: all `c_when_*` and `c_weekday_*` keys of the
    addon; an older session is named after its weekday, its date on the left), on
    the right levels and events, below it the route of your own zones as badges with chevrons
    (`chapterHead`). The cards as `UI/Book/ChronicleCard.lua`: a sunken strip with whose event it
    is ("Alias (Name)", `labelOf`; your own character is "Tamsin Ashgrove", `ME`) and the time
    (a bundle its first and last), picture and text, the place in the foot with the reaction at
    its right. Weights as `WEIGHT` in `UI/ChronicleEntries.lua` (`weightOf`): light 80 %, medium 90 %,
    heavy 100 % of the column, a narrower card hangs on the line; picture 40/48/56 px; square
    dots of 5/7/9 px instead of icons on the line, only a heavy one glowing, a light one muted
    (in the fellows' book too). The
    sentences have no place (`c_death_nowhere`, `c_deaths_nowhere`), except a zone discovered,
    which names itself in the book and the rail (`c_zone`, a run `c_zones`; the feed keeps
    `c_zone_nowhere`), as in the addon since 2026-11-29.
  - **Reactions:** the icons `i-sad`, `i-cheer`, `i-strong`, `i-clap` are the same Phosphor
    icons as the addon's (the paths of `tools/phosphor/*.svg`, filled, viewBox 256; licence in
    `assets/icons/phosphor-LICENSE.txt`, named on the legal page). A friend's card has the button
    (muted, lit after a click, a second click takes it back; a bundle reacts to its newest);
    your own card shows the number and, on the mouse, who (`from` on an entry; the level 40 has
    three, a death yesterday one). Today's sample data gained your own death in Feralas at
    18:40, so the route has two stops.
  - **Live feed:** cards in three rows as `UI/Feed.lua` since #64: whose (with a glowing dot,
    none for your own), what (without place), where and the rest; 64 or 76 px tall, 230 to
    340 px wide, slots 84 px apart; a friend's card has the reaction button at its right end
    (a click lights it and the card goes a second later); a line along the foot runs out over
    the card's time; the mouse on the card holds it, leaving lets it go 1.5 s later.
    **Rows as since #75 (2026-11-27, the next step after the gallery):** only the newest card is
    large; the ones before it are slim rows below it (34 px, a 24 px crest, "whose · what" on one
    line, your own under your character's name, the reaction at 24 px), the newest on top, a
    fourth pushed out (`arrange` in `main.js`). Cards that come faster than 1.2 s apart (`STEP`,
    as in `UI/Feed.lua`) wait, and the top card counts them in an accent badge ("+2"). Not
    built: the edges of the waiting cards behind the top one, keeping the last three
    (`SetKeep`), and the faster pace with three waiting. The feed's room is 170 px (a tall card
    and two rows). Checked at 1056 px: four chips in a row count +3, +2, +1 and stack
    the rows; the header's cards play on their own.
    **Actions (2026-12-01, after the addon's #173):** left of the reaction up to two buttons as
    `story.actions` (`ACTIONS` and `ACTION` in `main.js`; icons `i-help`, `i-wave`, `i-invite`
    in the sprite, as `help/wave/invite.tga`): a friend's death offers help beside the reaction
    (one or the other); three more chips and cards as `/fam feed test`: Mira offers help
    ("Offers help", invite and whisper), Mira arrives in Tanaris (offer a group and whisper),
    Borin is up for a group (invite and whisper). Each button names itself (`title`); a click
    on one says in the hint below the chips (`#feed-hint`) what the game would do, and every
    one but the whisper lights up and lets the card go. The section's autoplay shows the new cards too;
    the hero keeps its six events (its death gets the help button). Checked at 800 and 375 px, English and German, no
    horizontal scrolling, no console messages.
  - **Campfire:** tabs "Nearby", "Readiness" and "Fellows" above the demo (`#campfire-tabs`).
    Nearby opens first. Readiness shows a sample plan for Uldaman and four cards with activity
    filters, shared destinations, interest and whisper actions (2026-12-14). The grid fits
    three columns on desktop and drops to two or one as space narrows. Filtering leaves
    the column widths intact. Cards show the
    alias in muted parentheses and colour the level difference. The two Uldaman plans
    come first. Within each group, level proximity takes precedence over recency.
    A subtle tint and a full-width divider separate the character details from the activities.
    Three cards show sample ages opposite "Open to" in whole hours, including one under an hour. The player's
    own plan and a fourth card without a timestamp have no clock.
    Shared activities come first on a tinted row with linked rings on the right.
    Hovering the rings explains that both players selected the activity.
    The hand marks the main action and turns
    into a check after a reply. Hovering the crest reveals the bond and time together.
    Hovering the difference shows the player's level and advice for that range. The people
    icon opens a story and Back restores the filter. Footer actions align to the right,
    including on cards without a story. The demo omits the plan editor
    and incoming replies. Checked in Chrome at 320, 375 and 1280 px in all five languages.
    The confirmation explains what would happen in game. Nearby uses the same groups as
    `UI.NearbyList`: "Here in Tanaris", "Similar level" (up to 5 apart) and "Also online",
    rows with crest, name and below it name, class and where from, level with the difference to
    yours (40), zone (yours in the accent), bond, whisper; a fellow's row opens the
    story. A new person only there: Garrick Stonehand, guild, level 22 in Westfall. Speech
    bubbles (`i-chat`, from `tools/make_media.py`) on the tiles, the rows and the person's card;
    on the page a click says in the hint below the demo what the game would do (`#cf-said`).
    The card's buttons are square icons in a row: in the chronicle (flag), set alias (tag),
    whisper (40 px, accent). "Your story" by sessions like the chronicle (the owner noticed it
    in the preview): title by time of day, on the left from–to or the date, on the right the
    time together; the stretch card is "On the road in <zone>" with "18:50 to 21:15" (no
    duration, as in the addon). A day of the log is one session, as in the addon. Not built:
    "Forget", the card of Nearby (only in the live feed's demo since 2026-12-01), "Where your people are", the tab "Groups".
  - **Class colours (2026-11-27, the owner's request after the addon's #83):** a class named in
    the fellows' tiles, list, the person's card and the rows of Nearby stands in the
    addon's muted colour (`.cls--<class>` in `styles.css`, the values of `class<FILE>` in
    `UI/Theme.lua`; `classWord`, `levelClass` and `joined` in `main.js` build the line as nodes).
    The game's tooltip below the aliases window keeps the game's look. The page has nobody out of
    reach, so no faction colours. Checked at 1440 and 375 px, English and German: colours, the
    rows still cut with "…", no horizontal scrolling, no console messages.
  - **Still behind then:** the aliases window and the screenshot; both caught up the same day.
  - Checked in the built-in browser at 1440 and 375 px, English and German: book (positions of
    cards and dots measured), live feed (three cards), Nearby, the story's buttons, whisper;
    no horizontal scrolling, no console messages.
- **Aliases window (2026-11-27, issue #50; built after the owner's screenshot of Aliases ›
  Settings, details the assistant's decisions, not yet seen by the owner):** as the window in
  the addon (see "Layout" in docs/window.md), since 2026-11-29 with the Settings page: a head
  across the top (logo and name, then the chosen page's name, without a line below it since
  2026-11-30 as in the addon, close), a sidebar that is the same on every page (search, the three
  areas as cards with a tile and name. The static Chronicle and Campfire cards show the
  state without new events or active plans. Aliases has the
  live count, `#alias-count`, "Off" while its main switch is off; below a line Settings and About
  as rows). The Aliases card and the Settings row are buttons (`data-tab`, the chosen one with
  `aria-current`, the fading accent and the glowing bar); Chronicle, Campfire and About do
  nothing. Aliases shows the list alone. Settings shows the Settings page's tabs (General,
  Chronicle, Campfire, Aliases, Appearance, Language & time; only Aliases is chosen, the others
  are pictures) with "Reset" at their right end, asking first, and below them Settings › Aliases:
  a list of the entries (`ALIAS_FEATURES` in `main.js`: the main switch `master`, chosen first as
  in the addon, then chat, tooltip, menu, Battle.net characters and Guildy, as if Guildy were
  loaded; its switch changes nothing in the picture), each with its icon (`i-tag`, `i-chat`,
  `i-tooltip`, `i-menu`, `i-link`, `i-shield`, from `tools/make_media.py`), name, "On · 1 option" and
  its switch, and beside it the chosen one in full: area, name, switch, "On" and "Default: on",
  description and, for chat, the option "Display". No live picture: the game view below the
  window shows the effect; the main switch off shows the real names there. "Characters of
  Battle.net friends" switches nothing else in the demo (in the addon it only stops learning new
  characters). From the morning of 2026-11-29 to the evening the window showed the addon's
  sidebar with the tabs inside the open card (#136); back with the addon. Below 900 px one column
  with the cards and the Settings row as one row (search and About hidden), below 680 px only
  their icons, on the Settings page only the chosen tab, and the settings stack. Checked on
  2026-11-29 at 1440, 768 and 375 px in German: the list, Settings › Aliases, the main switch
  (count "Off", real names in the chat, Reset active), no horizontal scrolling, no console
  messages.
- **Animated title of the aliases (2026-11-27, the owner's request: a title that shows by example
  how you name your friends; wording, examples and timing the assistant's decisions, not yet seen
  by the owner):** "To you, Grimtusk is just Tom." / "Nenn Grimtusk einfach Tom." (`al_title`
  with the character name and the alias as `%s`; before: "Call them by the names you know.").
  Name and alias need words between them: side by side ("Just call Kaelric Papa.") they read
  as one name (the owner). The name
  stands in its class colour, the alias in the accent. After about three seconds both fade out
  with a blur (the alias first), the next name fades in and its alias follows a moment later, so
  the naming reads as a second step (`TITLE_EXAMPLES` in `main.js`: Grimtusk → Tom as in the
  lead, Kaelric → Papa as in the demo, Balduk → BigBossDaddy for fun (the owner's example),
  Dârkñêss → Ben for a name you can't type, Mira → Lena). A typed alias was too abrupt for the
  owner. In Spanish and French the first wording wrapped at 1440 px, so they are short too
  ("Para ti, %s es solo %s.", "Pour vous, %s, c'est %s."). **One line on the desktop, wrapping on a phone** (the owner): the title may reach past
  the head's 780 px to the page's width; only where the longest example does not fit there does
  it wrap (`is-wrapping`, set by `fitTitle` for all examples at once). Measured: one line at
  1440, 1024 and 768 px at the normal size, two lines at 375 px. All examples stand invisible
  in the same grid cell, so the title keeps the height of the longest one and the lead does not
  jump. It moves only while half of it is on screen and the
  tab is in front; with reduced motion the first example stands; screen readers read the first
  example once. Without scripts the HTML shows the first example. Checked at 1440 and 375 px,
  English and German: the four examples in turn, a steady height, no horizontal scrolling, no
  console messages. Not checked: reduced motion (cannot be switched on in the app's browser).
- **Keep in step with changes to the addon:** the screenshot in the header as soon as the window
  visibly changes; the aliases' features in Settings (`ALIAS_FEATURES` in `main.js`), new main
  features as entries in the window's sidebar and as their own section with an entry in the
  navigation; the bond tiers (`TIERS` in `main.js`) like `FellowService.TIERS`; the answers of
  the help (`hp_a_*`) when a command, a language or what Famulus sends changes; the privacy
  policy in `legal.html` (and its date) when the page loads something from elsewhere, stores
  something new or embeds a service, and when the addon starts sending something new; the
  footer's links in both HTML files (a new section, the Discord server); a language the addon
  starts to offer (see "Languages"); a text the addon renames in its `Locales/`, in every
  language of the page.
