import { SuperDoc } from 'superdoc';
import 'superdoc/style.css';
import '../fonts.css';
import './style.css';
import { preparePrintPages } from './print-pages.js';

const send = (type, value) => window.WordPdfBridge?.postMessage(JSON.stringify({ type, ...value }));
const failure = error => {
  const known = ['pdfLayoutUnavailable', 'pdfLayoutTimeout', 'pdfImageUnavailable', 'pdfCanvasUnsupported', 'pdfInkAnchorMissing', 'pdfEmptyPage'];
  const code = known.includes(error?.message) ? error.message : 'pdfRenderFailed';
  window.pdfFailure = code; send('error', { code });
};
let printPages;
window.wordPdf = {
  async page(index) {
    try {
      const size = printPages.page(index);
      await document.fonts.ready;
      await Promise.all([...document.querySelectorAll('#word-print-root img')].map(i => i.decode()));
      send('page', { index, ...size }); return size;
    } catch (error) { failure(error); }
  },
  dispose() { printPages?.dispose(); },
};
try {
  // Load the actual bundled faces before the engine measures any paragraphs.
  await Promise.all([...document.fonts].map(face => face.load()));
  const response = await fetch('./document.docx');
  if (!response.ok) throw new Error('pdfInputUnavailable');
  const inkResponse = await fetch('./ink.json');
  const ink = inkResponse.ok ? await inkResponse.json() : { strokes: [] };
  let resolveReady;
  const ready = new Promise(resolve => { resolveReady = resolve; });
  const editor = new SuperDoc({
    selector: '#editor', document: new File([await response.blob()], 'snapshot.docx',
      { type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' }),
    documentMode: 'viewing', telemetry: { enabled: false }, rulers: false,
    modules: { comments: false, toolbar: false },
    layoutEngineOptions: { virtualization: { enabled: false }, trackedChanges: { mode: 'final' } },
    zoom: 1, onReady: resolveReady, onException: failure, onContentError: failure,
  });
  await ready;
  printPages = await preparePrintPages(editor, ink);
  window.pdfDimensions = printPages.dimensions;
  send('ready', { pages: printPages.dimensions });
} catch (error) { failure(error); }
