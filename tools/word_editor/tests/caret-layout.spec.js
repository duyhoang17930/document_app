import { test, expect } from '@playwright/test';
import { trackCaretLayout } from '../src/caret-layout.js';

test('a document change waits for completed paint rather than a frame count', () => {
  let painted;
  let detached = 0;
  const active = { state: { doc: {} } };
  const primary = { presentationEditor: {
    getActiveEditor: () => active,
    onLayoutUpdated: callback => { painted = callback; return () => detached++; },
  } };
  const tracker = trackCaretLayout(() => ({ activeEditor: primary }));
  expect(tracker.state().ready).toBe(true);
  active.state = { doc: {} };
  for (let i = 0; i < 30; i++) expect(tracker.state().ready).toBe(false);
  painted();
  expect(tracker.state().ready).toBe(true);
  tracker.dispose();
  expect(detached).toBe(1);
});

test('switching editing stories detaches the previous paint listener', () => {
  let active = { state: { doc: {} } };
  let attached = 0;
  let detached = 0;
  const primary = { presentationEditor: {
    getActiveEditor: () => active,
    onLayoutUpdated: () => { attached++; return () => detached++; },
  } };
  const tracker = trackCaretLayout(() => ({ activeEditor: primary }));
  tracker.bind();
  active = { state: { doc: {} } };
  expect(tracker.state().active).toBe(active);
  expect(attached).toBe(2);
  expect(detached).toBe(1);
  tracker.dispose();
});
