import { SuperDoc } from 'superdoc';
import { installMobileInput } from './mobile-input.js';
import 'superdoc/style.css';
import './style.css';
import './fonts.css';

let editor;
let ready = false;
let revision = 0;
let exporting = false;
const send = (data) => window.WordBridge?.postMessage(JSON.stringify(data));
const status = document.getElementById('status');
const fail = (error) => {
  const message = error?.message || String(error || 'Could not open document');
  status.hidden = false;
  status.textContent = `Could not open Word document: ${message}`;
  send({ type: 'error', message });
};
const changed = () => {
  if (!ready) return;
  revision++;
  send({ type: 'changed', revision });
};
window.addEventListener('error', (event) => fail(event.error || event.message));
window.addEventListener('unhandledrejection', (event) => fail(event.reason));
document.addEventListener('click', (event) => {
  if (event.target.closest('a[href]')) event.preventDefault();
}, true);

window.wordEditor = {
  get editor() { return editor; },
  async exportDocument(id) {
    if (!ready || exporting) {
      send({ type: 'exportError', id, message: 'Word editor is not ready.' });
      return;
    }
    exporting = true;
    document.body.classList.add('exporting');
    try {
      document.activeElement?.blur();
      await new Promise((resolve) => requestAnimationFrame(resolve));
      const exportedRevision = revision;
      const blob = await editor.export({ exportType: ['docx'], triggerDownload: false });
      if (!(blob instanceof Blob)) throw new Error('Editor did not return a DOCX file.');
      const bytes = new Uint8Array(await blob.arrayBuffer());
      const chunkSize = 36 * 1024;
      for (let offset = 0; offset < bytes.length; offset += chunkSize) {
        const chunk = bytes.subarray(offset, offset + chunkSize);
        let binary = '';
        for (let i = 0; i < chunk.length; i++) binary += String.fromCharCode(chunk[i]);
        send({ type: 'exportChunk', id, content: btoa(binary) });
      }
      send({ type: 'exportDone', id, revision: exportedRevision });
    } catch (error) {
      send({ type: 'exportError', id, message: error?.message || String(error) });
    } finally {
      exporting = false;
      document.body.classList.remove('exporting');
    }
  },
};
installMobileInput({ root: document.getElementById('editor'),
  getEditor: () => editor, isReady: () => ready && !exporting });

try {
  const response = await fetch('./document.docx');
  if (!response.ok) throw new Error('The local document could not be loaded.');
  const file = new File([await response.blob()], 'document.docx', {
    type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  });
  editor = new SuperDoc({
    selector: '#editor', toolbar: '#toolbar', document: file,
    documentMode: 'editing', telemetry: { enabled: false }, rulers: true,
    zoom: { mode: 'fit-width' },
    onReady: () => { ready = true; status.hidden = true; send({ type: 'ready' }); },
    onEditorUpdate: changed,
    onCommentsUpdate: changed,
    onContentError: ({ error }) => fail(error),
    onException: ({ error }) => fail(error),
  });
} catch (error) { fail(error); }
