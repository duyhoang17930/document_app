import { readFileSync } from 'node:fs';

// SuperDoc 1.47.2's break translator bypasses the existing tracking-mark
// translators, although its transactions track those atoms correctly. Apply
// the same delegation that the adjacent noBreakHyphen translator already uses.
// Keep this build-time patch reproducible without modifying node_modules.
export function preserveBreakRevisions() {
  let patched = false;
  return {
    name: 'superdoc-1.47.2-break-revisions',
    enforce: 'pre',
    buildStart() {
      patched = false;
      const pkg = JSON.parse(readFileSync(new URL('./node_modules/superdoc/package.json', import.meta.url), 'utf8'));
      if (pkg.version !== '1.47.2') throw new Error('Review the break-revision patch before changing SuperDoc versions.');
    },
    transform(code, id) {
      if (!id.replaceAll('\\', '/').includes('/superdoc/dist/chunks/SuperConverter-') || !id.endsWith('.es.js')) return null;
      const needle = 'var decode$81 = (params, decodedAttrs) => {\n\tconst { node } = params;\n\tif (!node) return;\n\tconst wBreak = { name: "w:br" };';
      if (code.split(needle).length !== 2 || !code.includes('const translator$84 =') || !code.includes('const translator$59 =')) {
        throw new Error('SuperDoc break exporter changed; the tracking patch requires review.');
      }
      const replacement = needle.replace('\tconst wBreak', `\tconst trackedMark = node.marks?.find(m => m.type === 'trackInsert' || m.type === 'trackDelete');
\tif (trackedMark) return (trackedMark.type === 'trackInsert' ? translator$84 : translator$59).decode(params);
\tconst wBreak`);
      const runTypes = 'const TRACKABLE_RUN_CONTENT_TYPES = new Set(["text", "noBreakHyphen"]);';
      const wholeTypes = 'const TRACKABLE_WHOLE_NODE_TYPES = new Set(["crossReference"]);';
      if (code.split(runTypes).length !== 2 || code.split(wholeTypes).length !== 2) {
        throw new Error('SuperDoc break importer changed; the tracking patch requires review.');
      }
      const result = code.replace(needle, replacement)
        .replace(runTypes, 'const TRACKABLE_RUN_CONTENT_TYPES = new Set(["text", "noBreakHyphen", "hardBreak", "lineBreak"]);')
        .replace(wholeTypes, 'const TRACKABLE_WHOLE_NODE_TYPES = new Set(["crossReference", "hardBreak", "lineBreak"]);');
      patched = true;
      return {code:result, map:null};
    },
    buildEnd(error) {
      if (!error && !patched) throw new Error('The break-revision exporter patch was not applied.');
    },
  };
}
