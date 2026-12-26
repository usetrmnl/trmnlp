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
