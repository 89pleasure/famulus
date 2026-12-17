'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const sharp = require('sharp');
const { build, parse } = require('.');
const detect = require('./detect');

// Release temporary file handles before cleanup on Windows.
sharp.cache(false);

function workspace(t) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'famulus-gallery-'));
  t.after(() => {
    if (path.dirname(temp) === path.resolve(os.tmpdir()) && path.basename(temp).startsWith('famulus-gallery-')) {
      fs.rmSync(temp, { recursive: true, force: true, maxRetries: 3 });
    }
  });
  return temp;
}

const width = 1990, height = 1400;
function frame(left, top) {
  const pixels = Buffer.alloc(width * height, 16);
  for (const x of [left + 2, left + 1766]) {
    for (let y = top; y < top + 1200; y++) pixels.fill(120, y * width + x, y * width + x + 2);
  }
  for (const y of [top + 2, top + 1196]) {
    for (const i of [y, y + 1]) pixels.fill(100, i * width + left, i * width + left + 1770);
  }
  return pixels;
}

test('detects a moved frame and rejects missing or incomplete borders', () => {
  const pixels = frame(97, 81);
  assert.deepEqual(detect(pixels, width, height), { left: 97, top: 81, width: 1770, height: 1200 });
  pixels.fill(0, 0, width * 100);
  assert.throws(() => detect(pixels, width, height), /complete modern/);
  assert.throws(() => detect(pixels.fill(0), width, height), /complete modern/);
});

test('latest respects capture dates across years, skips unrelated files and rejects duplicates', t => {
  const temp = workspace(t);
  const names = ['120125', '123125', '010126', '010226', '010326', '010426'];
  for (const date of names) fs.writeFileSync(path.join(temp, 'WoWScrnShot_' + date + '_190000.jpg'), '');
  fs.writeFileSync(path.join(temp, 'other.jpg'), '');
  const { files } = parse(['--latest', temp]);
  assert.match(files.get('chronicle'), /123125/);
  assert.match(files.get('aliases'), /010426/);
  const file = files.get('chronicle');
  assert.throws(() => parse(['chronicle=' + file, 'aliases=' + file]), /Repeated screenshot/);
  assert.throws(() => parse(['chronicle=' + file, '--crop', 'aliases=0,0,1770,1200']), /No screenshot/);
});

test('a single capture produces lossless previews and a pixel-exact original, one JPEG, five captions and only updates on request', async t => {
  const temp = workspace(t);
  const shots = path.join(temp, 'website/assets/shots');
  fs.mkdirSync(shots, { recursive: true });
  const image = path.join(temp, 'test.png');
  await sharp(frame(94, 37), { raw: { width, height, channels: 1 } }).ensureAlpha().png().toFile(image);
  const args = ['readiness=' + image];
  const out = await build(args, temp);
  assert.deepEqual(fs.readdirSync(shots), []);
  for (const lang of ['en', 'de', 'fr', 'es', 'it']) {
    assert.match(fs.readFileSync(path.join(out, 'curseforge', lang, 'gallery.txt'), 'utf8'),
      /^03-readiness\.jpg\n.+\n.+\n$/);
  }
  const jpg = await sharp(path.join(out, 'curseforge/images/03-readiness.jpg')).metadata();
  assert.deepEqual([jpg.format, jpg.width, jpg.height], ['jpeg', 1770, 1200]);
  const invalid = path.join(temp, 'bad.png');
  fs.writeFileSync(invalid, 'invalid');
  await assert.rejects(build([...args, 'aliases=' + invalid, '--apply'], temp), /aliases/);
  await assert.rejects(build([...args, '--crop', 'readiness=500,0,1770,1200'], temp), /Invalid crop/);
  assert.deepEqual(fs.readdirSync(shots), []);
  await build([...args, '--apply', '--crop', 'readiness=94,37,1770,1200'], temp);
  assert.equal(fs.readdirSync(shots).length, 3);
  const original = await sharp(image).extract({ left: 94, top: 37, width: 1770, height: 1200 })
    .removeAlpha().raw().toBuffer();
  const native = await sharp(path.join(shots, 'readiness-full.webp')).raw().toBuffer();
  assert.deepEqual(native, original);
  for (const w of [560, 1118]) {
    const file = 'readiness-' + w + '.webp';
    const bytes = fs.readFileSync(path.join(shots, file));
    assert.equal(bytes.toString('ascii', 12, 16), 'VP8L');
    const meta = await sharp(bytes).metadata();
    assert.deepEqual([meta.width, meta.height, meta.format], [w, Math.round(w * 800 / 1180), 'webp']);
    assert.deepEqual(fs.readFileSync(path.join(shots, file)), fs.readFileSync(path.join(out, 'website', file)));
  }
});
