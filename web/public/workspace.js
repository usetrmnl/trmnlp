'use strict';
const $ = (selector) => document.querySelector(selector);
const $$ = (selector) => [...document.querySelectorAll(selector)];
const paths = {
  full: '',
  horizontal: 'M3 12h18',
  vertical: 'M12 3v18',
  quadrant: 'M3 12h18 M12 3v18',
  down: 'M6 9l6 6 6-6',
  minus: 'M5 12h14',
  plus: 'M5 12h14M12 5v14',
  refresh: 'M21 10a9 9 0 1 0-2 8 M21 4v6h-6',
  settings: 'M3 7h6m4 0h8M3 17h10m4 0h4M9 4h4v6H9zM13 14h4v6h-4z',
  variables: 'M9 3H8Q6 3 6 6v3q0 3-3 3 3 0 3 3v3q0 3 3 3M15 3q3 0 3 3v3q0 3 3 3-3 0-3 3v3q0 3-3 3',
  close: 'M6 6l12 12M18 6L6 18',
  rotate: 'M3 10a9 9 0 0 1 16-4l2 3M21 4v5h-5M21 14a9 9 0 0 1-16 4l-2-3M3 20v-5h5',
  sun: 'M16 12a4 4 0 1 1-8 0 4 4 0 1 1 8 0M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1',
  pause: 'M7 4v16M17 4v16',
  warning: 'M12 4 2.5 20h19zM12 10v4m0 3v.01',
  open: 'M10 5H4v15h15v-6M13 3h8v8m0-8-11 11',
};
function icon(name) {
  const box = ['full', 'horizontal', 'vertical', 'quadrant'].includes(name)
    ? '<rect x="3" y="3" width="18" height="18" rx="1.5"/>'
    : '';
  return (
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    box +
    '<path d="' +
    paths[name] +
    '"/></svg>'
  );
}
$$('[data-icon]').forEach((el) => (el.innerHTML = icon(el.dataset.icon)));
for (const dialog of $$('dialog')) {
  const close = document.createElement('button');
  close.className = 'close';
  close.setAttribute('aria-label', 'Close');
  close.innerHTML = icon('close');
  close.onclick = () => dialog.close();
  dialog.prepend(close);
  dialog.onclick = (e) => {
    if (e.target !== dialog) return;
    const { left, right, top, bottom } = dialog.getBoundingClientRect();
    if (e.clientX < left || e.clientX > right || e.clientY < top || e.clientY > bottom) dialog.close();
  };
}
function openDialog(id, anchor) {
  const dialog = $(id);
  dialog.showModal();
  if (anchor) {
    dialog.style.margin = '0';
    dialog.style.left =
      Math.max(
        5,
        Math.min(
          innerWidth - dialog.offsetWidth - 10,
          anchor.getBoundingClientRect().right - dialog.offsetWidth,
        ),
      ) + 'px';
    dialog.style.top = Math.min(innerHeight - dialog.offsetHeight - 5, $('header').offsetHeight + 5) + 'px';
  }
}
const names = {
  full: 'Full',
  half_vertical: 'Half Vertical',
  half_horizontal: 'Half Horizontal',
  quadrant: 'Quadrant',
};
const layouts = Object.keys(names);
const viewport = $('#viewport'),
  canvas = $('#canvas'),
  all = $('#all');
let picker,
  view = layouts.find((key) => location.pathname === '/' + key) || 'quadrant',
  mode = 'html',
  zoom = null,
  ratio = 1,
  fitRatio = 1,
  tiles = [],
  paused = false,
  connected = false,
  liveRender = true;
