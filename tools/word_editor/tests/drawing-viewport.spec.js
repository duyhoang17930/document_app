import { test, expect } from '@playwright/test';
import { captureDrawingViewport, projectDrawingViewport } from '../src/drawing-viewport.js';

test('scroll projection uses page transforms and invalidates replaced/recycled pages', () => {
  const previous = globalThis.document;
  let rect = { left: 10, top: 100, width: 400, height: 600 };
  let number = '1';
  const node = { getBoundingClientRect: () => rect, getAttribute: name => name === 'data-page-number' ? number : null };
  let nodes = [node];
  globalThis.document = { querySelectorAll: () => nodes };
  try {
    const anchors = [{ id: 'P', page: 0, position: 3, left: 30, top: 150,
      width: 200, height: 20, scale: 0.5, hitBounds: { left: 30, top: 150, width: 250, height: 80 } }];
    const cache = captureDrawingViewport(anchors);
    rect = { left: 20, top: -200, width: 800, height: 1200 };
    const [a] = projectDrawingViewport(cache);
    expect(a.left).toBe(60); expect(a.top).toBe(-100); expect(a.scale).toBe(1);
    expect(a.hitBounds.height).toBe(160); expect(a.position).toBe(3);
    expect(anchors[0].top).toBe(150);
    number = '2'; expect(projectDrawingViewport(cache)).toBeNull();
    number = '1'; nodes = [{ ...node }]; expect(projectDrawingViewport(cache)).toBeNull();
  } finally { globalThis.document = previous; }
});

test('scroll projection uses absolute page identity in a virtual window starting at page six', () => {
  const previous = globalThis.document;
  let rect = { left: 0, top: 100, width: 400, height: 600 };
  const node = { getBoundingClientRect: () => rect,
    getAttribute: name => name === 'data-page-number' ? '6' : null };
  globalThis.document = { querySelectorAll: () => [node] };
  try {
    const cache = captureDrawingViewport([{ id: 'P6', page: 5,
      left: 20, top: 150, width: 200, height: 20, scale: .5 }]);
    rect = { left: 0, top: -200, width: 400, height: 600 };
    const [anchor] = projectDrawingViewport(cache);
    expect(anchor.page).toBe(5);
    expect(anchor.top).toBe(-150);
    expect(anchor.pageBounds.top).toBe(-200);
  } finally { globalThis.document = previous; }
});

test.use({ viewport: { width: 390, height: 500 }, hasTouch: true, isMobile: true });
test('repeated scrolling does not resolve all paragraph positions or bounce back', async ({ page }) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && m.anchors.length));
  await page.waitForTimeout(400);
  const result = await page.evaluate(async () => {
    const presentation = window.wordEditor.editor.activeEditor.presentationEditor;
    const original = presentation.coordsAtPos;
    let calls = 0;
    presentation.coordsAtPos = function(...args) { calls++; return original.apply(this, args); };
    const samples = [], origin = scrollY;
    try {
      for (let i = 0; i < 12; i++) {
        scrollBy(0, 8);
        await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
        samples.push(scrollY);
      }
      return { calls, samples, origin, last: scrollY };
    } finally { presentation.coordsAtPos = original; }
  });
  expect(result.calls).toBeLessThan(5);
  expect(result.last - result.origin).toBeGreaterThan(80);
  expect(result.samples.every((y, i) => i === 0 || y >= result.samples[i - 1] - 1)).toBe(true);
});
