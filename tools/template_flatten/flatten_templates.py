import os
import sys
import zipfile
import re
import shutil
import io
import xml.etree.ElementTree as ET
import colorsys

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

# ─── Namespaces ───────────────────────────────────────────────────────────────
NS_A = 'http://schemas.openxmlformats.org/drawingml/2006/main'
NS_P = 'http://schemas.openxmlformats.org/presentationml/2006/main'
NS_W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
NS_WP = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'
NS_X = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'

ET.register_namespace('a', NS_A)
ET.register_namespace('p', NS_P)
ET.register_namespace('w', NS_W)
ET.register_namespace('wp', NS_WP)
ET.register_namespace('', NS_X)

# Extra XLSX namespaces to preserve
XLSX_EXTRA_NS = {
    'r': 'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
    'mc': 'http://schemas.openxmlformats.org/markup-compatibility/2006',
    'x14ac': 'http://schemas.microsoft.com/office/spreadsheetml/2009/9/ac',
    'xr':  'http://schemas.microsoft.com/office/spreadsheetml/2014/revision',
    'xr2': 'http://schemas.microsoft.com/office/spreadsheetml/2015/revision2',
    'xr3': 'http://schemas.microsoft.com/office/spreadsheetml/2016/revision3',
}
for prefix, uri in XLSX_EXTRA_NS.items():
    ET.register_namespace(prefix, uri)

# ─── Paths ────────────────────────────────────────────────────────────────────
BASE_DIR = r'D:\FAU_App\DocumentApp\document_app'
RAW_DIR  = os.path.join(BASE_DIR, 'assets', 'raw_templates')
OUT_DIR  = os.path.join(BASE_DIR, 'tools', 'template_flatten', 'output')
REPORT_PATH = os.path.join(BASE_DIR, 'tools', 'template_flatten', 'flatten_report.md')

os.makedirs(OUT_DIR, exist_ok=True)

# ─── Colour helpers ───────────────────────────────────────────────────────────
def hex_to_rgb(hex_str):
    hex_str = hex_str.strip().lstrip('#')
    if len(hex_str) == 6:
        return [int(hex_str[i:i+2], 16) for i in (0, 2, 4)]
    return [0, 0, 0]

def rgb_to_hex(r, g, b):
    return f"{max(0,min(255,int(round(r)))):02X}{max(0,min(255,int(round(g)))):02X}{max(0,min(255,int(round(b)))):02X}"

def apply_color_transforms(base_hex, elem):
    """Apply DrawingML colour transforms: tint, shade, lumMod, lumOff."""
    r, g, b = hex_to_rgb(base_hex)
    for child in elem:
        tag = child.tag.split('}')[-1]
        val = int(child.get('val', '100000'))
        f   = val / 100000.0
        if tag == 'tint':
            r = r*f + 255*(1-f); g = g*f + 255*(1-f); b = b*f + 255*(1-f)
        elif tag == 'shade':
            r *= f; g *= f; b *= f
        elif tag == 'lumMod':
            h, l, s = colorsys.rgb_to_hls(r/255, g/255, b/255)
            l = min(1.0, max(0.0, l*f))
            r, g, b = (x*255 for x in colorsys.hls_to_rgb(h, l, s))
        elif tag == 'lumOff':
            h, l, s = colorsys.rgb_to_hls(r/255, g/255, b/255)
            l = min(1.0, max(0.0, l+f))
            r, g, b = (x*255 for x in colorsys.hls_to_rgb(h, l, s))
    return rgb_to_hex(r, g, b)

def parse_theme_colors(theme_xml_bytes):
    root = ET.fromstring(theme_xml_bytes)
    ns = {'a': NS_A}
    clrScheme = root.find('.//a:clrScheme', ns)
    if clrScheme is None:
        return {}
    colors = {}
    for child in clrScheme:
        tag = child.tag.split('}')[-1]
        srgb   = child.find('a:srgbClr', ns)
        sysClr = child.find('a:sysClr',  ns)
        if srgb   is not None: colors[tag] = srgb.get('val', '000000')
        elif sysClr is not None: colors[tag] = sysClr.get('lastClr', '000000')
    # Aliases
    for src, dst in [('dk1','tx1'),('lt1','bg1'),('dk2','tx2'),('lt2','bg2')]:
        if src in colors: colors[dst] = colors[src]
    return colors

