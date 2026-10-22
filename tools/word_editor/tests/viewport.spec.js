import { test, expect } from '@playwright/test';

test.use({ viewport: { width: 390, height: 500 }, hasTouch: true, isMobile: true });

async function openLowerPage(page, nearBottom = false) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  const text = page.locator('[data-page-number]').nth(1)
    .getByText('Second page content', { exact: true }).last();
  await text.scrollIntoViewIfNeeded();
  if (nearBottom) {
    await text.evaluate(node => window.scrollBy(0, node.getBoundingClientRect().top - (window.innerHeight - 90)));
  }
  const box = await text.boundingBox();
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
  await page.waitForTimeout(250);
  return text;
}

async function caretState(page) {
  return page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const presentation = primary.presentationEditor;
    const active = presentation?.getActiveEditor?.() ?? primary;
    const head = active.state.selection.head;
    const rect = presentation.coordsAtPos(head);
    const viewport = window.visualViewport;
    const visualCaret = document.querySelector('.presentation-editor__selection-caret')?.getBoundingClientRect();
    return { head, domTop: visualCaret?.top, domBottom: visualCaret?.bottom, top: rect?.top, bottom: rect?.bottom, scroll: window.scrollY,
      visibleTop: viewport?.offsetTop ?? 0,
      visibleBottom: Math.min(window.innerHeight, (viewport?.offsetTop ?? 0) + (viewport?.height ?? window.innerHeight)) };
  });
}

async function fakeFocusJump(page, text, intent) {
  return text.evaluate((node, intent) => {
    const rect = node.getBoundingClientRect();
    const before = window.scrollY;
    let clipped = node.parentElement;
    while (clipped && !(getComputedStyle(clipped).overflowY === 'hidden' && clipped.scrollHeight > clipped.clientHeight)) {
      clipped = clipped.parentElement;
    }
    window.viewportTestScroller = clipped;
    const nestedBefore = clipped?.scrollTop;
    const suppress = event => event.stopImmediatePropagation();
    node.addEventListener('pointerdown', suppress, { capture: true, once: true });
    node.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, isPrimary: true,
      button: 0, clientX: rect.left + 5, clientY: rect.top + 5 }));
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.view.dom.addEventListener('focusin', suppress, { capture: true, once: true });
    active.view.dom.dispatchEvent(new FocusEvent('focusin', { bubbles: true }));
    window.scrollTo(0, 0); // Browser scrolls the hidden input into view.
    if (clipped) clipped.scrollTop += 100;
    node.addEventListener('wheel', suppress, { capture: true, once: true });
    node.addEventListener('pointermove', suppress, { capture: true, once: true });
    active.view.dom.addEventListener('beforeinput', suppress, { capture: true, once: true });
    if (intent === 'wheel') node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 80 }));
    if (intent === 'drag') node.dispatchEvent(new PointerEvent('pointermove', { bubbles: true,
      clientX: rect.left + 50, clientY: rect.top + 50 }));
    if (intent) window.scrollTo(0, before + 80);
    return { before, expected: intent ? window.scrollY : before,
      nestedBefore, nestedAfter: clipped?.scrollTop };
  }, intent);
}

test('a hidden-input focus jump is corrected once, not on later scrolling', async ({ page }) => {
  const text = await openLowerPage(page);
  const { before, nestedBefore } = await fakeFocusJump(page, text);
  expect(before).toBeGreaterThan(100);
  await expect.poll(() => page.evaluate(() => window.scrollY)).toBeCloseTo(before, 0);
  expect(await page.evaluate(() => window.viewportTestScroller?.scrollTop)).toBe(nestedBefore);
  const intentional = await page.evaluate(() => { window.scrollBy(0, 80); return window.scrollY; });
  await page.waitForTimeout(250);
  expect(await page.evaluate(() => window.scrollY)).toBeCloseTo(intentional, 0);
});

for (const intent of ['wheel', 'drag']) {
  test(`${intent} cancels pending focus recovery`, async ({ page }) => {
    const text = await openLowerPage(page);
    const { before, expected, nestedAfter } = await fakeFocusJump(page, text, intent);
    expect(before).toBeGreaterThan(100);
    await page.waitForTimeout(300);
    expect(await page.evaluate(() => window.scrollY)).toBeCloseTo(expected, 0);
    expect(await page.evaluate(() => window.viewportTestScroller?.scrollTop)).toBe(nestedAfter);
  });
}

