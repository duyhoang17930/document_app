import base64
import io
import json
import posixpath
import sys
from zipfile import ZipFile
import xml.etree.ElementTree as ET

data = json.load(sys.stdin)
original = ZipFile(io.BytesIO(base64.b64decode(data['original'])))
exported = ZipFile(io.BytesIO(base64.b64decode(data['exported'])))
ns = {'w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
root = ET.fromstring(exported.read('word/document.xml'))
text = lambda node: ''.join(t.text or '' for t in node.findall('.//w:t', ns))
dangling = []
for name in exported.namelist():
    if not name.endswith('.rels'):
        continue
    base = name.split('/_rels/')[0] if '/_rels/' in name else ''
    for rel in ET.fromstring(exported.read(name)):
        if rel.get('TargetMode') == 'External':
            continue
        target = rel.get('Target', '').split('#')[0]
        target = posixpath.normpath(posixpath.join(base, target)).lstrip('/')
        if target not in exported.namelist():
            dangling.append([name, target])
opaque = ['customXml/item1.xml', 'word/embeddings/opaque.bin']
print(json.dumps({
    'text': text(root),
    'cells': [text(cell) for cell in root.findall('.//w:tc', ns)],
    'pageBreaks': len(root.findall('.//w:br[@w:type="page"]', ns)),
    'header': text(ET.fromstring(exported.read('word/header1.xml'))),
    'footer': text(ET.fromstring(exported.read('word/footer1.xml'))),
    'opaqueEqual': all(name in exported.namelist() and original.read(name) == exported.read(name) for name in opaque),
    'imageEqual': original.read('word/media/image1.png') == exported.read('word/media/image1.png'),
    'dangling': dangling,
}))
