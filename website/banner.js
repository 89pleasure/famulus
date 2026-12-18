// The guild editor and home page examples share the 1200 × 540 PNG layout.
window.FamulusBanner = (canvas, { background, world, accent, name, label, tag, motto, emblem }) => {
  const c = canvas.getContext('2d');
  c.fillStyle = '#0a1012';
  c.fillRect(0, 0, 1200, 540);
  if (world) c.drawImage(background, 0, 0, 1200, 426);
  else c.drawImage(background, -850, 0, 2160, 540);
  const shade = c.createLinearGradient(0, 0, world ? 800 : 1150, 250);
  shade.addColorStop(0, world ? '#070d1180' : '#070d11f5');
  shade.addColorStop(0.6, '#070d1199');
  shade.addColorStop(1, world ? '#070d1100' : '#070d111a');
  c.fillStyle = shade;
  c.fillRect(0, 0, 1200, 540);
  c.fillStyle = '#070d11ed';
  c.fillRect(0, 430, 1200, 110);
  c.fillStyle = accent;
  c.fillRect(0, 426, 1200, 4);
  c.fillRect(68, 78, 64, 5);

  function line(value, x, y, size, width, color = '#fff') {
    c.font = '600 ' + size + 'px Commissioner, sans-serif';
    const scale = Math.min(1, width / c.measureText(value).width);
    c.font = '600 ' + size * scale + 'px Commissioner, sans-serif';
    c.fillStyle = color;
    c.shadowColor = '#000';
    c.shadowBlur = 12;
    c.fillText(value, x, y);
    c.shadowBlur = 0;
  }
  line(label, 68, 134, 30, 760);
  line(name, 64, 243, 86, world ? 590 : 808);
  line(tag, 68, 320, 44, world ? 590 : 790);
  line(motto, 64, 495, 30, 814);
  line('famulus.camp', 922, 495, 30, 230);
  // Keep the camp and the moon clear in the home page landscapes.
  c.save();
  if (world) {
    c.translate(1110, 0);
    c.scale(0.58, 0.58);
    c.translate(-1030, 0);
  }
  c.beginPath();
  c.moveTo(922, 0);
  c.lineTo(922, 284);
  c.lineTo(1030, 360);
  c.lineTo(1138, 284);
  c.lineTo(1138, 0);
  c.fillStyle = '#0b1318e8';
  c.fill();
  c.lineWidth = 6;
  c.strokeStyle = accent;
  c.stroke();
  const ratio = 168 / Math.max(emblem.width, emblem.height);
  const w = emblem.width * ratio, h = emblem.height * ratio;
  c.drawImage(emblem, 1030 - w / 2, 162 - h / 2, w, h);
  c.restore();
};