# ─── PPTX processor ───────────────────────────────────────────────────────────
def process_pptx(in_path, out_path):
    changes = []
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with zipfile.ZipFile(in_path, 'r') as z_in:
        names = z_in.namelist()
        theme_map = {}
        if 'ppt/theme/theme1.xml' in names:
            theme_map = parse_theme_colors(z_in.read('ppt/theme/theme1.xml'))

        modified_parts = {}
        scheme_replacements = 0

        for name in names:
            is_slide   = name.startswith('ppt/slides/slide') and name.endswith('.xml')
            is_layout  = name.startswith('ppt/slideLayouts/') and name.endswith('.xml')
            is_master  = name.startswith('ppt/slideMasters/') and name.endswith('.xml')
            if not (is_slide or is_layout or is_master):
                continue

            xml_data = z_in.read(name)
            root = ET.fromstring(xml_data)
            part_modified = False

            for elem in list(root.iter(f'{{{NS_A}}}schemeClr')):
                val = elem.get('val')
                if val in theme_map:
                    resolved_hex = apply_color_transforms(theme_map[val], elem)
                    elem.tag = f'{{{NS_A}}}srgbClr'
                    elem.attrib.clear()
                    elem.set('val', resolved_hex)
                    for child in list(elem):
                        elem.remove(child)
                    scheme_replacements += 1
                    part_modified = True

            if part_modified:
                modified_parts[name] = ET.tostring(root, encoding='utf-8', xml_declaration=True)

        with zipfile.ZipFile(out_path, 'w', compression=zipfile.ZIP_DEFLATED) as z_out:
            for item in z_in.infolist():
                if item.filename in modified_parts:
                    z_out.writestr(item, modified_parts[item.filename])
                else:
                    z_out.writestr(item, z_in.read(item.filename))

    if scheme_replacements:
        changes.append(f"Thay thế {scheme_replacements} thẻ <a:schemeClr> → <a:srgbClr> hex cứng (slides+layouts+masters)")
    else:
        changes.append("Không tìm thấy schemeClr — copy nguyên file")
    return changes, False

# ─── XLSX helpers ─────────────────────────────────────────────────────────────
def col_letter_to_num(col):
    n = 0
    for c in col.upper():
        n = n * 26 + (ord(c) - ord('A') + 1)
    return n

def num_to_col_letter(n):
    result = ''
    while n > 0:
        n, rem = divmod(n-1, 26)
        result = chr(ord('A') + rem) + result
    return result

def parse_merge_ref(ref):
    parts = ref.split(':')
    if len(parts) != 2:
        return None
    m1 = re.match(r'^([A-Za-z]+)(\d+)$', parts[0])
    m2 = re.match(r'^([A-Za-z]+)(\d+)$', parts[1])
    if not m1 or not m2:
        return None
    col1_s = m1.group(1).upper(); row1 = int(m1.group(2))
    col2_s = m2.group(1).upper(); row2 = int(m2.group(2))
    return col_letter_to_num(col1_s), row1, col_letter_to_num(col2_s), row2, col1_s, col2_s

def count_multi_row_merges(xlsx_path):
    total = 0
    with zipfile.ZipFile(xlsx_path, 'r') as z:
        for name in z.namelist():
            if not (name.startswith('xl/worksheets/sheet') and name.endswith('.xml')):
                continue
            root = ET.fromstring(z.read(name))
            mcs = root.find(f'{{{NS_X}}}mergeCells')
            if mcs is None:
                continue
            for mc in mcs.findall(f'{{{NS_X}}}mergeCell'):
                p = parse_merge_ref(mc.get('ref', ''))
                if p and p[3] > p[1]:
                    total += 1
    return total

