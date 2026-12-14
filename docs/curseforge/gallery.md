# Gallery for CurseForge and Wago

The pictures are the website's screenshots (`website/assets/shots/<name>-1593.webp`, see
"Window in the header" and "Gallery" in docs/website.md), turned into JPG because the upload
form of CurseForge may not take WebP. Make them in Git Bash (ffmpeg, see "Sound" in
docs/chronicle.md), in the order of the table:

```bash
mkdir -p dist/gallery && i=1 && for n in window-lemon fellows story groups feed welcome aliases bronze; do ffmpeg -loglevel error -y -i "website/assets/shots/$n-1593.webp" -q:v 2 "dist/gallery/$(printf %02d $i)-$n.jpg"; i=$((i+1)); done
```

`dist/gallery/` is in `.gitignore`. Upload the same JPGs to both project galleries.
The 2026-12-14 set replaces all window views. The live feed is unchanged.
The captures show real character names and aliases. The interface is English, with some
German zone, class and boss names. See docs/website.md for the source files and crops.

| File | Title | Description |
|---|---|---|
| `01-window-lemon.jpg` | The chronicle | Your friends' journeys as a picture book, one chapter per play session, with their stats beside it. |
| `02-fellows.jpg` | Campfire | Your closest fellows and everyone you grouped with. |
| `03-story.jpg` | Your story | Two sessions with Arisa, four bosses defeated together. |
| `04-groups.jpg` | Groups | Each group has its own chapter. See who joined you and who you played with most this week. |
| `05-feed.jpg` | Live feed | The newest card on top, older ones as rows. |
| `06-welcome.jpg` | Welcome | Open the chronicle or set up social features. The welcome page shows Famulus sharing and party chat status separately. |
| `07-aliases.jpg` | Aliases | The aliases' settings, with a live picture of the chat. |
| `08-bronze.jpg` | Forever bronze | The chronicle in Forever bronze: a bronze frame, gold headings and the game's tabs. |