if (location.pathname === '/' + view) all.checked = false;
function status(message) {
  $('#status').textContent = message;
  $('#status').classList.toggle('ok', message === 'Ready');
}
// Each device gets a column of the same width, each layout a row as high as its highest tile.
function layoutDevices() {
  const gap = 18,
    label = 24;
  const columns = [...new Set(tiles.map((tile) => tile.state))];
  const top = $('#controls').offsetHeight + 20;
  const gaps = gap * (columns.length - 1);
  const fitWidth = (viewport.clientWidth - 32 - gaps) / columns.length;
  fitRatio = Math.max(MIN_DEVICE_COLUMN_WIDTH, fitWidth) / DEVICE_COLUMN_WIDTH;
  ratio = zoom ?? fitRatio;
  const columnWidth = DEVICE_COLUMN_WIDTH * ratio;
  let y = 0;
  for (const key of new Set(tiles.map((tile) => tile.key))) {
    const row = tiles.filter((tile) => tile.key === key);
    for (const { node, frame, media, w, h, state } of row) {
      const scale = columnWidth / state.width;
      node.style.left = columns.indexOf(state) * (columnWidth + gap) + 'px';
      node.style.top = y + 'px';
      node.style.width = columnWidth + 'px';
      frame.style.width = w * scale + 'px';
      frame.style.height = h * scale + 'px';
      media.style.transform = 'scale(' + scale + ')';
    }
    y += Math.max(...row.map(({ h, state }) => (h * columnWidth) / state.width)) + label + gap;
  }
  canvas.style.width = columns.length * columnWidth + gaps + 'px';
  canvas.style.height = y + 'px';
  canvas.style.marginTop = top + 'px';
}
function layout() {
  if (!tiles.length) return;
  if (mode === 'devices') layoutDevices();
  else layoutOneDevice();
  $('#zoom').textContent = Math.round(ratio * 100) + '%';
  $('#fit').setAttribute('aria-pressed', zoom === null);
  $('#actual').setAttribute('aria-pressed', zoom === 1);
}
function layoutOneDevice() {
  const { width: w, height: h } = picker.state;
  const narrow = viewport.clientWidth < 580;
  const multi = all.checked || mode === 'compare';
  const stack = narrow && multi;
  const tile = tiles[0];
  const baseW = all.checked ? 1.5 * w : tile.w;
  const baseH = all.checked ? 1.5 * h : tile.h;
  const cols = mode === 'compare' && !stack ? 2 : 1;
  const rows = stack && mode === 'compare' ? 2 : 1;
  const gap = narrow ? 10 : 18,
    label = 24;
  const extraW = gap * (all.checked ? 1 : cols - 1);
  const extraH = all.checked ? label * 2 + gap : rows * label + (rows - 1) * gap;
  const top = $('#controls').offsetHeight + 20;
  const width = viewport.clientWidth - 32 - extraW;
  const height = viewport.clientHeight - top - 12;
  fitRatio = Math.max(0.01, Math.min(width / (baseW * cols), (height - extraH) / (baseH * rows)));
  ratio = zoom ?? fitRatio;
  const totalW = Math.ceil(baseW * cols * ratio + extraW),
    totalH = Math.ceil(baseH * rows * ratio + extraH);
  canvas.style.width = totalW + 'px';
  canvas.style.height = totalH + 'px';
  canvas.style.marginTop = top + Math.max(0, (height - totalH) / 2) + 'px';
  tiles.forEach(({ node, frame, media, w: tw, h: th, key }, i) => {
    const right = all.checked ? ['half_vertical', 'quadrant'].includes(key) : !stack && i === 1;
    const bottom = all.checked ? ['half_horizontal', 'quadrant'].includes(key) : stack && i === 1;
    node.style.left = right ? Math.round((all.checked ? w : tw) * ratio + gap) + 'px' : '0';
    node.style.top = bottom ? Math.round((all.checked ? h : th) * ratio + label + gap) + 'px' : '0';
    frame.style.width = Math.round(tw * ratio) + 'px';
    frame.style.height = Math.round(th * ratio) + 'px';
    media.style.transform = 'scale(' + ratio + ')';
  });
}
function setZoom(value) {
  zoom = value === null ? null : Math.max(0.01, Math.min(3 * Math.max(1, fitRatio), value));
  layout();
  viewport.scrollTo(
    (viewport.scrollWidth - viewport.clientWidth) / 2,
    (viewport.scrollHeight - viewport.clientHeight) / 2,
  );
}
new ResizeObserver(layout).observe(viewport);
$('#minus').onclick = () => setZoom(ratio / 1.2);
$('#plus').onclick = () => setZoom(ratio * 1.2);
$('#actual').onclick = () => setZoom(1);
$('#fit').onclick = $('#zoom').onclick = () => setZoom(null);

