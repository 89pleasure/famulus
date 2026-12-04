# UX review follow-up, 4 December 2026

The review covered the chronicle, welcome page, release news and settings. The first
three fixes are implemented and covered by the mock: the book and its rail follow the
character selection, sharing is an explicit setup decision, and paused features show
their saved preference and why they are paused. Start with the client checks below.
The remaining design suggestions are open.

## Verify the three fixes in WoW Forever

- [ ] **Character selection.** Use two characters with entries less than two hours apart,
  at different levels and in different zones. In Chronicle → My journey, select each and
  then all characters. Check the chapter heading, weekly figures and profession bars
  together. The mixed chapter should show its time and event count. Only the logged-in
  character should have live level and profession values. On Everyone, filtering to a
  friend should hide the player's weekly figures.
- [ ] **Sharing and party chat.** Reopen Welcome from About. Check the two channel states
  against Settings → Chronicle. Open the book directly, then reopen setup and decline
  sharing. Neither action should start sharing. Repeat with sharing saved on and the
  chronicle master switch off. After declining, enable friend tracking: sharing should
  stay off. Verify that the reaction control explains the dependency. In a separate
  opt-in run, check that the recipients, past milestones and character stats are visible
  beside the decision before accepting.
- [ ] **Paused settings.** Enable a feature, turn off its category and select the feature.
  The list should name the paused category, and the detail should show the saved choice.
  Turn the category on again and verify the feature resumes. A feature explicitly turned
  off should stay off. Inspect the welcome footer and status labels in Modern and Forever
  bronze, including a long translation such as French. Record client findings in
  [testing.md](../../testing.md). The existing client-check issue is
  [#53](https://github.com/89pleasure/famulus/issues/53).
- [ ] **Refresh the welcome image after the visual check.** The website, CurseForge and Wago
  still show the old one-click button. Capture the English welcome page with the new footer.
  Use the crop and export steps in [website.md](../../website.md) for
  `website/assets/shots/welcome-{1180,1593}.webp` and regenerate both
  `website/assets/{curseforge,wago}/shot-welcome.jpg`. Check the image at both website widths.

## Remaining design work

| Priority | Task and starting point | Acceptance check |
|---|---|---|
| 1 | **Explain an empty Friends book.** In `Famulus/UI/Window/Areas/Chronicle.lua`, `ChronicleRecording` treats the player's journey as a source for the Friends tab. Use the effective state of friend tracking and sharing. Offer a way to the relevant setting when both are off. | With defaults and no friend entries, Friends explains how to start receiving them. With either source active it explains what to wait for. Existing entries remain readable with both sources off. |
| 2 | **Make older events reachable.** `UI.ChronicleBook` in `Famulus/UI/ChronicleEntries.lua` allows four pages of 50 matching entries. The storage limit in `ChronicleService.lua` is separate. Page through a bounded number of cards at a time. | With 201 matching entries, the oldest one can be reached and the player can return to newer ones. Character and friend filters hold across pages, with no gaps or duplicate events. The number of allocated card frames stays bounded when browsing a full archive. |
| 3 | **Link release notes to their destinations.** Start in `Famulus/Core/NewsService.lua` and `Famulus/UI/Window/NewsPage.lua`. Give applicable items an action such as “Open readiness” or “Open appearance”. Show kind labels when they distinguish entries. | The action opens the named tab without changing an option. “Got it” still returns to the previous view. A list of only new items omits the repeated “New” label. |
| 4 | **Clarify the scope of reset.** `ResetClicked` and `UpdateResetButton` in `Famulus/UI/Window/Options.lua` apply to the current settings tab. Name that tab in the existing confirmation. | With one alias feature selected, the confirmation says it resets the Alias settings. Only the current tab resets, and the existing second-click and timeout behaviour still works. |
| 5 | **Reorder the settings detail.** In `ShowEntry` in `Famulus/UI/Window/Settings.lua`, the preview precedes the title, state and controls. Try placing the title, effective state and most-used option first. Keep prominent previews where they explain the outcome, such as chat aliases. | Compare a short alias setting with the option-heavy live feed. Players can identify the selected feature and reach its main control without scrolling through the preview. |
| 6 | **Simplify the welcome overview.** The review proposed moving style and colour choices to Appearance and presenting the live feed as part of the chronicle. Both current placements reflect earlier owner choices documented in [window.md](../../window.md). | Compare the existing overview with a mockup that retains the feature preview and the two entry actions. Record the owner's preference before changing the layout. |

Run `luajit tests/run.lua` from the repository root for behaviour and locale parity.
The client checks above cover visual layout and interaction that the mock cannot verify.
