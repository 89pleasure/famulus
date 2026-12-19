// What moves and answers on the page: language, navigation, and the demos
// (exchange, readiness, chronicle with live feed, campfire, aliases). The demos rebuild
// what the addon shows, with made-up people; nothing is sent anywhere.
(() => {
  'use strict';

  const root = document.documentElement;
  const I18N = window.FAMULUS_I18N;
  const Scene = window.FamulusScene;
  // Read whenever it matters: the setting can change while the page is open.
  const motion = matchMedia('(prefers-reduced-motion: reduce)');
  const SVG = 'http://www.w3.org/2000/svg';

  const $ = (selector, scope = document) => scope.querySelector(selector);
  const $$ = (selector, scope = document) => [...scope.querySelectorAll(selector)];
  const clamp = (value, low, high) => Math.max(low, Math.min(high, value));

  function make(tag, className, text) {
    const element = document.createElement(tag);
    if (className) element.className = className;
    if (text != null) element.textContent = text;
    return element;
  }

  // Parts joined by "  ·  " into an element: strings, nodes or lists of them.
  function joined(element, parts) {
    parts.filter(Boolean).forEach((part, index) => {
      if (index) element.append('  ·  ');
      element.append(...[].concat(part));
    });
    return element;
  }

  // A class named in a line, in its muted colour (UI.Colored in the addon).
  function classWord(cls) {
    return make('span', `cls cls--${cls}`, t(`cls_${cls}`));
  }

  // "Level 40 Mage" with the class in its colour, as fresh nodes.
  function levelClass(level, cls) {
    const [before, after] = t('tip_level', level, '\u0001').split('\u0001');
    return [before, classWord(cls), after];
  }

  function icon(name, size = 16) {
    const svg = document.createElementNS(SVG, 'svg');
    svg.setAttribute('class', 'icon');
    svg.setAttribute('width', size);
    svg.setAttribute('height', size);
    svg.setAttribute('aria-hidden', 'true');
    const use = document.createElementNS(SVG, 'use');
    use.setAttribute('href', `#i-${name}`);
    svg.append(use);
    return svg;
  }

  // Tabs: arrow keys, Home and End move between the tabs of a list and choose
  // the one they land on; only the chosen tab is in the Tab order.
  function tablist(list) {
    const tabs = $$('[role="tab"]', list);
    const STEP = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 };
    list.addEventListener('keydown', event => {
      const index = tabs.indexOf(event.target);
      if (index < 0) return;
      const step = STEP[event.key];
      const to = step ? (index + step + tabs.length) % tabs.length
        : event.key === 'Home' ? 0 : event.key === 'End' ? tabs.length - 1 : -1;
      if (to < 0) return;
      event.preventDefault();
      tabs[to].focus();
      tabs[to].click();
    });
  }
  function chooseTab(tab, chosen) {
    tab.setAttribute('aria-selected', String(chosen));
    tab.tabIndex = chosen ? 0 : -1;
  }

  // Remembering a choice is a convenience; the page works without it.
  const store = {
    get(key) {
      try { return localStorage.getItem(key); } catch { return null; }
    },
    set(key, value) {
      try { localStorage.setItem(key, value); } catch { /* private mode */ }
    },
    remove(key) {
      try { localStorage.removeItem(key); } catch { /* private mode */ }
    },
  };

  // -------------------------------------------------------------------------
  // Language. English stands in the HTML; collect it once, so that switching
  // back works. Scripts that put text together register a renderer.
  // -------------------------------------------------------------------------

  let lang = 'en';
  const renderers = [];
  const attributeKeys = element => element.dataset.i18nAttr.split(';').map(pair => pair.split(':'));

  for (const element of $$('[data-i18n]')) I18N.en[element.dataset.i18n] = element.innerHTML;
  for (const element of $$('[data-i18n-attr]')) {
    for (const [attribute, key] of attributeKeys(element)) I18N.en[key] = element.getAttribute(attribute);
  }
  I18N.en.meta_title = document.title;
  I18N.en.meta_desc = $('meta[name="description"]').content;

  // Every language must know every key, as in the addon.
  for (const [code, table] of Object.entries(I18N)) {
    const missing = Object.keys(I18N.en).filter(key => table[key] == null);
    if (missing.length) console.warn(`[famulus] ${code} lacks: ${missing.join(', ')}`);
  }

  function t(key, ...values) {
    const table = I18N[lang];
    const text = table && table[key] != null ? table[key] : I18N.en[key];
    if (text == null) return key;
    let index = 0;
    return text.replace(/%[sd]/g, () => values[index++]);
  }

  const pageLinks = $$('a[href^="legal.html"], a[href="guilds/"]');
  function setLanguage(next, remember) {
    lang = I18N[next] ? next : 'en';
    root.lang = lang;
    for (const element of $$('[data-i18n]')) element.innerHTML = t(element.dataset.i18n);
    for (const element of $$('[data-i18n-attr]')) {
      for (const [attribute, key] of attributeKeys(element)) element.setAttribute(attribute, t(key));
    }
    document.title = t('meta_title');
    $('meta[name="description"]').content = t('meta_desc');
    languages.mark(item => item.dataset.lang === lang);
    $('#langs-current').textContent = lang.toUpperCase();
    const toggle = $('#langs-toggle');
    toggle.setAttribute('aria-label', `${t('nav_lang')}: ${$(`#langs-menu [data-lang="${lang}"]`).lastElementChild.textContent}`);
    toggle.title = toggle.getAttribute('aria-label');
    if (remember) store.set('famulus-lang', lang);
    for (const link of pageLinks) link.search = '?lang=' + lang;
    for (const render of renderers) render();
  }

  // The language beside the scene: a button with its code opens the choice.
  const languages = window.FamulusPick($('#langs'), item => setLanguage(item.dataset.lang, true));

  // -------------------------------------------------------------------------
  // Coming in on scroll, drifting with it, and the navigation's state.
  // -------------------------------------------------------------------------

  const revealer = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      entry.target.classList.add('is-in');
      revealer.unobserve(entry.target);
    }
  }, { rootMargin: '0px 0px -7% 0px', threshold: 0.06 });

  function watch(scope) {
    for (const element of $$('.reveal:not(.is-in)', scope)) revealer.observe(element);
  }

  // data-parallax="0.1": the element drifts by that share of its parent's
  // distance from the middle of the screen.
  const drifting = $$('[data-parallax]').map(element => ({
    element,
    anchor: element.parentElement,
    speed: parseFloat(element.dataset.parallax),
    near: false,
  }));
  const nearby = new IntersectionObserver(entries => {
    for (const entry of entries) {
      for (const item of drifting) if (item.anchor === entry.target) item.near = entry.isIntersecting;
    }
    drift();
  }, { rootMargin: '30% 0px' });
  for (const item of drifting) nearby.observe(item.anchor);

  function drift() {
    const middle = innerHeight / 2;
    for (const item of drifting) {
      if (motion.matches) {
        item.element.style.transform = '';
        continue;
      }
      if (!item.near) continue;
      const box = item.anchor.getBoundingClientRect();
      const offset = (box.top + box.height / 2 - middle) * item.speed;
      item.element.style.transform = `translate3d(0,${offset.toFixed(1)}px,0)`;
    }
  }

  const nav = $('#nav');
  let ticking = false;
  function onScroll() {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(() => {
      ticking = false;
      nav.classList.toggle('is-stuck', scrollY > 24);
      drift();
    });
  }
  addEventListener('scroll', onScroll, { passive: true });
  addEventListener('resize', onScroll);
  motion.addEventListener('change', drift);

  // Which section the middle of the screen is in.
  const links = $$('.nav__links a');
  const spy = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      for (const link of links) link.classList.toggle('is-here', link.getAttribute('href') === `#${entry.target.id}`);
    }
  }, { rootMargin: '-45% 0px -50% 0px' });
  for (const section of $$('#top, main > section')) spy.observe(section);

  // -------------------------------------------------------------------------
  // The people of the demos. All of them are made up.
  // -------------------------------------------------------------------------

  const MIRA = 'Mira Stormfeather';
  const BORIN = 'Borin Ironbeard';
  const KAELRIC = 'Kaelric Dornwald';
  const THESSA = 'Thessa Dornwald';
  const YORICK = 'Yorick Talwind';
  const LYSA = 'Lysa Morningdew';
  const ENA = 'Ena Silverbrook';
  const ME = 'Tamsin Ashgrove'; // the player's own character
  const GARRICK = 'Garrick Stonehand'; // a guild member you never grouped with

  const TANK = 'Grimtusk';
  const ALT = 'Balduk';
  const PEOPLE = {
    [TANK]: { level: 40, cls: 'warrior', colour: '#c69b6d' },
    [ALT]: { level: 12, cls: 'hunter', colour: '#aad372' },
    [LYSA]: { level: 39, cls: 'priest', colour: '#ffffff' },
    [ENA]: { level: 37, cls: 'druid', colour: '#ff7c0a' },
    [MIRA]: { level: 40, cls: 'mage', colour: '#3fc7eb' },
    [BORIN]: { level: 31, cls: 'warrior', colour: '#c69b6d' },
    [KAELRIC]: { level: 39, cls: 'paladin', colour: '#f48cba' },
    [THESSA]: { level: 12, cls: 'hunter', colour: '#aad372' },
    [YORICK]: { level: 40, cls: 'rogue', colour: '#fff468' },
    [GARRICK]: { level: 22, cls: 'warrior', colour: '#c69b6d' },
  };

  // A character alias takes priority over an account alias.
  const characterNames = new Map([[MIRA, 'Lena'], [BORIN, 'Jonas']]);
  const accounts = [
    { tag: 'Tom#1234', chars: [TANK, ALT], alias: 'Tom' },
    { tag: 'Papa#5678', chars: [KAELRIC, THESSA], alias: 'Papa' },
  ];
  const accountOf = name => accounts.find(account => account.chars.includes(name));
  const initial = name => ([...name.trim()][0] || '?').toUpperCase();
  const aliasOf = name => characterNames.get(name) || accountOf(name)?.alias;
  const nameOf = name => aliasOf(name) || name;

  // Preview edits in chat and the tooltip only. Save applies them to the other demos.
  const form = $('#alias-form');
  const nameField = $('#alias-name');
  const aliasField = $('#alias-alias');
  const removeAlias = $('#alias-remove');
  const saved = $('#alias-saved');
  const selectedAccount = () => accounts.find(account => account.tag === nameField.value);
  const exampleCharacter = () => selectedAccount()?.chars[0] || nameField.value;
  const storedAlias = () => selectedAccount()?.alias || characterNames.get(nameField.value) || '';
  function draft() {
    const encoder = new TextEncoder();
    let value = '';
    for (const char of aliasField.value.replace(/\|/g, '').trim()) {
      if (encoder.encode(value + char).length > 48) break;
      value += char;
    }
    return value;
  }
  let tipWho = TANK;
  for (const who of [...accounts.map(account => account.tag), ...Object.keys(PEOPLE)]) nameField.append(make('option', '', who));

  function previewName(who) {
    const selected = nameField.value;
    if (selectedAccount()?.chars.includes(who)) return characterNames.get(who) || draft() || who;
    if (who === selected) return draft() || accountOf(who)?.alias || who;
    return nameOf(who);
  }

  function renderTip() {
    const person = PEOPLE[tipWho];
    const tip = $('#tip');
    const name = make('strong', '', tipWho);
    name.style.color = person.colour;
    tip.replaceChildren(name, make('span', '', t('tip_level', person.level, t('cls_' + person.cls))));
    const alias = previewName(tipWho);
    if (alias !== tipWho) {
      const line = make('span', 'tip__alias');
      line.append(make('span', '', t('tt_alias')), make('b', '', alias));
      tip.append(line);
    }
  }

  function updatePreview() {
    saved.textContent = '';
    for (const button of $$('.chat__name', $('#chat'))) {
      button.textContent = previewName(button.dataset.who);
    }
    tipWho = exampleCharacter();
    renderTip();
  }

  function renderChat() {
    const who = exampleCharacter();
    const account = accountOf(who);
    const alt = account?.chars.find(char => char !== who);
    const box = $('#chat');
    box.replaceChildren();
    function line(channel, player, text) {
      const row = make('p', 'chat__line chat__line--' + channel);
      const name = make('button', 'chat__name', previewName(player));
      name.type = 'button';
      name.dataset.who = player;
      name.setAttribute('aria-describedby', 'tip');
      const point = () => {
        if (tipWho === player) return;
        tipWho = player;
        renderTip();
      };
      for (const event of ['pointerenter', 'focus', 'click']) name.addEventListener(event, point);
      if (channel === 'whisper') row.append('[', name, '] ' + t('chat_whispers', t(text)));
      else row.append('[' + t('chat_' + channel) + '] [', name, ']: ' + t(text));
      box.append(row);
    }
    line('guild', who === MIRA ? BORIN : MIRA, 'chat_1');
    line('party', who, who === TANK ? 'chat_2' : 'chat_5');
    if (alt) line('whisper', alt, 'chat_4');
    else line('guild', KAELRIC, 'chat_3');
    renderTip();
  }

  function selectCharacter(who) {
    nameField.value = who;
    tipWho = exampleCharacter();
    aliasField.value = storedAlias();
    removeAlias.disabled = !storedAlias();
    const account = selectedAccount() || accountOf(who);
    $('#alias-pair').textContent = account ? [account.tag, ...account.chars].join(' · ') : '';
    saved.textContent = '';
    renderChat();
  }

  nameField.addEventListener('change', () => selectCharacter(nameField.value));
  aliasField.addEventListener('input', updatePreview);
  function changeAlias(alias) {
    const who = nameField.value;
    const before = storedAlias();
    if (before === alias) {
      saved.textContent = t('ui_feedback_unchanged');
      return;
    }
    if (selectedAccount()) selectedAccount().alias = alias;
    else if (alias) characterNames.set(who, alias);
    else characterNames.delete(who);
    selectCharacter(who);
    refreshFriends();
    renderPreview();
    saved.textContent = alias ? t('al_saved') : t('ui_feedback_alias_removed', before);
  }
  removeAlias.onclick = () => changeAlias('');
  form.addEventListener('submit', event => {
    event.preventDefault();
    const alias = draft();
    if (!alias) {
      saved.textContent = t('ui_alias_need_alias');
      aliasField.focus();
    } else changeAlias(alias);
  });
  selectCharacter(accounts[0].tag);

  function refreshFriends() {
    renderBook();
    renderCampfire();
    renderReadiness();
    renderExchange();
    for (const name of $$('#exchange-mail [data-who]')) name.textContent = labelOf(name.dataset.who);
    recipeExample();
    quickExchange();
    quickPlans();
    memory();
  }

  // The section's title names a friend by example: the character's name in
  // its class colour, the alias in the accent behind it. Both fade out, the
  // next name fades in and its alias follows a moment later, so the naming
  // reads as a second step. It only moves while it is on screen; with
  // reduced motion the first example stands. The first two are the lead's
  // tank and the demo's Papa, then one for fun.
  const TITLE_EXAMPLES = [
    { name: 'Grimtusk', cls: 'warrior', alias: 'Tom' },
    { name: KAELRIC.split(' ')[0], cls: PEOPLE[KAELRIC].cls, alias: 'Papa' },
    { name: 'Balduk', cls: 'hunter', alias: 'BigBossDaddy' },
    { name: 'Dârkñêss', cls: 'warlock', alias: 'Ben' },
    { name: MIRA.split(' ')[0], cls: PEOPLE[MIRA].cls, alias: 'Lena' },
  ];
  const HOLD = 3200; // a complete example stands this long
  const FADE_OUT = 420; // the alias first, the name FADE_STAGGER later
  const FADE_STAGGER = 120;
  const NAME_IN = 650;
  const ALIAS_AFTER = 600; // the alias starts fading in this long after the name
  const ALIAS_IN = 800;
  const SOFT = 'cubic-bezier(0.22, 0.61, 0.36, 1)';
  const FADED = { opacity: 0, filter: 'blur(6px)' };
  const CLEAR = { opacity: 1, transform: 'none', filter: 'blur(0)' };
  const titleEl = $('#alias-title');
  const title = { at: 0, phase: 'out', timer: 0, seen: false, live: null, leaving: [] };

  // One line of the title: the language's sentence around name and alias.
  function titleLine(example) {
    const [before, between, after] = t('al_title', '\u0001', '\u0001').split('\u0001');
    const name = make('span', `aka__name cls cls--${example.cls}`, example.name);
    const word = make('span', 'aka__alias', example.alias);
    const line = make('span');
    line.append(before, name, between, word, after);
    return { line, name, word };
  }

  // Reserve the engraving's column and pick one wrapping mode for every
  // example so the heading stays the same height as the names rotate.
  function fitTitle() {
    if (motion.matches) {
      titleEl.classList.add('is-wrapping');
      return;
    }
    titleEl.classList.remove('is-wrapping');
    const room = titleEl.clientWidth;
    const widest = Math.max(...$$('.aka__ghost', titleEl).map(ghost => ghost.getBoundingClientRect().width));
    titleEl.classList.toggle('is-wrapping', widest > room);
  }

  // Every example stands invisible in the same grid cell as the one that
  // moves, so the title keeps the height of its longest example and the
  // text below does not jump.
  // The example on screen is drawn complete; a fade that was under way when
  // the language changes starts over with the example it left.
  function drawTitle() {
    for (const fade of title.leaving) fade.cancel();
    title.leaving = [];
    title.phase = 'out';
    clearTimeout(title.timer);
    title.timer = 0;
    const first = TITLE_EXAMPLES[0];
    const said = make('span', 'sr-only', t('al_title', first.name, first.alias));
    const stage = make('span', 'aka__stage');
    stage.setAttribute('aria-hidden', 'true');
    if (!motion.matches) {
      for (const example of TITLE_EXAMPLES) {
        const ghost = titleLine(example).line;
        ghost.className = 'aka__ghost';
        stage.append(ghost);
      }
    }
    title.live = titleLine(TITLE_EXAMPLES[title.at]);
    title.live.line.className = 'aka__live';
    stage.append(title.live.line);
    titleEl.textContent = '';
    titleEl.append(said, stage);
    fitTitle();
    scheduleTitle();
  }

  function titleLater(ms) {
    title.timer = setTimeout(titleStep, ms);
  }

  function titleStep() {
    title.timer = 0;
    const live = title.live;
    if (title.phase === 'out') {
      const gone = { ...FADED, transform: 'translateY(-0.12em)' };
      title.leaving = [
        live.word.animate([CLEAR, gone], { duration: FADE_OUT, easing: 'ease-in', fill: 'forwards' }),
        live.name.animate([CLEAR, gone], { duration: FADE_OUT, delay: FADE_STAGGER, easing: 'ease-in', fill: 'forwards' }),
      ];
      title.phase = 'in';
      return titleLater(FADE_OUT + FADE_STAGGER);
    }
    for (const fade of title.leaving) fade.cancel();
    title.leaving = [];
    title.at = (title.at + 1) % TITLE_EXAMPLES.length;
    const example = TITLE_EXAMPLES[title.at];
    live.name.textContent = example.name;
    live.name.className = `aka__name cls cls--${example.cls}`;
    live.word.textContent = example.alias;
    const coming = { ...FADED, transform: 'translateY(0.18em)' };
    live.name.animate([coming, CLEAR], { duration: NAME_IN, easing: SOFT });
    // "backwards" keeps the alias invisible while it waits for the name.
    live.word.animate([coming, CLEAR], { duration: ALIAS_IN, delay: ALIAS_AFTER, easing: SOFT, fill: 'backwards' });
    title.phase = 'out';
    return titleLater(ALIAS_AFTER + ALIAS_IN + HOLD);
  }

  function scheduleTitle() {
    const run = title.seen && !document.hidden && !motion.matches;
    if (!run) {
      clearTimeout(title.timer);
      title.timer = 0;
    } else if (!title.timer) {
      // A complete example stands a while first; a half-finished change goes on.
      titleLater(title.phase === 'out' ? HOLD : 0);
    }
  }

  new IntersectionObserver(entries => {
    title.seen = entries[entries.length - 1].isIntersecting;
    scheduleTitle();
  }, { threshold: 0.5 }).observe(titleEl);
  document.addEventListener('visibilitychange', scheduleTitle);
  motion.addEventListener('change', drawTitle);
  // The width changes with the window, and once the font has loaded.
  let fitting = 0;
  addEventListener('resize', () => {
    cancelAnimationFrame(fitting);
    fitting = requestAnimationFrame(fitTitle);
  });
  if (document.fonts) document.fonts.ready.then(fitTitle);
  renderers.push(drawTitle);
  drawTitle();

  // -------------------------------------------------------------------------
  // 02 Chronicle: the picture book. The entries are the addon's own samples
  // (/fam chronicle demo), told the way the book tells them.
  // -------------------------------------------------------------------------

  // Per kind: the picture's icon (none: the number) and its tone. As
  // PICTURES in Famulus/UI/Book/Layout.lua.
  const PICTURES = {
    level: { tone: 'accent' },
    achievement: { icon: 'star', tone: 'accent' },
    zone: { icon: 'peaks', tone: 'plain' },
    skill: { tone: 'accent' },
    item: { icon: 'chest', tone: 'accent' },
    ability: { icon: 'horseshoe', tone: 'accent' },
    death: { icon: 'skull', tone: 'death' },
    boss: { icon: 'swords', tone: 'boss' },
    // The story of a fellow: time together, and the bond's milestones.
    fellow: { icon: 'people', tone: 'plain' },
    bond: { icon: 'people', tone: 'accent' },
    // The live feed's cards of friends: help offered, nearby, up for a group.
    helped: { icon: 'help', tone: 'accent' },
    nearby: { icon: 'people', tone: 'plain' },
    offer: { icon: 'wave', tone: 'accent' },
  };

  // How much an event weighs, as WEIGHT in Famulus/UI/ChronicleEntries.lua: light
  // cards for deaths and new zones, heavy ones (milestones) for bosses and
  // levels, medium for the rest. The weight sets the picture, the headline,
  // the card's width and its dot on the line.
  const WEIGHT = { death: 'low', zone: 'low', boss: 'high', level: 'high' };
  const weightOf = event => (event.big ? 'high' : WEIGHT[event.kind] || 'medium');

  // ChronicleService reaction sets, with the default first.
  const typical = ['cheer', 'clap', 'fire'];
  const REACTIONS = {
    death: ['sad', 'strong', 'heart'], boss: ['strong', 'cheer', 'clap', 'fire'],
    level: ['cheer', 'clap', 'strong'], skill: ['clap', 'cheer'],
    ability: typical, item: typical, achievement: typical,
  };

  function alternatives(button, choices, choose) {
    let timer;
    function open() {
      clearTimeout(timer);
      if (button.disabled || !button.isConnected || $('dialog[open]')) return;
      const menu = make('dialog', 'demo-menu');
      menu.setAttribute('aria-label', button.id === 'widget-pause' ? t('ui_widget_pause') : button.title);
      const close = make('button', 'chip', '×');
      describe(close, t('fd_dismiss'));
      close.onclick = () => menu.close();
      for (const [value, label, symbol] of choices()) {
        const option = make('button', 'chip', label);
        if (symbol) option.prepend(icon(symbol));
        option.onclick = () => {
          menu.close();
          if (button.isConnected) choose(value);
        };
        menu.append(option);
      }
      menu.append(close);
      menu.onclick = event => { if (event.target === menu) menu.close(); };
      const toast = button.closest('.toast');
      if (toast) {
        toast.picking = true;
        syncCard(toast);
      }
      menu.onclose = () => {
        menu.remove();
        if (toast?.isConnected) {
          toast.picking = false;
          syncCard(toast);
        }
      };
      document.body.append(menu);
      menu.showModal();
    }
    button.oncontextmenu = event => {
      event.preventDefault();
      event.stopPropagation();
      open();
    };
    button.onkeydown = event => {
      if (event.key === 'ContextMenu' || (event.shiftKey && event.key === 'F10')) {
        event.preventDefault();
        open();
      }
    };
    button.onpointerdown = event => {
      if (event.button === 0) timer = setTimeout(open, 480);
    };
    for (const type of ['pointerup', 'pointercancel', 'pointerleave']) {
      button.addEventListener(type, () => clearTimeout(timer));
    }
  }

  function reactionPicker(button, kind, choose) {
    describe(button, t('c_react') + ' · ' + t('c_react_more'));
    alternatives(button, () => REACTIONS[kind].map(id => [id, t('c_reaction_' + id), id]), choose);
  }

  // Newest first. Yesterday holds three deaths in a row and two levels of a
  // friend, so the book shows how it bundles them. A chapter is a session of
  // play; its head is worked out from the events it shows (chapterHead).
  // `from`: friends who reacted to one of your events; `mine`: you reacted
  // to a friend's.
  const CHAPTERS = [
    {
      day: 'c_today',
      ago: 0,
      events: [
        { time: '21:42', kind: 'item', who: MIRA, zone: 'Feralas' },
        { time: '21:25', kind: 'skill', number: 150, who: MIRA, zone: 'Tanaris' },
        { time: '21:10', kind: 'boss', who: BORIN, zone: 'Uldaman', first: true },
        { time: '20:36', kind: 'item', zone: 'Tanaris' },
        { time: '20:05', kind: 'ability', level: 40, big: true },
        { time: '19:48', kind: 'level', number: 40, zone: 'Tanaris', from: [MIRA, BORIN, KAELRIC] },
        { time: '19:02', kind: 'zone', zone: 'Tanaris', level: 39 },
        { time: '18:40', kind: 'death', zone: 'Feralas', level: 39 },
      ],
    },
    {
      day: 'c_yesterday',
      ago: 1,
      events: [
        { time: '23:15', kind: 'ability', who: MIRA, zoneKey: 'fd_elwynn', level: 40, big: true },
        { time: '22:58', kind: 'level', who: BORIN, number: 31, zone: 'Feralas' },
        { time: '22:31', kind: 'level', who: BORIN, number: 30, zone: 'Feralas' },
        { time: '22:20', kind: 'skill', number: 75, zone: 'Uldaman' },
        { time: '21:52', kind: 'death', zone: 'Uldaman', level: 39, from: [BORIN] },
        { time: '21:47', kind: 'death', zone: 'Uldaman', level: 39 },
        { time: '21:44', kind: 'death', zone: 'Uldaman', level: 39 },
        { time: '21:40', kind: 'death', who: BORIN, zone: 'Feralas', level: 29 },
        { time: '21:05', kind: 'level', number: 39, zone: 'Uldaman' },
        { time: '20:30', kind: 'boss', zone: 'Uldaman' },
        { time: '19:10', kind: 'achievement', zone: 'Desolace' },
      ],
    },
  ];

  // What the friends shared: their stats (deaths, creatures defeated,
  // quests, dungeons; the game's statistics).
  const FRIENDS = {
    [MIRA]: { stats: [212, 4810, 388, 41] },
    [BORIN]: { stats: [340, 3102, 251, 27] },
  };
  const CRAFTS = [
    { name: 'n_tailoring', value: 92, max: 150 },
    { name: 'n_cooking', value: 38, max: 75 },
  ];

  // The headline and the line below it, without the place: the book has it
  // in the card's foot, the live feed on the card's last row (Placeless in
  // Famulus/UI/ChronicleEntries.lua). Whose event it is stands above, in both.
  // `named`: a zone discovered names itself, as in the book and the rail.
  function tell(event, named) {
    const level = event.level ? t('c_at_level', event.level) : null;
    switch (event.kind) {
      case 'level': return { title: t('c_level', event.number) };
      case 'death': return { title: t('c_death_nowhere'), detail: level };
      case 'boss': return { title: t(event.first ? 'c_boss_first' : 'c_boss', 'Archaedas') };
      case 'zone': return { title: named ? t('c_zone', event.zone) : t('c_zone_nowhere'), detail: level };
      case 'ability': return { title: t('c_ability_riding'), detail: level };
      case 'item': return { title: t('c_item', t('n_bag')) };
      case 'skill': return { title: t('c_skill', t('n_tailoring'), event.number) };
      // Help offered after your death in Feralas (18:40 today), and who is
      // nearby or up for a group in your zone.
      case 'helped': return { title: t('c_reacted_help'), detail: `${t('c_death_nowhere')}  ·  Feralas` };
      case 'nearby': return { title: t('fd_near_came', 'Tanaris') };
      case 'offer': return { title: t('c_group_offer') };
      default: return { title: t('c_achievement', t('n_challenge')) };
    }
  }

  // "Alias (Character Name)", as ChronicleService.Label; without an alias the name.
  // An alias that is the first name would stand twice: then the name alone.
  const labelOf = name => {
    const alias = aliasOf(name);
    if (!alias) return name;
    return name.split(' ')[0].toLowerCase() === alias.toLowerCase() ? name : `${alias} (${name})`;
  };

  // `count`: how many events a bundled card stands for, in the corner of a
  // picture that has no number of its own.
  function picture(event, count) {
    const look = PICTURES[event.kind];
    const frame = make('span', `pic pic--${look.tone}`);
    frame.append(look.icon ? icon(look.icon, 28) : make('b', '', event.number));
    if (count > 1 && look.icon) frame.append(make('i', 'pic__count', count));
    return frame;
  }

  // Events that follow each other share a card: deaths in the same zone, zones
  // discovered, and levels of the same friend. Your own levels stay single;
  // they are the milestones. As SameRun in Famulus/UI/ChronicleEntries.lua.
  const sameRun = (a, b) => a.kind === b.kind && a.who === b.who
    && ((a.kind === 'death' && a.zone === b.zone) || a.kind === 'zone' || (a.kind === 'level' && a.who != null));

  function runsOf(events) {
    const runs = [];
    for (const event of events) {
      const run = runs[runs.length - 1];
      if (run && sameRun(run[0], event)) run.push(event);
      else runs.push([event]);
    }
    return runs;
  }

  // Headline and line below for a bundle (newest first).
  function tellRun(run) {
    if (run[0].kind === 'death') {
      const levels = run.map(event => event.level);
      const low = Math.min(...levels);
      const high = Math.max(...levels);
      return { title: t('c_deaths_nowhere', run.length), detail: low === high ? t('c_at_level', low) : t('c_at_levels', low, high) };
    }
    if (run[0].kind === 'zone') {
      return { title: t('c_zones', run.length), detail: run.map(event => event.zone).reverse().join(', ') };
    }
    const numbers = run.map(event => event.number);
    return { title: t('c_levels', Math.min(...numbers), Math.max(...numbers)) };
  }

  // The reaction at a card's foot, as UI.ReactionButton. On a friend's card a
  // click reacts to their newest event, and takes it back; a bundle with a
  // reaction anywhere in it takes them all back. Your own card shows how many
  // reacted, and who on the mouse; there is no reaction to yourself.
  function reaction(run, size = 16) {
    const event = run[0];
    const kind = REACTIONS[event.kind]?.[0];
    if (!kind) return null;
    if (!event.who) {
      const from = [...new Set(run.flatMap(each => each.from || []))];
      if (!from.length) return null;
      const badge = make('span', 'react is-lit');
      badge.append(icon(kind, size), make('span', '', from.length));
      badge.title = `${t('c_reactions_from')}: ${from.map(nameOf).join(', ')}`;
      badge.setAttribute('role', 'img');
      badge.setAttribute('aria-label', badge.title);
      return badge;
    }
    const button = make('button', 'react');
    button.type = 'button';
    const current = () => run.find(each => each.mine)?.mine;
    const paint = () => {
      const selected = current();
      button.replaceChildren(icon(selected || kind, size));
      button.classList.toggle('is-lit', !!selected);
      button.setAttribute('aria-pressed', String(!!selected));
      describe(button, t(selected ? 'c_react_given' : 'c_react') + ' · ' + t('c_react_more'));
    };
    const set = value => {
      for (const each of run) each.mine = null;
      event.mine = value;
      paint();
    };
    button.onclick = () => set(current() ? null : kind);
    reactionPicker(button, event.kind, set);
    for (const each of run) visibleReactions.set(each, { paint, button });
    paint();
    return button;
  }

  const visibleReactions = new Map();
  let bookTab = 'all';
  let bookWho = null; // a friend picked in the rail: the book shows only them

  const unread = new Set(CHAPTERS[0].events.filter(event => event.who));
  const kindFilter = $('#book-kind');
  const kinds = { progress: ['level', 'ability', 'skill', 'achievement'], dungeons: ['boss'], deaths: ['death'], travel: ['zone'], items: ['item'] };
  let bookKind = 'all';
  kindFilter.onchange = () => {
    bookKind = kindFilter.value;
    renderBook();
  };
  function markRead(events) {
    for (const event of events) unread.delete(event);
    counter('events', 'sparkle', 'fd_unread', unread.size);
  }
  const presented = new Set();
  function leaveFriends() {
    if (bookTab === 'theirs') markRead(presented);
    presented.clear();
  }
  $('#chronicle').addEventListener('toggle', event => {
    if (event.target.open) renderBook();
    else {
      leaveFriends();
      if (bookKind === 'new') bookKind = 'all';
      renderBook();
    }
  });
  const wanted = event => (bookTab === 'all' || (bookTab === 'mine') === !event.who)
    && (!bookWho || event.who === bookWho)
    && (bookKind === 'all' || (bookKind === 'new' ? unread.has(event) : kinds[bookKind].includes(event.kind)));

  // A day some days back, the way the reader's language writes a date.
  const dateOf = ago => new Date(Date.now() - ago * 86400000)
    .toLocaleDateString(lang === 'en' ? 'en-GB' : lang, { day: 'numeric', month: 'short' });

  // As SessionTitle in Famulus/UI/Book/Sessions.lua: a session of play is named
  // by the part of the day it began in ("This evening", "Yesterday
  // afternoon"); an older one after its weekday ("Sunday evening"), and then
  // its date stands on the left instead of the times. `ago`: days back.
  function sessionTitle(ago, from) {
    const hour = Number(from.slice(0, 2));
    const part = hour < 5 ? 'night' : hour < 11 ? 'morning' : hour < 14 ? 'midday' : hour < 18 ? 'afternoon' : hour < 23 ? 'evening' : 'night';
    const day = hour < 5 ? ago + 1 : ago; // until five in the morning it is the night before
    if (day === 0) return { title: t(`c_when_today_${part}`) };
    if (day === 1) return { title: t(`c_when_yesterday_${part}`) };
    const weekday = new Date(Date.now() - day * 86400000).getDay();
    return { title: t(`c_when_day_${part}`, t(`c_weekday_${weekday}`)), date: dateOf(day) };
  }

  // As TitleChapter in Famulus/UI/ChronicleEntries.lua, from the events shown: from
  // when to when, the session's name by the time it began, the levels you
  // reached (your own events only) and how many events there are; below it
  // the route, the zones of your own events in the order you visited them.
  function chapterHead(chapter, events) {
    let low = Infinity;
    let high = -Infinity;
    for (const event of events) {
      const level = event.who ? null : (event.kind === 'level' ? event.number : event.level);
      if (level) {
        low = Math.min(low, level);
        high = Math.max(high, level);
      }
    }
    const parts = [];
    if (low < Infinity) parts.push(low === high ? t('c_ch_level', low) : t('c_ch_levels', low, high));
    parts.push(events.length === 1 ? t('c_ch_event') : t('c_ch_events', events.length));
    const first = events[events.length - 1].time;
    const last = events[0].time;
    const route = [];
    for (const event of [...events].reverse()) {
      if (!event.who && event.zone && route[route.length - 1] !== event.zone) route.push(event.zone);
    }
    return { title: sessionTitle(chapter.ago, first).title, span: first === last ? first : `${first} – ${last}`, sub: parts.join('  ·  '), route };
  }

  function renderBook() {
    const book = $('#book');
    const options = ['all', ...Object.keys(kinds)];
    if (bookTab === 'theirs' && (unread.size || bookKind === 'new')) options.splice(1, 0, 'new');
    kindFilter.hidden = bookTab === 'groups';
    kindFilter.setAttribute('aria-label', t('c_kind_all'));
    kindFilter.replaceChildren(...options.map(id => new Option(t('c_kind_' + id), id)));
    kindFilter.value = bookKind;
    visibleReactions.clear();
    book.textContent = '';
    // One person's events (My journey, one friend) read top to bottom: one column, as in the addon.
    book.classList.toggle('is-single', Boolean(bookWho) || bookTab === 'mine');
    if (bookTab === 'groups') {
      renderFilter();
      renderGroups(book);
      return;
    }
    for (const chapter of CHAPTERS) {
      const events = chapter.events.filter(wanted);
      if (bookTab === 'theirs' && $('#chronicle').open) events.forEach(event => presented.add(event));
      if (!events.length) continue;

      // The head in one line: from when to when, the session in the book's
      // type, levels and the number of events; a line on each side running
      // out. Below it the route.
      const head = make('header', 'chapter__head');
      const told = chapterHead(chapter, events);
      const before = make('div', 'chapter__side');
      before.append(make('i'), make('p', 'chapter__day', told.span));
      const after = make('div', 'chapter__side');
      after.append(make('p', 'chapter__sub', told.sub), make('i'));
      head.append(before, make('h3', '', told.title), after);
      const section = make('section', 'chapter');
      section.append(head);
      if (told.route.length) {
        const route = make('ol', 'chapter__route');
        told.route.forEach((zone, index) => {
          const stop = make('li');
          if (index) stop.append(icon('chevron', 10));
          stop.append(make('span', '', zone));
          route.append(stop);
        });
        section.append(route);
      }

      const trail = make('div', 'chapter__events');
      for (const run of runsOf(events)) {
        const event = run[0];
        const many = run.length > 1;
        const weight = weightOf(event);
        const told = many ? tellRun(run) : tell(event, true);
        const story = make('article', `story story--${PICTURES[event.kind].tone} story--${weight}${weight === 'high' ? ' is-big' : ''}`);

        // The sunken strip: whose event it is (your own character's too), and
        // when; a bundle names its first and its last time.
        const strip = make('header', 'story__strip');
        const oldest = run[run.length - 1].time;
        strip.append(make('span', '', labelOf(event.who || ME)), make('time', '', many ? `${oldest} – ${event.time}` : event.time));

        const text = make('div', 'story__text');
        text.append(make('h4', '', told.title));
        if (told.detail) text.append(make('p', '', told.detail));
        // The foot: the place, and the reaction at its right.
        const place = event.kind !== 'zone' && run.every(each => each.zone === event.zone) ? event.zone : null;
        const react = reaction(run);
        if (place || react) {
          const foot = make('div', 'story__place');
          foot.append(make('span', '', place || ''));
          if (react) foot.append(react);
          text.append(foot);
        }
        // A friend's levels show the highest one in the picture.
        const shown = many && event.kind === 'level' ? { ...event, number: Math.max(...run.map(each => each.number)) } : event;
        const body = make('div', 'story__body');
        body.append(picture(shown, run.length), text);
        const card = make('div', 'story__card');
        card.append(strip, body);
        story.append(make('span', 'story__dot'), card);
        trail.append(story);
      }

      section.append(trail);
      book.append(section);
    }
    if (!book.children.length) book.append(make('p', 'hint', t('c_empty_kind')));
    renderFilter();
    renderRail();
    spaceDots();
    watch(book);
  }

  // -------------------------------------------------------------------------
  // The rail beside the book, as Famulus/UI/Window/Rail.lua: Everyone shows the week
  // and the friends, My journey the week and the professions, Friends
  // the stats of each friend.
  // -------------------------------------------------------------------------

  const ownEvents = () => CHAPTERS.flatMap(chapter => chapter.events).filter(event => !event.who);
  const number = value => value.toLocaleString(lang === 'en' ? 'en-US' : lang);

  // Everyone with an event in the book, the one heard from last first.
  function friends() {
    const list = [];
    for (const chapter of CHAPTERS) {
      for (const event of chapter.events) {
        if (event.who && !list.some(item => item.who === event.who)) list.push({ who: event.who, event, day: chapter.day });
      }
    }
    return list;
  }

  function railCard(title, note) {
    const card = make('section', 'rcard');
    const head = make('header', 'rcard__head');
    head.append(make('h4', '', title));
    if (note != null) head.append(make('span', '', note));
    card.append(head);
    return card;
  }

  function statGrid(stats) {
    const grid = make('div', 'rcard__stats');
    for (const [label, value, plus] of stats) {
      const cell = make('div', 'rstat');
      const figure = make('p');
      figure.append(make('b', '', value));
      if (plus) figure.append(make('em', '', plus));
      cell.append(figure, make('span', '', label));
      grid.append(cell);
    }
    return grid;
  }

  let focusWho = null; // keep the focus on a person's row when the rail is drawn again

  function personButton(who, line) {
    const name = nameOf(who);
    const button = make('button', 'person');
    button.type = 'button';
    button.dataset.who = who;
    button.setAttribute('aria-pressed', String(bookWho === who));
    // The name with the level at its right; the line below has the whole width.
    const head = make('span', 'person__head');
    head.append(make('strong', '', name), make('span', 'person__level', t('c_p_level', PEOPLE[who].level)));
    const text = make('span', 'person__text');
    text.append(head);
    if (line) text.append(make('span', '', line));
    button.append(make('span', 'avatar', initial(name)), text);
    button.addEventListener('click', () => {
      bookWho = bookWho === who ? null : who;
      focusWho = who;
      renderBook();
    });
    return button;
  }

  function weekCard() {
    const own = ownEvents();
    const counted = (...kinds) => String(own.filter(event => kinds.includes(event.kind)).length);
    const levels = own.filter(event => event.kind === 'level').map(event => event.number);
    const card = railCard(t('c_week'));
    card.append(statGrid([
      [t('c_week_level'), String(Math.max(...levels)), `+${levels.length}`],
      [t('c_week_deaths'), counted('death')],
      [t('c_week_zones'), counted('zone')],
      [t('c_week_crafts'), counted('skill', 'profession')],
    ]));
    return card;
  }

  function friendsCard() {
    const list = friends();
    const card = railCard(t('c_friends'), String(list.length));
    for (const { who, event, day } of list) {
      const when = day === 'c_today' ? event.time : t(day);
      card.append(personButton(who, `${when}  ·  ${tell(event, true).title}`));
    }
    card.append(make('p', 'rcard__hint', t('c_rail_filter')));
    return card;
  }

  function craftsCard() {
    const card = railCard(t('c_crafts'));
    for (const craft of CRAFTS) {
      const bar = make('div', 'rbar');
      const label = make('p');
      label.append(make('span', '', t(craft.name)), make('span', '', `${craft.value} / ${craft.max}`));
      const track = make('span', 'rbar__track');
      const fill = make('i');
      fill.style.width = `${(craft.value / craft.max) * 100}%`;
      track.append(fill);
      bar.append(label, track);
      card.append(bar);
    }
    return card;
  }

  function briefCard(who) {
    const card = make('section', `rcard rcard--brief${bookWho === who ? ' is-picked' : ''}`);
    card.append(personButton(who, aliasOf(who) ? who : null));
    const [deaths, creatures, quests, dungeons] = FRIENDS[who].stats;
    card.append(statGrid([
      [t('c_stat_60'), number(deaths)],
      [t('c_stat_107'), number(creatures)],
      [t('c_stat_98'), number(quests)],
      [t('c_stat_932'), number(dungeons)],
    ]));
    return card;
  }

  function renderRail() {
    const rail = $('#rail');
    rail.textContent = '';
    if (bookTab === 'all') rail.append(weekCard(), friendsCard());
    else if (bookTab === 'mine') rail.append(weekCard(), craftsCard());
    else for (const { who } of friends()) rail.append(briefCard(who));
    if (focusWho) {
      const row = $$('.person', rail).find(button => button.dataset.who === focusWho)
        || $('#book-tabs [aria-selected="true"]');
      row.focus({ preventScroll: true });
      focusWho = null;
    }
  }

  // Above the book while a friend is picked.
  function renderFilter() {
    $('#book-filter').hidden = !bookWho;
    if (bookWho) $('#book-filter-text').textContent = t('c_only_who', nameOf(bookWho));
  }

  $('#book-filter-clear').addEventListener('click', () => {
    focusWho = bookWho; // the button goes away; the focus goes back to the person
    bookWho = null;
    renderBook();
  });

  // Each column runs on by itself, so two events can start at almost the
  // same height. Their dots on the line keep a distance, as in the addon.
  const DOT_GAP = 36;
  const oneColumn = matchMedia('(max-width: 760px)');

  function spaceDots() {
    for (const trail of $$('.chapter__events')) {
      if (!trail.offsetWidth) continue;
      let last = -Infinity;
      for (const story of trail.children) {
        story.style.marginTop = '';
        if (oneColumn.matches) continue;
        const short = DOT_GAP - (story.offsetTop - last);
        if (short > 0) story.style.marginTop = `${parseFloat(getComputedStyle(story).marginTop) + short}px`;
        last = story.offsetTop;
      }
    }
  }

  for (const tab of $$('#book-tabs button')) {
    tab.addEventListener('click', () => {
      if (bookTab !== tab.dataset.book) leaveFriends();
      bookKind = 'all';
      bookTab = tab.dataset.book;
      bookWho = null; // another tab forgets the pick, as in the addon
      for (const other of $$('#book-tabs button')) chooseTab(other, other === tab);
      $('#book').setAttribute('aria-labelledby', tab.id);
      renderBook();
    });
  }
  tablist($('#book-tabs'));

  // -------------------------------------------------------------------------
  // 03 Campfire: who you were in a group with, as in
  // Famulus/UI/Fellows.lua. The people are the addon's samples
  // (/fam fellows demo), with the faces this page already knows.
  // -------------------------------------------------------------------------

  // Bond by time together, in minutes: FellowService.TIERS (0, 1, 10, 40 h).
  const TIERS = [0, 60, 600, 2400];

  // The tier (1 to 4), the way to the next (0 to 1; 1 at the top) and the
  // minutes still to go. As FellowService.Tier.
  function tierOf(minutes) {
    let tier = 1;
    while (tier < TIERS.length && minutes >= TIERS[tier]) tier++;
    if (tier === TIERS.length) return { tier, progress: 1, left: 0 };
    const from = TIERS[tier - 1];
    const to = TIERS[tier];
    return { tier, progress: (minutes - from) / (to - from), left: to - minutes };
  }

  // Per person: how often, how many bosses, minutes in all, and when you met
  // (`ago` in days, your level then). The day log, newest first: zone, the
  // first moment, minutes together, bosses by name with their time, and
  // bosses without a name (`more`, as in a raid). What the log does not
  // cover came before it, as in the addon, which keeps 30 days.
  const UL = (...times) => ['Revelosh', 'Ironaya', 'Archaedas'].map((name, index) => [name, times[index]]);
  const FELLOWS = [
    {
      who: MIRA, now: true, times: 14, bosses: 9, minutes: 1880,
      met: { ago: 9, zone: 'Westfall', level: 34, at: '18:12' },
      days: [
        { ago: 0, zone: 'Tanaris', from: '19:05', minutes: 160 },
        { ago: 2, zone: 'Feralas', from: '18:30', minutes: 205, more: 2 },
        { ago: 4, zone: 'Uldaman', from: '19:10', minutes: 185, kills: UL('19:40', '20:25', '21:50') },
        { ago: 7, zone: 'Desolace', from: '17:45', minutes: 235 },
      ],
    },
    {
      who: BORIN, times: 6, bosses: 7, minutes: 665,
      met: { ago: 6, zone: 'Desolace', level: 36, at: '20:00' },
      days: [
        { ago: 1, zone: 'Uldaman', from: '18:50', minutes: 145, kills: UL('19:20', '19:55', '20:30') },
        { ago: 3, zone: 'Feralas', from: '19:30', minutes: 130, more: 1 },
        { ago: 6, zone: 'Desolace', from: '20:00', minutes: 150 },
      ],
    },
    {
      who: ENA, times: 3, bosses: 5, minutes: 295,
      met: { ago: 12, zone: 'Westfall', level: 33, at: '17:30' },
      days: [
        { ago: 8, zone: 'Desolace', from: '18:00', minutes: 125, more: 2 },
        { ago: 10, zone: 'Uldaman', from: '19:15', minutes: 95, kills: UL('19:45', '20:20', '20:45') },
        { ago: 12, zone: 'Westfall', from: '17:30', minutes: 75 },
      ],
    },
    {
      who: LYSA, times: 1, bosses: 3, minutes: 160,
      met: { ago: 1, zone: 'Uldaman', level: 38, at: '18:50' },
      days: [{ ago: 1, zone: 'Uldaman', from: '18:50', minutes: 160, kills: UL('19:20', '19:55', '20:30') }],
    },
    {
      who: KAELRIC, times: 2, bosses: 0, minutes: 75,
      met: { ago: 4, zone: 'Desolace', level: 37, at: '20:20' },
      days: [
        { ago: 3, zone: 'Desolace', from: '21:00', minutes: 40 },
        { ago: 4, zone: 'Desolace', from: '20:20', minutes: 35 },
      ],
    },
    {
      who: YORICK, times: 1, bosses: 1, minutes: 25,
      met: { ago: 2, zone: 'Feralas', level: 38, at: '22:05' },
      days: [{ ago: 2, zone: 'Feralas', from: '22:05', minutes: 25, more: 1 }],
    },
  ];

  // A shared start time in the sample log identifies one party. Count its
  // bosses once, even when two companions recorded the same fight.
  const openRuns = new Map();
  function renderGroups(book) {
    const runs = new Map();
    const together = new Map();
    for (const { who, days } of FELLOWS) {
      for (const day of days) {
        const id = [day.ago, day.zone, day.from].join('/');
        if (!runs.has(id)) runs.set(id, { ...day, id, members: [] });
        const run = runs.get(id);
        run.minutes = Math.max(run.minutes, day.minutes);
        run.members.push(who);
        if (day.ago < 7) together.set(who, (together.get(who) || 0) + day.minutes);
      }
    }
    let minutes = 0, groups = 0;
    for (const run of [...runs.values()].sort((a, b) => a.ago - b.ago || b.from.localeCompare(a.from))) {
      const count = run.kills?.length || run.more || 0;
      if (run.ago < 7) {
        minutes += run.minutes;
        groups++;
      }
      const card = make('article', 'rcard group-run');
      const end = clock(minutesOf(run.from) + run.minutes);
      const head = make('header', 'rcard__head');
      head.append(make('h3', '', run.zone), make('span', '', when(run.ago) + ' · ' + t('cf_span', run.from, end)));
      const party = make('ul', 'group-party');
      for (const who of [ME, ...run.members]) {
        const member = make('li', '', labelOf(who));
        member.prepend(icon('people'));
        party.append(member);
      }
      card.append(head, party);
      const summary = joined(make('span'), [duration(run.minutes), count && bossesText(count)]);
      if (run.kills) {
        const log = make('details', 'group-log');
        const toggle = make('summary');
        toggle.append(summary);
        log.open = openRuns.get(run.id) ?? (run.ago === 1);
        log.addEventListener('toggle', () => { openRuns.set(run.id, log.open); });
        const list = make('ol');
        for (const [boss, time] of run.kills) {
          const row = make('li');
          row.append(make('time', '', time), make('span', '', t('c_boss', boss)));
          list.append(row);
        }
        log.append(toggle, list);
        card.append(log);
      } else card.append(summary);
      book.append(card);
    }
    const week = railCard(t('c_week'));
    week.classList.add('group-week');
    const met = FELLOWS.filter(fellow => fellow.met.ago < 7).length;
    const tiers = FELLOWS.flatMap(fellow => Object.keys(tierDays(fellow))).filter(day => day < 7).length;
    week.append(statGrid([[t('ch_group_groups'), groups], [t('ch_group_people'), together.size],
      [t('ch_group_time'), duration(minutes)], [t('ui_group_week_met'), met], [t('ui_group_week_tiers'), tiers]]));
    const people = railCard(t('cf_col_time'));
    for (const [who, time] of [...together].sort((a, b) => b[1] - a[1])) {
      const row = make('p', 'group-time');
      row.append(make('span', '', nameOf(who)), make('span', '', duration(time)));
      people.append(row);
    }
    $('#rail').replaceChildren(week, people);
  }

  let fellowSort = 'last'; // the list's order: 'last' or 'time'
  let fellowOpen = null; // whose story is open

  // "2 h 10 min", "25 min".
  const duration = minutes => (minutes < 60 ? t('cf_minutes', minutes) : t('cf_hours', Math.floor(minutes / 60), minutes % 60));
  const capital = text => text.charAt(0).toUpperCase() + text.slice(1);
  const clock = minutes => `${String(Math.floor(minutes / 60) % 24).padStart(2, '0')}:${String(minutes % 60).padStart(2, '0')}`;
  const minutesOf = time => Number(time.slice(0, 2)) * 60 + Number(time.slice(3));
  const when = ago => (ago === 0 ? t('cf_today') : ago === 1 ? t('cf_yesterday') : t('cf_on', dateOf(ago)));
  const tierName = tier => t(`cf_bond_${tier}`);
  const bossesText = count => (count === 1 ? t('cf_boss') : t('cf_bosses', count));

  // What the tiles, the list and the card show of a person.
  function fellowOf(fellow) {
    const alias = aliasOf(fellow.who);
    const person = PEOPLE[fellow.who];
    const bond = tierOf(fellow.minutes);
    const last = fellow.days[0];
    const stats = [duration(fellow.minutes), t('cf_times_short', fellow.times)];
    if (fellow.bosses) stats.push(bossesText(fellow.bosses));
    return {
      ...fellow,
      ...bond,
      name: alias || fellow.who,
      realName: alias ? fellow.who : null,
      colour: person.colour,
      levelClass: () => levelClass(person.level, person.cls),
      lastAgo: last.ago,
      lastText: capital(fellow.now ? t('cf_now') : t('cf_last', when(last.ago), last.zone)),
      lastShort: fellow.now ? t('cf_now_short') : capital(last.ago < 2 ? when(last.ago) : dateOf(last.ago)),
      statsText: stats.join('  ·  '),
      nextText: bond.tier < TIERS.length ? t('cf_bond_next', duration(Math.ceil(bond.left)), tierName(bond.tier + 1)) : '',
      firstText: capital(t('cf_first', when(fellow.met.ago), fellow.met.zone)),
    };
  }

  // The crest with the bond's ring: how far it is to the next tier.
  function crest(shown, size) {
    const ring = make('span', `crest crest--${size}`);
    ring.style.setProperty('--p', shown.progress.toFixed(3));
    const letter = make('b', '', initial(shown.name));
    letter.style.color = shown.colour;
    ring.append(letter);
    ring.setAttribute('aria-hidden', 'true');
    return ring;
  }

  // The tier's badge: in the accent from Trusted on.
  const badge = tier => make('span', `badge${tier >= 3 ? ' is-high' : ''}`, tierName(tier));

  // The speech bubble that opens a whisper (ChatService.Whisper). Nothing is
  // sent until you write; here the hint below the demo says what would happen.
  function whisperButton(who, big) {
    const button = make('button', `whisper${big ? ' whisper--big' : ''}`);
    button.type = 'button';
    button.title = t('cf_whisper_to', nameOf(who));
    button.setAttribute('aria-label', button.title);
    button.append(icon('chat', big ? 20 : 16));
    button.addEventListener('click', () => {
      const feedback = button.closest('.mini')?.querySelector('.mini__feedback')
        || $(button.closest('#readiness') ? '#ready-said' : button.closest('#exchange') ? '#exchange-said' : '#cf-said');
      feedback.textContent = t('cf_whisper_said', who);
    });
    return button;
  }

  // A button with a whisper beside it, in one box: a button cannot hold another.
  function withWhisper(button, who, className) {
    const box = make('div', className);
    box.append(button, whisperButton(who));
    return box;
  }

  function tile(shown, rank) {
    const button = make('button', `ftile${shown.now ? ' is-now' : ''}`);
    button.type = 'button';
    button.dataset.who = shown.who;
    button.append(
      make('span', 'ftile__rank', ['I', 'II', 'III'][rank]),
      crest(shown, 'big'),
      make('strong', 'ftile__name', shown.name),
      joined(make('span', 'ftile__sub'), [shown.levelClass()]),
      badge(shown.tier),
      make('span', 'ftile__stats', shown.statsText),
      make('span', 'ftile__last', shown.lastText),
      make('span', 'ftile__foot', t('cf_story')),
    );
    button.addEventListener('click', () => openStory(shown.who));
    return withWhisper(button, shown.who, 'ftile-box');
  }

  function row(shown) {
    const button = make('button', `frow${shown.now ? ' is-now' : ''}`);
    button.type = 'button';
    button.dataset.who = shown.who;
    const name = make('span', 'frow__name');
    name.append(make('strong', '', shown.name), joined(make('span'), [shown.realName, shown.levelClass()]));
    button.append(crest(shown, 'small'), name, badge(shown.tier), make('span', 'frow__time', duration(shown.minutes)), make('span', 'frow__last', shown.lastShort));
    button.addEventListener('click', () => openStory(shown.who));
    return withWhisper(button, shown.who, 'frow-box');
  }

  function fellowsView(host) {
    const people = FELLOWS.map(fellowOf).sort((a, b) => b.minutes - a.minutes);
    const top = people.slice(0, 3);
    const rest = people.slice(3).sort(fellowSort === 'time'
      ? (a, b) => b.minutes - a.minutes
      : (a, b) => (a.now ? -1 : b.now ? 1 : a.lastAgo - b.lastAgo));

    const tiles = make('div', 'ftiles');
    top.forEach((shown, rank) => tiles.append(tile(shown, rank)));

    const bar = make('div', 'campfire__bar');
    const sort = make('select', 'fsort');
    sort.setAttribute('aria-label', t('cf_sort'));
    for (const value of ['last', 'time']) {
      const option = make('option', '', t(`cf_sort_${value}`));
      option.value = value;
      option.selected = value === fellowSort;
      sort.append(option);
    }
    sort.addEventListener('change', () => {
      fellowSort = sort.value;
      renderCampfire();
      $('#campfire-demo .fsort').focus({ preventScroll: true });
    });
    bar.append(make('h3', 'campfire__title', t('cf_others', rest.length)), sort);

    const list = make('div', 'flist');
    const heads = make('div', 'flist__heads');
    heads.setAttribute('aria-hidden', 'true');
    for (const key of ['name', 'bond', 'time', 'last']) heads.append(make('span', `flist__${key}`, t(`cf_col_${key}`)));
    list.append(heads, ...rest.map(row));

    host.append(make('h3', 'campfire__title', t('cf_closest')), tiles, bar, list);
  }

  // The bond's four steps, the current one glowing.
  function ladder(tier) {
    const steps = make('ol', 'ladder');
    for (let step = 1; step <= TIERS.length; step++) {
      steps.append(make('li', step < tier ? 'is-done' : step === tier ? 'is-here' : '', tierName(step)));
    }
    return steps;
  }

  function profile(shown) {
    const card = make('aside', 'fprofile');
    card.append(
      crest(shown, 'huge'),
      make('h3', 'fprofile__name', shown.name),
      joined(make('p', 'fprofile__sub'), [shown.realName, shown.levelClass()]),
      make('p', `fprofile__status${shown.now ? ' is-now' : ''}`, shown.lastText),
      ladder(shown.tier),
    );
    if (shown.nextText) card.append(make('p', 'fprofile__next', shown.nextText));
    const cells = make('div', 'fprofile__cells');
    for (const [value, label] of [[duration(shown.minutes), t('cf_col_time')], [String(shown.times), t('cf_stat_times')], [String(shown.bosses), t('cf_stat_bosses')]]) {
      const cell = make('div');
      cell.append(make('b', '', value), make('span', '', label));
      cells.append(cell);
    }
    // When you last met stands above already, under the name.
    card.append(cells, make('p', 'fprofile__first', shown.firstText));

    // As in the addon: square icons in one row, named on the mouse. The
    // whisper in the middle, set an alias to its left, and their own events
    // in the chronicle left of that, if there are any.
    const buttons = make('div', 'fprofile__buttons');
    const square = (name, label, action) => {
      const button = make('button', 'iconbtn');
      button.type = 'button';
      button.title = label;
      button.setAttribute('aria-label', label);
      button.append(icon(name, 16));
      button.addEventListener('click', action);
      return button;
    };
    if (FRIENDS[shown.who]) buttons.append(square('flag', t('cf_chronicle'), () => showChronicleOf(shown.who)));
    buttons.append(square('tag', t('cf_alias'), () => editAlias(shown.who)), whisperButton(shown.who, true));
    card.append(buttons);
    return card;
  }

  // One chapter per session of play, the newest first, as FellowStory in
  // Famulus/UI/Window/Options.lua: named like the chronicle's, from when to when on
  // the left (an older one its date), the time together on the right. Inside:
  // where you were on the road, the bosses that fell, the day the bond
  // reached a new tier, and the day you met. The day log knows one stretch a
  // day, so a day is one session here, as in the addon.
  function tierDays(fellow) {
    // The days a new tier was reached (FellowService.Milestones): the walk
    // starts from the time before the log.
    const reached = {};
    let running = Math.max(0, fellow.minutes - fellow.days.reduce((sum, day) => sum + day.minutes, 0));
    let tier = tierOf(running).tier;
    for (const day of [...fellow.days].reverse()) {
      running += day.minutes;
      const now = tierOf(running).tier;
      if (now > tier) reached[day.ago] = tier = now;
    }

    return reached;
  }

  function storyChapters(fellow) {
    const reached = tierDays(fellow);
    const met = { kind: 'bond', big: true, title: t('cf_met'), detail: t('c_at_level', fellow.met.level), time: fellow.met.at, order: -1 };
    let metShown = false;
    const chapters = fellow.days.map(day => {
      const start = minutesOf(day.from);
      const end = clock(start + day.minutes);
      const span = t('cf_span', day.from, end);
      const events = [{ kind: 'fellow', title: t('cf_run', day.zone), detail: day.more ? `${span}  ·  ${bossesText(day.more)}` : span, sort: day.from }];
      for (const [name, time] of day.kills || []) {
        events.push({ kind: 'boss', title: t('c_boss', name), detail: t('c_in', day.zone), time, sort: time });
      }
      if (reached[day.ago]) {
        events.push({ kind: 'bond', big: true, title: t('cf_tier_up', tierName(reached[day.ago]).toLowerCase()), sort: end });
      }
      if (day.ago === fellow.met.ago) {
        events.push({ ...met, sort: fellow.met.at });
        metShown = true;
      }
      // Newest first; the meeting is the oldest of its day.
      events.sort((a, b) => (b.sort > a.sort ? 1 : b.sort < a.sort ? -1 : (b.order || 0) - (a.order || 0)));
      const from = day.ago === fellow.met.ago && fellow.met.at < day.from ? fellow.met.at : day.from;
      const head = sessionTitle(day.ago, from);
      return { day: head.date || `${from} – ${end}`, title: head.title, sub: t('cf_day_time', duration(day.minutes)), events };
    });
    // Met before the day log: a chapter of its own.
    if (!metShown) {
      const head = sessionTitle(fellow.met.ago, fellow.met.at);
      chapters.push({ day: head.date || fellow.met.at, title: head.title, sub: '', events: [met] });
    }
    return chapters;
  }

  function storyCard(event) {
    const look = PICTURES[event.kind];
    const story = make('article', `story story--${look.tone}${event.big ? ' is-big' : ''}`);
    const dot = make('span', 'story__dot');
    const text = make('div', 'story__text');
    text.append(make('h4', '', event.title));
    const line = [event.detail, event.time].filter(Boolean).join('  ·  ');
    if (line) text.append(make('p', '', line));
    const body = make('div', 'story__body');
    body.append(picture(event), text);
    const card = make('div', 'story__card');
    card.append(body);
    story.append(dot, card);
    return story;
  }

  function story(host, who) {
    const fellow = FELLOWS.find(each => each.who === who);
    const shown = fellowOf(fellow);
    const back = make('button', 'campfire__back');
    back.type = 'button';
    const readiness = host.id === 'readiness-demo';
    const backLabel = { fellows: 'cf_back', readiness: 'cf_ready_back', nearby: 'cf_tab_nearby' }[readiness ? 'readiness' : campfireView];
    back.append(icon('chevron', 14), make('span', '', t(backLabel)));
    back.addEventListener('click', () => {
      if (readiness) {
        readyOpen = null;
        renderReadiness();
      } else {
        fellowOpen = null;
        renderCampfire();
      }
      const again = $$('[data-who]', host).find(button => button.dataset.who === who);
      if (again) again.focus({ preventScroll: true });
    });

    const book = make('div', 'book fstory__book is-single');
    book.setAttribute('aria-label', t('cf_story_with', shown.name));
    for (const chapter of storyChapters(fellow)) {
      const head = make('header', 'chapter__head');
      const before = make('div', 'chapter__side');
      before.append(make('i'), make('p', 'chapter__day', chapter.day));
      const after = make('div', 'chapter__side');
      after.append(make('p', 'chapter__sub', chapter.sub), make('i'));
      head.append(before, make('h3', '', chapter.title), after);
      const trail = make('div', 'chapter__events');
      trail.append(...chapter.events.map(storyCard));
      const section = make('section', 'chapter');
      section.append(head, trail);
      book.append(section);
    }
    const grid = make('div', 'fstory');
    grid.append(profile(shown), book);
    host.append(back, grid);
    return back;
  }

  // Nearby: who of your friends and guild is online right now and where,
  // as NearbyService reads the friends list, Battle.net and the guild
  // roster. Nothing is sent, and they need no Famulus. You are level 40 in
  // Tanaris, as the chronicle says.
  const HERE = { zone: 'Tanaris', level: 40 };
  const SIMILAR = 5; // levels apart, as in the addon
  const ONLINE = [
    { who: MIRA, zone: 'Tanaris', from: 'friend' },
    { who: LYSA, zone: 'Tanaris', from: 'guild' },
    { who: YORICK, zone: 'Feralas', from: 'friend' },
    { who: ENA, zone: 'Desolace', from: 'guild' },
    { who: GARRICK, zone: 'Westfall', from: 'guild' },
  ];
  const apart = person => Math.abs(PEOPLE[person.who].level - HERE.level);

  // A row as UI.NearbyList: crest with the bond's ring, alias or name, below
  // it the name, class and where you know them from; level and how far from
  // yours; the zone, yours in the accent; the bond; the whisper. A fellow's
  // row opens your story.
  function nearRow(person) {
    const fellow = FELLOWS.find(each => each.who === person.who);
    const shown = fellow ? fellowOf(fellow) : null;
    const alias = aliasOf(person.who);
    const { level, cls, colour } = PEOPLE[person.who];
    const row = make(shown ? 'button' : 'div', 'frow nrow');
    const name = make('span', 'frow__name');
    name.append(make('strong', '', alias || person.who), joined(make('span'), [alias && person.who, classWord(cls), t(`cf_from_${person.from}`)]));
    const gap = level - HERE.level;
    const levelCell = make('span', 'nrow__level', t('c_p_level', level));
    levelCell.append(make('em', '', gap === 0 ? '\u00b10' : gap > 0 ? `+${gap}` : `\u2212${-gap}`));
    row.append(
      crest(shown || { progress: 0, name: alias || person.who, colour }, 'small'),
      name,
      levelCell,
      make('span', `nrow__zone${person.zone === HERE.zone ? ' is-here' : ''}`, person.zone),
      shown ? badge(shown.tier) : make('span'),
    );
    if (shown) {
      row.type = 'button';
      row.dataset.who = person.who;
      row.title = t('cf_near_story');
      row.addEventListener('click', () => openStory(person.who));
    }
    return withWhisper(row, person.who, 'frow-box');
  }

  function nearbyView(host) {
    const here = ONLINE.filter(person => person.zone === HERE.zone);
    const rest = ONLINE.filter(person => person.zone !== HERE.zone).sort((a, b) => apart(a) - apart(b));
    const similar = rest.filter(person => apart(person) <= SIMILAR);
    const others = rest.filter(person => apart(person) > SIMILAR);
    for (const [title, note, people] of [
      [t('cf_near_here', HERE.zone), null, here],
      [t('cf_near_similar'), t('cf_near_similar_note', SIMILAR), similar],
      [t('cf_near_others'), null, others],
    ]) {
      if (!people.length) continue;
      const bar = make('div', 'campfire__bar');
      const heading = make('h3', 'campfire__title', title);
      if (note) heading.append(make('span', 'campfire__note', note));
      bar.append(heading);
      const list = make('div', 'flist');
      list.append(...people.map(nearRow));
      host.append(bar, list);
    }
  }

  // Quest lists contain the intersection of open quests, independent of the selected destination.
  const dungeons = { uldaman: '41–51', monastery: '34–45' };
  const roleIcons = { t: 'shield', h: 'help', d: 'swords' };
  const plans = [
    { who: LYSA, kinds: ['dungeon'], hours: 1, dungeon: 'uldaman', roles: ['h', 'd'], quests: [1, 2] },
    { who: MIRA, kinds: ['dungeon', 'quests', 'company'], hours: 0, dungeon: 'uldaman', roles: ['d'], quests: [1, 2, 3] },
    { who: YORICK, kinds: ['quests', 'level', 'craft'], hours: 2 },
    { who: ENA, kinds: ['dungeon', 'company', 'pvp'], dungeon: 'monastery', roles: ['t', 'd'], quests: [1, 2] },
  ];
  const ownRoles = new Set(['t']);
  let destination = 'uldaman';
  let savedDestination = destination;
  let savedRoles = new Set(ownRoles);
  const interests = new Set();
  let readyFilter = 'dungeon';
  const readyRoles = new Set();
  const activity = kind => t((['level', 'craft', 'pvp'].includes(kind) ? 'ui_ready_kind_' : 'cf_ready_') + kind);

  const dungeonName = id => t('cf_ready_' + id) + ' (' + dungeons[id] + ')';
  function panorama(id) {
    const frame = make('div', 'ready-panorama');
    const art = make('img');
    art.alt = '';
    art.loading = 'lazy';
    art.src = 'assets/' + (id === 'monastery' ? 'stockade' : id) + '.svg';
    if (id === 'monastery') art.className = 'monastery';
    frame.append(art, make('strong', '', dungeonName(id)));
    return frame;
  }
  function roleList(selected) {
    const row = make('span', 'ready-roles');
    for (const role of selected) {
      const name = make('span', '', t('rd_role_' + role));
      name.prepend(icon(roleIcons[role]));
      row.append(name);
    }
    return row;
  }

  function comparePlans(a, b) {
    const priority = plan => plan.dungeon === savedDestination ? 0 : 1;
    const distance = plan => Math.abs(PEOPLE[plan.who].level - HERE.level);
    return priority(a) - priority(b) || distance(a) - distance(b)
      || (a.hours ?? Infinity) - (b.hours ?? Infinity) || a.who.localeCompare(b.who);
  }

  function readinessView(host) {
    const editor = make('div', 'ready-editor');
    const own = make('div', 'ready-plan');
    const filters = make('div', 'ready-filters');
    const list = make('div', 'ready-cards');
    const roles = make('div', 'ready-filters');
    const cards = [];
    function group(label) {
      const box = make('div', 'ready-choices');
      box.setAttribute('role', 'group');
      box.setAttribute('aria-label', label);
      box.append(make('strong', '', label));
      return box;
    }
    function choice(box, value, title, symbol, selected, onClick) {
      const button = make('button', 'chip chip--ghost', title);
      button.type = 'button';
      button.value = value;
      button.setAttribute('aria-pressed', String(selected));
      button.prepend(icon(symbol));
      button.addEventListener('click', () => onClick(button));
      box.append(button);
    }
    const destinations = group(t('cf_ready_dungeon'));
    const myRoles = group(t('rd_my_roles'));
    const controls = make('div', 'ready-controls');
    const save = make('button', 'chip', t('ui_action_save'));
    save.id = 'plan-save';
    function updateSave() {
      save.disabled = destination === savedDestination && ownRoles.size === savedRoles.size
        && [...ownRoles].every(role => savedRoles.has(role));
    }
    save.onclick = () => {
      savedDestination = destination;
      savedRoles = new Set(ownRoles);
      updateSave();
      showPlans();
      $('#ready-said').textContent = t('ui_feedback_plan_updated');
      if (feature[0] === 'readiness') selectPreview(feature);
    };
    updateSave();
    controls.append(make('h3', '', t('cf_ready_own')), destinations, myRoles, save);
    own.setAttribute('aria-live', 'polite');
    own.append(panorama(destination), roleList(ownRoles));
    editor.append(controls, own);
    for (const id of Object.keys(dungeons)) {
      choice(destinations, id, t('cf_ready_' + id), 'flag', id === destination, button => {
        if (destination === id) return;
        destination = id;
        updateSave();
        $('#ready-said').textContent = t('cf_ready_hint');
        quickPlans();
        for (const other of $$('button', destinations)) other.setAttribute('aria-pressed', String(other === button));
        own.firstChild.replaceWith(panorama(id));
        readyFilter = 'dungeon';
        readyRoles.clear();
        showPlans();
      });
    }
    for (const role of Object.keys(roleIcons)) {
      const label = t('rd_role_' + role);
      choice(myRoles, role, label, roleIcons[role], ownRoles.has(role), button => {
        if (ownRoles.has(role)) ownRoles.delete(role);
        else ownRoles.add(role);
        button.setAttribute('aria-pressed', String(ownRoles.has(role)));
        own.lastChild.replaceWith(roleList(ownRoles));
        $('#ready-said').textContent = t('cf_ready_hint');
        updateSave();
      });
      const count = plans.filter(plan => plan.roles?.includes(role)).length;
      choice(roles, role, label + ' · ' + count, roleIcons[role], readyRoles.has(role), () => {
        if (!readyRoles.delete(role)) readyRoles.add(role);
        applyFilters();
      });
    }
    roles.setAttribute('role', 'group');
    roles.setAttribute('aria-label', t('rd_filter'));
    roles.prepend(make('strong', '', t('rd_filter')));
    function applyFilters() {
      roles.hidden = readyFilter !== 'dungeon';
      for (const button of $$('button', roles)) button.setAttribute('aria-pressed', String(readyRoles.has(button.value)));
      for (const button of filters.children) button.setAttribute('aria-pressed', String(button.value === readyFilter));
      for (const { card, plan } of cards) {
        card.hidden = (readyFilter !== 'all' && !plan.kinds.includes(readyFilter))
          || (readyRoles.size && !plan.roles?.some(role => readyRoles.has(role)));
      }
    }
    function showPlans() {
      // Keep keyboard order in sync with the cards, even when the destination changes.
      cards.sort((a, b) => comparePlans(a.plan, b.plan));
      for (const { card, plan, common, link } of cards) {
        if (plan.dungeon) {
          const shared = plan.dungeon === savedDestination;
          link.hidden = !shared;
          common.hidden = !plan.quests.length;
          card.classList.toggle('ready-match', shared);
        }
        list.append(card);
      }
      applyFilters();
    }
    const symbols = { all: 'people', dungeon: 'shield', quests: 'flag', level: 'star', craft: 'hammer', pvp: 'swords', company: 'chat' };
    for (const kind of Object.keys(symbols)) {
      const count = plans.filter(({ kinds }) => kind === 'all' || kinds.includes(kind)).length;
      if (kind !== 'all' && (!count || count === plans.length)) continue;
      choice(filters, kind, activity(kind) + ' · ' + count, symbols[kind], kind === readyFilter, () => {
        readyFilter = kind;
        readyRoles.clear();
        applyFilters();
      });
    }
    const distance = who => Math.abs(PEOPLE[who].level - HERE.level);
    for (const plan of plans) {
      const { who, kinds, hours, dungeon } = plan;
      const { colour, level, cls } = PEOPLE[who];
      const alias = aliasOf(who);
      const heading = make('strong', '', who);
      if (alias && alias !== who) heading.append(make('span', 'ready-alias', ' (' + alias + ')'));
      const name = heading.textContent;
      const card = make('article', 'ready-card');
      const head = make('div', 'ready-head');
      const details = make('div');
      const open = make('div', 'ready-open');
      open.append(make('strong', '', t('cf_ready_open')));
      const gap = level - HERE.level;
      const tone = distance(who) <= 3 ? 'close' : distance(who) <= 5 ? 'medium' : 'far';
      const sign = gap === 0 ? '±' : gap > 0 ? '+' : '−';
      const delta = make('span', 'ready-gap ready-gap--' + tone, sign + distance(who));
      delta.title = t('cf_ready_your_level', HERE.level) + '. ' + t('cf_ready_' + tone);
      if (hours != null) {
        const age = make('span', 'ready-age', t('cf_ready_age', hours === 0 ? '< 1' : hours));
        age.prepend(icon('clock', 14));
        open.append(age);
      }
      details.append(heading, joined(make('p'), [
        [t('cf_ready_level', level) + ' ', delta], classWord(cls), ONLINE.find(person => person.who === who).zone,
      ]));
      const fellow = FELLOWS.find(each => each.who === who);
      const bond = fellow && tierOf(fellow.minutes);
      const portrait = crest({ progress: bond ? bond.progress : 0, name, colour }, 'small');
      if (bond) {
        portrait.title = tierName(bond.tier) + ' · ' + t('cf_day_time', duration(fellow.minutes));
        portrait.removeAttribute('aria-hidden');
        portrait.setAttribute('role', 'img');
        portrait.setAttribute('aria-label', portrait.title);
      }
      head.append(portrait, details);
      card.append(head, open);
      const entry = { card, plan };
      cards.push(entry);
      if (dungeon) {
        const image = panorama(dungeon);
        const link = make('span', 'ready-link');
        link.title = t('cf_ready_shared');
        link.setAttribute('role', 'img');
        link.setAttribute('aria-label', link.title);
        link.append(icon('link', 20));
        image.append(link);
        const common = make('details', 'ready-common');
        common.append(make('summary', '', t('rd_common') + ' · ' + plan.quests.length));
        const quests = make('ul');
        for (const id of plan.quests) quests.append(make('li', '', t('rd_' + dungeon + '_' + id)));
        common.append(quests);
        card.append(image, roleList(plan.roles), common);
        Object.assign(entry, { common, link });
      }
      const activities = make('ul', 'ready-activities');
      for (const kind of kinds) {
        if (kind === 'dungeon') continue;
        const item = make('li', '', activity(kind));
        item.prepend(icon(symbols[kind], 16));
        activities.append(item);
      }
      if (activities.childElementCount) card.append(activities);
      const actions = make('div', 'ready-actions');
      const interest = make('button', 'chip chip--ghost', t('cf_ready_interest'));
      interest.prepend(icon(interests.has(who) ? 'check' : 'wave'));
      interest.type = 'button';
      interest.setAttribute('aria-label', t('cf_ready_interest_for', name));
      interest.setAttribute('aria-pressed', String(interests.has(who)));
      interest.disabled = interests.has(who);
      interest.addEventListener('click', () => {
        if (interests.has(who)) return;
        interests.add(who);
        interest.disabled = true;
        interest.firstChild.replaceWith(icon('check'));
        interest.setAttribute('aria-pressed', 'true');
        quickPlans();
        $('#ready-said').textContent = t('cf_ready_interest_said', name);
      });
      actions.append(interest, whisperButton(who));
      if (fellow) {
        const storyButton = make('button', 'iconbtn ready-story');
        storyButton.type = 'button';
        storyButton.dataset.who = who;
        storyButton.title = t('cf_story');
        storyButton.setAttribute('aria-label', t('cf_story_with', name));
        storyButton.append(icon('people'));
        storyButton.addEventListener('click', () => openStory(who, true));
        actions.append(storyButton);
      }
      card.append(actions);
    }
    showPlans();
    host.append(editor, filters, roles, list);
  }

  // Everything on the example board is local to this page.
  const posts = [
    { who: MIRA, wanted: ['wool', 'silk', 'plans'], offered: ['leather'] },
    { who: BORIN, wanted: ['wool', 'iron'], offered: ['silk'] },
    { who: LYSA, wanted: ['leather'], offered: ['iron', 'wool', 'vest'] },
  ];
  const stock = { wool: [5, 12], iron: [0, 4] };
  const board = $('#exchange-board');
  const query = $('#exchange-query');
  const allPosts = $('#exchange-all');
  const helpPosts = $('#exchange-help');
  const minePosts = $('#exchange-mine');
  const knownPlan = $('#exchange-known');
  const wantedPosts = $('#exchange-seeking');
  const offeredPosts = $('#exchange-giving');
  const filters = [allPosts, wantedPosts, offeredPosts, minePosts, helpPosts];
  const choices = { wanted: new Set(['plans']), offered: new Set(['wool']) };
  const postDraft = { wanted: new Set(choices.wanted), offered: new Set(choices.offered) };
  const postSave = $('#exchange-save');
  function postChanged() {
    return Object.keys(choices).some(kind => choices[kind].size !== postDraft[kind].size
      || [...choices[kind]].some(key => !postDraft[kind].has(key)));
  }
  function updatePostSave() {
    const empty = !postDraft.wanted.size && !postDraft.offered.size;
    postSave.disabled = empty || !postChanged();
    $('#post-status').textContent = empty ? t('ui_exchange_preview_empty') : '';
  }
  postSave.onclick = () => {
    for (const kind of Object.keys(choices)) choices[kind] = new Set(postDraft[kind]);
    updateMatches();
    renderPreviewPosts();
    updatePostSave();
    $('#post-status').textContent = t('ui_feedback_post_saved');
  };
  const online = who => ONLINE.some(player => player.who === who);
  const fold = value => value.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  let activeFilter = allPosts;

  // A specific request still counts after the recipe is learned.
  const need = key => choices.wanted.has(key)
    || (key === 'vest' && choices.wanted.has('plans') && !knownPlan.checked);
  const canHelp = post => post.wanted.some(key => stock[key] || choices.offered.has(key));
  const forMe = post => post.offered.some(need);

  // The Exchange preview shares choices and inventory with the demo.
  const preview = $('.showcase');
  function previewLabel(symbol, text, style = '') {
    const label = make('span', style, text);
    if (symbol) label.prepend(icon(symbol, 15));
    return label;
  }

  function previewItem(key, kind) {
    const item = make('span', 'showcase__item', t('ex_' + key));
    const tile = make('span', 'material material--' + key);
    tile.append(icon({ wool: 'cloth', silk: 'cloth', leather: 'shield', iron: 'peaks',
      plans: 'hammer', vest: 'hammer' }[key]));
    item.prepend(tile);
    if (!kind) return item;
    const give = kind === 'wanted' && choices.offered.has(key);
    if (give || (kind === 'offered' && need(key))) {
      item.append(make('b', give ? 'give' : 'need', give ? '→' : '←'));
    }
    if (kind === 'wanted' && stock[key]) {
      const [bags, bank] = stock[key];
      item.append(previewLabel('bag', (bags + bank) + 'x', 'showcase__count'));
    }
    return item;
  }

  function previewCard(post) {
    const { cls } = PEOPLE[post.who];
    const card = make('div', 'showcase__card');
    const head = make('div', 'showcase__person');
    const name = make('span', 'cls--' + cls, post.who);
    name.append(make('small', '', t('cls_' + cls)));
    head.append(icon({ mage: 'sparkle', warrior: 'swords', priest: 'star' }[cls], 34), name);
    card.append(head);
    for (const kind of ['wanted', 'offered']) {
      card.append(make('small', '', t('ex_' + kind)));
      for (const key of post[kind]) card.append(previewItem(key, kind));
    }
    card.append(online(post.who) ? previewLabel('chat', t('preview_whisper'), 'showcase__action')
      : make('small', 'showcase__action', t('ex_mail')));
    return card;
  }

  function renderPreviewPosts() {
    if (feature[0] !== 'exchange') return;
    const own = $('.showcase__own', preview);
    const title = make('div', '', t('ex_board_demo'));
    title.append(make('span', '', t('preview_edit')));
    own.replaceChildren(title);
    for (const [kind, label] of [['wanted', 'ex_board_seek'], ['offered', 'ex_board_give']]) {
      const line = make('div');
      line.append(make('small', '', t(label)));
      for (const key of choices[kind]) line.append(previewItem(key));
      if (!choices[kind].size) line.append('—');
      own.append(line);
    }
    const filters = $('.showcase__filters', preview);
    filters.replaceChildren(
      previewLabel('people', t('ex_all') + ' · ' + posts.length),
      previewLabel('chest', t('ex_board_mine') + ' · ' + posts.filter(forMe).length),
      previewLabel('bag', t('ex_help') + ' · ' + posts.filter(canHelp).length),
      previewLabel('search', t('ex_search')),
    );
    $('.showcase__cards', preview).replaceChildren(...posts.map(previewCard));
  }

  // One manual feature selector. The panel links to the full demo and has
  // no nested controls. Keep the buttons in place when switching panels.
  const previewBody = $('.showcase__body', preview);
  const previewNav = $('.showcase__nav', preview);
  const features = [
    ['chronicle', 'book', 'nav_chronicle', 'ch_tab_theirs', previewChronicle],
    ['exchange', 'chest', 'nav_exchange', 'preview_overview', previewExchange],
    ['readiness', 'fire', 'cf_tab_readiness', 'cf_ready_dungeon', previewPlans],
    ['campfire', 'people', 'nav_campfire', 'cf_tab_fellows', previewFellows],
    ['aliases', 'tag', 'nav_aliases', 'ui_alias_name', previewAliases],
  ];
  let feature = features[0];

  function previewExchange() {
    for (const part of ['own', 'filters', 'cards', 'legend']) {
      previewBody.append(make('div', 'showcase__' + part));
    }
    $('.showcase__legend', preview).append(
      previewLabel(null, '← ' + t('ex_board_legend_want'), 'need'),
      previewLabel(null, '→ ' + t('ex_board_legend_offer'), 'give'),
      previewLabel('bag', t('ex_board_legend_stock')),
    );
    renderPreviewPosts();
  }

  function previewPerson(who, showAlias = false) {
    const { colour, cls, level } = PEOPLE[who];
    const row = make('div', 'sample-person');
    const text = make('div', 'cls--' + cls, showAlias ? labelOf(who) : who);
    const line = make('small');
    line.append(...levelClass(level, cls));
    text.append(line);
    row.append(crest({ progress: 0, name: who, colour }, 'small'), text);
    return row;
  }

  function previewChronicle() {
    const timeline = make('div', 'sample-timeline');
    const friends = make('div', 'sample-friends');
    friends.append(make('strong', '', t('ch_tab_theirs')));
    for (const who of [MIRA, BORIN, LYSA]) friends.append(previewPerson(who));
    const toast = make('div', 'sample-toast');
    toast.setAttribute('aria-hidden', 'true');
    const message = make('div', '', t('fd_title'));
    message.prepend(previewLabel('bell', t('fd_eyebrow')));
    toast.append(picture(FEED.ability), message);
    for (const event of [FEED.ability, FEED.item, FEED.skill, FEED.boss, FEED.level]) {
      const row = make('div', 'sample-event');
      const text = make('div');
      text.append(make('span', 'cls--' + PEOPLE[event.who].cls, event.who),
        make('strong', '', tell(event).title), make('small', '', feedLine(event)));
      row.append(picture(event), text, make('small', '', event === FEED.level ? capital(when(1)) : event.time));
      timeline.append(row);
    }
    previewBody.append(timeline, friends, toast);
  }

  function previewPlans() {
    for (const plan of plans.filter(plan => plan.dungeon).sort(comparePlans)) {
      const card = make('div', 'sample-plan');
      card.append(previewPerson(plan.who), panorama(plan.dungeon), roleList(plan.roles),
        make('small', '', t('rd_common')));
      for (const quest of plan.quests) {
        card.append(previewLabel('check', t('rd_' + plan.dungeon + '_' + quest)));
      }
      previewBody.append(card);
    }
  }

  function previewFellows() {
    for (const fellow of FELLOWS.slice(0, 3)) {
      const person = fellowOf(fellow);
      const card = make('div', 'sample-fellow');
      card.append(crest(person, 'big'), make('strong', '', person.name),
        make('small', '', person.realName || t('cls_' + PEOPLE[person.who].cls)), badge(person.tier),
        make('div', '', person.statsText), make('small', '', person.firstText));
      previewBody.append(card);
    }
  }

  function previewAliases() {
    for (const who of [TANK, ALT, MIRA, BORIN]) {
      const line = make('div', 'sample-alias');
      line.append(previewPerson(who), icon('arrow'), make('strong', '', nameOf(who)));
      if (accountOf(who)?.alias && !characterNames.has(who)) line.append(make('small', '', 'Battle.net'));
      previewBody.append(line);
    }
  }

  function selectPreview(next) {
    feature = next;
    const [id, symbol, key, tab, render] = feature;
    preview.dataset.feature = id;
    const link = $('.showcase__main', preview);
    link.href = '#' + id;
    link.setAttribute('aria-label', t('preview_try', t(key)));
    const header = $('.showcase__header', preview);
    const seal = $('.showcase__seal', header);
    $('use:last-child', seal).setAttribute('href', '#seal-' + id);
    const title = make('div');
    title.append(make('strong', '', t(key)), make('small', '', t(id === 'exchange' ? 'preview_desc' : 'preview_' + id)));
    header.replaceChildren(seal, icon(symbol, 38), title, icon('arrow'));
    $('.showcase__tabs', preview).replaceChildren(make('span', '', t(tab)), icon('gear', 15), make('span', '', t('preview_settings')));
    for (const button of $$('button', previewNav)) {
      const active = button.value === id;
      button.classList.toggle('current', active);
      button.setAttribute('aria-pressed', String(active));
    }
    previewBody.replaceChildren();
    render();
  }

  function renderPreview() {
    previewNav.setAttribute('role', 'group');
    previewNav.setAttribute('aria-label', t('preview_features'));
    previewNav.replaceChildren(previewLabel('search', t('preview_search')));
    for (const entry of features) {
      const [id, symbol, key] = entry;
      const button = make('button', '', t(key));
      button.type = 'button';
      button.value = id;
      button.prepend(icon(symbol, 16));
      button.addEventListener('click', () => {
        if (feature !== entry) selectPreview(entry);
      });
      previewNav.append(button);
    }
    for (const [symbol, key] of [['info', 'about'], ['bell', 'news'], ['gear', 'settings']]) {
      previewNav.append(previewLabel(symbol, t('preview_' + key)));
    }
    selectPreview(feature);
  }

  // Start the one-shot notification when the timeline comes into view.
  const previewObserver = new IntersectionObserver(entries => {
    if (!entries.some(entry => entry.intersectionRatio >= 0.35)) return;
    preview.classList.add('in-view');
    previewObserver.disconnect();
  }, { threshold: 0.35 });
  previewObserver.observe(preview);

  // Keep the controls and open inventory details in place while editing.
  for (const [kind, items] of Object.entries({
    wanted: ['silk', 'iron'], offered: ['wool', 'leather'], recipes: ['plans', 'vest'],
  })) {
    for (const key of items) {
      const button = make('button', 'chip chip--ghost');
      button.type = 'button';
      button.value = key;
      const label = make('span');
      label.dataset.i18n = 'ex_' + key;
      button.append(icon('check', 14), label);
      const selected = kind === 'recipes' ? postDraft.wanted : postDraft[kind];
      button.setAttribute('aria-pressed', String(selected.has(key)));
      button.addEventListener('click', () => {
        if (selected.has(key)) selected.delete(key);
        else selected.add(key);
        button.setAttribute('aria-pressed', String(selected.has(key)));
        updatePostSave();
        filterChoices();
      });
      $('#exchange-' + kind).append(button);
    }
  }

  function updateMatches() {
    let help = 0;
    for (const [index, post] of posts.entries()) {
      const card = board.children[index];
      card.classList.toggle('for-me', forMe(post));
      if (card.classList.toggle('can-help', canHelp(post))) help++;
      for (const item of $$('.exchange__item', card)) {
        const { key, kind } = item.dataset;
        const want = kind === 'offered' && need(key);
        const give = kind === 'wanted' && choices.offered.has(key);
        item.classList.toggle('is-wanted', want);
        item.classList.toggle('is-offered', give);
        const marker = $('.exchange__arrow', item);
        marker.textContent = want ? '←' : give ? '→' : '';
        marker.hidden = !want && !give;
        marker.setAttribute('aria-label', t(want ? 'ex_board_legend_want' : 'ex_board_legend_offer'));
      }
    }
    counter('help', 'bag', 'ex_help', help);
    for (const offers of $$('.exchange__offers', board)) offers.hidden = !need(offers.dataset.key);
    filterPosts();
  }

  function filterPosts() {
    $('#exchange-said').textContent = t('ex_hint');
    const term = fold(query.value.trim());
    const counts = new Map(filters.map(button => [button, 0]));
    for (const card of board.children) {
      const matches = new Set();
      for (const group of $$('.exchange__group', card)) {
        let visible = false;
        for (const item of $$('.exchange__item', group)) {
          const { key, kind, search } = item.dataset;
          const hits = [];
          if (search.includes(term)) {
            hits.push(allPosts, kind === 'wanted' ? wantedPosts : offeredPosts);
            if (kind === 'wanted' && (stock[key] || choices.offered.has(key))) hits.push(helpPosts);
            if (kind === 'offered' && need(key)) hits.push(minePosts);
          }
          hits.forEach(hit => matches.add(hit));
          const show = hits.includes(activeFilter);
          (item.closest('details.exchange__stock') || item).hidden = !show;
          item.classList.toggle('is-match', show && !!term);
          visible ||= show;
        }
        group.hidden = !visible;
      }
      card.hidden = !matches.has(activeFilter);
      const mail = $('.ready-actions', card);
      if (!mail.querySelector('button')) {
        mail.textContent = t($('.exchange__group', card).hidden ? 'ui_exchange_ask_mail' : 'ex_mail');
      }
      for (const hit of matches) counts.set(hit, counts.get(hit) + 1);
    }
    const empty = $('#exchange-empty');
    empty.hidden = counts.get(activeFilter) > 0;
    empty.textContent = empty.hidden ? '' : term ? t('ex_empty', query.value.trim())
      : t(activeFilter === helpPosts ? 'ui_exchange_no_help' : 'ex_board_no_mine');
    const labels = ['ex_all', 'ex_wanted', 'ex_offered', 'ex_board_mine', 'ex_help'];
    const icons = ['people', 'search', 'bag', 'chest', 'bag'];
    filters.forEach((button, index) => {
      button.replaceChildren(icon(icons[index]), t(labels[index]) + ' · ' + counts.get(button));
      button.setAttribute('aria-pressed', String(button === activeFilter));
    });
  }

  function boardItem(kind, key) {
    const item = make('span', 'exchange__item');
    const label = t('ex_' + key);
    Object.assign(item.dataset, { kind, key, search: fold(label) });
    const arrow = make('b', 'exchange__arrow');
    arrow.setAttribute('role', 'img');
    item.append(arrow, make('span', '', label), icon('search', 14));
    return item;
  }

  const finder = $('#exchange-find');
  const noItems = make('p', 'hint');
  finder.after(noItems);
  function filterChoices() {
    const term = fold(finder.value.trim());
    let found = false;
    for (const group of $$('.exchange__choices', $('#exchange-editor'))) {
      for (const button of $$('button', group)) {
        const match = fold(button.textContent).includes(term);
        button.hidden = !match && button.getAttribute('aria-pressed') !== 'true';
        button.classList.toggle('is-match', !!term && match);
        found ||= match;
      }
      group.hidden = !group.querySelector('button:not([hidden])');
    }
    noItems.hidden = found;
  }
  finder.oninput = filterChoices;

  // Make a local draft using only bag stock, never the bank total.
  function sampleMail() {
    const mail = $('#exchange-mail');
    const draft = make('output');
    const stack = stock.wool[0] + ' × ' + t('ex_wool');
    const clear = make('button', 'chip chip--ghost', t('ui_reset_page'));
    function address(who, attach) {
      draft.textContent = t('ex_to') + ' · ' + (who || '—') + (attach ? '   /   ' + t('ex_attached') + ' · ' + stack : '');
      for (const button of $$('button', mail)) button.disabled = attach && button !== clear;
      clear.disabled = !who;
    }
    mail.replaceChildren();
    for (const { who, wanted } of posts) {
      if (!wanted.includes('wool')) continue;
      const row = make('div', 'chips');
      const name = make('button', 'chip', labelOf(who));
      name.dataset.who = who;
      name.onclick = () => address(who, false);
      const item = make('button', 'chip', stack);
      item.prepend(icon('bag'));
      describe(item, t('ex_attach') + ' · ' + stack + ' · ' + who);
      item.onclick = () => address(who, true);
      row.append(name, item);
      mail.append(row);
    }
    clear.onclick = () => address('', false);
    mail.append(clear, draft);
    address('', false);
  }
  // The example plan goes to the first smith who can learn it.
  function recipeExample() {
    const example = $('#exchange-recipe');
    const summary = make('summary', 'chip', t('ex_vest'));
    summary.append(icon('chevron', 12));
    const list = make('ul');
    for (const [who, rank] of [[MIRA, 125], [BORIN, 210]]) {
      const smith = make('li', '', labelOf(who) + ' · ' + t('ex_profession') + ' ' + rank);
      if (who === MIRA) {
        smith.className = 'recipe-pick';
        smith.prepend(icon('star'));
      }
      list.append(smith);
    }
    example.replaceChildren(summary, list);
  }
  renderers.push(() => {
    finder.placeholder = t('ex_find');
    finder.setAttribute('aria-label', t('ex_find'));
    noItems.textContent = t('ex_nothing');
    filterChoices();
    sampleMail();
    recipeExample();
  });

  function stockDetails(key) {
    const [bags, bank] = stock[key];
    const details = make('details', 'exchange__stock');
    const summary = make('summary');
    const item = boardItem('wanted', key);
    const total = make('span', 'exchange__total', (bags + bank) + 'x');
    total.prepend(icon('bag'));
    total.append(icon('chevron', 12));
    summary.append(item, total);
    const list = make('ul');
    const wanted = posts.filter(post => post.wanted.includes(key));
    wanted.sort((a, b) => Number(online(b.who)) - Number(online(a.who)));
    for (const { who } of wanted) {
      const alias = aliasOf(who);
      list.append(make('li', online(who) ? 'is-online' : '', alias && alias !== who ? who + ' (' + alias + ')' : who));
    }
    details.append(summary, joined(make('p'), [t('ex_bags', bags), t('ex_bank', bank)]),
      make('strong', '', t('ex_by')), list);
    const suppliers = posts.filter(post => post.offered.includes(key));
    if (suppliers.length) {
      const offers = make('p', 'exchange__offers');
      offers.dataset.key = key;
      offers.append(t('ex_offered') + ' · ' + suppliers.map(post => labelOf(post.who)).join(', '));
      details.append(offers);
    }
    return details;
  }

  function renderExchange() {
    updatePostSave();
    board.replaceChildren();
    for (const post of posts) {
      const { who } = post;
      const { colour, cls, level } = PEOPLE[who];
      const card = make('article', 'ready-card');
      const head = make('div', 'ready-head');
      const info = make('div');
      const heading = make('strong', '', who);
      const alias = aliasOf(who);
      if (alias && alias !== who) heading.append(make('span', 'ready-alias', ' (' + alias + ')'));
      const subtitle = make('p');
      subtitle.append(...levelClass(level, cls));
      info.append(heading, subtitle);
      head.append(crest({ progress: 0, name: who, colour }, 'small'), info);
      card.append(head);
      for (const kind of ['wanted', 'offered']) {
        const group = make('div', 'exchange__group');
        group.append(make('h3', '', t('ex_' + kind)));
        for (const key of post[kind]) {
          group.append(kind === 'wanted' && stock[key] ? stockDetails(key)
            : boardItem(kind, key));
        }
        card.append(group);
      }
      const actions = make('div', 'ready-actions');
      if (online(who)) {
        const button = whisperButton(who);
        button.append(t('cf_whisper_to', nameOf(who)));
        actions.append(button);
      } else actions.append(t('ex_mail'));
      card.append(actions);
      board.append(card);
    }
    updateMatches();
  }

  knownPlan.addEventListener('change', () => {
    updateMatches();
    renderPreviewPosts();
  });
  for (const button of filters) {
    button.addEventListener('click', () => {
      activeFilter = button;
      filterPosts();
    });
  }
  query.addEventListener('input', filterPosts);

  // The short examples use the same people, stock and plans as the full demos.
  const cheer = $('#hero-cheer');
  cheer.onclick = () => {
    cheer.disabled = true;
    $('span', cheer).textContent = t('home_cheered');
    if (!motion.matches) {
      $('.hero-event .icon').animate([
        { transform: 'scale(1)' }, { transform: 'scale(1.45) rotate(-12deg)' }, { transform: 'scale(1)' },
      ], 550);
    }
  };
  renderers.push(() => {
    if (cheer.disabled) $('span', cheer).textContent = t('home_cheered');
  });

  function quickChoices(host, items, selected, label, change) {
    const buttons = $('.mini__choices', host);
    buttons.replaceChildren();
    for (const id of items) {
      const button = make('button', 'chip', label(id));
      button.setAttribute('aria-pressed', String(id === selected));
      button.onclick = () => {
        for (const other of buttons.children) other.setAttribute('aria-pressed', String(other === button));
        change(id);
      };
      buttons.append(button);
    }
  }

  let material = 'wool';
  function quickExchange() {
    const host = $('#mini-exchange');
    const result = $('.mini__result', host);
    quickChoices(host, Object.keys(stock), material, id => t('ex_' + id), id => {
      material = id;
      paint();
    });
    function paint() {
      const [bags, bank] = stock[material];
      const totals = joined(make('div', 'mini__stock'), [t('ex_bags', bags), t('ex_bank', bank)]);
      totals.prepend(icon('bag', 22));
      result.replaceChildren(totals, make('strong', '', t('home_seek')));
      const feedback = make('p', 'mini__feedback');
      for (const post of posts.filter(post => post.wanted.includes(material))) {
        const row = previewPerson(post.who, true);
        row.append(online(post.who) ? whisperButton(post.who) : make('small', '', t('ex_mail')));
        result.append(row);
      }
      result.append(feedback);
    }
    paint();
  }

  function quickPlans() {
    quickChoices($('#mini-plans'), Object.keys(dungeons), destination, id => t('cf_ready_' + id), id => {
      destination = id;
      readyRoles.clear();
      readyFilter = 'dungeon';
      readyOpen = null;
      renderReadiness();
      paintPlans();
    });
    paintPlans();
  }

  function paintPlans() {
    const result = $('#mini-plans .mini__result');
    result.replaceChildren(panorama(destination));
    const feedback = make('p', 'mini__feedback');
    for (const plan of plans.filter(plan => plan.dungeon === destination).sort(comparePlans)) {
      const who = plan.who;
      const row = previewPerson(who, true);
      const join = make('button', 'chip', t('cf_ready_interest'));
      describe(join, t('cf_ready_interest_for', nameOf(who)));
      join.disabled = interests.has(who);
      join.prepend(icon(join.disabled ? 'check' : 'wave'));
      join.onclick = () => {
        interests.add(who);
        join.disabled = true;
        join.firstChild.replaceWith(icon('check'));
        feedback.textContent = t('cf_ready_interest_said', nameOf(who));
        renderReadiness();
      };
      row.append(roleList(plan.roles), join);
      result.append(row);
    }
    result.append(feedback);
  }

  function memory() {
    const fellow = fellowOf(FELLOWS[0]);
    const host = $('#memory');
    const head = make('div', 'memory__head');
    head.append(crest(fellow, 'big'), make('strong', '', labelOf(fellow.who)), badge(fellow.tier));
    host.replaceChildren(head, make('p', '', fellow.firstText), make('p', '', fellow.statsText));
  }

  // Open the right demo before following shortcuts, even from a closed section.
  function openDemo(id) {
    const section = document.getElementById(id);
    const panel = section.matches('details') ? section : $('.more', section);
    if (panel) panel.open = true;
    return panel || section;
  }
  for (const link of [$('#widget-events'), $('#widget-help'), $('#widget-plans'), $('.showcase__main')]) {
    link.addEventListener('click', event => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      const target = openDemo(link.hash.slice(1));
      target.scrollIntoView({ block: 'start' });
      $('summary', target)?.focus({ preventScroll: true });
    });
  }
  function followHistoryLink() {
    if (location.hash === '#chronicle' || location.hash === '#campfire') {
      openDemo(location.hash.slice(1)).scrollIntoView({ block: 'start' });
    }
  }
  window.addEventListener('hashchange', followHistoryLink);
  for (const panel of $$('.more')) {
    panel.addEventListener('toggle', () => {
      if (panel.open) spaceDots();
    });
  }

  let readyOpen = null;

  function renderReadiness() {
    const host = $('#readiness-demo');
    host.replaceChildren();
    if (readyOpen) story(host, readyOpen);
    else readinessView(host);
    $('#ready-said').textContent = readyOpen ? '' : t('cf_ready_hint');
    spaceDots();
  }

  let campfireView = 'fellows';

  function renderCampfire() {
    const host = $('#campfire-demo');
    host.textContent = '';
    host.classList.toggle('is-story', fellowOpen != null);
    if (fellowOpen) story(host, fellowOpen);
    else if (campfireView === 'nearby') nearbyView(host);
    else fellowsView(host);
    $('#cf-said').textContent = fellowOpen ? '' : t({ nearby: 'cf_near_hint', fellows: 'cf_hint' }[campfireView]);
    spaceDots();
  }

  for (const tab of $$('#campfire-tabs button')) {
    tab.addEventListener('click', () => {
      campfireView = tab.dataset.view;
      fellowOpen = null; // another tab closes a story, as in the addon
      for (const other of $$('#campfire-tabs button')) chooseTab(other, other === tab);
      $('#campfire-demo').setAttribute('aria-labelledby', tab.id);
      renderCampfire();
    });
  }
  tablist($('#campfire-tabs'));

  function openStory(who, readiness = false) {
    const host = $(readiness ? '#readiness-demo' : '#campfire-demo');
    if (readiness) {
      readyOpen = who;
      renderReadiness();
    } else {
      fellowOpen = who;
      renderCampfire();
    }
    $('.campfire__back', host).focus({ preventScroll: true });
    const top = host.getBoundingClientRect().top;
    if (top < 0) scrollBy({ top: top - 90, behavior: motion.matches ? 'auto' : 'smooth' });
  }

  // Keep the link from a fellow's story to the compact editor.
  function editAlias(who) {
    openDemo('aliases');
    selectCharacter(who);
    form.scrollIntoView({ behavior: motion.matches ? 'auto' : 'smooth', block: 'center' });
    aliasField.focus({ preventScroll: true });
    aliasField.select();
  }

  // "In the chronicle": their own events, on the chronicle's Friends tab.
  function showChronicleOf(who, event) {
    openDemo('chronicle');
    bookKind = 'all';
    bookTab = 'theirs';
    bookWho = who;
    focusWho = who;
    for (const tab of $$('#book-tabs button')) chooseTab(tab, tab.dataset.book === 'theirs');
    $('#book').setAttribute('aria-labelledby', 'book-tab-theirs');
    renderBook();
    const target = visibleReactions.get(event)?.button;
    if (target) target.focus({ preventScroll: true });
    (target || $('.journal')).scrollIntoView({ behavior: motion.matches ? 'auto' : 'smooth', block: target ? 'center' : 'start' });
  }

  // -------------------------------------------------------------------------
  // Live feed: cards that appear for a few seconds. At most three, the
  // newest on top, as in Famulus/UI/Feed.lua.
  // -------------------------------------------------------------------------

  const MAX_CARDS = 3;

  // Things that happen now, so they fit what the book and the rail say:
  // Mira learns to ride in Elwynn. The separate level 40 and 60 examples
  // are local previews and never create entries in the sample Chronicle.
  // Reuse the actual book entries for stories that appear in both demos.
  const sharedEntries = CHAPTERS.flatMap(chapter => chapter.events).filter(event => event.who);
  const sharedEntry = (who, kind) => sharedEntries.find(event => event.who === who && event.kind === kind);
  const FEED = {
    level: sharedEntry(BORIN, 'level'),
    boss: sharedEntry(BORIN, 'boss'), // the addon's feed shows only first kills by default
    death: sharedEntry(BORIN, 'death'),
    ability: sharedEntry(MIRA, 'ability'),
    skill: sharedEntry(MIRA, 'skill'),
    item: sharedEntry(MIRA, 'item'),
    // As /fam feed test: Mira offers help after your death and arrives in
    // your zone, Borin is up for a group.
    helped: { kind: 'helped', who: MIRA },
    nearby: { kind: 'nearby', who: MIRA },
    offer: { kind: 'offer', who: BORIN, zone: 'Tanaris' },
  };

  // The actions left of the reaction, left to right, as story.actions in
  // Famulus/UI/Feed.lua: help after a death, a group to a friend nearby, and
  // the answers to an offer, an invite and a whisper.
  const ACTIONS = {
    death: ['help'],
    helped: ['chat', 'invite'],
    nearby: ['chat', 'wave'],
    offer: ['chat', 'invite'],
  };
  // Per action its tooltip and what the hint below the demo says it does.
  const ACTION = {
    help: { tip: 'c_action_help', said: 'fd_help_said' },
    wave: { tip: 'c_action_assist', said: 'fd_offer_said' },
    invite: { tip: 'c_action_invite', said: 'fd_invite_said' },
    chat: { tip: 'cf_whisper_to', said: 'cf_whisper_said' },
  };

  function leave(card) {
    if (card.classList.contains('is-leaving')) return;
    clearTimeout(card.timer);
    card.classList.add('is-leaving');
    card.classList.remove('is-in');
    const host = card.parentElement;
    setTimeout(() => card.remove(), 520);
    if (host) arrange(host); // the others move up
  }

  // The last row of a card: the place first, then what else there is to say.
  const feedLine = event => [event.zoneKey ? t(event.zoneKey) : event.zone, tell(event).detail].filter(Boolean).join('  ·  ');

  // Keep the remaining lifetime when the player hovers, tabs into a
  // card, or a milestone temporarily takes the whole stack's place.
  function syncCard(card) {
    if (card.remaining == null || card.classList.contains('is-leaving')) return;
    const held = card.picking || feedCards.hidden || card.querySelector(':focus-visible') ||
      (matchMedia('(hover: hover)').matches && card.matches(':hover'));
    card.style.setProperty('--running', held ? 'paused' : 'running');
    if (held && card.timer) {
      clearTimeout(card.timer);
      card.timer = 0;
      card.remaining = Math.max(0, card.remaining - (performance.now() - card.started));
    } else if (!held && !card.timer) {
      card.started = performance.now();
      card.timer = setTimeout(() => leave(card), card.remaining);
    }
  }

  function stackVisible(visible) {
    feedCards.hidden = !visible;
    for (const card of feedCards.children) syncCard(card);
    if (visible) arrange(feedCards);
  }

  function clearStack() {
    clearTimeout(feedCards.pump);
    feedCards.pump = feedCards.last = 0;
    feedCards.waiting = [];
    for (const card of feedCards.children) clearTimeout(card.timer);
    feedCards.replaceChildren();
  }

  function arrange(host) {
    const cards = $$('.toast:not(.is-leaving)', host);
    const narrow = host.clientWidth < 326;
    let y = 0;
    for (const [index, card] of cards.entries()) {
      const person = narrow ? nameOf(card.person).split(' ')[0] : labelOf(card.person);
      const who = $('.toast__who', card);
      if (who) who.textContent = person;
      $('.toast__line b', card).textContent = person;
      const slim = card.folded ?? (index > 0);
      card.classList.toggle('is-slim', slim);
      $('.toast-toggle', card).setAttribute('aria-expanded', String(!slim));
      card.style.setProperty('--y', y + 'px');
      y += card.offsetHeight + 6;
      const line = $('.toast__line', card);
      if (slim && line.scrollWidth > line.clientWidth) line.title = line.textContent;
      else line.removeAttribute('title');
    }
    for (const count of $$('.toast__count', host)) count.remove();
    if (host.waiting?.length && cards[0]) cards[0].append(make('span', 'toast__count', '+' + host.waiting.length));
  }

  const STEP = 1200;
  function pumpCards() {
    clearTimeout(feedCards.pump);
    if (!feedCards.waiting?.length || feedCards.hidden || paused) return;
    $('.widget-notice', feedCards)?.remove();
    const due = (feedCards.last || 0) + STEP - Date.now();
    if (due > 0) {
      feedCards.pump = setTimeout(pumpCards, due);
      return;
    }
    const cards = $$('.toast:not(.is-leaving)', feedCards);
    if (cards.length >= MAX_CARDS) {
      const old = cards.reverse().find(card => !card.picking && !card.matches(':hover, :focus-within'));
      if (!old) return;
      leave(old);
    }
    enter(feedCards, ...feedCards.waiting.shift());
    if (feedCards.waiting.length) feedCards.pump = setTimeout(pumpCards, STEP);
  }

  function showCard(host, event, seconds) {
    if (paused) return;
    host.waiting ||= [];
    host.waiting.push([event, seconds]);
    pumpCards();
    arrange(host);
  }

  function controls(card, toggle, close) {
    if (toggle) {
      const expand = make('button', 'sr-only toast-toggle');
      expand.setAttribute('aria-label', t('fd_compact') + ' · ' + $('.toast__line', card).textContent);
      expand.onclick = toggle;
      card.prepend(expand);
      card.addEventListener('click', event => {
        if (!event.target.closest('button')) toggle();
      });
    }
    card.addEventListener('contextmenu', event => {
      event.preventDefault();
      close(event.shiftKey);
    });
    card.addEventListener('keydown', event => {
      if (event.key === 'Delete' || event.key === 'Escape') close(event.shiftKey);
    });
    const dismiss = make('button', 'widget-dismiss', '×');
    dismiss.type = 'button';
    describe(dismiss, t('fd_dismiss'));
    dismiss.onclick = event => close(event.shiftKey);
    card.append(dismiss);
  }

  // A card in three rows: whose it is (none for your own), what happened,
  // where; as a row, whose it is and what happened. A friend's card has the
  // reaction at its right end: a click gives it and the card goes a second
  // later. A line along the foot runs out while the card stays; the mouse on
  // the card holds it.
  function enter(host, event, seconds) {
    host.last = Date.now();
    const card = make('div', `toast toast--${PICTURES[event.kind].tone}${event.big ? ' is-big' : ''}`);
    card.person = event.who || ME;
    const text = make('div', 'toast__text');
    if (event.who) text.append(make('p', 'toast__who', labelOf(event.who)));
    text.append(make('strong', '', tell(event).title));
    const line = feedLine(event);
    if (line) text.append(make('span', '', line));
    card.classList.toggle('is-tall', text.childElementCount === 3);
    const row = make('p', 'toast__line');
    row.append(make('b', '', labelOf(event.who || ME)), `  ·  ${tell(event).title}`);
    card.append(picture(event), text, row);
    // A button gives once and the card goes a second later; help and the
    // reaction are one or the other. A whisper is never given.
    const addButton = (name, tip, said, gives) => {
      const button = make('button', 'react react--feed');
      button.type = 'button';
      button.title = tip;
      button.setAttribute('aria-label', tip);
      button.append(icon(name, 18));
      const act = selected => {
        if (gives && (card.given || card.classList.contains('is-leaving'))) return;
        feedReturn.hidden = true;
        feedHint.textContent = said || t('fd_reacted', labelOf(event.who));
        if (!gives) return;
        if (!said || name === 'help') {
          event.mine = selected;
          markRead([event]);
          visibleReactions.get(event)?.paint();
          feedReturn.hidden = false;
          feedReturn.onclick = () => showChronicleOf(event.who, event);
        }
        button.replaceChildren(icon(selected, 18));
        button.classList.add('is-lit');
        clearTimeout(card.timer);
        card.timer = 0;
        card.remaining = 1000;
        syncCard(card);
        card.given = true;
      };
      button.onclick = () => act(name);
      if (!said) reactionPicker(button, event.kind, act);
      card.append(button);
    };
    if (event.who) {
      for (const name of ACTIONS[event.kind] || []) {
        const { tip, said } = ACTION[name];
        addButton(name, t(tip, nameOf(event.who)), t(said, nameOf(event.who)), name !== 'chat');
      }
      const kind = REACTIONS[event.kind]?.[0];
      if (kind) addButton(kind, t('c_react'), null, true);
    }
    controls(card, () => {
      card.folded = !card.classList.contains('is-slim');
      arrange(host);
    }, all => all ? clearStack() : leave(card));
    if (Number.isFinite(seconds)) {
      const bar = make('i', 'toast__bar');
      bar.style.animationDuration = seconds + 's';
      card.append(bar);
      card.remaining = seconds * 1000;
    }
    for (const type of ['mouseenter', 'mouseleave', 'focusin', 'focusout']) {
      card.addEventListener(type, () => queueMicrotask(() => {
        if (!card.isConnected) return;
        syncCard(card);
        if (type === 'mouseleave' || type === 'focusout') pumpCards();
      }));
    }
    host.prepend(card);
    arrange(host);
    syncCard(card);
    requestAnimationFrame(() => {
      if (!card.classList.contains('is-leaving')) card.classList.add('is-in');
    });
  }

  // Shows the events in turn while `anchor` is on screen; nothing runs while
  // it is not (also not while it is hidden by the layout), or while the tab
  // is in the background. Whoever asks for less motion gets a still picture
  // instead: two cards that stay. Returns a function that starts over, for
  // when the language changes.
  function play(host, anchor, order, every, seconds) {
    let index = 0;
    let timer = 0;
    let first = 0;
    let onScreen = false;
    const next = () => {
      if (autoEvents && !paused && !host.hidden && !host.querySelector(':focus-visible') &&
          !(matchMedia('(hover: hover)').matches && host.querySelector('.toast:hover'))) {
        showCard(host, FEED[order[index++ % order.length]], seconds);
      }
    };
    // A language or motion change replaces the entire queue, including pending timers.
    const reset = () => {
      clearStack();
      if (motion.matches && !paused && autoEvents) {
        enter(host, FEED[order[1]], Infinity);
        enter(host, FEED[order[0]], Infinity);
        host.last = 0;
      }
    };
    const sync = () => {
      const run = onScreen && !document.hidden && !motion.matches;
      if (run && !timer) {
        if (!host.childElementCount) first = setTimeout(next, 900);
        timer = setInterval(next, every);
      } else if (!run && timer) {
        clearTimeout(first);
        clearInterval(timer);
        timer = 0;
      }
    };
    const start = () => {
      clearTimeout(first);
      clearInterval(timer);
      timer = index = 0;
      reset();
      sync();
    };
    new IntersectionObserver(entries => {
      onScreen = entries[entries.length - 1].isIntersecting;
      sync();
    }, { threshold: 0.3 }).observe(anchor);
    document.addEventListener('visibilitychange', sync);
    motion.addEventListener('change', start);
    if (motion.matches) reset();
    return start;
  }

  // Announce manually triggered events without reading the whole rotating feed.
  const feedCards = $('#feed-toasts');
  const feedSaid = $('#feed-said');
  const feedHint = $('#feed-hint');
  const feedReturn = $('#feed-return');
  renderers.push(() => { feedReturn.hidden = true; });
  for (const chip of $$('[data-feed]')) {
    chip.addEventListener('click', () => {
      feedReturn.hidden = true;
      feedHint.textContent = t('fd_hint');
      const event = FEED[chip.dataset.feed];
      toggleSettings(false);
      showCard(feedCards, event, motion.matches ? Infinity : 7);
      feedSaid.textContent = [event.who && labelOf(event.who), tell(event).title, feedLine(event)].filter(Boolean).join(', ');
    });
  }

  // Toolbar shortcuts, local settings and two silent milestone scenes.
  const feedView = $('#feed-view');
  const spot = $('#feed-spot');
  const mover = $('#feed-mover');
  const stage = $('#widget-stage');
  const pause = $('#widget-pause');
  const gear = $('#widget-settings');
  const options = $('#widget-options');
  let paused = false, autoEvents = true, celebratePaused = false;
  let resumeTimer, finale, applause, dragged;
  const milestones = [];
  function describe(element, title) {
    element.title = title;
    element.setAttribute('aria-label', title);
  }

  function counter(id, symbol, label, n) {
    const link = $('#widget-' + id);
    link.replaceChildren(icon(symbol, 14), String(n));
    describe(link, t(label) + ' · ' + n);
    link.classList.toggle('is-muted', n === 0);
  }
  $('#widget-events').addEventListener('click', () => {
    $('#book-tab-theirs').click();
  });
  $('#widget-help').addEventListener('click', () => {
    query.value = '';
    if (activeFilter !== helpPosts) helpPosts.click();
    else filterPosts();
  });
  function paintPause() {
    pause.replaceChildren(icon(paused ? 'play' : 'pause'));
    describe(pause, t(paused ? 'fd_resume' : 'fd_pause') + ' · ' + t('ui_widget_duration'));
    pause.setAttribute('aria-pressed', String(paused));
    for (const chip of $$('[data-feed]')) chip.disabled = paused;
    for (const chip of $$('[data-milestone]')) chip.disabled = paused && !celebratePaused;
  }

  function finishMilestone(all = false) {
    clearInterval(applause);
    clearTimeout(finale);
    stage.replaceChildren();
    stage.hidden = true;
    if (all) {
      milestones.length = 0;
      clearStack();
    }
    if (milestones.length) celebrate(milestones.shift());
    else {
      stackVisible(options.hidden);
      pumpCards();
    }
  }

  function celebrate({ level, own }) {
    if (paused && !celebratePaused) return;
    if (!stage.hidden) {
      milestones.push({ level, own });
      return;
    }
    toggleSettings(false);
    stackVisible(false);
    const high = level === 60;
    const person = own ? ME : high ? 'Lina' : labelOf(MIRA);
    const card = make('div', 'milestone ' + (high ? 'is-gold' : 'is-silver'));
    const art = make('div', 'milestone-art');
    art.setAttribute('aria-hidden', 'true');
    const badge = make('div', 'milestone-badge', String(level));
    const symbol = high ? 'crown' : 'horseshoe';
    art.append(make('i', 'milestone-rays'), make('i', 'milestone-wave'), icon(symbol), badge, icon(symbol));
    if (!motion.matches) {
      for (let i = 0; i < 28; i++) {
        const spark = make('i', 'milestone-spark');
        spark.style.setProperty('--x', ((i * 0.618 % 1) - 0.5) * 315 + 'px');
        spark.style.setProperty('--lag', (i % 5) * 0.16 + 's');
        spark.style.setProperty('--drift', (i % 2 ? 1 : -1) * (8 + i % 16) + 'px');
        art.append(spark);
      }
    }
    const title = make('strong', '', t('c_level', level));
    const name = make('span', 'milestone-name', person);
    card.append(art, title, name);
    if (own) {
      const total = make('div', 'milestone-total');
      const count = make('b');
      const guests = [MIRA, LYSA, ENA, YORICK];
      let n = 0;
      const receive = () => {
        n++;
        count.textContent = String(n);
        total.title = t('c_reactions_from') + ' · ' + guests.slice(0, n).map(nameOf).join(', ');
        if (n === guests.length) clearInterval(applause);
      };
      total.append(icon('cheer'), count);
      card.append(total);
      if (motion.matches) guests.forEach(receive);
      else applause = setInterval(receive, 1100);
    } else {
      const cheer = make('button', 'react');
      const give = id => {
        cheer.disabled = true;
        cheer.classList.add('is-lit');
        cheer.replaceChildren(icon(id));
        feedHint.textContent = t('fd_reacted', person);
      };
      cheer.append(icon('cheer'));
      cheer.onclick = () => give('cheer');
      reactionPicker(cheer, 'level', give);
      card.append(cheer);
    }
    controls(card, null, finishMilestone);
    stage.append(card);
    stage.hidden = false;
    feedSaid.textContent = person + ' · ' + title.textContent;
    finale = setTimeout(() => finishMilestone(), 8000);
  }

  function toggleSettings(open) {
    options.hidden = !open;
    gear.setAttribute('aria-expanded', String(open));
    stackVisible(!open && stage.hidden);
    if (!open) pumpCards();
  }

  function setPaused(on, minutes = 30) {
    clearTimeout(resumeTimer);
    paused = on;
    if (paused) {
      finishMilestone(true);
      resumeTimer = setTimeout(() => setPaused(false), minutes * 60000);
    }
    toggleSettings(false);
    paintPause();
    feedHint.textContent = t(on ? 'fd_paused' : 'fd_resumed');
    if (stage.hidden) {
      $('.widget-notice', feedCards)?.remove();
      const notice = make('div', 'widget-notice', feedHint.textContent);
      notice.prepend(icon('bell'));
      feedCards.append(notice);
      notice.timer = setTimeout(() => notice.remove(), 4000);
    }
  }

  alternatives(pause, () => [15, 30, 60].map(n => [n, t('ui_widget_' + n)]), n => setPaused(true, n));
  pause.onclick = () => setPaused(!paused);
  gear.onclick = () => toggleSettings(options.hidden);
  options.addEventListener('keydown', event => {
    if (event.key === 'Escape') {
      toggleSettings(false);
      gear.focus();
    }
  });
  function setting(label, checked, change) {
    const row = make('label');
    const input = make('input');
    input.type = 'checkbox';
    input.checked = checked;
    input.onchange = () => change(input.checked);
    row.append(input, t(label));
    options.append(row);
  }
  renderers.push(() => {
    finishMilestone(true);
    toggleSettings(false);
    describe(mover, t('fd_move'));
    describe(gear, t('fd_eyebrow') + ' · ' + t('preview_settings'));
    gear.replaceChildren(icon('gear', 14));
    counter('events', 'sparkle', 'fd_unread', unread.size);
    counter('plans', 'fire', 'cf_tab_readiness', plans.length);
    counter('help', 'bag', 'ex_help', posts.filter(canHelp).length);
    paintPause();
    options.replaceChildren();
    setting('fd_auto', autoEvents, on => { autoEvents = on; });
    setting('fd_celebrate', celebratePaused, on => { celebratePaused = on; paintPause(); });
    const clear = make('button', 'chip', t('fd_clear'));
    clear.onclick = () => { finishMilestone(true); toggleSettings(false); };
    options.append(clear);
    $('#feed-reset').textContent = t('fd_reset');
    for (const chip of $$('[data-milestone]')) {
      const level = Number(chip.dataset.milestone);
      chip.replaceChildren(icon(level === 60 ? 'crown' : 'horseshoe'), t('c_ch_level', level));
      chip.onclick = () => {
        feedReturn.hidden = true;
        feedHint.textContent = t('fd_hint');
        celebrate({ level, own: $('#own-level').checked });
      };
    }
  });
  $('#feed-reset').onclick = () => spot.removeAttribute('style');
  mover.onclick = event => {
    if (!dragged || !event.detail) openDemo('shots').scrollIntoView({ block: 'start' });
  };

  // Keep the entire stack inside the scene, even with three expanded cards.
  function placeSpot(left, top) {
    spot.style.left = clamp(left, 0, Math.max(0, feedView.clientWidth - spot.offsetWidth)) + 'px';
    spot.style.top = clamp(top, 0, Math.max(0, feedView.clientHeight - 306)) + 'px';
    spot.style.transform = 'none';
  }
  const moved = () => spot.style.transform === 'none';

  mover.addEventListener('pointerdown', down => {
    if (down.button !== 0) return; // only the main button drags
    const view = feedView.getBoundingClientRect();
    const box = spot.getBoundingClientRect();
    const grip = { x: down.clientX - box.left, y: down.clientY - box.top };
    dragged = false;
    mover.setPointerCapture(down.pointerId);
    const move = event => {
      if (!dragged && Math.hypot(event.clientX - down.clientX, event.clientY - down.clientY) < 4) return;
      dragged = true;
      placeSpot(event.clientX - view.left - grip.x, event.clientY - view.top - grip.y);
    };
    const up = () => {
      mover.removeEventListener('pointermove', move);
      mover.removeEventListener('pointerup', up);
      mover.removeEventListener('pointercancel', up);
    };
    mover.addEventListener('pointermove', move);
    mover.addEventListener('pointerup', up);
    mover.addEventListener('pointercancel', up);
  });

  // The arrow keys move it too; with Shift in bigger steps.
  const STEPS = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
  mover.addEventListener('keydown', event => {
    const step = STEPS[event.key];
    if (!step) return;
    event.preventDefault();
    const size = event.shiftKey ? 40 : 10;
    // Where it stands now, also while it is still centred by a transform.
    const view = feedView.getBoundingClientRect();
    const box = spot.getBoundingClientRect();
    const left = box.left - view.left - feedView.clientLeft;
    const top = box.top - view.top - feedView.clientTop;
    placeSpot(left + step[0] * size, top + step[1] * size);
  });

  // A narrower view keeps a moved spot inside.
  const keepSpot = () => {
    arrange(feedCards);
    if (moved()) placeSpot(spot.offsetLeft, spot.offsetTop);
  };

  // -------------------------------------------------------------------------
  // Enhance the five direct image links. Only the selected picture has an
  // image element on the page. Its large version also works without scripts.
  const galleryTabs = $('.gallery__tabs');
  const shotLinks = $$('a', galleryTabs);
  const shotPanel = $('#shot-panel');
  const openShot = $('.gallery__open');
  const shotImage = $('img', shotPanel);
  const shotCaption = $('figcaption > span', shotPanel);
  const viewer = $('.viewer');
  const canvas = $('.viewer__canvas', viewer);
  const largeShot = $('img', canvas);
  const sizeButton = $('.viewer__size', viewer);
  let currentShot = shotLinks[0];

  function describeShot() {
    const key = 'sh_' + currentShot.id.slice('shot-'.length);
    shotImage.alt = t(key + '_alt');
    shotCaption.textContent = t(key);
  }

  galleryTabs.setAttribute('role', 'tablist');
  shotPanel.setAttribute('role', 'tabpanel');
  shotPanel.setAttribute('aria-labelledby', currentShot.id);
  for (const link of shotLinks) {
    link.setAttribute('role', 'tab');
    link.setAttribute('aria-controls', shotPanel.id);
    chooseTab(link, link === currentShot);
    link.addEventListener('click', event => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (link === currentShot) return;
      chooseTab(currentShot, false);
      currentShot = link;
      chooseTab(link, true);
      shotPanel.setAttribute('aria-labelledby', link.id);
      const large = link.getAttribute('href');
      const base = large.slice(0, -'full.webp'.length);
      openShot.href = large;
      shotImage.srcset = base + '560.webp 560w, ' + base + '1118.webp 1118w, ' + large + ' 1770w';
      shotImage.src = base + '1118.webp';
      describeShot();
    });
  }
  galleryTabs.addEventListener('keydown', event => {
    if (event.key !== ' ') return;
    event.preventDefault();
    event.target.click();
  });
  tablist(galleryTabs);
  renderers.push(describeShot);

  // The dialog takes the viewport. Keep a direct link as a fallback and
  // let the browser handle focus containment, focus return and Escape.
  if (typeof viewer.showModal === 'function') {
    openShot.setAttribute('aria-haspopup', 'dialog');
    openShot.addEventListener('click', event => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      $('#viewer-title').textContent = currentShot.textContent.trim();
      $('p', viewer).textContent = shotCaption.textContent;
      largeShot.alt = shotImage.alt;
      largeShot.src = openShot.href;
      viewer.showModal();
      sizeObserver.observe(canvas);
    });
    function setZoom(zoom) {
      canvas.classList.toggle('is-zoomed', zoom);
      sizeButton.setAttribute('aria-pressed', String(zoom));
      canvas.scrollTo(0, 0);
    }
    // Only offer zoom when fitting the image actually reduces it.
    function updateSizeControl() {
      if (!viewer.open || !largeShot.naturalWidth) return;
      const fits = largeShot.naturalWidth <= canvas.clientWidth && largeShot.naturalHeight <= canvas.clientHeight;
      if (fits) setZoom(false);
      sizeButton.hidden = fits;
    }
    const sizeObserver = new ResizeObserver(updateSizeControl);
    largeShot.addEventListener('load', updateSizeControl);
    const toggleZoom = () => {
      if (!sizeButton.hidden) setZoom(!canvas.classList.contains('is-zoomed'));
    };
    sizeButton.addEventListener('click', toggleZoom);
    largeShot.addEventListener('click', toggleZoom);
    $('.viewer__close', viewer).addEventListener('click', () => viewer.close());
    viewer.addEventListener('close', () => {
      sizeObserver.disconnect();
      setZoom(false);
      largeShot.removeAttribute('src');
    });
  }

  // -------------------------------------------------------------------------
  // The landscapes. Ridges from far to near; see scene.js for the fields.
  // -------------------------------------------------------------------------

  // The hero: friends at a fire on a hill, dark against the large moon, an
  // old tree with an owl beside them, forest all round. See scene.js for
  // the figures.
  const MOON = {
    x: 1150, y: 540, r: 165, depth: 0.1,
    small: { x: 1440, y: 150, r: 17 },
    bats: [[1035, 420, 0.9], [1072, 398, 0.7], [1010, 392, 0.6]],
  };

  const CAMP = {
    fire: 1150,
    size: 1,
    // A group of four with the hunter's wolf; the old tree stands farther
    // back.
    cast: [
      { figure: 'oak', at: 18.5, back: true, facing: 1, rim: false },
      { figure: 'mage', at: -15.5 },
      { figure: 'wolf', at: -11.2, scale: 0.9 },
      { figure: 'warrior', at: -6.4 },
      { figure: 'rogue', at: 11.5 },
      { figure: 'hunter', at: 6 },
    ],
  };

  const HERO = [
    { seed: 11, base: 650, amp: 330, scale: 520, sharp: true, tone: 1, depth: 0.16, haze: 50, valley: { at: 0.72, width: 0.2, depth: 1 } },
    { seed: 23, base: 725, amp: 290, scale: 400, sharp: true, tone: 2, depth: 0.3, haze: 50, valley: { at: 0.72, width: 0.2, depth: 1 } },
    { seed: 37, base: 750, amp: 110, scale: 520, octaves: 3, tone: 3, depth: 0.48, valley: { at: 0.72, width: 0.12, depth: 0.9 }, trees: { gap: [9, 24], height: [12, 34], clump: 140, broad: 0.45, clear: [930, 1420] } },
    { seed: 43, base: 770, amp: 70, scale: 420, octaves: 3, tone: 4, depth: 0.7, plateau: { from: 890, to: 1475, y: 640, edge: 170 }, grass: { gap: [5, 14], height: [4, 11] }, bushes: [[905, 20], [1530, 22]], camp: CAMP, flies: { from: 860, to: 1540, count: 14, seed: 3 } },
    { seed: 59, base: 886, amp: 40, scale: 380, octaves: 2, tone: 5, depth: 1, grass: { gap: [6, 18], height: [6, 20] }, trees: { gap: [22, 60], height: [30, 330], frame: [0.35, 1], broad: 0.35, bushes: 0.15, clear: [900, 1400] }, flies: { from: 1250, to: 1600, count: 6, seed: 9, height: 120 } },
  ];

  const glimpse = seed => [
    { seed: seed + 1, base: 580, amp: 300, scale: 460, sharp: true, tone: 1, haze: 50 },
    { seed: seed + 2, base: 680, amp: 250, scale: 380, sharp: true, tone: 2, haze: 50 },
    { seed: seed + 3, base: 760, amp: 130, scale: 420, octaves: 3, tone: 3, trees: { gap: [10, 24], height: [14, 34], clump: 150 } },
    { seed: seed + 4, base: 850, amp: 110, scale: 400, octaves: 3, tone: 4, trees: { gap: [10, 24], height: [26, 60] } },
  ];

  // The live feed's demo: somewhere else in the world a hunter kneels on a
  // hill with her wolf and looks out to a keep on a far ridge, while a
  // friend's card comes in over it (no camp: the camp is the hero's).
  const FEED_SCENE = [
    { seed: 201, base: 580, amp: 300, scale: 460, sharp: true, tone: 1, haze: 50 },
    { seed: 202, base: 680, amp: 250, scale: 380, sharp: true, tone: 2, haze: 50, cast: [{ figure: 'keep', x: 420, scale: 0.42, sink: 24 }] },
    { seed: 203, base: 760, amp: 130, scale: 420, octaves: 3, tone: 3, trees: { gap: [10, 24], height: [14, 34], clump: 150 } },
    { seed: 204, base: 850, amp: 110, scale: 400, octaves: 3, tone: 4, plateau: { from: 1000, to: 1300, y: 705, edge: 170 },
      grass: { gap: [6, 16], height: [4, 10] }, trees: { gap: [10, 24], height: [26, 60], clear: [960, 1320] },
      cast: [{ figure: 'hunter', x: 1170, scale: 1.3, facing: -1 }, { figure: 'wolf', x: 1095, scale: 1.15, facing: -1 }] },
  ];

  const FOOT = [
    { seed: 71, base: 640, amp: 330, scale: 480, sharp: true, tone: 2, haze: 60 },
    { seed: 73, base: 760, amp: 170, scale: 460, octaves: 3, tone: 3, trees: { gap: [10, 24], height: [14, 36], clump: 150 } },
    { seed: 83, base: 800, amp: 120, scale: 420, octaves: 3, tone: 4, trees: { gap: [9, 22], height: [24, 60] } },
    { seed: 79, base: 862, amp: 70, scale: 380, octaves: 2, tone: 5, fire: 800, trees: { gap: [22, 60], height: [30, 300], frame: [0.3, 1] } },
  ];

  // The worlds of the hero: the moonlit night and four more. Each keeps the
  // camp against the large moon (or a setting sun) and changes the world
  // around it; their colours are #scene[data-world] in styles.css.
  //   moon      see FamulusScene.moon (also bats and a dragon)
  //   aurora    northern lights, see FamulusScene.aurora
  //   clouds    clouds lit from below, see FamulusScene.clouds
  //   snowfall  how many snowflakes (half as many on phones)
  //   layers    the ridges, far to near, as HERO
  const [FAR, MID, WOODS, HILL, GROUND] = HERO;
  const WORLDS = {
    night: { moon: MOON, layers: HERO },

    // A wizard's tower on a crag beside the moon, islands of rock floating in
    // a violet sky, the sky shimmering with arcane light.
    arcane: {
      moon: MOON,
      aurora: {
        depth: 0.05,
        bands: [
          { y: 250, amp: 46, height: 180, seed: 4, color: 'var(--magic)', from: 760, to: 1760, blur: 2.6 },
          { y: 150, amp: 30, height: 100, seed: 9, color: 'var(--magic3)', from: -100, to: 1000, blur: 2.2 },
        ],
      },
      layers: [
        { ...FAR, float: [{ figure: 'isle', x: 1395, y: 262, scale: 0.86, facing: -1, tone: 2 }, { figure: 'rock', x: 1560, y: 170, scale: 0.8, tone: 2 }] },
        { ...MID, cast: [{ figure: 'tower', x: 912, scale: 0.68, facing: -1, sink: 24 }] },
        { ...WOODS, mist: { y: 690, height: 90, opacity: 0.22 } },
        HILL,
        GROUND,
      ],
    },

    // A castle on the heights at sunset, a waterfall far off, long clouds lit
    // from beneath, a dragon gliding across the sky.
    dusk: {
      moon: { ...MOON, small: null, bats: [], dragons: [[1500, 300, 0.95]] },
      clouds: {
        depth: 0.06,
        clouds: [[1240, 130, 480, 40, 8], [1250, 452, 560, 20, 3], [250, 480, 560, 26, 12], [560, 96, 380, 24, 21]],
      },
      layers: [
        { ...FAR, cast: [{ figure: 'cascade', x: 150, scale: 0.9, sink: 6 }] },
        { ...MID, cast: [{ figure: 'keep', x: 850, scale: 0.76, facing: -1, sink: 46 }] },
        { ...WOODS, mist: { y: 700, height: 110, opacity: 0.3, puffs: [[150, 660, 140, 40], [560, 700, 200, 40], [760, 712, 260, 36]] } },
        { ...HILL, flies: { ...HILL.flies, count: 8 } },
        GROUND,
      ],
    },

    // A world tree on the horizon, its crown over half the sky, an old forest
    // below it, a moonwell at its edge, glowing mushrooms and wisps on the
    // hill, mist in the valleys.
    forest: {
      moon: MOON,
      layers: [
        { seed: 11, base: 610, amp: 90, scale: 520, octaves: 3, tone: 1, depth: 0.16, haze: 60, valley: { at: 0.72, width: 0.2, depth: 1 }, trees: { gap: [7, 15], height: [14, 26], bushes: 0.5, giants: [[400, 480, 'world']] } },
        { seed: 23, base: 690, amp: 100, scale: 400, octaves: 3, tone: 2, depth: 0.3, haze: 60, valley: { at: 0.72, width: 0.2, depth: 1 }, mist: { y: 600, height: 140, opacity: 0.3, puffs: [[400, 590, 260, 50]] }, trees: { gap: [8, 18], height: [18, 40], bushes: 0.3 } },
        { ...WOODS, mist: { y: 720, height: 110, opacity: 0.3, puffs: [[800, 690, 200, 40]] }, trees: { ...WOODS.trees, broad: 0.2, clear: [770, 1420] }, cast: [{ figure: 'well', x: 810, scale: 0.95, sink: 4 }] },
        { ...HILL, cast: [{ figure: 'shrooms', x: 882, scale: 1.7, sink: 2 }, { figure: 'shrooms', x: 1510, scale: 1.3, facing: -1, sink: 2 }], flies: { ...HILL.flies, count: 22 } },
        { ...GROUND, trees: { ...GROUND.trees, broad: 0.2 } },
      ],
    },

    // Snow on the peaks, northern lights over them, a hold of the mountain
    // folk with braziers burning at the foot of the mountains, snow falling.
    frost: {
      moon: MOON,
      aurora: {
        depth: 0.05,
        bands: [
          { y: 210, amp: 60, height: 200, seed: 21, color: 'var(--magic)', from: 300, to: 1750, blur: 2.6 },
          { y: 130, amp: 30, height: 110, seed: 33, color: 'var(--magic3)', from: -100, to: 900, blur: 2.2 },
        ],
      },
      snowfall: 70,
      layers: [
        { ...FAR, amp: 380, snow: { line: 450, depth: 60 } },
        { ...MID, amp: 320, snow: { line: 530, depth: 50 }, cast: [{ figure: 'hold', x: 868, scale: 0.7, sink: 40 }] },
        { ...WOODS, mist: { y: 700, height: 80, opacity: 0.2 }, trees: { ...WOODS.trees, broad: 0 } },
        { ...HILL, flies: null },
        { ...GROUND, trees: { ...GROUND.trees, broad: 0, bushes: 0 }, flies: null },
      ],
    },
  };

  const hero = $('#top');
  const heroScene = $('#scene');
  let heroCamp;
  // Draws a world into the hero, in place of the one before. Its key on the
  // root brings its colours to the whole page (styles.css).
  function drawHero(name) {
    const spec = WORLDS[name];
    for (const old of $$(':scope > .ridge, :scope > .world', heroScene)) old.remove();
    root.dataset.world = name;
    Scene.moon(heroScene, spec.moon);
    if (spec.aurora) Scene.aurora(heroScene, spec.aurora);
    if (spec.clouds) Scene.clouds(heroScene, spec.clouds);
    heroCamp = Scene.build(heroScene, spec.layers).find(layer => layer.camp);
    if (spec.snowfall) Scene.snow(heroScene, innerWidth < 760 ? spec.snowfall / 2 : spec.snowfall);
  }
  // The world was settled before the first paint (the script in the head of
  // index.html): the one asked for with ?world=, the one the reader chose
  // before (remembered like the language), or one by chance. Only a choice in
  // the menu is remembered, not ?world=.
  const worldKeys = Object.keys(WORLDS);
  const isWorld = key => Object.hasOwn(WORLDS, key || '');
  const byChance = (not = null) => {
    const keys = worldKeys.filter(key => key !== not);
    return keys[Math.floor(Math.random() * keys.length)];
  };
  let chosenWorld = isWorld(store.get('famulus-scene')) ? store.get('famulus-scene') : null;
  let world = isWorld(root.dataset.world) ? root.dataset.world : chosenWorld || byChance();
  drawHero(world);
  Scene.stars($('.scene__stars', heroScene), 170, 5);
  // Build each decorative landscape once, shortly before it scrolls into view.
  const landscapes = new IntersectionObserver(entries => {
    for (const { target, isIntersecting } of entries) {
      if (!isIntersecting) continue;
      landscapes.unobserve(target);
      Scene.build(target, target.id === 'scene-feed' ? FEED_SCENE : glimpse(100));
    }
  }, { rootMargin: '600px 0px' });
  landscapes.observe($('#scene-alias'));
  landscapes.observe($('#scene-feed'));
  const footScene = $('#scene-foot');
  const footLayers = Scene.build(footScene, FOOT);

  // In one column the camp stands below the text, and the drawing pans so
  // that it is in view, from the mage to the old tree (the CSS makes it smaller).
  const heroInColumn = matchMedia('(max-width: 980px)');
  const CAMP_MIDDLE = 1170;

  // Sparks rise from the fires; where they are depends on how the drawing
  // is cut to the window, so it is found again after a resize. (Whoever
  // asks for less motion does not see them; the CSS hides them.)
  function kindle() {
    if (heroInColumn.matches) Scene.pan(heroScene, CAMP_MIDDLE);
    else for (const name of ['--pan-left', '--pan-width']) heroScene.style.removeProperty(name);
    const few = innerWidth < 760;
    const fires = [[heroScene, heroCamp, heroCamp.camp.x, few ? 16 : 34], [footScene, footLayers[footLayers.length - 1], 800, few ? 10 : 20]];
    for (const [scene, ground, x, count] of fires) {
      const host = $('.scene__embers', scene);
      Scene.embers(host, count, Scene.place(ground.svg, x, Scene.heightAt(ground.points, x), host));
    }
  }
  // Only a new width calls for new sparks. On phones the address bar comes
  // and goes while scrolling and changes only the height.
  let resizing = 0;
  let kindledAt = innerWidth;
  addEventListener('resize', () => {
    clearTimeout(resizing);
    resizing = setTimeout(() => {
      if (innerWidth !== kindledAt) {
        kindledAt = innerWidth;
        kindle();
      }
      spaceDots();
      keepSpot();
    }, 200);
  });

  // The sparks of the foot rest while it is out of sight, as the hero's do
  // (scene.js).
  new IntersectionObserver(entries => {
    footScene.classList.toggle('is-away', !entries[entries.length - 1].isIntersecting);
  }).observe(footScene);

  // -------------------------------------------------------------------------
  // Start.
  // -------------------------------------------------------------------------

  renderers.push(renderChat, refreshFriends, renderPreview, () => { saved.textContent = ''; });

  const supported = code => Object.keys(I18N).find(key => key === code?.toLowerCase());
  setLanguage(supported(new URLSearchParams(location.search).get('lang'))
    || supported(store.get('famulus-lang')) || 'en', false);

  kindle();
  const depth = Scene.parallax(hero);
  watch(document);

  // The scene beside the languages: a button with the shown world's small
  // picture opens a menu of all of them (pick.js). A world picked there is
  // remembered (famulus-scene); "Random" forgets it and shows another one.
  // The world fades out, is drawn anew and fades in.
  let fading = 0;
  function markWorld() {
    scenes.mark(item => item.dataset.world === (chosenWorld || 'random'));
    $('#scenes-current').className = `worlds__dot worlds__dot--${world}`;
    const toggle = $('#scenes-toggle');
    toggle.setAttribute('aria-label', `${t('world_pick')}: ${t(`world_${world}`)}`);
    toggle.title = toggle.getAttribute('aria-label');
  }
  function switchWorld(next) {
    if (next === world) return;
    world = next;
    resetSamples();
    markWorld();
    const swap = () => {
      drawHero(world);
      kindle();
      depth.refresh();
      heroScene.classList.remove('is-fading');
    };
    clearTimeout(fading);
    if (motion.matches) return swap();
    heroScene.classList.add('is-fading');
    fading = setTimeout(swap, 300);
  }
  const scenes = window.FamulusPick($('#scenes'), item => {
    const key = item.dataset.world;
    chosenWorld = isWorld(key) ? key : null;
    if (chosenWorld) store.set('famulus-scene', chosenWorld);
    else store.remove('famulus-scene');
    switchWorld(chosenWorld || byChance(world));
    markWorld();
  });
  // Paint examples with the editor's renderer only while the section is visible.
  const samples = $('.guild-samples');
  const [back, lower, upper] = $$('canvas', samples);
  const control = $('button', samples);
  const caption = $('.guild-samples__controls span', samples);
  const emblem = $('.nav__brand img');
  let sampleVisible = false, samplePaused = false, sampleTimer, sampleRevision = 0;
  let sampleIndex = worldKeys.indexOf(world);

  async function paintSample() {
    clearTimeout(sampleTimer);
    const revision = ++sampleRevision;
    const running = !motion.matches && !samplePaused;
    control.replaceChildren(icon(samplePaused ? 'play' : 'pause'));
    describe(control, t(samplePaused ? 'g_resume' : 'g_pause'));
    if (!sampleVisible || document.hidden) return;
    const key = worldKeys[sampleIndex];
    const background = new Image();
    background.src = 'guilds/' + key + '.webp';
    try {
      await Promise.all([background.decode(), emblem.decode(), document.fonts.load('600 44px Commissioner')]);
    } catch {
      return;
    }
    if (revision !== sampleRevision) return;
    const options = {
      background, emblem, world: true, accent: '#f2d640', name: t('g_sample'),
      label: 'WoW Forever', tag: t('g_tag'), motto: t('g_motto'),
    };
    const showUpper = samples.classList.contains('is-ready') && !upper.classList.contains('is-active');
    window.FamulusBanner(showUpper ? upper : lower, options);
    upper.classList.toggle('is-active', showUpper);
    if (!samples.classList.contains('is-ready') || key === world) {
      window.FamulusBanner(back, { ...options, accent: '#8de8d1' });
    }
    caption.textContent = t('world_' + key);
    samples.classList.add('is-ready');
    if (running) sampleTimer = setTimeout(() => {
      sampleIndex = (sampleIndex + 1) % worldKeys.length;
      paintSample();
    }, 7500);
  }
  function resetSamples() {
    sampleIndex = worldKeys.indexOf(world);
    paintSample();
  }
  control.onclick = () => {
    samplePaused = !samplePaused;
    paintSample();
  };
  new IntersectionObserver(([entry]) => {
    sampleVisible = entry.isIntersecting;
    resetSamples();
  }, { threshold: 0.2 }).observe(samples);
  motion.addEventListener('change', resetSamples);
  document.addEventListener('visibilitychange', paintSample);
  renderers.push(paintSample);

  renderers.push(markWorld);
  markWorld();
  followHistoryLink();
  onScroll();
  // The book's cards change height once the font has loaded; the dots follow.
  if (document.fonts) document.fonts.ready.then(spaceDots);

  renderers.push(
    play(feedCards, feedView, ['ability', 'boss', 'nearby', 'level', 'helped', 'item', 'skill', 'death', 'offer'], 5200, 8),
  );
})();