// The picker's state for another model, in its palette with the most grays; a color screen lists its colors first.
function stateOf(model) {
  const palettes = picker.palettes.filter((p) => p.framework_class && model.palette_ids.includes(p.id));
  palettes.sort((a, b) => model.palette_ids.indexOf(a.id) - model.palette_ids.indexOf(b.id));
  const palette = palettes.reduce((best, p) => ((p.grays || 2) > (best.grays || 2) ? p : best));
  return Object.create(picker, { _state: { value: { ...picker._state, model, palette } } }).state;
}
function deviceStates() {
  const current = picker.state;
  const models = picker.models.filter((m) => m.kind === 'trmnl' || m === current.model);
  models.sort((a, b) => a.label.localeCompare(b.label));
  return models.map((model) => (model === current.model ? current : stateOf(model)));
}
function deviceParams(format, { model, palette, screenClasses, isPortrait } = picker.state) {
  const bits = Math.ceil(Math.log2(palette.grays || 2));
  // The panel's own size, also when it is turned, as TRMNL gives it to a plugin.
  const params = new URLSearchParams({
    width: model.width,
    height: model.height,
    model: model.name,
    orientation: isPortrait ? 'portrait' : 'landscape',
    bit_depth: bits,
    screen_classes: screenClasses.join(' '),
    // Names one draw: its layouts share one transform run, and the next draw loads a fresh image.
    revision: performance.timeOrigin + '-' + revision,
  });
  for (const id of ['theme', 'scale', 'text_scale']) if ($('#' + id).value) params.set(id, $('#' + id).value);
  if (format === 'png') {
    params.set('color_depth', bits);
    if (palette.id) params.set('palette', palette.id);
  }
  return params;
}
function url(key, format, state) {
  const params = deviceParams(format, state);
  return '/render/' + key + '.' + format + '?' + params;
}
function highlight() {
  for (const el of $$('[data-view]')) el.setAttribute('aria-pressed', el.dataset.view === view);
  for (const el of $$('[data-mode]')) el.setAttribute('aria-pressed', el.dataset.mode === mode);
  for (const tile of tiles) tile.node.setAttribute('aria-current', mode !== 'devices' && tile.key === view);
  $('#pop').href = url(view, mode === 'png' ? 'png' : 'html').replace(/&revision=[^&]*/, '');
}
function selectView(key) {
  view = key;
  if (all.checked) highlight();
  else {
    zoom = null;
    render();
  }
}
const DEVICE_COLUMN_WIDTH = 800;
const MIN_DEVICE_COLUMN_WIDTH = 200;
// Longer than a page with a map and slow fonts may take to settle.
const SETTLE_TIMEOUT = 35000;
window.addEventListener('message', ({ source, data }) => {
  const problems = data?.trmnlpProblems;
  if (!Array.isArray(problems)) return;
  tiles.find((tile) => tile.media.contentWindow === source)?.finish(false, problems.map(String));
});
function showProblems() {
  const broken = tiles.filter((tile) => tile.problems?.length);
  const count = broken.reduce((sum, tile) => sum + tile.problems.length, 0);
  $('#problems').hidden = !count;
  $('#problems span').textContent = count + (count === 1 ? ' problem' : ' problems');
  $('#problemList').replaceChildren(
    ...broken.flatMap((tile) => [['h3', tile.name], ...tile.problems.map((text) => ['p', text])]).map(([tag, text]) => {
      const line = document.createElement(tag);
      line.textContent = text;
      return line;
    }),
  );
}
$('#problems').onclick = () => openDialog('#found');
// TRMNL refuses merge variables of 100 KB or more.
const PAYLOAD_LIMIT = 100 * 1024;
async function pluginStatus() {
  const id = revision;
  const { payload_size: size, transform_error: error } = await json('/api/status?' + deviceParams('html'));
  if (id !== revision) return;
  $('#payload').textContent = 'Payload: ' + (size < 1024 ? size + ' bytes' : (size / 1024).toFixed(1) + ' KB');
  $('#payload').className = size >= PAYLOAD_LIMIT ? 'over' : size >= 0.75 * PAYLOAD_LIMIT ? 'warn' : 'ok';
  $('#transformError').textContent = error;
  $('#transformError').hidden = !error;
  return error && 'Transform failed';
}
let revision = 0;
const gray = $('#gray');
let preferGrayscale = gray.checked;

