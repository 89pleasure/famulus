# Gallery of the CurseForge project page

The pictures are the website's screenshots (`website/assets/shots/<name>-1593.webp`, see
"Window in the header" and "Gallery" in docs/website.md), turned into JPG because the upload
form of CurseForge may not take WebP. Make them in Git Bash (ffmpeg, see "Sound" in
docs/chronicle.md), in the order of the table:

```bash
mkdir -p dist/gallery && i=1 && for n in window-lemon fellows story groups feed welcome aliases bronze; do ffmpeg -loglevel error -y -i "website/assets/shots/$n-1593.webp" -q:v 2 "dist/gallery/$(printf %02d $i)-$n.jpg"; i=$((i+1)); done
```

`dist/gallery/` is in `.gitignore`. When a screenshot on the website changes, upload it here again.
For 0.7.0, replace the Welcome upload with the new capture. The older window captures still
show Fellowship or the previous tab layout and need new in-game captures before reuploading.
The first picture shows real friends' names (the owner allowed them on the website, 2026-11-27).

| File | Title | Description |
|---|---|---|
| `01-window-lemon.jpg` | The chronicle | Your friends' journeys as a picture book, one chapter per play session, with their stats beside it. |
| `02-fellows.jpg` | Campfire | Your closest fellows and everyone you grouped with. |
| `03-story.jpg` | Your story | Your bond with Mira, your numbers and every session together. |
| `04-groups.jpg` | Groups | Who was out with whom, and who you play with most often. |
| `05-feed.jpg` | Live feed | The newest card on top, older ones as rows. |
| `06-welcome.jpg` | Welcome | Open the chronicle or set up social features. The welcome page shows Famulus sharing and party chat status separately. |
| `07-aliases.jpg` | Aliases | The aliases' settings, with a live picture of the chat. |
| `08-bronze.jpg` | Forever bronze | The chronicle in Forever bronze: a bronze frame, gold headings and the game's tabs. |