test('keyboard-like viewport resizing reveals the painted caret and keeps selection', async ({ page }) => {
  await openLowerPage(page, true);
  const before = await caretState(page);
  expect(before.bottom).toBeGreaterThan(340);
  await page.setViewportSize({ width: 390, height: 520 });
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.head).toBe(before.head);
  expect(after.scroll).toBeGreaterThan(before.scroll);
  expect(after.top).toBeGreaterThanOrEqual(after.visibleTop + 10);
  expect(after.bottom).toBeLessThanOrEqual(after.visibleBottom - 10);
  expect(after.scroll - before.scroll).toBeLessThan(450);
  await page.setViewportSize({ width: 390, height: 500 });
  await page.waitForTimeout(350);
  const closed = await caretState(page);
  expect(closed.head).toBe(before.head);
  expect(closed.top).toBeGreaterThanOrEqual(closed.visibleTop + 10);
  expect(closed.bottom).toBeLessThanOrEqual(closed.visibleBottom - 10);
  expect(closed.top).toBeCloseTo(after.top, 0);
});

test('user scrolling during resize cancels automatic caret reveal', async ({ page }) => {
  const text = await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  const intentional = await text.evaluate(node => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 90 }));
    window.scrollBy(0, 90);
    return window.scrollY;
  });
  await page.waitForTimeout(400);
  expect(await page.evaluate(() => window.scrollY)).toBeCloseTo(intentional, 0);
});

test('visualViewport-only keyboard resize is handled once with native metrics notification', async ({ page }) => {
  await openLowerPage(page, true);
  const before = await caretState(page);
  expect(before.bottom).toBeGreaterThan(260);
  await page.evaluate(() => {
    // Some Android configurations change only the visual viewport. Simulate
    // that event without also shrinking the layout viewport/WebView.
    Object.defineProperty(window.visualViewport, 'height', { configurable: true, value: 260 });
    window.visualViewport.dispatchEvent(new Event('resize'));
    window.wordEditor.viewportChanged();
  });
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.head).toBe(before.head);
  expect(after.visibleBottom).toBe(260);
  expect(after.top).toBeGreaterThanOrEqual(10);
  expect(after.bottom).toBeLessThanOrEqual(250);
  expect(after.scroll - before.scroll).toBeLessThan(500);
  await page.evaluate(() => window.wordEditor.viewportChanged());
  await page.waitForTimeout(250);
  expect((await caretState(page)).scroll).toBeCloseTo(after.scroll, 0);
});

test('typing and Enter during resize reveal the new caret, not the old tap', async ({ page }) => {
  await openLowerPage(page, true);
  const before = await caretState(page);
  const paragraphCount = () => page.evaluate(() => {
    let count = 0;
    window.wordEditor.editor.activeEditor.state.doc.descendants(node => { if (node.type.name === 'paragraph') count++; });
    return count;
  });
  const count = await paragraphCount();
  await page.setViewportSize({ width: 390, height: 340 });
  await page.keyboard.insertText('Tiếng Việt');
  await page.keyboard.press('Enter');
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.head).not.toBe(before.head);
  expect(after.top).toBeGreaterThanOrEqual(after.visibleTop + 10);
  expect(after.bottom).toBeLessThanOrEqual(after.visibleBottom - 10);
  expect(await paragraphCount()).toBe(count + 1);
  await expect(page.locator('#editor')).toContainText('Tiếng Việt');
});

test('continuous typing does not keep postponing keyboard caret visibility', async ({ page }) => {
  await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  for (const character of ['a', 'b', 'c', 'd', 'e', 'f']) {
    await page.keyboard.insertText(character);
    await page.waitForTimeout(60); // Shorter than the keyboard settling delay.
  }
  const state = await caretState(page);
  expect(state.top).toBeGreaterThanOrEqual(state.visibleTop + 10);
  expect(state.bottom).toBeLessThanOrEqual(state.visibleBottom - 10);
});


test('with keyboard open a new tap and visible typing keep the viewport unchanged', async ({ page }) => {
  const text = await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  const before = await caretState(page);
  const box = await text.boundingBox();
  await page.touchscreen.tap(box.x + 5, box.y + box.height / 2);
  await page.waitForTimeout(300);
  const moved = await caretState(page);
  expect(moved.head).not.toBe(before.head);
  expect(moved.scroll).toBeCloseTo(before.scroll, 0);
  await page.keyboard.insertText('X');
  await page.waitForTimeout(300);
  const typed = await caretState(page);
  expect(typed.head).toBe(moved.head + 1);
  expect(typed.scroll).toBeCloseTo(moved.scroll, 0);
  expect(typed.top).toBeGreaterThanOrEqual(10);
  expect(typed.bottom).toBeLessThanOrEqual(330);
});

