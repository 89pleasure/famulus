# Languages

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

- **Player-facing explanations (owner, 2026-12-18).** In every language, use familiar words
  and lead with what the player needs to know or do. Keep hints and tooltips brief. Explain
  how a feature works internally only if it affects the player's decision. For example, a
  recipe hint can say who benefits most. The ranking rules belong in the documentation.
- **Languages (since 2026-11-26, the owner's request):** English (`enUS`, the reference and the
  fallback for a missing key), German (`deDE`), Spanish (`esES`), French (`frFR`), Italian
  (`itIT`), Polish (`plPL`) and Ukrainian (`ukUA`). Ukrainian was asked for as the hard test:
  Cyrillic, three plural forms, cases. The five new translations were written by the assistant
  and have not been read by a native speaker.
- **Polish and Ukrainian are not offered yet (the owner's decision, 2026-11-26):** in game the
  game's font showed Polish letters only in part and Ukrainian ones not at all. Their files stay,
  are loaded and tested; `NOT_OFFERED` in `Core/Locale.lua` keeps them out of the language
  option (`ns:GetLocaleCodes()`; `GetLocaleCodes(true)` lists every file), and a saved choice of
  one speaks and reads as the game client. To offer them, take them out of `NOT_OFFERED` and the
  test's list of offered languages. Likely cause, not checked: the window's own texts are in
  Commissioner, which has these letters, but `UI.SetDisplayFont` (the chronicle's headings, from
  `QuestTitleFont`) and `UI.SetGameFont` (the game's places in the pictures) and, since 2026-11-30, the headings
  (weight `"heading"`, Friz Quadrata from `GameFontNormal`) take only the file
  of the client's font object, and on an English or German client that file has Latin-1 only
  (no ł, ę, ż, no Cyrillic); the font object's family with its other alphabets is lost. The
  stand-in while Commissioner loads (`STANDARD_TEXT_FONT`) is such a file too.
- **German terminology:** Use “Level” and “Levelaufstieg” throughout the German
  addon and website, including previews and sample text. Use “Rang” for a bond tier.
- **Which language speaks:** the option "Language" (`general.language`, default "auto" = the
  client's `GetLocale()`). `enGB` speaks English, `esMX` Spanish (`SAME_AS` in
  `Core/Locale.lua`). WoW has no Polish or Ukrainian client: those players use another one
  (mostly English) and choose the language in the option. What the client names itself stays in
  the client's language (zones, bosses, items, classes), so a Polish text gets English zone
  names; the texts are written so that such a name fits (see "Writing the texts").
- **A new language** is its file in `Locales/`, its line in the `.toc` (with `## Notes-<code>` if
  the game has such a client), its rows of samples (see "Samples") and the list of languages the
  test expects. Once it is offered, the website speaks it too (see "Languages" in
  docs/website.md). The dropdown and the picture `lang` take the name from the file (`lang_name`, the
  language's own name: "Українська").
- **Settings summaries:** Keep `g_<key>_short` and `ui_fellow_tidy_short`
  within two lines in the entry list. The narrowest selector leaves 110 UI
  units at caption size 11. Keep full help in the detail pane and search.
- **Numbers:** `ns.Plural(key, n)` returns the text for n, still to be formatted:
  `<key>_one`, `<key>_few` or `<key>`, after the language's rule (CLDR). English, German,
  Spanish, Italian: one = 1. French: one = 0 and 1. Polish: one = 1, few = 2–4, 22–24 … (not
  12–14). Ukrainian: one = 1, 21, 31 … (not 11), few as in Polish. `<key>` holds the form most
  numbers take (English "other", Polish and Ukrainian "many"); a language adds `_one`/`_few`
  only where its grammar needs them, so the one-form keeps the number ("%d event": in Ukrainian
  it is also 21). Only keys the code passes to `ns.Plural` may have such forms (the test finds
  them in the source). A text with a number that does not go through `ns.Plural` is written so
  that any number fits ("OK: %d, błędy: %d").
- **Upper and lower case:** `string.upper` and `string.lower` change only A–Z.
  `ns.Upper`, `ns.Lower` and `ns.Capital` (`Core/Locale.lua`) also change the letters of
  Latin-1, Latin Extended-A and Cyrillic. Used for the column heads of the fellows,
  initials, the bond tiers inside a sentence, lines that begin with a sentence fragment and the
  search, which so ignores case in every language.
- **Fonts:** Open Sans and Inter both support Latin, Greek and Cyrillic
  (`tools/make_fonts.py`). The
  test reads the character maps of all six font files and fails for every letter of any
  language they lack. Not in them: U+02BC, the Ukrainian apostrophe as a letter; write ’. The
  game's fonts (the pictures of chat, tooltip and menu) are font families with Cyrillic.
- **Writing the texts** (the rules the translations follow):
  - Reuse the five `ui_action_*` labels for editing, saving, cancelling,
    removing and whispering across features. Posting a new plan, ending it
    and discarding a draft have distinct consequences and their own labels.
  - In general addon copy, use “other players” (German “Mitspieler”) for guildmates
    and friends together. Keep the specific groups in settings, sharing disclosures,
    eligibility rules and cleanup confirmations. Distinguish reciprocal WoW friends
    from Battle.net friends where their access differs.
  - The placeholders of enUS, in the same order. No `%1$s`: the client knows it, the mock's Lua
    does not.
  - No gendered forms for the player or other people: friends' events in the present tense
    ("%s osiąga poziom %d"), one's own as a noun or impersonal ("Osiągnięto poziom %d",
    "Décès : %s"). Ukrainian addresses the player with "ви" (its past tense has no gender),
    French with "vous", Spanish, Italian and Polish informally.
  - A path through the window (a breadcrumb) is written in braces with " » " between its
    steps and no quotes, `{Settings » Appearance}`, with the names the window shows in that
    language; `UI.Breadcrumbs` shows it in the accent without the braces (the owner, 2026-12-02:
    paths always in the accent; before, quoted with " › " or written as "the Settings tab").
    `ns.L` and `ns.Plural` do it for every text they read, so it reaches the window, the chat and
    tooltips alike; the accent is the one of the moment the text is read. A path has at least two
    letters (`c_date`'s `{y}` stays as it is). A single page is a path too (`{Settings}`,
    `{%s}` for "About"). Where the grammar needs a case, a word before it takes it ("w sekcji
    {Ustawienia}", "у розділі {Налаштування}"). The test counts the paths of every text against
    English. A text sent to other players must hold no braces: a raid marker such as `{rt2}`
    would turn into a colour code, so the code that sends it adds the marker (`GroupChat.lua`).
  - Names and zones are inserted as they are (nominative): phrase so that they fit (subject,
    colon, a preposition before a foreign name).
  - Game terms as the client of that language names them (French, Spanish, Italian); in Polish
    and Ukrainian the words players use, the Edit Mode with its English menu name in brackets.
  - Labels short: the window has fixed widths, and French, Polish and Ukrainian run about a
    third longer than English.
  - The bond tiers (`ui_bond_<n>`) are also inserted in lower case into `ui_fellow_tier_up` and
    `ui_group_tier`; tiers and sentences are chosen so that both read well.
  - Dates and times: `c_date` is the language's order and must be one of `ns.DATE_FORMATS`
    (French, Spanish, Italian `{d}/{m}/{y}`, Polish, Ukrainian `{d}.{m}.{y}`); the picture names
    the orders in the language's letters (`ui_preview_date_y/m/d`: "AAAA", "RRRR", "РРРР" …). The
    12-hour clock writes AM/PM, in Spanish "a. m."/"p. m.", in Ukrainian "дп"/"пп".
  - The game texts in the pictures (`ui_preview_chat_*`, the tooltip line, the menu) as the client
    of that language shows them; in Polish and Ukrainian translated, so that a picture reads in
    one language.
- **Samples:** `DEMO_ZONES`, `DEMO_NAMES`, `DEMO_PEOPLE` (`ChronicleService`, in
  `Modules/Chronicle/Data/Samples.lua`) and `DEMO_ZONES`, `DEMO_BOSSES`, `DEMO_PEOPLE`
  (`FellowService`, in `Modules/Campfire/Data/Samples.lua`) have a row per language: zones,
  professions and bosses as the client of that language names them, Polish and Ukrainian with the English names.
  The people keep their first names and get surnames in the language (Ukrainian in Cyrillic).
- **Checks** (`tests/run.lua`): every language has every key of enUS and no other, with the same
  placeholders; plural forms only for keys passed to `ns.Plural`; the rules of English, German,
  French, Polish and Ukrainian with a test key; `esMX` speaks Spanish; every letter in all three
  fonts; upper and lower case; every page and the picture of every settings entry drawn in every
  offered language; samples in every offered language; the picture `lang` with the five names
  and French chosen by hand; Polish and Ukrainian not offered, a saved choice of one follows the
  client. The mock measures text by letters, not bytes (a Cyrillic letter is two bytes).
- **Open:** a native speaker's reading of the five new languages. In game: whether the longer
  texts fit (labels, tabs, column heads, pills); a way for the game's fonts to show Polish and
  Ukrainian letters, then offer both.
