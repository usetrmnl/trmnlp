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
// A line box reaches past its glyphs when the font's line is taller than its line-height; keep the glyphs' ink.
const textMeasuringContext = document.createElement('canvas').getContext('2d');
const inkOf = (line, text, style) => {
  textMeasuringContext.font = `${style.fontStyle} ${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
  const metrics = textMeasuringContext.measureText(text);
  const scale = line.height / (metrics.fontBoundingBoxAscent + metrics.fontBoundingBoxDescent);
  const baseline = line.top + metrics.fontBoundingBoxAscent * scale;
  return { left: line.left, right: line.right, top: baseline - metrics.actualBoundingBoxAscent * scale,
           bottom: baseline + metrics.actualBoundingBoxDescent * scale };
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
const range = document.createRange();
const walker = document.createTreeWalker(view, NodeFilter.SHOW_TEXT);
for (let node = walker.nextNode(); node; node = walker.nextNode()) {
  const owner = node.parentElement;
  const text = node.data.trim();
  if (!text || owner.closest('svg, script, style, .title_bar') || hiddenOnPurpose(owner) ||
      !owner.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
  range.selectNodeContents(node);
  const style = getComputedStyle(owner);
  const shown = shownArea(owner);
  const inks = [...range.getClientRects()].filter((line) => line.width > 0 && line.height > 0)
    .map((line) => inkOf(line, text, style));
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
