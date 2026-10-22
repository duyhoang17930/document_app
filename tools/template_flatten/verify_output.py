import io, sys, zipfile, xml.etree.ElementTree as ET, re

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

NS_A = 'http://schemas.openxmlformats.org/drawingml/2006/main'
NS_X = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'

pptx_files = [
    'tools/template_flatten/output/pptx/business_and_productivity/Presentation 11.pptx',
    'tools/template_flatten/output/pptx/project_report/Presentation 16.pptx',
    'tools/template_flatten/output/pptx/project_report/Presentation 19.pptx',
]
print('=== PPTX schemeClr check (in slides only) ===')
for p in pptx_files:
    with zipfile.ZipFile(p) as z:
        remaining = 0
        for name in z.namelist():
            if name.startswith('ppt/slides/slide') and name.endswith('.xml'):
                root = ET.fromstring(z.read(name))
                remaining += sum(1 for _ in root.iter(f'{{{NS_A}}}schemeClr'))
        fname = p.split('/')[-1]
        print(f'  {fname}: schemeClr in slides = {remaining} (should be 0)')

def parse_merge_ref(ref):
    parts = ref.split(':')
    if len(parts) != 2:
        return None
    m1 = re.match(r'^([A-Za-z]+)(\d+)', parts[0])
    m2 = re.match(r'^([A-Za-z]+)(\d+)', parts[1])
    if not m1 or not m2:
        return None
    return int(m1.group(2)), int(m2.group(2))

xlsx_fixed = [
    'tools/template_flatten/output/xlsx/calendars_and_schedules/Workbook 2.xlsx',
    'tools/template_flatten/output/xlsx/budgets/Workbook 14.xlsx',
    'tools/template_flatten/output/xlsx/charts/Workbook 22.xlsx',
]
print()
print('=== XLSX multi-row merge check ===')
for p in xlsx_fixed:
    remaining = 0
    with zipfile.ZipFile(p) as z:
        for name in z.namelist():
            if name.startswith('xl/worksheets/sheet') and name.endswith('.xml'):
                root = ET.fromstring(z.read(name))
                mcs = root.find(f'{{{NS_X}}}mergeCells')
                if mcs is None:
                    continue
                for mc in mcs.findall(f'{{{NS_X}}}mergeCell'):
                    r = parse_merge_ref(mc.get('ref', ''))
                    if r and r[1] > r[0]:
                        remaining += 1
    fname = p.split('/')[-1]
    print(f'  {fname}: multi-row merges remaining = {remaining} (should be 0)')

print()
print('All checks done.')
