// Comment interaction belongs to the Flutter Review panel. Native pins can be
// recreated by pagination/virtualization, so suppress them in every mode.
const selector = '.sd-comment-anchor, .sd-comment-box';
function suppress(node) {
  if (!(node instanceof HTMLElement) || !node.matches(selector)) return;
  for (const [name, value] of [['display', 'none'], ['visibility', 'hidden'], ['pointer-events', 'none']]) {
    if (node.style.getPropertyValue(name) !== value || node.style.getPropertyPriority(name) !== 'important') {
      node.style.setProperty(name, value, 'important');
    }
  }
  if (!node.hidden) node.hidden = true;
  if (node.getAttribute('aria-hidden') !== 'true') node.setAttribute('aria-hidden', 'true');
}
function inspect(node) {
  if (!(node instanceof Element)) return;
  suppress(node);
  node.querySelectorAll(selector).forEach(suppress);
}
inspect(document.documentElement);
new MutationObserver(records => {
  for (const record of records) {
    if (record.type === 'attributes') suppress(record.target);
    else record.addedNodes.forEach(inspect);
  }
}).observe(document.documentElement, {
  subtree: true, childList: true, attributes: true,
  attributeFilter: ['class', 'style', 'hidden', 'aria-hidden'],
});