function render() {
  if (!picker) return;
  for (const update of displayDropdowns) update();
  const id = ++revision,
    started = performance.now();
  const { model, palette, width, height, isPortrait } = picker.state;
  const devices = mode === 'devices';
  $('#model').textContent = model.label || model.name;
  gray.disabled = palette.framework_class.includes('color');
  gray.checked = !gray.disabled && preferGrayscale;
  canvas.classList.toggle('grayscale', preferGrayscale);
  $('#palette').textContent = palette.grays || palette.name;
  $('#orientation').innerHTML = icon(isPortrait ? 'vertical' : 'horizontal');
  $('#dimensions').textContent = width + ' × ' + height;
  $('#elapsed').textContent = '';
  status('Rendering…');
  tiles = [];
  canvas.replaceChildren();
  const formats = mode === 'compare' ? ['html', 'png'] : [devices ? 'html' : mode];
  const states = devices ? deviceStates() : [picker.state];
  const keys = all.checked ? layouts : [view];
  showProblems();
  let pending = keys.length * formats.length * states.length + 1,
    failed = 0,
    problem;
  function done() {
    if (id !== revision || --pending) return;
    const broken = tiles.filter((tile) => tile.problems?.length).length;
    const found = broken && broken + ' of ' + tiles.length + (broken === 1 ? ' has problems' : ' have problems');
    status(failed ? 'Render failed' : problem || found || 'Ready');
    $('#elapsed').textContent = Math.round(performance.now() - started) + ' ms';
  }
  pluginStatus()
    .catch((error) => {
      if (!(error instanceof TypeError)) return 'Could not load plugin data';
      // No server answered, and a frame that cannot connect never loads, so do not wait for the tiles.
      pending = 1;
      return 'Cannot reach trmnlp serve';
    })
    .then((message) => {
      problem = message;
      done();
    });
  for (const key of keys)
    for (const state of states) for (const format of formats) addTile(key, state, format);
  function addTile(key, state, format) {
    const node = document.createElement('figure'),
      frame = document.createElement('div');
    const caption = document.createElement('figcaption');
    const suffix = mode === 'compare' ? ' · ' + format.toUpperCase() : '';
    const name = (devices ? state.model.label + ' · ' : '') + names[key] + suffix;
    caption.textContent = name;
    node.classList.toggle('color', state.palette.framework_class.includes('color'));
    node.tabIndex = 0;
    node.setAttribute('role', 'button');
    node.setAttribute('aria-label', 'Select ' + name);
    node.onclick = () => {
      if (all.checked) selectView(key);
    };
    node.ondblclick = () => {
      if (!all.checked && !devices) return;
      all.checked = false;
      zoom = null;
      view = key;
      if (!devices) return render();
      mode = 'html';
      picker.setParams({ modelName: state.model.name, paletteId: state.palette.id });
    };
    node.onkeydown = (e) => {
      if (e.key === 'Enter') node.ondblclick();
    };
    frame.className = 'frame';
    const media = document.createElement(format === 'html' ? 'iframe' : 'img');
    if (format === 'html') media.setAttribute('sandbox', 'allow-scripts');
    media.title = name;
    media.tabIndex = -1;
    media.width = state.width;
    media.height = state.height;
    const w = state.width / (['half_vertical', 'quadrant'].includes(key) ? 2 : 1);
    const h = state.height / (['half_horizontal', 'quadrant'].includes(key) ? 2 : 1);
    const tile = { node, frame, media, w, h, key, state, name, finish };
    tiles.push(tile);
    let finished = false;
    function finish(error, problems = []) {
      if (id !== revision || finished) return;
      finished = true;
      if (error) {
        failed++;
        frame.classList.add('error');
        frame.textContent = 'Render failed. Try refreshing.';
      }
      tile.problems = problems;
      node.classList.toggle('problem', problems.length > 0);
      if (problems.length) {
        caption.textContent = '⚠ ' + problems.length + ' · ' + name;
        caption.title = problems.join('\n');
      }
      showProblems();
      done();
    }
    // An HTML page reports its problems when it has settled.
    const unsettled = ['The screen did not finish drawing'];
    if (format === 'html') media.onload = () => setTimeout(() => finish(false, unsettled), SETTLE_TIMEOUT);
    else media.onload = () => finish(false);
    media.onerror = () => finish(true);
    media.src = url(key, format, state);
    frame.append(media);
    node.append(caption, frame);
    canvas.append(node);
  }
  highlight();
  layout();
}
all.onchange = () => {
  if (all.checked && mode === 'compare') mode = 'html';
  zoom = null;
  render();
};
for (const b of $$('[data-view]')) b.onclick = () => selectView(b.dataset.view);
for (const b of $$('[data-mode]'))
  b.onclick = () => {
    mode = b.dataset.mode;
    if (mode === 'compare') all.checked = false;
    if (mode === 'devices') all.checked = true;
    zoom = null;
    render();
  };
