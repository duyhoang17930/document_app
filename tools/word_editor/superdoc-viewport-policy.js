import { readFileSync } from 'node:fs';

// SuperDoc 1.47.2 scrolls selection changes immediately, including taps within
// its 20px margin, and replays an old focus scroll in the following frame.
// The app owns visibility in the paginated editor. Leave PDF/thumbnail editors
// and explicit page/search navigation on their existing paths.
export function managedWordViewport() {
  let patched = false;
  return {
    name: 'superdoc-1.47.2-word-viewport', enforce: 'pre',
    buildStart() {
      patched = false;
      const pkg = JSON.parse(readFileSync(new URL('./node_modules/superdoc/package.json', import.meta.url), 'utf8'));
      if (pkg.version !== '1.47.2') throw new Error('Review the viewport adapter before changing SuperDoc versions.');
    },
    transform(code, id) {
      if (!id.replaceAll('\\', '/').includes('/superdoc/dist/chunks/src-') || !id.endsWith('.es.js')) return null;
      const scroll = '#scrollActiveEndIntoView(pageIndex) {\n';
      const focus = 'view.focus = () => {\n\t\t\tconst win = this.#visibleHost.ownerDocument?.defaultView;';
      if (code.split(scroll).length !== 2 || code.split(focus).length !== 2) {
        throw new Error('SuperDoc selection/focus scrolling changed; review the viewport adapter.');
      }
      const managed = "this.#visibleHost.closest('#editor') && this.#visibleHost.ownerDocument.defaultView?.wordEditor?.managesViewport === true";
      const result = code.replace(scroll, `${scroll}\t\tif (${managed}) return;\n`)
        .replace(focus, `view.focus = () => {\n\t\t\tif (${managed}) {\n\t\t\t\tObject.getPrototypeOf(view).focus.call(view);\n\t\t\t\treturn;\n\t\t\t}\n\t\t\tconst win = this.#visibleHost.ownerDocument?.defaultView;`);
      patched = true;
      return { code: result, map: null };
    },
    buildEnd(error) {
      if (!error && !patched) throw new Error('The Word viewport adapter was not applied.');
    },
  };
}
