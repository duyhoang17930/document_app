"""Deterministic length/structure controls; no private document data."""
import sys, json, struct, zlib, random, hashlib
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from lxml import etree as E
w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
w14='http://schemas.microsoft.com/office/word/2010/wordml'
n={'w':w}
pages=int(sys.argv[1]); kind=sys.argv[2]; out=Path(sys.argv[3])
with ZipFile(Path(__file__).parent/'fixture.docx') as z: parts={name:z.read(name) for name in z.namelist()}
root=E.fromstring(parts['word/document.xml']); body=root.find('w:body',n)
section=body.find('w:sectPr',n); table=body.find('w:tbl',n); image=body.xpath('w:p[w:r/w:drawing]',namespaces=n)[0]
import copy
body.clear()
for page in range(pages):
 p=E.SubElement(body,'{'+w+'}p'); p.set('{'+w14+'}paraId',f'{page+1:08X}')
 if page: E.SubElement(E.SubElement(p,'{'+w+'}pPr'),'{'+w+'}pageBreakBefore')
 r=E.SubElement(p,'{'+w+'}r'); E.SubElement(r,'{'+w+'}t').text=f'PAGE-{page+1:03d} Tiếng Việt: tài liệu kiểm thử lưu sau chỉnh sửa. '
 for j in range(6):
  p=E.SubElement(body,'{'+w+'}p'); r=E.SubElement(p,'{'+w+'}r')
  E.SubElement(r,'{'+w+'}t').text=f'Đoạn {j+1}: Nội dung tiếng Việt có dấu, bảng và hình ảnh được giữ nguyên qua hai lần lưu.'
 if kind != 'text':
  body.append(copy.deepcopy(table))
  picture=copy.deepcopy(image)
  for node in picture.iter():
   if E.QName(node).localname in ['docPr','cNvPr']: node.set('id',str(page+1))
  if kind=='media':
   def png_chunk(tag,data): return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
   rng=random.Random(page);width=256;height=192
   pixels=b''.join(b'\x00'+rng.randbytes(width*3) for _ in range(height))
   png=b'\x89PNG\r\n\x1a\n'+png_chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,2,0,0,0))+png_chunk(b'IDAT',zlib.compress(pixels))+png_chunk(b'IEND',b'')
   name=f'word/media/photo-{page}.png';parts[name]=png
   rels=E.fromstring(parts['word/_rels/document.xml.rels'])
   rid='rIdPhoto'+str(page)
   E.SubElement(rels,'{http://schemas.openxmlformats.org/package/2006/relationships}Relationship',Id=rid,Type='http://schemas.openxmlformats.org/officeDocument/2006/relationships/image',Target=name[5:])
   parts['word/_rels/document.xml.rels']=E.tostring(rels)
   for node in picture.iter():
    if E.QName(node).localname=='blip':node.set('{http://schemas.openxmlformats.org/officeDocument/2006/relationships}embed',rid)
  body.append(picture)
 if kind == 'review' and page in [0,pages//2,pages-1]:
  p=E.SubElement(body,'{'+w+'}p'); ins=E.SubElement(p,'{'+w+'}ins')
  for a,v in [('id',str(page+1)),('author','Fixture'),('date','2026-01-01T00:00:00Z')]: ins.set('{'+w+'}'+a,v)
  E.SubElement(E.SubElement(ins,'{'+w+'}r'),'{'+w+'}t').text='Thay đổi chờ duyệt'
 if kind in ['sections','review'] and page in [pages//3,2*pages//3]:
  p=E.SubElement(body,'{'+w+'}p'); props=E.SubElement(p,'{'+w+'}pPr'); sec=copy.deepcopy(section)
  E.SubElement(sec,'{'+w+'}type').set('{'+w+'}val','continuous'); props.append(sec)
body.append(section)
if kind in ['sections','review']:
 p=E.SubElement(body,'{'+w+'}p')
 field=E.fromstring(('<w:r xmlns:w="'+w+'"><w:fldChar w:fldCharType="begin"/></w:r>').encode());p.append(field)
 r=E.SubElement(p,'{'+w+'}r'); E.SubElement(r,'{'+w+'}instrText').text=' PAGE '
 r=E.SubElement(p,'{'+w+'}r'); E.SubElement(r,'{'+w+'}fldChar').set('{'+w+'}fldCharType','separate')
 E.SubElement(E.SubElement(p,'{'+w+'}r'),'{'+w+'}t').text=str(pages)
 E.SubElement(E.SubElement(p,'{'+w+'}r'),'{'+w+'}fldChar').set('{'+w+'}fldCharType','end')
 body.remove(p);body.insert(len(body)-1,p)
 # Real reports commonly put a PAGE field in a footer without w14 identities.
 footer=E.fromstring(parts['word/footer1.xml']);footer.append(copy.deepcopy(p))
 parts['word/footer1.xml']=E.tostring(footer)
if kind=='review':
 first=body.find('{'+w+'}p')
 start=E.Element('{'+w+'}commentRangeStart');start.set('{'+w+'}id','0');first.insert(0,start)
 end=E.SubElement(first,'{'+w+'}commentRangeEnd');end.set('{'+w+'}id','0')
 E.SubElement(E.SubElement(first,'{'+w+'}r'),'{'+w+'}commentReference').set('{'+w+'}id','0')
 parts['word/settings.xml']=('<w:settings xmlns:w="'+w+'"><w:trackRevisions/></w:settings>').encode()
 parts['word/comments.xml']=('<w:comments xmlns:w="'+w+'"><w:comment w:id="0" w:author="Fixture" w:date="2026-01-01T00:00:00Z"><w:p><w:r><w:t>Bình luận tiếng Việt</w:t></w:r></w:p></w:comment></w:comments>').encode()
 ink={'version':1,'strokes':[{'id':'long-ink','paragraph':'00000001','position':0,'color':4294901760,'width':3,'points':[[10,15],[120,18]]}]}
 parts['word/document-app-ink.xml']=('<ink xmlns="urn:document-app:ink:1" version="1" assets="">'+json.dumps(ink)+'</ink>').encode()
 ct=E.fromstring(parts['[Content_Types].xml']); rels=E.fromstring(parts['word/_rels/document.xml.rels'])
 for name,typ in [('comments.xml','application/vnd.openxmlformats-officedocument.wordprocessingml.comments+xml'),('settings.xml','application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml'),('document-app-ink.xml','application/xml')]:
  E.SubElement(ct,'{http://schemas.openxmlformats.org/package/2006/content-types}Override',PartName='/word/'+name,ContentType=typ)
  E.SubElement(rels,'{http://schemas.openxmlformats.org/package/2006/relationships}Relationship',Id='rIdLong'+name.split('.')[0],Type='http://schemas.openxmlformats.org/officeDocument/2006/relationships/'+({'comments.xml':'comments','settings.xml':'settings'}.get(name,'customXml')),Target=name)
 parts['[Content_Types].xml']=E.tostring(ct);parts['word/_rels/document.xml.rels']=E.tostring(rels)
# Mirror the app's prepareDrawingDocument identity prerequisite. In particular
# field whitespace restoration must match a stable paragraph, never by order.
ids={p.get('{'+w14+'}paraId') for p in root.iter('{'+w+'}p')}; counter=0x1000000
for p in root.iter('{'+w+'}p'):
 if not p.get('{'+w14+'}paraId'):
  while f'{counter:08X}' in ids: counter+=1
  p.set('{'+w14+'}paraId',f'{counter:08X}');ids.add(f'{counter:08X}');counter+=1
parts['word/document.xml']=E.tostring(root,xml_declaration=True,encoding='UTF-8')
out.parent.mkdir(parents=True,exist_ok=True)
with ZipFile(out,'w',ZIP_DEFLATED) as z:
 for name,data in parts.items():
  info=ZipInfo(name,(2026,1,1,0,0,0));info.compress_type=ZIP_DEFLATED;z.writestr(info,data)
print(json.dumps({'sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'pagesRequested':pages,'kind':kind,'compressedBytes':out.stat().st_size,'uncompressedBytes':sum(len(b) for b in parts.values()),'parts':len(parts)}))
