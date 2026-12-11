const trmnlp = {};

trmnlp.connectLiveRender = function () {
  // EventSource reconnects automatically, so no manual retry loop is needed.
  const source = new EventSource("/live_reload");

  source.onopen = function () {
    console.log("Connected to live reload stream");
  };

  source.onmessage = function (event) {
    const payload = JSON.parse(event.data);

    if (payload.type === "reload") {
      trmnlp.fetchPreview();
      trmnlp.showUserData(JSON.stringify(payload.user_data, null, 2));
    }
  };
};


// The file watcher cannot see an override served by another URL, such as a bundler's dev server.
trmnlp.watchOverrides = function () {
  let bodies = new Map();
  trmnlp.iframe.addEventListener("load", () => { bodies = new Map(); });

  const poll = async () => {
    const entries = trmnlp.iframe.contentWindow?.performance?.getEntriesByType("resource") || [];
    for (const { name } of entries.filter((entry) => new URL(entry.name).pathname.startsWith("/overrides/"))) {
      const body = await fetch(name, { cache: "no-store" }).then((response) => response.text()).catch(() => null);
      if (bodies.has(name) && bodies.get(name) !== body) {
        trmnlp.fetchPreview();
        break;
      }
      bodies.set(name, body);
    }
    setTimeout(poll, 1000);
  };
  poll();
};

// trmnl.device values the picked model and palette decide.
trmnlp.deviceParams = function (state) {
  const bitDepth = Math.ceil(Math.log2(state.palette?.grays || 2));
  const orientation = state.isPortrait ? 'portrait' : 'landscape';
  return new URLSearchParams({ width: state.width, height: state.height, model: state.model.name, bit_depth: bitDepth, orientation });
};

trmnlp.fetchPreview = function (pickerState) {
  const state = pickerState || trmnlp.picker?.state;
  const screenClasses = (state?.screenClasses || []).join(" ");
  const encodedScreenClasses = encodeURIComponent(screenClasses);
  let src = `/render/${trmnlp.view}.${trmnlp.formatSelect.value}?screen_classes=${encodedScreenClasses}`;
  if (trmnlp.themeSelect.value) src += `&theme=${encodeURIComponent(trmnlp.themeSelect.value)}`;
  if (trmnlp.scaleSelect.value) src += `&scale=${encodeURIComponent(trmnlp.scaleSelect.value)}`;
  if (trmnlp.textScaleSelect.value) src += `&text_scale=${encodeURIComponent(trmnlp.textScaleSelect.value)}`;

  // Pass the device for both HTML and PNG renders so trmnl.device.{width,height,model,bit_depth}
  // in the Liquid context tracks the picker model selection.
  if (state) {
    src += `&${trmnlp.deviceParams(state)}`;
  }

  // PNG-only: color depth from palette
  if (trmnlp.formatSelect.value === 'png' && state) {
    const grays = state.palette.grays || 2;
    const colorDepth = Math.ceil(Math.log2(grays));
    src += `&color_depth=${colorDepth}`;
    if (state.palette.id) src += `&palette=${encodeURIComponent(state.palette.id)}`;
  }

  trmnlp.spinner.style.display = "inline-block";
  trmnlp.iframe.src = src;
};

// The text goes in the <code>: replacing the <pre>'s text removed it, and with it the
// highlighting and the width cap, so one long line widened the whole page.
trmnlp.showUserData = function (text) {
  const code = trmnlp.userData.querySelector("code");
  code.textContent = text;
  delete code.dataset.highlighted;
  hljs.highlightElement(code);
};

trmnlp.refreshUserData = async function (state) {
  if (!state) return;
  const params = trmnlp.deviceParams(state);
  try {
    const response = await fetch(`/data?${params}`);
    if (!response.ok) return;
    trmnlp.showUserData(await response.text());
  } catch (e) {
    console.warn("Failed to refresh user-data:", e);
  }
};

// Load custom fields from API and populate editor
trmnlp.loadCustomFields = async function () {
  const container = document.getElementById('custom-fields-container');
  container.innerHTML = ''; // Clear existing fields

  let config;
  try {
    const response = await fetch('/api/config');
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    config = await response.json();
  } catch (err) {
    trmnlp.showCustomFieldsError(`Failed to load custom fields: ${err.message}`);
    return;
  }

  trmnlp.clearCustomFieldsError();
  const customFields = config.custom_fields || {};
  const pluginFields = config.plugin_fields || [];

  // Create a set of existing field keys
  const existingKeys = new Set(Object.keys(customFields));

  // First, add rows for plugin-defined fields (with or without values)
  pluginFields.forEach(field => {
    const keyname = field.keyname;
    const value = customFields[keyname] || field.default || '';

    if (field.field_type === 'select' && field.options) {
      // Render as dropdown
      trmnlp.addSelectFieldRow(container, keyname, value, field.options);
    } else {
      // Render as text input
      const placeholder = field.description || 'Value';
      trmnlp.addFieldRowWithHint(container, keyname, value, placeholder, true);
    }
    existingKeys.delete(keyname);
  });

  // Then add any custom fields that aren't in plugin definition
  existingKeys.forEach(key => {
    trmnlp.addFieldRow(container, key, customFields[key]);
  });
};