test('arrow navigation may move caret offscreen without scrolling until typing', async ({ page }) => {
  await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  const before = await caretState(page);
  for (let i = 0; i < 20; i++) await page.keyboard.press('ArrowUp');
  await page.waitForTimeout(300);
  const moved = await caretState(page);
  expect(moved.head).not.toBe(before.head);
  expect(moved.scroll).toBeCloseTo(before.scroll, 0);
  expect(moved.bottom).toBeLessThan(0);
  await page.keyboard.insertText('X');
  await page.waitForTimeout(350);
  const typed = await caretState(page);
  expect(typed.head).toBe(moved.head + 1);
  expect(typed.scroll).toBeLessThan(moved.scroll);
  expect(typed.top).toBeGreaterThanOrEqual(10);
  expect(typed.bottom).toBeLessThanOrEqual(330);
});

test('scrolling away from caret stays put and subsequent typing reveals the caret', async ({ page }) => {
  const text = await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  await text.evaluate(node => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 340 }));
    window.scrollBy(0, 340);
  });
  const moved = await caretState(page);
  expect(moved.bottom).toBeLessThan(0);
  await page.waitForTimeout(300);
  expect((await caretState(page)).scroll).toBeCloseTo(moved.scroll, 0);
  await page.keyboard.insertText('X');
  await page.waitForTimeout(350);
  const typed = await caretState(page);
  expect(typed.head).toBe(moved.head + 1);
  expect(typed.scroll).toBeLessThan(moved.scroll);
  expect(typed.top).toBeGreaterThanOrEqual(10);
  expect(typed.bottom).toBeLessThanOrEqual(330);
});

// An already open keyboard may change height (suggestion rows, IME panels).
// That alone must not pull the user back to an offscreen caret.
test('resizing an already open keyboard does not reveal an offscreen caret', async ({ page }) => {
  const text = await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  await text.evaluate(node => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 340 }));
    window.scrollBy(0, 340);
  });
  const before = await caretState(page);
  await page.setViewportSize({ width: 390, height: 300 });
  await page.waitForTimeout(400);
  const after = await caretState(page);
  expect(after.head).toBe(before.head);
  expect(after.scroll).toBeCloseTo(before.scroll, 0);
  expect(after.bottom).toBeLessThan(0);
});

for (const geometry of ['mismatched', 'unavailable']) {
  test(`typing waits for ${geometry} caret geometry`, async ({ page }) => {
    const text = await openLowerPage(page, true);
    await page.setViewportSize({ width: 390, height: 340 });
    await page.waitForTimeout(450);
    await text.evaluate((node, geometry) => {
      node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 340 }));
      window.scrollBy(0, 340);
      const presentation = window.wordEditor.editor.activeEditor.presentationEditor;
      const original = presentation.coordsAtPos.bind(presentation);
      window.wordEditor.viewportDiagnostics.enable();
      window.restoreCaretGeometry = () => { presentation.coordsAtPos = original; };
      presentation.coordsAtPos = pos => {
        if (geometry === 'unavailable') return null;
        const rect = original(pos);
        return rect ? { ...rect, top: rect.top + 900, bottom: rect.bottom + 900 } : rect;
      };
    }, geometry);
    const scroll = await page.evaluate(() => window.scrollY);
    await page.keyboard.insertText('X');
    await page.waitForTimeout(300); // Longer than the old 12-frame fallback.
    expect(await page.evaluate(() => window.scrollY)).toBeCloseTo(scroll, 0);
    await page.evaluate(() => window.restoreCaretGeometry());
    await expect.poll(async () => (await caretState(page)).top).toBeGreaterThanOrEqual(10);
    expect((await caretState(page)).bottom).toBeLessThanOrEqual(330);
  });
}

