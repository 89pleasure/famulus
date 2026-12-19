// From the repository root, with sharp available: node tools/make_chronicle_art.js
// Only the selected panorama is bound to the reader's single texture.
const fs = require("node:fs");
const sharp = require("sharp");
const source = fs.readFileSync("tools/chronicle.svg", "utf8");

async function write(name, ...layers) {
    const uses = layers.map(id => '<use xlink:href="#fc-' + id + '"/>').join("");
    const svg = source.replace('<use xlink:href="#fc-temple"/>', uses);
    const { data, info } = await sharp(Buffer.from(svg), { density: 216 })
        .resize(1024, 256).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
    const { width, height } = info;
    // Uncompressed BGRA, bottom row first, with the lower edge fading into the skin.
    const tga = Buffer.alloc(18 + data.length);
    tga[2] = 2;
    tga.writeUInt16LE(width, 12);
    tga.writeUInt16LE(height, 14);
    tga[16] = 32;
    tga[17] = 8;
    for (let y = 0; y < height; y++) {
        const opacity = Math.min(1, (height - y - 1) / 46);
        for (let x = 0; x < width; x++) {
            const src = 4 * (y * width + x);
            const dst = 18 + 4 * ((height - 1 - y) * width + x);
            tga[dst] = data[src + 2];
            tga[dst + 1] = data[src + 1];
            tga[dst + 2] = data[src];
            tga[dst + 3] = Math.round(data[src + 3] * opacity);
        }
    }
    fs.writeFileSync("Famulus/Media/" + name + ".tga", tga);
}

write("vault", "temple");
write("journey", "hill", "lone");
write("rider", "hill", "rider");
write("wilds", "mesa", "lone");