// Custom fields editor functionality
trmnlp.initCustomFieldsEditor = async function () {
  const container = document.getElementById('custom-fields-container');
  const addBtn = document.getElementById('add-field-btn');
  const saveBtn = document.getElementById('save-fields-btn');

  await trmnlp.loadCustomFields();

  // Add field button
  addBtn.addEventListener('click', () => {
    trmnlp.addFieldRow(container, '', '');
  });

  // Save button
  saveBtn.addEventListener('click', async () => {
    const fields = trmnlp.collectCustomFields(container);
    if (!fields) return; // validation error already shown

    saveBtn.disabled = true;
    saveBtn.textContent = 'Saving...';

    try {
      const response = await fetch('/api/config', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ custom_fields: fields })
      });

      let result = {};
      try {
        result = await response.json();
      } catch {
        // non-JSON response body; fall through to the status check
      }

      if (!response.ok || result.error) {
        trmnlp.showCustomFieldsError(`Error saving: ${result.error || `HTTP ${response.status}`}`);
      } else {
        trmnlp.clearCustomFieldsError();
        // Refresh the preview and user data display
        trmnlp.fetchPreview();
        trmnlp.refreshUserData(trmnlp.picker?.state);
      }
    } catch (err) {
      trmnlp.showCustomFieldsError(`Error saving: ${err.message}`);
    } finally {
      saveBtn.disabled = false;
      saveBtn.textContent = 'Save & Reload';
    }
  });
};

// Gathers field rows into an object, validating before anything is sent to
// the server. Returns null (with the error banner shown) on invalid input.
trmnlp.collectCustomFields = function (container) {
  const rows = container.querySelectorAll('.custom-field-row');
  // Null prototype so field names like "constructor" behave as plain keys.
  const fields = Object.create(null);
  const problems = [];

  rows.forEach((row, index) => {
    const key = row.querySelector('input[name="key"]').value.trim();
    // Value can be either input or select
    const valueInput = row.querySelector('input[name="value"]');
    const valueSelect = row.querySelector('select[name="value"]');
    const value = valueInput ? valueInput.value : (valueSelect ? valueSelect.value : '');

    if (!key) {
      if (value.trim()) problems.push(`row ${index + 1} has a value but no field name`);
      return;
    }
    if (key in fields) {
      problems.push(`duplicate field name "${key}"`);
      return;
    }
    fields[key] = value;
  });

  if (problems.length > 0) {
    trmnlp.showCustomFieldsError(`Not saved: ${problems.join('; ')}`);
    return null;
  }

  trmnlp.clearCustomFieldsError();
  return fields;
};

trmnlp.showCustomFieldsError = function (message) {
  const banner = document.getElementById('custom-fields-error');
  banner.textContent = message;
  banner.hidden = false;
};

trmnlp.clearCustomFieldsError = function () {
  const banner = document.getElementById('custom-fields-error');
  banner.textContent = '';
  banner.hidden = true;
};

trmnlp.addFieldRow = function (container, key, value) {
  trmnlp.addFieldRowWithHint(container, key, value, 'Value', false);
};

trmnlp.addSelectFieldRow = function (container, key, selectedValue, options) {
  const row = document.createElement('div');
  row.className = 'custom-field-row';

  // Saved as TRMNL saves them: "New York" as new_york, { Label: value } as its value.
  const choices = options.map(opt => (opt && typeof opt === 'object')
    ? [String(Object.keys(opt)[0]), String(Object.values(opt)[0])]
    : [String(opt), String(opt).toLowerCase().replaceAll(' ', '_')]);
  const optionsHtml = choices.map(([label, value]) => {
    const selected = [label, value].includes(String(selectedValue)) ? 'selected' : '';
    return `<option value="${trmnlp.escapeHtml(value)}" ${selected}>${trmnlp.escapeHtml(label)}</option>`;
  }).join('');

  row.innerHTML = `
    <input type="text" name="key" placeholder="Field name" value="${trmnlp.escapeHtml(key)}" readonly class="required-field">
    <select name="value" class="custom-field-select">
      ${optionsHtml}
    </select>
    <button type="button" class="btn btn-remove" disabled>×</button>
  `;

  container.appendChild(row);
};