function displayDropdown(select, index) {
  const label = select.parentElement;
  const name = label.firstChild.textContent.trim();
  const button = document.createElement('button');
  const value = document.createElement('span');
  const menu = document.createElement('div');
  button.className = 'display-select';
  button.id = 'display-select-' + index;
  label.htmlFor = button.id;
  button.append(value);
  button.insertAdjacentHTML('beforeend', icon('down'));
  button.setAttribute('aria-haspopup', 'listbox');
  button.popoverTargetElement = menu;
  button.setAttribute('aria-expanded', 'false');
  menu.popover = 'auto';
  menu.className = 'display-menu';
  menu.setAttribute('role', 'listbox');
  menu.setAttribute('aria-label', name);
  select.hidden = true;
  select.after(button);
  $('#display').append(menu);

  menu.onbeforetoggle = (event) => {
    button.setAttribute('aria-expanded', event.newState === 'open');
    if (event.newState !== 'open') return;
    menu.replaceChildren();
    let group;
    for (const option of select.options) {
      if (option.parentElement !== group && option.parentElement.tagName === 'OPTGROUP') {
        group = option.parentElement;
        const heading = document.createElement('div');
        heading.textContent = group.label;
        menu.append(heading);
      }
      const item = document.createElement('button');
      item.setAttribute('role', 'option');
      item.setAttribute('aria-selected', option.selected);
      item.tabIndex = -1;
      item.autofocus = option.selected;
      item.textContent = option.textContent;
      item.onclick = () => {
        menu.hidePopover();
        button.focus();
        if (option.selected) return;
        option.selected = true;
        select.dispatchEvent(new Event('change', { bubbles: true }));
      };
      menu.append(item);
    }
    const rect = button.getBoundingClientRect();
    const below = innerHeight - rect.bottom - 10;
    const above = rect.top - 10;
    const up = below < Math.min(300, menu.childElementCount * 30 + 14) && above > below;
    menu.style.maxHeight = Math.min(300, up ? above : below) + 'px';
    menu.style.top = up ? 'auto' : rect.bottom + 4 + 'px';
    menu.style.bottom = up ? innerHeight - rect.top + 4 + 'px' : 'auto';
    menu.style.setProperty('--anchor-left', rect.left + 'px');
  };
  button.onkeydown = (event) => {
    if (!['ArrowDown', 'ArrowUp'].includes(event.key)) return;
    event.preventDefault();
    menu.showPopover();
  };
  menu.onkeydown = (event) => {
    if (event.key === 'Tab') {
      menu.hidePopover();
      button.focus();
      return;
    }
    const items = [...menu.querySelectorAll('button')];
    const current = items.indexOf(event.target);
    if (event.key.length === 1 && event.key !== ' ' && !event.metaKey && !event.ctrlKey && !event.altKey) {
      const ordered = items.slice(current + 1).concat(items.slice(0, current + 1));
      ordered.find((item) => item.textContent.toLowerCase().startsWith(event.key.toLowerCase()))?.focus();
      return;
    }
    const next = { ArrowUp: current - 1, ArrowDown: current + 1, Home: 0, End: items.length - 1 }[event.key];
    if (next === undefined) return;
    event.preventDefault();
    items[next]?.focus();
  };
  return () => {
    value.textContent = select.selectedOptions[0]?.textContent;
    button.setAttribute('aria-label', name + ', ' + value.textContent);
  };
}
const displayDropdowns = $$('#display select').map(displayDropdown);
$('#device').onclick = (e) => openDialog('#display', e.currentTarget);
$('#tools').onclick = (e) => openDialog('#options', e.currentTarget);
$('#refresh').onclick = () => render();
$('#pop').onclick = () => $('#options').close();
for (const id of ['scale', 'text_scale']) {
  const sizes =
    id === 'scale'
      ? ['xxsmall', 'xsmall', 'small', '', 'large', 'xlarge', 'xxlarge']
      : ['small', '', 'large', 'xlarge'];
  for (const size of sizes) $('#' + id).add(new Option(size || 'Regular', size, !size, !size));
}
for (const el of $$('#display>label select')) el.onchange = () => render();
gray.onchange = () => {
  preferGrayscale = gray.checked;
  canvas.classList.toggle('grayscale', gray.checked);
};
$('#reset').onclick = () => {
  preferGrayscale = true;
  for (const el of $$('#display>label select')) el.value = '';
  picker.setParams({ modelName: picker.state.model.name, isPortrait: false, isDarkMode: false });
};
document.addEventListener('keydown', (e) => {
  if ($('dialog[open]') || e.altKey || e.ctrlKey || e.metaKey) return;
  const key = e.key.toLowerCase();
  const action = {
    1: '[data-view=full]',
    2: '[data-view=half_horizontal]',
    3: '[data-view=half_vertical]',
    4: '[data-view=quadrant]',
    a: '#all',
    f: '#fit',
    0: '#actual',
    '+': '#plus',
    '=': '#plus',
    '-': '#minus',
    r: '#refresh',
  }[key];
  if (action) {
    e.preventDefault();
    $(action).click();
  }
});
async function json(path) {
  const response = await fetch(path, { cache: 'no-store' });
  if (!response.ok) throw Error('Unable to load ' + path.split('?')[0]);
  return response.json();
}
const secretWords =
  /(^|_)(tokens?|secrets?|passwords?|authorization|credentials?|oauth|(api|access|private|client|secret|auth)_?keys?)(_|$)|^polling_(url|headers|body)$/i;