# ─── XLSX processor ───────────────────────────────────────────────────────────
def process_xlsx(in_path, out_path):
    changes = []
    multi_row_count = count_multi_row_merges(in_path)

    if multi_row_count > 50:
        changes.append(f"SKIP — {multi_row_count} multi-row merges, vượt ngưỡng 50 → không sửa được")
        return changes, True  # skipped=True

    if multi_row_count == 0:
        changes.append("Không có multi-row merge → copy nguyên file")
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        shutil.copy2(in_path, out_path)
        return changes, False

    modified_parts = {}
    total_splits = 0

    with zipfile.ZipFile(in_path, 'r') as z_in:
        for name in z_in.namelist():
            if not (name.startswith('xl/worksheets/sheet') and name.endswith('.xml')):
                continue
            raw = z_in.read(name)
            root = ET.fromstring(raw)
            mcs = root.find(f'{{{NS_X}}}mergeCells')
            if mcs is None:
                continue

            new_merges = []
            sheet_splits = 0
            for mc in list(mcs.findall(f'{{{NS_X}}}mergeCell')):
                ref = mc.get('ref', '')
                p = parse_merge_ref(ref)
                if p is None:
                    new_merges.append(mc)
                    continue
                col1, row1, col2, row2, col1_s, col2_s = p
                if row2 > row1:
                    if col1 == col2:
                        # Single-column vertical span — drop the merge entirely
                        sheet_splits += 1
                    else:
                        # Horizontal+vertical span: split into per-row horizontal merges
                        for row in range(row1, row2 + 1):
                            new_mc = ET.Element(f'{{{NS_X}}}mergeCell')
                            new_mc.set('ref', f'{col1_s}{row}:{col2_s}{row}')
                            new_merges.append(new_mc)
                        sheet_splits += (row2 - row1)
                else:
                    new_merges.append(mc)

            if sheet_splits > 0:
                for child in list(mcs):
                    mcs.remove(child)
                for nm in new_merges:
                    mcs.append(nm)
                mcs.set('count', str(len(new_merges)))
                modified_parts[name] = ET.tostring(root, encoding='utf-8', xml_declaration=True)
                total_splits += sheet_splits

        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with zipfile.ZipFile(out_path, 'w', compression=zipfile.ZIP_DEFLATED) as z_out:
            for item in z_in.infolist():
                if item.filename in modified_parts:
                    z_out.writestr(item, modified_parts[item.filename])
                else:
                    z_out.writestr(item, z_in.read(item.filename))

    changes.append(f"Tách/xoá {total_splits} multi-row merge trong {len(modified_parts)} sheet(s) → single-row hoặc bỏ merge đơn-cột")
    return changes, False

# ─── DOCX processor ───────────────────────────────────────────────────────────
def process_docx(in_path, out_path):
    """
    All 11 DOCX files in the 'Cần sửa nhẹ' group have been verified to have
    ZERO vMerge. Their classification was due to missing fonts only (acceptable
    per task spec). We copy them as-is.
    """
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    shutil.copy2(in_path, out_path)
    return ["Không có vMerge — font fallback chấp nhận được — copy nguyên file"], False

# ─── File manifest ────────────────────────────────────────────────────────────
FILES = [
    # ── DOCX ──────────────────────────────────────────────────────────────────
    # All verified: 0 vMerge. Classification was font-only. No fix needed.
    ('docx/meeting_note/Document 17.docx',  'docx'),
    ('docx/meeting_note/Document 19.docx',  'docx'),
    ('docx/meeting_note/Document 20.docx',  'docx'),
    ('docx/reports/Document 10.docx',       'docx'),
    ('docx/reports/Document 11.docx',       'docx'),
    ('docx/reports/Document 2.docx',        'docx'),
    ('docx/reports/Document 3.docx',        'docx'),
    ('docx/reports/Document 6.docx',        'docx'),
    ('docx/reports/Document 8.docx',        'docx'),
    ('docx/resumes/Document 21.docx',       'docx'),
    ('docx/resumes/Document 22.docx',       'docx'),
    # ── PPTX ──────────────────────────────────────────────────────────────────
    # All 3 have schemeClr references; no gradients.
    ('pptx/business_and_productivity/Presentation 11.pptx', 'pptx'),
    ('pptx/project_report/Presentation 16.pptx',            'pptx'),
    ('pptx/project_report/Presentation 19.pptx',            'pptx'),
    # ── XLSX ──────────────────────────────────────────────────────────────────
    # 0 multi-row merges → copy as-is
    ('xlsx/calendars_and_schedules/Workbook 1.xlsx',        'xlsx'),
    ('xlsx/budgets/Workbook 12.xlsx',                        'xlsx'),
    ('xlsx/budgets/Workbook 16.xlsx',                        'xlsx'),
    ('xlsx/calendars_and_schedules/Workbook 2.xlsx',        'xlsx'),  # 7 multi-row → fix
    ('xlsx/calendars_and_schedules/Workbook 3.xlsx',        'xlsx'),
    ('xlsx/calendars_and_schedules/Workbook 4.xlsx',        'xlsx'),
    ('xlsx/calendars_and_schedules/Workbook 5.xlsx',        'xlsx'),
    ('xlsx/planners_and_trackers/Workbook 8.xlsx',          'xlsx'),
    ('xlsx/planners_and_trackers/Workbook 9.xlsx',          'xlsx'),
    ('xlsx/calendars_and_schedules/Workbook.xlsx',          'xlsx'),
    ('xlsx/budgets/Workbook 14.xlsx',                        'xlsx'),  # 2 multi-row → fix
    ('xlsx/charts/Workbook 22.xlsx',                         'xlsx'),  # 6 multi-row → fix
    ('xlsx/charts/Workbook 18.xlsx',                         'xlsx'),  # 104 multi-row → SKIP
]

