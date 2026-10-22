// Page identity belongs to the document, never to the current virtual window.
export function pageIndex(node, fallback = -1) {
  const index = node.getAttribute('data-page-index');
  if (index != null && /^\d+$/.test(index)) return Number(index);
  const number = node.getAttribute('data-page-number');
  return number != null && /^\d+$/.test(number) ? Number(number) - 1 : fallback;
}

export function mountedDocumentPages(root = document.getElementById?.('editor') ?? document) {
  return [...(root?.querySelectorAll('[data-page-number]') ?? [])];
}