const sensitive = (name) => secretWords.test(name.replace(/([a-z\d])([A-Z])/g, '$1_$2').replaceAll('-', '_'));
function variableNode(name, value, depth = 0) {
  if (sensitive(name)) value = '••••';
  const array = Array.isArray(value);
  const entries = value && typeof value === 'object' ? Object.entries(value) : [];
  const size = entries.length;
  if (!size && depth) {
    const row = document.createElement('div');
    const key = document.createElement('span');
    const literal = document.createElement('span');
    row.className = 'variable';
    key.className = 'key';
    key.textContent = name;
    literal.className = value === null ? 'null' : typeof value;
    literal.textContent = JSON.stringify(value);
    row.append(key, ': ', literal);
    const text = row.textContent.toLowerCase();
    return {
      node: row,
      filter(query) {
        row.hidden = !text.includes(query);
      },
    };
  }

  const node = document.createElement('details');
  const summary = document.createElement('summary');
  const count = document.createElement('span');
  const content = document.createElement('div');
  const unit = array ? 'item' : 'key';
  count.textContent = size + ' ' + unit + (size === 1 ? '' : 's');
  summary.append(name, count);
  summary.insertAdjacentHTML('beforeend', icon('down'));
  const children = entries.map(([key, child]) => variableNode(array ? '[' + key + ']' : key, child, depth + 1));
  for (const child of children) content.append(child.node);
  if (!size) content.textContent = '{}';
  node.append(summary, content);
  node.open = depth === 0 ? name === 'data' : depth === 1 && !array;

  let expanded = node.open;
  function filter(query, searching) {
    if (!searching) expanded = node.open;
    const match = name.toLowerCase().includes(query);
    for (const child of children) child.filter(match ? '' : query, searching);
    node.hidden = !match && children.every((child) => child.node.hidden);
    node.open = !!query || expanded;
  }
  return { node, filter };
}
$('#variables').onclick = async () => {
  openDialog('#data');
  const search = $('#search');
  const results = $('#json');
  search.value = '';
  results.textContent = 'Loading…';
  try {
    const { trmnl = {}, ...data } = await json('/data?' + deviceParams('html'));
    const groups = [variableNode('data', data), variableNode('trmnl', trmnl)];
    const empty = document.createElement('span');
    empty.textContent = 'No matching variables';
    results.replaceChildren(...groups.map((group) => group.node), empty);
    let searching = false;
    search.oninput = () => {
      const query = search.value.trim().toLowerCase();
      for (const group of groups) group.filter(query, searching);
      searching = !!query;
      empty.hidden = groups.some((group) => !group.node.hidden);
      results.scrollTop = 0;
    };
    search.oninput();
  } catch {
    results.textContent = 'Unable to read variables';
  }
};
$('#data').onclose = () => {
  $('#search').oninput = null;
  $('#json').replaceChildren();
};
function textControl(field, current) {
  const multiline = ['text', 'code'].includes(field.field_type);
  const input = document.createElement(multiline ? 'textarea' : 'input');
  if (!multiline) input.type = field.field_type === 'password' || sensitive(field.keyname) ? 'password' : 'text';
  input.autocomplete = 'off';
  input.placeholder = field.placeholder || field.description || '';
  input.value = current;
  return input;
}
function rowButton(name, action) {
  const button = document.createElement('button');
  button.type = 'button';
  button.setAttribute('aria-label', name);
  button.innerHTML = icon('close');
  button.onclick = action;
  return button;
}
$('#addField').onclick = () => {
  const row = document.createElement('label');
  const [key, value] = ['Field name', 'Value of the new field'].map((name) => {
    const input = document.createElement('input');
    input.setAttribute('aria-label', name);
    input.placeholder = name === 'Field name' ? name : 'Value';
    return input;
  });
  row.className = 'extra new';
  row.append(key, value, rowButton('Remove the new field', () => row.remove()));
  $('#inputs').append(row);
  key.focus();
};
// Adds the new rows to the changes, or throws what is wrong with them.
function withNewFields(changes, taken) {
  const all = new Map(changes);
  for (const row of $$('#inputs .new')) {
    const [key, value] = [...row.querySelectorAll('input')].map((input) => input.value);
    const name = key.trim();
    if (!name && !value.trim()) continue;
    if (!name) throw Error('A new field has a value but no name.');
    if (taken.has(name)) throw Error('Not saved: duplicate field name "' + name + '".');
    taken.add(name);
    all.set(name, value);
  }
  return Object.fromEntries(all);
}
function fieldControl(field, current) {
  if (field.field_type === 'boolean') {
    const toggle = document.createElement('input');
    toggle.type = 'checkbox';
    toggle.setAttribute('role', 'switch');
    toggle.checked = String(current).toLowerCase() === 'true';
    return toggle;
  }
  if (field.field_type !== 'select' || !Array.isArray(field.options)) return textControl(field, current);

  const select = document.createElement('select');
  for (const option of field.options) {
    if (option == null) continue;
    const pair = typeof option === 'object' ? Object.entries(option)[0] : [option, option];
    if (pair) select.add(new Option(...pair));
  }
  if (!select.options.length) return textControl(field, current);

  const normalize = (x) => String(x).toLowerCase().replaceAll(' ', '_');
  const selected = [...select.options].find((o) => normalize(o.value) === normalize(current));
  if (selected) selected.selected = true;
  else {
    const placeholder = new Option(current || 'Choose an option', '', true, true);
    placeholder.disabled = true;
    select.add(placeholder, 0);
  }
  return select;
}

