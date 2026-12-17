'use strict';

// Run from the repository root. See docs/curseforge/gallery.md for examples.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const sharp = require('sharp');
const detect = require('./detect');

const root = path.resolve(__dirname, '../..');
const site = path.join(root, 'website');
const features = ['chronicle', 'exchange', 'readiness', 'campfire', 'aliases'];
const languages = ['en', 'de', 'fr', 'es', 'it'];
const previewWidths = [560, 1118];
const usage = `node tools/gallery --latest <WoW Screenshots folder>
node tools/gallery <chronicle> <exchange> <readiness> <campfire> <aliases>
node tools/gallery <feature>=<file> [...]
Optional: --crop <feature>=<left>,<top>,<width>,<height>
Optional: --apply also updates the selected website images.`;

function latest(folder) {
  // The client uses MMDDYY, so sort by capture time, not directory or copy order.
  const captures = [];
  for (const name of fs.readdirSync(folder)) {
    const match = /^WoWScrnShot_(\d\d)(\d\d)(\d\d)_(\d{6})\.(?:jpe?g|png)$/i.exec(name);
    if (match) captures.push({ name, time: match[3] + match[1] + match[2] + match[4] });
  }
  if (captures.length < features.length) throw Error('Need five WoW screenshots in ' + folder);
  return captures.sort((a, b) => a.time.localeCompare(b.time)).slice(-features.length)
    .map(({ name }) => path.join(folder, name));
}

function parse(args) {
  const crops = new Map(), files = new Map();
  let apply = false, folder;
  const inputs = [];
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--apply') apply = true;
    else if (arg === '--latest') {
      if (folder || !args[i + 1]) throw Error(usage);
      folder = args[++i];
    } else if (arg === '--crop') {
      const match = /^([a-z]+)=(\d+),(\d+),(\d+),(\d+)$/.exec(args[++i]);
      if (!match || crops.has(match[1])) throw Error(usage);
      const [left, top, width, height] = match.slice(2).map(Number);
      crops.set(match[1], { left, top, width, height });
    } else if (arg.startsWith('-')) throw Error(usage);
    else inputs.push(arg);
  }
  if (folder && inputs.length) throw Error(usage);
  const sources = folder ? latest(folder) : inputs;
  const named = !folder && sources.some(file => /^[a-z]+=/.test(file));
  if (!sources.length || (!named && sources.length !== features.length)) throw Error(usage);
  sources.forEach((source, i) => {
    const split = named ? source.indexOf('=') : -1;
    const id = named ? source.slice(0, split) : features[i];
    if ((named && split < 1) || !features.includes(id) || files.has(id)) throw Error('Unknown or repeated feature: ' + id);
    const file = fs.realpathSync(source.slice(split + 1));
    if ([...files.values()].includes(file)) throw Error('Repeated screenshot: ' + file);
    files.set(id, file);
  });
  for (const id of crops.keys()) if (!files.has(id)) throw Error('No screenshot for crop: ' + id);
  return { files, crops, apply };
}

function captions(images) {
  const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
  const window = {};
  const output = {};
  for (const lang of languages) {
    // The local website dictionaries are data scripts. English navigation is in HTML.
    const source = fs.readFileSync(path.join(site, 'i18n', lang + '.js'), 'utf8');
    vm.runInNewContext(source, { window });
    const text = window.FAMULUS_I18N[lang];
    const blocks = images.map(({ id, name }) => {
      const key = id === 'readiness' ? 'cf_tab_readiness' : 'nav_' + id;
      const title = lang === 'en' ? html.match(new RegExp('data-i18n="' + key + '">([^<]+)<'))?.[1] : text[key];
      const caption = text['sh_' + id];
      if (!title || !caption) throw Error('Missing gallery text for ' + lang + '/' + id);
      return [name, title, caption].join('\n');
    });
    output[lang] = blocks.join('\n\n') + '\n';
  }
  return output;
}