test('geometry diagnostics are bounded and do not contain document text', async ({ page }) => {
  await openLowerPage(page);
  const entries = await page.evaluate(() => {
    window.wordEditor.viewportDiagnostics.enable();
    for (let i = 0; i < 130; i++) window.wordEditor.viewportChanged({ nativeViewport: { top: 80, height: 500 } });
    return window.wordEditor.viewportDiagnostics.read();
  });
  expect(entries).toHaveLength(120);
  expect(entries.at(-1).native).toEqual({ top: 80, height: 500 });
  expect(entries.at(-1).selection.from).toBeGreaterThan(0);
  expect(JSON.stringify(entries)).not.toContain('Second page content');
  await page.evaluate(() => window.wordEditor.viewportDiagnostics.enable(false));
  expect(await page.evaluate(() => window.wordEditor.viewportDiagnostics.read())).toEqual([]);
});

test('touch mapping stays aligned after editor zoom and host offset', async ({ page }) => {
  const text = await openLowerPage(page);
  await page.evaluate(() => {
    document.getElementById('editor').style.paddingTop = '75px';
    window.wordEditor.editor.activeEditor.presentationEditor.setZoom(0.65);
    window.wordEditor.viewportDiagnostics.enable();
  });
  await page.waitForTimeout(300);
  await text.scrollIntoViewIfNeeded();
  const box = await text.boundingBox();
  const point = { x: box.x + box.width / 2, y: box.y + box.height / 2 };
  await page.touchscreen.tap(point.x, point.y);
  await page.waitForTimeout(250);
  const state = await caretState(page);
  expect(state.domTop).toBeCloseTo(state.top, 0);
  const tap = await page.evaluate(() => window.wordEditor.viewportDiagnostics.read().findLast(entry => entry.reason === 'tap'));
  // Playwright touch points use the visual viewport, while DOM clientY and
  // the painter use CSS layout viewport coordinates. Compare the same space.
  expect(tap.y).toBeGreaterThanOrEqual(state.top - 4);
  expect(tap.y).toBeLessThanOrEqual(state.bottom + 4);
  expect(tap.hit).toBe(state.head);
  expect(tap.normalized.x).toBeGreaterThan(0);
});

async function positionCaret(page, text, bottom) {
  await text.evaluate((node, bottom) => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 1 }));
    window.scrollBy(0, node.getBoundingClientRect().bottom - bottom);
  }, bottom);
  const box = await text.boundingBox();
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
  await page.waitForTimeout(250);
  return caretState(page);
}

for (const bottom of [210, 335]) {
  test(`opening the keyboard leaves a visible caret at ${bottom}px completely still`, async ({ page }) => {
    const text = await openLowerPage(page);
    const before = await positionCaret(page, text, bottom);
    expect(before.bottom).toBeLessThan(340);
    await page.setViewportSize({ width: 390, height: 340 });
    await page.waitForTimeout(450);
    const after = await caretState(page);
    expect(after.head).toBe(before.head);
    expect(after.scroll).toBeCloseTo(before.scroll, 0);
    expect(after.top).toBeCloseTo(before.top, 0);
  });
}

test('an obscured caret moves by one keyboard height, once, without double-counting native insets', async ({ page }) => {
  const text = await openLowerPage(page);
  const before = await positionCaret(page, text, 450);
  expect(before.bottom).toBeGreaterThan(340);
  await page.setViewportSize({ width: 390, height: 340 });
  // The engine may first scroll its hidden input. The final adjustment must
  // still be measured from the viewport where the user originally tapped.
  await page.evaluate(() => window.scrollBy(0, 45));
  await page.evaluate(() => window.wordEditor.viewportChanged({
    keyboardVisible: true,
    nativeViewport: { width: 390, height: 340, keyboardInset: 160 },
  }));
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.head).toBe(before.head);
  expect(after.scroll - before.scroll).toBeCloseTo(160, 0);
  expect(before.top - after.top).toBeCloseTo(160, 0);
  expect(after.bottom).toBeLessThan(340);
  for (var i = 0; i < 3; i++) {
    await page.evaluate(() => window.wordEditor.viewportChanged({
      keyboardVisible: true,
      nativeViewport: { width: 390, height: 340, keyboardInset: 160 },
    }));
  }
  await page.waitForTimeout(250);
  expect((await caretState(page)).scroll).toBeCloseTo(after.scroll, 0);
});

test('a native keyboard notification before WebView resizing waits for the actual visible area', async ({ page }) => {
  const text = await openLowerPage(page);
  const before = await positionCaret(page, text, 450);
  await page.evaluate(() => window.wordEditor.viewportChanged({
    keyboardVisible: true,
    nativeViewport: { width: 390, height: 500, keyboardInset: 160 },
  }));
  await page.waitForTimeout(200);
  expect((await caretState(page)).scroll).toBeCloseTo(before.scroll, 0);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.scroll - before.scroll).toBeCloseTo(160, 0);
  expect(after.bottom).toBeLessThan(340);
});