trmnlp.addFieldRowWithHint = function (container, key, value, placeholder, isRequired) {
  const row = document.createElement('div');
  row.className = 'custom-field-row';
  const keyReadonly = isRequired ? 'readonly' : '';
  const keyClass = isRequired ? 'required-field' : '';
  row.innerHTML = `
    <input type="text" name="key" placeholder="Field name" value="${trmnlp.escapeHtml(key)}" ${keyReadonly} class="${keyClass}">
    <input type="text" name="value" placeholder="${trmnlp.escapeHtml(placeholder)}" value="${trmnlp.escapeHtml(value)}">
    <button type="button" class="btn btn-remove" ${isRequired ? 'disabled' : ''}>×</button>
  `;

  const removeBtn = row.querySelector('.btn-remove');
  if (!isRequired) {
    removeBtn.addEventListener('click', () => {
      row.remove();
    });
  }

  container.appendChild(row);
};

// A screen wider than the window, such as the TRMNL Frame's 2560 by 1440, is shown scaled down to fit.
// The iframe keeps the device's CSS size, so the page inside lays out and measures as on the device.
trmnlp.fitPreview = function () {
  const iframe = trmnlp.iframe;
  const width = parseFloat(iframe.style.width);
  const height = parseFloat(iframe.style.height);
  const left = iframe.parentElement.getBoundingClientRect().left;
  const borders = iframe.offsetWidth - iframe.clientWidth;
  const available = document.documentElement.clientWidth - 2 * left - borders;
  const scale = Math.min(1, available / width);

  iframe.style.transform = scale < 1 ? `scale(${scale})` : "";
  iframe.style.transformOrigin = "0 0";
  iframe.style.marginRight = `${(scale - 1) * width}px`;
  iframe.style.marginBottom = `${(scale - 1) * height}px`;
  iframe.title = scale < 1 ? `Shown at ${Math.round(scale * 100)}%` : "";
};

trmnlp.escapeHtml = function (text) {
  const div = document.createElement('div');
  div.textContent = text;
  return div.innerHTML;
};

document.addEventListener("DOMContentLoaded", async function () {
  trmnlp.view = document.querySelector("meta[name='trmnl-view']").content;
  trmnlp.iframe = document.querySelector("iframe");
  trmnlp.formatSelect = document.querySelector(".select-format");
  trmnlp.themeSelect = document.querySelector("[data-theme-select]");
  trmnlp.scaleSelect = document.querySelector("[data-scale-select]");
  trmnlp.textScaleSelect = document.querySelector("[data-text-scale-select]");
  trmnlp.userData = document.getElementById("user-data");
  trmnlp.spinner = document.querySelector(".spinner");
  trmnlp.isLiveReloadEnabled =
    document.querySelector("meta[name='live-reload']").content === "true";

  if (trmnlp.isLiveReloadEnabled) {
    trmnlp.connectLiveRender();
    trmnlp.watchOverrides();
  }

  const formatValue = localStorage.getItem("trmnlp-format") || "html";

  trmnlp.formatSelect.value = formatValue;
  trmnlp.formatSelect.addEventListener("change", () => {
    localStorage.setItem("trmnlp-format", trmnlp.formatSelect.value);
    trmnlp.fetchPreview();
  });

  for (const [select, key] of [[trmnlp.themeSelect, "trmnlp-theme"], [trmnlp.scaleSelect, "trmnlp-scale"],
                                [trmnlp.textScaleSelect, "trmnlp-text-scale"]]) {
    select.value = localStorage.getItem(key) || "";
    select.addEventListener("change", () => {
      localStorage.setItem(key, select.value);
      trmnlp.fetchPreview();
    });
  }

  trmnlp.iframe.addEventListener("load", () => {
    trmnlp.spinner.style.display = "none";
  });

  window.addEventListener("resize", trmnlp.fitPreview);

  document.getElementById('picker-form').addEventListener('trmnl:change', (event) => {
    trmnlp.iframe.style.width = `${event.detail.width}px`;
    trmnlp.iframe.style.height = `${event.detail.height}px`;
    trmnlp.fitPreview();

    trmnlp.fetchPreview(event.detail);
    trmnlp.refreshUserData(event.detail);
  });

  trmnlp.picker = await TRMNLPicker.create('picker-form', { localStorageKey: 'trmnlp-picker' });

  // Initialize custom fields editor
  await trmnlp.initCustomFieldsEditor();
});
