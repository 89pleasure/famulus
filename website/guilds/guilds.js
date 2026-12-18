(() => {
  'use strict';

  const byId = id => document.getElementById(id);
  const all = selector => [...document.querySelectorAll(selector)];
  const languages = window.FAMULUS_I18N;
  const output = byId('language');
  const preview = byId('preview');
  const canvas = byId('image');
  const context = canvas.getContext('2d');
  const logo = byId('logo');
  const guild = () => byId('name').value.trim();
  const ui = key => languages[document.documentElement.lang][key];
  const text = key => languages[output.value]['g_' + key];
  const fields = all('[data-i18n]');
  for (const field of fields) languages.en[field.dataset.i18n] = field.innerHTML;
  languages.en.nav_lang = 'Language';
  languages.en.nav_main = 'Main';

  const picker = window.FamulusPick(byId('langs'), item => {
    const code = item.dataset.lang;
    try { localStorage.setItem('famulus-lang', code); } catch { /* private mode */ }
    localize(code);
  });

  function localize(code) {
    document.documentElement.lang = code;
    document.title = 'Famulus · ' + ui('g_nav');
    document.querySelector('meta[name=description]').content = ui('g_intro');
    for (const field of fields) field.innerHTML = ui(field.dataset.i18n);
    for (const field of all('[data-i18n-attr]')) {
      const [attr, key] = field.dataset.i18nAttr.split(':');
      field.setAttribute(attr, ui(key));
    }
    for (const link of all('a[href^="../"]')) link.search = '?lang=' + code;
    picker.mark(item => item.dataset.lang === code);
    byId('langs-current').textContent = code.toUpperCase();
    byId('langs-toggle').setAttribute('aria-label', ui('nav_lang') + ' · ' + code);
    if (!outputChanged) output.value = code;
    render();
  }

  function showTool(id) {
    for (const button of all('.switch button')) {
      const section = byId(button.getAttribute('aria-controls'));
      section.hidden = section.id !== id;
      button.setAttribute('aria-pressed', String(!section.hidden));
    }
  }
  for (const button of all('.switch button')) {
    button.onclick = () => showTool(button.getAttribute('aria-controls'));
  }

  function post() {
    const features = all('fieldset input:checked').map(input => '- ' + languages[output.value][input.value]);
    const heading = guild() ? guild() + ' · Famulus' : text('hello');
    preview.lang = output.value;
    preview.value = [
      '**' + heading + '**',
      text('invite'),
      byId('note').value.trim(),
      features.join('\n'),
      'https://www.curseforge.com/wow/addons/famulus\nhttps://famulus.camp/?lang=' + output.value,
    ].filter(Boolean).join('\n\n');
    byId('feedback').textContent = '';
  }
  byId('copy').onclick = async () => {
    try {
      await navigator.clipboard.writeText(preview.value);
      byId('feedback').textContent = ui('g_copied');
    } catch {
      preview.focus();
      preview.select();
      byId('feedback').textContent = ui('g_manual');
    }
  };

  // Draw the preview at export size so the PNG has exactly the same layout.
  const scene = byId('scene');
  const flame = new Image(128, 128);
  flame.src = '../assets/logo.svg';
  const essentials = Promise.all([document.fonts.load('600 44px Commissioner'), flame.decode()]);
  let background;
  let customLogo, ready = false, loading = false;
  const landscape = () => !scene.selectedOptions[0].hasAttribute('data-panorama');

  async function loadScene() {
    const image = new Image();
    background = image;
    ready = false;
    updateSave();
    byId('result').textContent = '';
    image.src = landscape() ? scene.value + '.webp' : '../assets/' + scene.value + '.svg';
    try {
      await Promise.all([essentials, image.decode()]);
      if (background !== image) return;
      ready = true;
      banner();
      updateSave();
    } catch {
      if (background !== image) return;
      context.clearRect(0, 0, canvas.width, canvas.height);
      byId('result').textContent = ui('g_failed');
    }
  }

  function banner() {
    const accent = byId('color').value;
    const faction = byId('faction').value;
    const name = guild() || text('generic');
    const label = ['WoW Forever', faction && languages[output.value][faction]].filter(Boolean).join('  ·  ');
    canvas.lang = output.value;
    canvas.setAttribute('aria-label', [name, label, text('tag'), text('motto'), 'famulus.camp'].join('. '));
    if (!ready) return;
    window.FamulusBanner(canvas, {
      background, world: landscape(), accent, name, label, tag: text('tag'),
      motto: text('motto'), emblem: customLogo || flame,
    });
  }

  function render() {
    byId('name').placeholder = text('generic');
    post();
    banner();
  }
  let outputChanged = false;
  output.oninput = () => { outputChanged = true; };
  byId('tools').oninput = event => {
    if (event.target === logo || event.target === preview) return;
    if (event.target === scene) loadScene();
    else if (byId('post').contains(event.target)) post();
    else if (byId('banner').contains(event.target)) banner();
    else render();
  };

  function updateSave() {
    byId('save').disabled = !ready || loading;
  }
  function removeLogo() {
    logo.value = '';
    customLogo?.close();
    customLogo = null;
    byId('clear').hidden = true;
    byId('error').textContent = '';
    banner();
  }
  byId('clear').onclick = removeLogo;
  logo.onchange = async () => {
    const file = logo.files[0];
    if (!file) return removeLogo();
    loading = logo.disabled = true;
    byId('clear').hidden = true;
    updateSave();
    try {
      if (!['image/png', 'image/jpeg', 'image/webp'].includes(file.type) || file.size > 5000000) throw Error();
      const bitmap = await createImageBitmap(file);
      customLogo?.close();
      customLogo = bitmap;
      byId('error').textContent = '';
      byId('clear').hidden = false;
      banner();
    } catch {
      removeLogo();
      byId('error').textContent = ui('g_invalid');
    } finally {
      loading = logo.disabled = false;
      updateSave();
    }
  };
  byId('save').onclick = () => {
    const link = document.createElement('a');
    link.download = 'Famulus.png';
    link.href = canvas.toDataURL('image/png');
    link.click();
  };

  let stored;
  try { stored = localStorage.getItem('famulus-lang'); } catch { /* private mode */ }
  const known = code => [...output.options].find(option => option.value === code?.toLowerCase())?.value;
  localize(known(new URLSearchParams(location.search).get('lang')) || known(stored) || 'en');
  showTool('post');
  loadScene();
})();
