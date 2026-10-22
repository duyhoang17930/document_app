"""Outline SVG text with the app's bundled Liberation fonts for Flutter SVG."""
from pathlib import Path
import xml.etree.ElementTree as ET
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

root = Path(__file__).resolve().parents[3]
ET.register_namespace('', 'http://www.w3.org/2000/svg')
for asset in (root / 'assets/icons/word_editor/toolbar').glob('*.svg'):
    tree = ET.parse(asset)
    changed = False
    for parent in tree.iter():
        for node in list(parent):
            if node.tag.rsplit('}', 1)[-1] != 'text':
                continue
            serif = 'Times' in node.get('font-family', '')
            weight = 'Bold' if node.get('font-weight') in ('700', 'bold') else ''
            italic = 'Italic' if node.get('font-style') == 'italic' else ''
            font = TTFont(root / f"assets/word_editor/Liberation{'Serif' if serif else 'Sans'}-{weight + italic or 'Regular'}.ttf")
            glyphs = font.getGlyphSet()
            cmap = font.getBestCmap()
            scale = float(node.get('font-size', '14')) / font['head'].unitsPerEm
            x, y = float(node.get('x', '0')), float(node.get('y', '0'))
            pen = SVGPathPen(glyphs)
            for char in node.text or '':
                glyph = glyphs[cmap[ord(char)]]
                glyph.draw(TransformPen(pen, (scale, 0, 0, -scale, x, y)))
                x += glyph.width * scale
            path = ET.Element('{http://www.w3.org/2000/svg}path', {'d': pen.getCommands(), 'fill': node.get('fill', '#8E8E93')})
            parent.insert(list(parent).index(node), path)
            parent.remove(node)
            changed = True
    if changed:
        tree.write(asset, encoding='unicode')
        print(asset.name)
