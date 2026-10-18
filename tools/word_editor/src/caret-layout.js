/** Follow the engine's paint lifecycle without changing selection or IME state. */
export function trackCaretLayout(getEditor) {
  let primary = null;
  let active = null;
  let paintedDoc = null;
  let revision = 0;
  let unsubscribe = null;
  const presentation = () => primary?.presentationEditor;
  const bind = () => {
    const next = getEditor()?.activeEditor;
    const nextActive = next?.presentationEditor?.getActiveEditor?.() ?? next;
    if (next === primary && nextActive === active) return;
    unsubscribe?.();
    primary = next;
    active = nextActive;
    paintedDoc = active?.state?.doc;
    revision++;
    // Subscribe before input, then retain document identity at each completed
    // paint. A changed document must never use the preceding page geometry.
    unsubscribe = presentation()?.onLayoutUpdated?.(() => {
      paintedDoc = active?.state?.doc;
      revision++;
    });
  };
  return {
    bind,
    state() {
      bind();
      return { active, revision, ready: !presentation()?.onLayoutUpdated ||
        paintedDoc === active?.state?.doc };
    },
    dispose() { unsubscribe?.(); },
  };
}
