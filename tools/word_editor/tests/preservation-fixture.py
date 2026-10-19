"""Public synthetic content-control fixture; invokes the long fixture generator."""
import json
import subprocess
import sys
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from lxml import etree as E

pages, output = sys.argv[1:]
subprocess.run([sys.executable, str(Path(__file__).with_name('long-save-fixture.py')),
                pages, 'sections', output], check=True, capture_output=True)
with ZipFile(output) as z:
    parts = {name: z.read(name) for name in z.namelist()}
w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
root = E.fromstring(parts['word/document.xml'])
body = root.find('{'+w+'}body')
# Keep the first page's height unchanged when adding a control paragraph.
for paragraph in list(body.findall('{'+w+'}p'))[1:3]:
    body.remove(paragraph)
control = E.fromstring(('''<w:sdt xmlns:w="'''+w+'''">
<w:sdtPr>
  <w:alias w:val="Fixture control"/>
  <w:id w:val="100001"/>
  <w:richText/>
</w:sdtPr><w:sdtContent><w:p><w:r><w:t>Protected control content</w:t></w:r></w:p></w:sdtContent>
</w:sdt>''').encode())
body.insert(1, control)
parts['word/document.xml'] = E.tostring(root, xml_declaration=True, encoding='UTF-8')
with ZipFile(output, 'w', ZIP_DEFLATED) as z:
    for name, data in parts.items():
        info = ZipInfo(name, (2026, 1, 1, 0, 0, 0))
        info.compress_type = ZIP_DEFLATED
        z.writestr(info, data)
print(json.dumps({'pagesRequested': int(pages), 'compressedBytes': Path(output).stat().st_size,
                  'uncompressedBytes': sum(map(len, parts.values())), 'parts': len(parts)}))
