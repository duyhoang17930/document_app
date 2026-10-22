"""
XLSX multi-row merge flattener module.
Splits merges that span multiple rows into single-row merges.
"""
import io
import sys
import os
import zipfile
import xml.etree.ElementTree as ET

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

NS_X = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
ET.register_namespace('', NS_X)

# Register ALL known SpreadsheetML namespaces to avoid stripping them
XLSX_NS = {
    '': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
    'r': 'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
    'mc': 'http://schemas.openxmlformats.org/markup-compatibility/2006',
    'x14ac': 'http://schemas.microsoft.com/office/spreadsheetml/2009/9/ac',
    'xr': 'http://schemas.microsoft.com/office/spreadsheetml/2014/revision',
    'xr2': 'http://schemas.microsoft.com/office/spreadsheetml/2015/revision2',
    'xr3': 'http://schemas.microsoft.com/office/spreadsheetml/2016/revision3',
}
for prefix, uri in XLSX_NS.items():
    ET.register_namespace(prefix, uri)


def col_letter_to_num(col):
    """Convert column letter(s) to 1-based number. e.g. 'A'->1, 'Z'->26, 'AA'->27"""
    n = 0
    for c in col.upper():
        n = n * 26 + (ord(c) - ord('A') + 1)
    return n


def num_to_col_letter(n):
    """Convert 1-based column number to letter(s). e.g. 1->'A', 27->'AA'"""
    result = ''
    while n > 0:
        n, rem = divmod(n - 1, 26)
        result = chr(ord('A') + rem) + result
    return result


def parse_cell_ref(ref):
    """Parse 'A1' into (col_letter, row_num). Returns (col_str, row_int)."""
    import re
    m = re.match(r'^([A-Za-z]+)(\d+)$', ref)
    if not m:
        raise ValueError(f"Invalid cell ref: {ref}")
    return m.group(1).upper(), int(m.group(2))


def parse_merge_ref(ref):
    """Parse 'A1:C3' into (col1, row1, col2, row2) with col as number."""
    parts = ref.split(':')
    if len(parts) != 2:
        return None
    col1_s, row1 = parse_cell_ref(parts[0])
    col2_s, row2 = parse_cell_ref(parts[1])
    return col_letter_to_num(col1_s), row1, col_letter_to_num(col2_s), row2, col1_s, col2_s


def count_multi_row_merges(xlsx_path):
    """Count merges that span multiple rows across all sheets."""
    total = 0
    with zipfile.ZipFile(xlsx_path, 'r') as z:
        names = z.namelist()
        sheet_names = [n for n in names if n.startswith('xl/worksheets/sheet') and n.endswith('.xml')]
        for sn in sheet_names:
            xml_data = z.read(sn)
            root = ET.fromstring(xml_data)
            mergeCells = root.find(f'{{{NS_X}}}mergeCells')
            if mergeCells is None:
                continue
            for mc in mergeCells.findall(f'{{{NS_X}}}mergeCell'):
                ref = mc.get('ref', '')
                parsed = parse_merge_ref(ref)
                if parsed:
                    _, row1, _, row2, _, _ = parsed
                    if row2 > row1:
                        total += 1
    return total


def process_xlsx(in_path, out_path):
    """Split multi-row merges into single-row merges. Returns list of change descriptions."""
    changes = []
    multi_row_count = count_multi_row_merges(in_path)
    
    if multi_row_count > 50:
        changes.append(f"SKIP — {multi_row_count} multi-row merges (quá phức tạp, hơn ngưỡng 50)")
        return changes, True  # True = skipped

    with zipfile.ZipFile(in_path, 'r') as z_in:
        names = z_in.namelist()
        sheet_names = [n for n in names if n.startswith('xl/worksheets/sheet') and n.endswith('.xml')]
        modified_parts = {}
        total_splits = 0

        for sn in sheet_names:
            xml_data = z_in.read(sn)
            root = ET.fromstring(xml_data)
            mergeCells = root.find(f'{{{NS_X}}}mergeCells')
            if mergeCells is None:
                continue

            new_merges = []
            sheet_splits = 0
            for mc in list(mergeCells.findall(f'{{{NS_X}}}mergeCell')):
                ref = mc.get('ref', '')
                parsed = parse_merge_ref(ref)
                if parsed is None:
                    new_merges.append(mc)
                    continue
                col1, row1, col2, row2, col1_s, col2_s = parsed
                if row2 > row1:
                    # Split into per-row merges
                    # Only split if there's a horizontal span (col2 > col1)
                    # If it's a single-column multi-row merge (col1==col2), just remove
                    if col1 == col2:
                        # Single column spanning rows — no merge needed per row
                        # Just remove it entirely (no merge = plain cells)
                        sheet_splits += 1
                    else:
                        for row in range(row1, row2 + 1):
                            new_mc = ET.Element(f'{{{NS_X}}}mergeCell')
                            new_mc.set('ref', f'{col1_s}{row}:{col2_s}{row}')
                            new_merges.append(new_mc)
                        sheet_splits += row2 - row1  # number of new merges added beyond original
                else:
                    new_merges.append(mc)

            if sheet_splits > 0:
                # Rebuild mergeCells element
                for child in list(mergeCells):
                    mergeCells.remove(child)
                for nm in new_merges:
                    mergeCells.append(nm)
                mergeCells.set('count', str(len(new_merges)))
                modified_parts[sn] = ET.tostring(root, encoding='utf-8', xml_declaration=True)
                total_splits += sheet_splits

        if total_splits == 0:
            changes.append("Không có multi-row merge nào — copy nguyên file")
            # Just copy
            import shutil
            os.makedirs(os.path.dirname(out_path), exist_ok=True)
            shutil.copy2(in_path, out_path)
            return changes, False

        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with zipfile.ZipFile(out_path, 'w', compression=zipfile.ZIP_DEFLATED) as z_out:
            for item in z_in.infolist():
                if item.filename in modified_parts:
                    z_out.writestr(item, modified_parts[item.filename])
                else:
                    z_out.writestr(item, z_in.read(item.filename))

        changes.append(f"Tách {total_splits} multi-row merge thành single-row merges trong {len([s for s in modified_parts])} sheet(s)")
    return changes, False