test('a tall keyboard never pushes an obscured caret out above the visible area', async ({ page }) => {
  const text = await openLowerPage(page);
  const before = await positionCaret(page, text, 250);
  await page.setViewportSize({ width: 390, height: 140 });
  await page.evaluate(() => window.wordEditor.viewportChanged({
    keyboardVisible: true,
    nativeViewport: { width: 390, height: 140, keyboardInset: 360 },
  }));
  await page.waitForTimeout(450);
  const after = await caretState(page);
  expect(after.head).toBe(before.head);
  expect(after.scroll - before.scroll).toBeLessThan(360);
  expect(after.top).toBeGreaterThanOrEqual(10);
  expect(after.bottom).toBeLessThan(140);
});

test('repeated taps near the keyboard do not move any painted frame', async ({ page }) => {
  const text = await openLowerPage(page, true);
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(500);
  await text.evaluate(node => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 1 }));
    window.scrollBy(0, node.getBoundingClientRect().bottom - 335);
    window.caretTapFrames = [];
    window.recordCaretTaps = true;
    const record = () => {
      if (!window.recordCaretTaps) return;
      window.caretTapFrames.push({ top: window.scrollY, textTop: node.getBoundingClientRect().top });
      requestAnimationFrame(record);
    };
    requestAnimationFrame(record);
  });
  const heads = [];
  for (const fraction of [.15, .75, .35, .9, .2, .6]) {
    const box = await text.boundingBox();
    await page.touchscreen.tap(box.x + box.width * fraction, box.y + box.height / 2);
    await page.waitForTimeout(90);
    heads.push((await caretState(page)).head);
  }
  await page.waitForTimeout(250);
  const frames = await page.evaluate(() => { window.recordCaretTaps = false; return window.caretTapFrames; });
  expect(new Set(heads).size).toBeGreaterThan(2);
  expect(frames.length).toBeGreaterThan(15);
  expect(Math.max(...frames.map(f => f.top)) - Math.min(...frames.map(f => f.top))).toBeLessThanOrEqual(1);
  expect(Math.max(...frames.map(f => f.textTop)) - Math.min(...frames.map(f => f.textTop))).toBeLessThanOrEqual(1);
});

test('keyboard reveal moves smoothly in one direction and a user scroll cancels it', async ({ page }) => {
  const text = await openLowerPage(page);
  const before = await positionCaret(page, text, 450);
  await page.evaluate(() => {
    window.wordEditor.viewportDiagnostics.enable();
    window.keyboardFrames = [];
    window.recordKeyboardFrames = true;
    const record = () => {
      if (!window.recordKeyboardFrames) return;
      window.keyboardFrames.push(window.scrollY);
      requestAnimationFrame(record);
    };
    requestAnimationFrame(record);
  });
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForTimeout(500);
  const after = await caretState(page);
  const frames = await page.evaluate(() => { window.recordKeyboardFrames = false; return window.keyboardFrames; });
  const changes = frames.slice(1).map((n, i) => n - frames[i]);
  expect(after.scroll - before.scroll).toBeCloseTo(160, 0);
  expect(Math.min(...changes)).toBeGreaterThanOrEqual(-1);
  expect(changes.filter(n => n > 1).length).toBeGreaterThan(3);
  expect(Math.max(...changes)).toBeLessThan(100);

  await page.setViewportSize({ width: 390, height: 500 });
  await page.waitForTimeout(200);
  await positionCaret(page, text, 450);
  await page.evaluate(() => window.wordEditor.viewportDiagnostics.enable(false));
  await page.evaluate(() => window.wordEditor.viewportDiagnostics.enable());
  await page.setViewportSize({ width: 390, height: 340 });
  await page.waitForFunction(() => window.wordEditor.viewportDiagnostics.read().some(e => e.reason === 'keyboard-reveal'));
  const intentional = await text.evaluate(node => {
    node.dispatchEvent(new WheelEvent('wheel', { bubbles: true, deltaY: 50 }));
    window.scrollBy(0, 50);
    return window.scrollY;
  });
  await page.waitForTimeout(350);
  expect((await caretState(page)).scroll).toBeCloseTo(intentional, 0);
});
