const view = document.querySelector('.view');
if (!view) return [];
// The title bar bounds the layout only when it is drawn and sits below the layout's top.
const titleBar = view.querySelector('.title_bar')?.getBoundingClientRect();
const layoutTop = view.querySelector('.layout')?.getBoundingClientRect().top ?? -Infinity;
const titleBarTop = titleBar && titleBar.height > 0 && titleBar.top > layoutTop ? titleBar.top : Infinity;
const truncatesOnPurpose = (style) => style.textOverflow === 'ellipsis' || style.webkitLineClamp !== 'none';
const hiddenOnPurpose = (el) => {
  for (let node = el; node && node !== view; node = node.parentElement) {
    const style = getComputedStyle(node);
    if (truncatesOnPurpose(style) || style.clipPath === 'inset(50%)') return true;
  }
  return false;
};
// A glyph's box reaches past its ink by the font's line height, side bearings and letter-spacing; keep the ink.
const textMeasuringContext = document.createElement('canvas').getContext('2d');
const inkOf = (box, glyph, style) => {
  const measure = (fontSize) => {
    textMeasuringContext.font = `${style.fontStyle} ${style.fontWeight} ${fontSize}px ${style.fontFamily}`;
    return textMeasuringContext.measureText(glyph);
  };
  const fontSize = parseFloat(style.fontSize);
  // The line box comes from the font's height rounded at its own size, so the scale and baseline must too.
  const line = measure(fontSize);
  const scale = box.height / (line.fontBoundingBoxAscent + line.fontBoundingBoxDescent);
  const baseline = box.top + line.fontBoundingBoxAscent * scale;
  // Firefox measures ink in whole pixels, which a scaled device draws larger, so measure it on a larger font.
  // It measures no font larger than 2000px: past that the ink would come out too small and hide a real cut.
  const zoom = Math.min(20, 2000 / fontSize);
  const ink = measure(fontSize * zoom);
  const inkScale = scale / zoom;
  return { left: box.left - ink.actualBoundingBoxLeft * inkScale, right: box.left + ink.actualBoundingBoxRight * inkScale,
           top: baseline - ink.actualBoundingBoxAscent * inkScale, bottom: baseline + ink.actualBoundingBoxDescent * inkScale };
};
const glyphInks = (node, style) => {
  const glyphRange = document.createRange();
  const inks = [];
  let offset = 0;
  for (const glyph of node.data) {
    glyphRange.setStart(node, offset);
    glyphRange.setEnd(node, offset += glyph.length);
    const box = glyphRange.getBoundingClientRect();
    if (glyph.trim() && box.width > 0 && box.height > 0) inks.push(inkOf(box, glyph, style));
  }
  return inks;
};
const screen = document.documentElement.getBoundingClientRect();
const intersect = (a, b) => ({ left: Math.max(a.left, b.left), top: Math.max(a.top, b.top),
                               right: Math.min(a.right, b.right), bottom: Math.min(a.bottom, b.bottom) });
// What the boxes that hide their overflow, and the screen, leave visible of an element's text.
const shownArea = (el) => {
  let area = screen;
  for (let node = el; node; node = node.parentElement) {
    if (getComputedStyle(node).overflow !== 'visible') area = intersect(area, node.getBoundingClientRect());
  }
  return area;
};
const found = [];
const walker = document.createTreeWalker(view, NodeFilter.SHOW_TEXT);
for (let node = walker.nextNode(); node; node = walker.nextNode()) {
  const owner = node.parentElement;
  const text = node.data.trim();
  if (!text || owner.closest('svg, script, style, .title_bar') || hiddenOnPurpose(owner) ||
      !owner.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
  const shown = shownArea(owner);
  const inks = glyphInks(node, getComputedStyle(owner));
  // Whole code points: half an emoji makes the result invalid JSON for the WebDriver.
  const shortened = Array.from(text).slice(0, 40).join('');
  if (inks.some((ink) => ink.bottom > titleBarTop + 1)) {
    found.push(`"${shortened}" past the title bar`);
  } else if (inks.some((ink) => ink.left < shown.left - 1 || ink.top < shown.top - 1 ||
                                ink.right > shown.right + 1 || ink.bottom > shown.bottom + 1)) {
    found.push(`"${shortened}" past the edge of the box that holds it`);
  }
}
return [...new Set(found)];
