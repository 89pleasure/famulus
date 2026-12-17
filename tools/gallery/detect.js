'use strict';

// The modern window has a bright two-pixel rim, inset two pixels from
// the black outer edge at 4K. Count the rim along both axes, then check
// that the four lines actually enclose the same rectangle.
function detect(pixels, width, height) {
  function rim(i, step) {
    return Math.min(pixels[i], pixels[i + step]) >
      Math.max(33, pixels[i - step], pixels[i + 2 * step]) + 26;
  }

  function candidates(length, across, step, stride, minimum, minLength) {
    const lines = [];
    for (let i = 2; i <= length - 4; i++) {
      let count = 0;
      for (let j = 0; j < across; j += 5) {
        if (rim(i * step + j * stride, step)) count++;
      }
      if (count * 5 >= minimum * 0.8) lines.push(i);
    }
    if (lines.length > 32) throw Error('Too many candidate borders. Specify --crop.');
    const pairs = [];
    for (const first of lines) {
      for (const last of lines) {
        const size = last - first + 6;
        if (size >= minLength) pairs.push([first - 2, size]);
      }
    }
    return pairs;
  }

  function coverage(start, step, stride, length) {
    let count = 0;
    for (let i = 0; i < length; i++) {
      if (rim(start + i * stride, step)) count++;
    }
    return count / length;
  }

  const xs = candidates(width, height, 1, width, 1080, 1593);
  const ys = candidates(height, width, width, 1, 1593, 1080);
  const matches = [];
  for (const [left, w] of xs) {
    for (const [top, h] of ys) {
      if (Math.abs(w / h - 1180 / 800) > 0.0015) continue;
      const origin = top * width + left;
      const score = Math.min(
        coverage(origin + 2, 1, width, h),
        coverage(origin + w - 4, 1, width, h),
        coverage(origin + 2 * width, width, 1, w),
        coverage(origin + (h - 4) * width, width, 1, w),
      );
      if (score >= 0.85) matches.push({ left, top, width: w, height: h });
    }
  }
  if (matches.length !== 1) {
    throw Error('Expected one complete modern Famulus frame, found ' + matches.length +
      '. Check resolution and UI scale or pass --crop x,y,width,height.');
  }
  return matches[0];
}

module.exports = detect;
