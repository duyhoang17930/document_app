import os, zipfile, xml.etree.ElementTree as ET

root = r'D:\FAU_App\DocumentApp\document_app\assets\raw_templates\xlsx'
target_wb = ['Workbook 14.xlsx', 'Workbook 18.xlsx', 'Workbook 2.xlsx', 'Workbook 22.xlsx']

for fname in target_wb:
    for dirpath, _, files in os.walk(root):
        if fname in files:
            p = os.path.join(dirpath, fname)
            with zipfile.ZipFile(p, 'r') as z:
                sst = []
                if 'xl/sharedStrings.xml' in z.namelist():
                    s_root = ET.fromstring(z.read('xl/sharedStrings.xml'))
                    ns_s = {'x': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
                    for si in s_root.findall('.//x:si', ns_s):
                        t = si.find('.//x:t', ns_s)
                        sst.append(t.text if t is not None else '')
                
                sheets = [n for n in z.namelist() if n.startswith('xl/worksheets/sheet') and n.endswith('.xml')]
                for s in sheets:
                    s_xml = z.read(s)
                    root_el = ET.fromstring(s_xml)
                    ns = {'x': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
                    mr_list = []
                    for mc in root_el.findall('.//x:mergeCell', ns):
                        ref = mc.get('ref', '')
                        if ':' in ref:
                            c1, c2 = ref.split(':')
                            r1 = ''.join([ch for ch in c1 if ch.isdigit()])
                            r2 = ''.join([ch for ch in c2 if ch.isdigit()])
                            if r1 != r2:
                                cell = root_el.find(f'.//x:c[@r="{c1}"]', ns)
                                val = ''
                                if cell is not None:
                                    t_attr = cell.get('t')
                                    v = cell.find('x:v', ns)
                                    if v is not None and v.text:
                                        if t_attr == 's' and int(v.text) < len(sst):
                                            val = sst[int(v.text)]
                                        else:
                                            val = v.text
                                mr_list.append((ref, val))
                    if mr_list:
                        print(f'=== {fname} ({s}) multi-row merges: {len(mr_list)} ===')
                        for ref, val in mr_list[:8]:
                            print(f'   {ref:12s} -> "{val}"')