$('#fields').onclick = async () => {
  const form = $('#editor form'),
    inputs = $('#inputs'),
    save = $('#editor .primary');
  openDialog('#editor');
  inputs.replaceChildren();
  $('#fieldError').textContent = '';
  save.disabled = true;
  try {
    const config = await json('/api/config');
    const values = config.custom_fields || {};
    const changes = new Map();
    const declared = config.plugin_fields.map((field) => field.keyname);
    const undeclared = Object.keys(values).filter((key) => !declared.includes(key));
    for (const field of [...config.plugin_fields, ...undeclared.map((keyname) => ({ keyname }))]) {
      const key = field.keyname;
      const control = fieldControl(field, values[key] || (field.default ?? ''));
      const label = document.createElement('label');
      const name = document.createElement('span');
      name.textContent = field.name || key;
      label.append(name);
      const read = () => (control.type === 'checkbox' ? String(control.checked) : control.value);
      const initial = read();
      control.onchange = () => {
        const value = read();
        if (value === initial) changes.delete(key);
        else changes.set(key, value);
      };
      label.append(control);
      if (undeclared.includes(key)) {
        label.className = 'extra';
        const remove = () => {
          changes.set(key, null);
          label.remove();
        };
        label.append(rowButton('Remove ' + key, remove));
      }
      inputs.append(label);
    }
    save.disabled = false;
    form.onsubmit = async (e) => {
      e.preventDefault();
      save.disabled = true;
      try {
        const custom_fields = withNewFields(changes, new Set([...declared, ...undeclared]));
        const r = await fetch('/api/config', {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ custom_fields }),
        });
        if (!r.ok) throw Error((await r.json()).error);
        $('#editor').close();
        render();
      } catch (error) {
        $('#fieldError').textContent = error.message;
      } finally {
        save.disabled = false;
      }
    };
  } catch {
    $('#fieldError').textContent = 'Unable to load fields';
  }
};
// The file watcher cannot see an override served by another URL, such as a bundler's dev server.
async function watchOverrides() {
  let bodies = new Map(),
    seen;
  for (;;) {
    const names = await json('/overrides').catch(() => []);
    if (seen !== revision) bodies = new Map();
    seen = revision;
    for (const name of names) {
      const body = await fetch(name, { cache: 'no-store' }).then((r) => r.text()).catch(() => null);
      if (!paused && bodies.has(name) && bodies.get(name) !== body) {
        render();
        break;
      }
      bodies.set(name, body);
    }
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
}
function connectLiveReload() {
  const events = new EventSource('/live_reload');
  events.onopen = () => {
    connected = true;
    liveStatus();
  };
  events.onerror = () => {
    connected = false;
    liveStatus();
  };
  events.onmessage = (e) => {
    if (!paused && JSON.parse(e.data).type === 'reload') render();
  };
}
function showOauth({ configured, connected: account } = {}) {
  if (!configured) return;
  $('#oauth span').textContent = account
    ? 'OAuth account connected (beta).'
    : "Connect an account to authorize this plugin's OAuth requests (beta).";
  $('#oauth .control').textContent = account ? 'Disconnect' : 'Connect account';
  $('#oauth .control').href = account ? '/oauth/disconnect' : '/oauth/connect';
  $('#oauth').hidden = false;
}
function liveStatus() {
  $('#live').textContent = !liveRender ? 'Live reload off' : paused ? 'Paused' : connected ? 'Live reload' : 'Reconnecting';
  $('#freeze span').textContent = paused ? 'Resume live reload' : 'Pause live reload';
}
$('#freeze').onclick = () => {
  paused = !paused;
  liveStatus();
  if (!paused) render();
};
$('#poll').onclick = async () => {
  $('#options').close();
  status('Polling…');
  try {
    const r = await fetch('/poll', { redirect: 'manual' });
    if (!r.ok && r.type !== 'opaqueredirect') throw Error();
    render();
  } catch {
    status('Poll failed');
  }
};
async function start() {
  const key = 'trmnlp-workspace';
  let first = true;
  try {
    first = !localStorage.getItem(key);
  } catch {
    /* Storage is optional. */
  }
  picker = await TRMNLPicker.create('picker', { localStorageKey: key });
  if (first) picker.setParams({ modelName: 'v2' });
  for (const option of $$('[data-model-select] option')) {
    const model = picker.models.find((m) => m.name === option.value);
    const label = model.label || model.name;
    const duplicate = picker.models.some((m) => m.name !== model.name && m.label === model.label);
    option.textContent =
      label + (duplicate ? ' (' + model.name + ')' : '') + ' · ' + model.width + ' × ' + model.height;
  }
  $('#picker').addEventListener('trmnl:change', () => {
    zoom = null;
    render();
  });
  render();
  const config = await json('/api/config');
  const name = config.plugin_name || 'TRMNLP';
  $('#project').textContent = name;
  if (config.plugin_id) {
    $('#plugin-id').textContent = 'ID: ' + config.plugin_id;
    $('#plugin-id').hidden = false;
  }
  document.title = name + ' · TRMNLP';
  showOauth(config.oauth);
  liveRender = config.live_render;
  if (!liveRender) return liveStatus();
  connectLiveReload();
  watchOverrides();
}
start().catch(() => {
  status('Could not load preview');
  $('#elapsed').textContent = 'Check your connection and reload.';
});
