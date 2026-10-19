import sys,json
from collections import Counter
from zipfile import ZipFile
from lxml import etree as E
w='http://schemas.openxmlformats.org/wordprocessingml/2006/main';ns={'w':w}
if sys.argv[1]=='--changed':
    with ZipFile(sys.argv[2]) as z:r=E.fromstring(z.read('word/document.xml'))
    assert any(e.text=='TOC \\o "1-2" \\h' for e in r.findall('.//w:instrText',ns))
    print(json.dumps({'instructionChanged':True}));sys.exit(0)
roots=[]
for path in sys.argv[1:3]:
    with ZipFile(path) as z:roots.append(E.fromstring(z.read('word/document.xml')))
source,saved=roots
instructions=Counter(e.text for e in source.findall('.//w:instrText',ns))
instructions.update(e.get('{'+w+'}instr') for e in source.findall('.//w:fldSimple',ns))
assert instructions==Counter(e.text for e in saved.findall('.//w:instrText',ns))
for kind in ['begin','separate','end']:
    assert len(saved.xpath('.//w:fldChar[@w:fldCharType="'+kind+'"]',namespaces=ns))==4
text=''.join(saved.itertext())
for edit in range(1,int(sys.argv[3])+1):assert text.count(f'TOC-EDIT-{edit} ')==3
assert 'Simple field cached entry' in text
assert 'Split instruction cached entry' in text
print(json.dumps({'valid':True,'fields':4,'instructionTokens':sum(instructions.values())}))
