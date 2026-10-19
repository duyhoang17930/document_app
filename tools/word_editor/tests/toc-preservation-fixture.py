"""Minimal public fixture for the field shapes seen in the approved DOCX."""
import sys, subprocess, json, hashlib
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED, ZipInfo
from lxml import etree as E

out=Path(sys.argv[1]);w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
pages=int(sys.argv[2]) if len(sys.argv)>2 else 1
subprocess.run([sys.executable,str(Path(__file__).with_name('long-save-fixture.py')),str(pages),'text' if pages==1 else 'sections',str(out)],check=True,capture_output=True)
with ZipFile(out) as z: parts={n:z.read(n) for n in z.namelist()}
root=E.fromstring(parts['word/document.xml']);body=root.find('{'+w+'}body')
section=body.find('{'+w+'}sectPr')
if pages==1:body.clear()
else:
    original_body=body
    for paragraph in list(original_body.findall('{'+w+'}p'))[1:7]:original_body.remove(paragraph)
    body=E.Element('{'+w+'}body')
def p(text=None):
    node=E.SubElement(body,'{'+w+'}p')
    if text is not None:E.SubElement(E.SubElement(node,'{'+w+'}r'),'{'+w+'}t').text=text
    return node
def char(node,kind):E.SubElement(E.SubElement(node,'{'+w+'}r'),'{'+w+'}fldChar').set('{'+w+'}fldCharType',kind)
def complex_field(instructions,label):
    node=p();char(node,'begin')
    for text in instructions:
        field=E.SubElement(E.SubElement(node,'{'+w+'}r'),'{'+w+'}instrText')
        field.set('{http://www.w3.org/XML/1998/namespace}space','preserve');field.text=text
    char(node,'separate');E.SubElement(E.SubElement(node,'{'+w+'}r'),'{'+w+'}t').text=label
    char(node,'end')
p('EDIT-TARGET-FIRST')
complex_field([' TOC \\o "1-3" \\h \\z \\u '],'First cached entry')
complex_field([' TO','C \\o "1-1" \\h '],'Split instruction cached entry')
p('EDIT-TARGET-MIDDLE')
complex_field([' TOC \\o "1-1" \\h '],'Repeated instruction cached entry')
simple=E.SubElement(p(),'{'+w+'}fldSimple');simple.set('{'+w+'}instr',' TOC \\o "1-1" \\h ')
E.SubElement(E.SubElement(simple,'{'+w+'}r'),'{'+w+'}t').text='Simple field cached entry'
if pages>1:
    body.append(E.fromstring(('''<w:sdt xmlns:w="'''+w+'''">
<w:sdtPr>
 <w:alias w:val="Fixture control"/><w:id w:val="100001"/><w:richText/>
</w:sdtPr><w:sdtContent><w:p><w:r><w:t>Protected control content</w:t></w:r></w:p></w:sdtContent>
</w:sdt>''').encode()))
p('EDIT-TARGET-LAST')
if pages==1:body.append(section)
else:
    for index,node in enumerate(list(body)):original_body.insert(index+1,node)
parts['word/document.xml']=E.tostring(root,encoding='UTF-8',xml_declaration=True)
with ZipFile(out,'w',ZIP_DEFLATED) as z:
    for name,data in parts.items():
        info=ZipInfo(name,(2026,1,1,0,0,0));info.compress_type=ZIP_DEFLATED;z.writestr(info,data)
print(json.dumps({'kind':'toc','pagesRequested':pages,'compressedBytes':out.stat().st_size,
                  'uncompressedBytes':sum(map(len,parts.values())),'parts':len(parts),
                  'sha256':hashlib.sha256(out.read_bytes()).hexdigest()}))