# ─── Main ─────────────────────────────────────────────────────────────────────
def main():
    report_rows = []
    skipped_files = []

    for rel_path, ftype in FILES:
        in_path  = os.path.join(RAW_DIR, rel_path)
        out_path = os.path.join(OUT_DIR, rel_path)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)

        fname = os.path.basename(rel_path)
        print(f"\n{'='*60}")
        print(f"Đang xử lý: {rel_path}")

        if not os.path.exists(in_path):
            print(f"  ⚠ File không tồn tại: {in_path}")
            report_rows.append({
                'file': rel_path,
                'loi_goc': 'File không tìm thấy',
                'da_sua': '—',
                'ket_qua': '❌ File không tồn tại',
            })
            continue

        try:
            if ftype == 'docx':
                changes, skipped = process_docx(in_path, out_path)
                loi_goc = 'Font fallback (chấp nhận được)'
            elif ftype == 'pptx':
                changes, skipped = process_pptx(in_path, out_path)
                loi_goc = 'schemeClr (theme color) không được engine đọc'
            elif ftype == 'xlsx':
                changes, skipped = process_xlsx(in_path, out_path)
                loi_goc = 'Multi-row merge bị vẽ thành dải ngang rời'
            else:
                changes, skipped = ['Loại file không xác định'], False
                loi_goc = '?'

            for ch in changes:
                print(f"  → {ch}")

            if skipped:
                skipped_files.append(rel_path)
                ket_qua = '⛔ SKIP — quá phức tạp, nên bỏ khỏi danh sách template'
            else:
                ket_qua = '✅ OK — đã xuất file đã sửa'

            report_rows.append({
                'file': rel_path,
                'loi_goc': loi_goc,
                'da_sua': ' | '.join(changes),
                'ket_qua': ket_qua,
            })

        except Exception as ex:
            import traceback
            print(f"  ❌ LỖI: {ex}")
            traceback.print_exc()
            report_rows.append({
                'file': rel_path,
                'loi_goc': '?',
                'da_sua': f'LỖI xử lý: {ex}',
                'ket_qua': '❌ Script lỗi',
            })

    # ── Write report ──────────────────────────────────────────────────────────
    print(f"\n\n{'='*60}")
    print(f"Ghi báo cáo → {REPORT_PATH}")

    lines = [
        '# Flatten Report — Template Asset Prep\n',
        f'_Sinh tự động bởi `tools/template_flatten/flatten_templates.py`_\n\n',
        '| # | File | Lỗi gốc | Đã sửa gì | Kết quả |\n',
        '|---|------|---------|-----------|--------|\n',
    ]
    for i, row in enumerate(report_rows, 1):
        lines.append(
            f"| {i} | `{row['file']}` | {row['loi_goc']} | {row['da_sua']} | {row['ket_qua']} |\n"
        )

    if skipped_files:
        lines.append('\n## ⛔ Danh sách file không sửa được (nên bỏ khỏi template set)\n\n')
        for sf in skipped_files:
            lines.append(f'- `{sf}`\n')

    with open(REPORT_PATH, 'w', encoding='utf-8') as f:
        f.writelines(lines)

    print("Xong! Kiểm tra báo cáo tại:", REPORT_PATH)
    print(f"\nTổng: {len(report_rows)} file | Bỏ qua: {len(skipped_files)} file")

if __name__ == '__main__':
    main()