async function prepare(id, file, crop) {
  const source = sharp(file, { limitInputPixels: 40000000 });
  const { width, height } = await source.metadata();
  if (!crop) {
    const pixels = await source.clone().removeAlpha().greyscale().raw().toBuffer();
    crop = detect(pixels, width, height);
  }
  if (crop.width < 1593 || !crop.height || crop.width + crop.left > width ||
      crop.height + crop.top > height || Math.abs(crop.width / crop.height - 1.55) > 0.1) {
    throw Error('Invalid crop or insufficient resolution. Need a complete window at least 1593 px wide.');
  }
  const { data, info } = await source.extract(crop).removeAlpha().toColourspace('srgb')
    .raw().toBuffer({ resolveWithObject: true });
  const frame = sharp(data, { raw: info });
  const name = '0' + (features.indexOf(id) + 1) + '-' + id + '.jpg';
  const jpeg = await frame.clone().jpeg({ quality: 92, chromaSubsampling: '4:4:4' }).toBuffer();
  // Encode the native crop directly. Only the smaller previews need a
  // little edge contrast after resizing. Each starts from the original.
  const web = { [id + '-full.webp']: await frame.clone().webp({ lossless: true }).toBuffer() };
  for (const width of previewWidths) {
    web[id + '-' + width + '.webp'] = await frame.clone()
      .resize({ width, kernel: sharp.kernel.lanczos3 })
      .sharpen({ sigma: 0.55, m1: 0.25, m2: 0.5 })
      .webp({ lossless: true }).toBuffer();
  }
  const thumb = await frame.resize(480, 326, { fit: 'contain' }).png().toBuffer();
  console.log(id, path.basename(file), crop);
  return { id, name, crop, jpeg, web, thumb, source: path.basename(file) };
}

async function build(args, base = root) {
  const { files, crops, apply } = parse(args);
  const images = [];
  // Decode one full screen at a time. Validate the entire batch before writing.
  for (const id of features) {
    if (!files.has(id)) continue;
    try {
      images.push(await prepare(id, files.get(id), crops.get(id)));
    } catch (error) {
      throw Error(id + ' (' + path.basename(files.get(id)) + '): ' + error.message);
    }
  }
  const texts = captions(images);
  const cols = Math.min(2, images.length);
  const sheet = await sharp({ create: { width: cols * 492, height: Math.ceil(images.length / cols) * 338,
    channels: 3, background: '#101318' } }).composite(images.map(({ thumb }, i) => ({
    input: thumb, left: 6 + (i % cols) * 492, top: 6 + Math.floor(i / cols) * 338,
  }))).jpeg({ quality: 88 }).toBuffer();

  const parent = path.join(base, 'dist/gallery');
  fs.mkdirSync(parent, { recursive: true });
  const out = fs.mkdtempSync(path.join(parent, 'batch-'));
  const save = (relative, bytes) => {
    const dest = path.join(out, relative);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, bytes);
  };
  save('preview.jpg', sheet);
  save('captures.json', JSON.stringify(images.map(({ id, source, crop }) => ({ id, source, crop })), null, 2) + '\n');
  for (const image of images) {
    save('curseforge/images/' + image.name, image.jpeg);
    for (const [file, bytes] of Object.entries(image.web)) save('website/' + file, bytes);
  }
  for (const lang of languages) save('curseforge/' + lang + '/gallery.txt', texts[lang]);
  console.log('Review:', out);
  if (apply) {
    for (const { web } of images) {
      for (const file of Object.keys(web)) {
        const dest = path.join(base, 'website/assets/shots', file);
        if ([...files.values()].includes(dest)) throw Error('Input is also a destination: ' + dest);
      }
    }
    for (const { web } of images) {
      for (const file of Object.keys(web)) {
        fs.copyFileSync(path.join(out, 'website', file), path.join(base, 'website/assets/shots', file));
      }
    }
    console.log('Updated local website images.');
  }
  return out;
}

if (require.main === module) {
  if (process.argv.includes('--help')) console.log(usage);
  else build(process.argv.slice(2)).catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
module.exports = { build, parse };
