#!/usr/bin/env python3
"""Sanitize a monthly attendance Excel template.

Reads an .xlsx workbook as a zip of XML (macros are never executed) and writes
an unbranded template that contains:

* no drawings, pictures, media or embedded objects;
* no macros, external links, shared strings or calculation chain;
* neutral header placeholders in the fixed cells the app fills at export time;
* generic document properties.

Styles, merged cells, column widths, row heights, freeze panes, RTL layout and
print setup are kept as they are. The script validates its own output: sheet
text must match the expected generic labels exactly, embedded objects must be
gone, and no localized metadata may survive outside the sheet and the new core
properties.

Usage:
    python3 tool/sanitize_template.py <source.xlsx> [out.xlsx]

The bundled assets/excel/report_template.xlsx is already sanitized. This tool
documents how it was produced and can be re-run when replacing the template.
"""
from __future__ import annotations

import re
import sys
import zipfile
from xml.sax.saxutils import escape

FIXED_TIME = (1980, 1, 1, 0, 0, 0)
SHEET_PATH = 'xl/worksheets/sheet1.xml'
SHEET_RELS_PATH = 'xl/worksheets/_rels/sheet1.xml.rels'
CORE_PATH = 'docProps/core.xml'
CONTENT_TYPES_PATH = '[Content_Types].xml'

HEADER_TEXT = {
    'A1': 'لیست حضور و غیاب در سال 1405',
    'B2': 'رشته:',
    'D2': 'پایگاه:',
    'I2': 'ساعت:',
    'Q2': 'رده سنی:',
    'T2': '',  # age-group value, filled by the app
    'Z2': 'ماه:',
}
for _col in range(5, 30):  # F .. AD (0-based 5..29)
    _n = _col + 1
    _name = ''
    while _n > 0:
        _n, _r = divmod(_n - 1, 26)
        _name = chr(65 + _r) + _name
    HEADER_TEXT[f'{_name}4'] = ''  # session date headers, filled by the app

# Every text value left in the template sheet after sanitizing.
GENERIC_SHEET_TEXTS = frozenset(
    {
        'لیست حضور و غیاب در سال 1405',
        'تعداد جلسات تشکیل شده',
        'رشته:',
        'پایگاه:',
        'ساعت:',
        'رده سنی:',
        'ماه:',
        'مشخصات ورزشکاران',
        'تاریخ',
        'ردیف',
        'نام و نام خانوادگی',
        'کد ملی',
        'سایز',
        'سال تولد',
        'مجموع حضور',
        'درصد حضور',
        'رده سنی',
        'منتخب',
        'سال ورود',
    }
)

# Parts that may never appear in the sanitized template.
UNSUPPORTED_PREFIXES = (
    'xl/media/',
    'xl/drawings/',
    'xl/activeX/',
    'xl/embeddings/',
    'xl/ctrlProps/',
)
UNSUPPORTED_PARTS = frozenset(
    {
        'xl/vbaProject.bin',
        'xl/calcChain.xml',
        'xl/sharedStrings.xml',
    }
)

TEXT_RE = re.compile(r'<t[^>]*>([^<]*)</t>')
LOCALIZED_RE = re.compile(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]')
EMBEDDED_RE = re.compile(r'<(?:drawing|legacyDrawing|oleObject|controls|control)\b')

CORE_XML = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
    'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
    'xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
    '<dc:title>لیست حضور و غیاب</dc:title><dc:creator>NFC Attendance</dc:creator>'
    '<dcterms:created xsi:type="dcterms:W3CDTF">2026-01-01T00:00:00Z</dcterms:created>'
    '<dcterms:modified xsi:type="dcterms:W3CDTF">2026-01-01T00:00:00Z</dcterms:modified>'
    '</cp:coreProperties>'
)


def _cell_pattern(ref: str) -> re.Pattern[str]:
    # Lazy attribute scan so a self-closing cell such as `<c r="T2" s="64"/>`
    # ends at its own `/>` instead of swallowing the next cell.
    return re.compile(r'<c r="' + re.escape(ref) + r'"(?:\s[^>]*?)?(?:/>|>.*?</c>)', re.S)


def _replace_cell(xml: str, ref: str, text: str) -> str:
    pattern = _cell_pattern(ref)
    match = pattern.search(xml)
    if match is None:
        raise SystemExit(f'template cell {ref} is missing')
    old = match.group(0)
    style_match = re.search(r'\ss="(\d+)"', old)
    style = f' s="{style_match.group(1)}"' if style_match else ''
    if text:
        space = ' xml:space="preserve"' if text != text.strip() else ''
        new = (
            f'<c r="{ref}"{style} t="inlineStr"><is><t{space}>'
            f'{escape(text, {chr(34): "&quot;"})}</t></is></c>'
        )
    else:
        new = f'<c r="{ref}"{style}/>'
    return xml[: match.start()] + new + xml[match.end() :]


def _sanitize_sheet(xml: str) -> str:
    for ref, text in HEADER_TEXT.items():
        xml = _replace_cell(xml, ref, text)
    xml = re.sub(r'<drawing\b[^>]*/>', '', xml)
    xml = re.sub(r'<legacyDrawing\b[^>]*/>', '', xml)
    if EMBEDDED_RE.search(xml):
        raise SystemExit('an embedded object remains in the sheet XML')
    return xml


def _sanitize_rels(xml: str) -> str | None:
    """Drop drawing/image relationships. Returns None when nothing remains."""
    rels = re.findall(r'<Relationship\b[^>]*/>', xml)
    keep = [
        rel
        for rel in rels
        if '/drawing' not in rel
        and '/image' not in rel
        and '/media/' not in rel
        and '/vmlDrawing' not in rel
    ]
    if not keep:
        return None
    head = xml.split('<Relationship', 1)[0]
    return head + ''.join(keep) + '</Relationships>'


def _sanitize_content_types(xml: str) -> str:
    xml = re.sub(r'<Override\b[^>]*PartName="/xl/(?:drawings|media|activeX|embeddings)/[^"]*"[^>]*/>', '', xml)
    xml = re.sub(r'<Default\b[^>]*Extension="(?:png|jpe?g|gif|emf|wmf|vml)"[^>]*/>', '', xml)
    return xml


def _is_unsupported(name: str) -> bool:
    return name.startswith(UNSUPPORTED_PREFIXES) or name in UNSUPPORTED_PARTS


def _validate_part(name: str, text: str) -> None:
    if name == SHEET_PATH:
        texts = set(TEXT_RE.findall(text))
        if texts != GENERIC_SHEET_TEXTS:
            extra = sorted(texts - GENERIC_SHEET_TEXTS)
            missing = sorted(GENERIC_SHEET_TEXTS - texts)
            raise SystemExit(
                f'sheet text mismatch: extra={extra!r} missing={missing!r}'
            )
    elif name == CORE_PATH:
        if text != CORE_XML:
            raise SystemExit('core properties were not replaced')
    elif name.endswith(('.xml', '.rels')):
        if LOCALIZED_RE.search(text):
            raise SystemExit(f'localized text remains in {name}')


def sanitize(src: str, dst: str) -> None:
    with zipfile.ZipFile(src) as z:
        parts: list[tuple[str, bytes]] = []
        for name in z.namelist():
            if _is_unsupported(name) or name.endswith('/'):
                continue
            data = z.read(name)
            if name in (SHEET_PATH, SHEET_RELS_PATH, CONTENT_TYPES_PATH, CORE_PATH):
                text = data.decode('utf-8')
                if name == SHEET_PATH:
                    text = _sanitize_sheet(text)
                elif name == SHEET_RELS_PATH:
                    cleaned = _sanitize_rels(text)
                    if cleaned is None:
                        continue
                    text = cleaned
                elif name == CONTENT_TYPES_PATH:
                    text = _sanitize_content_types(text)
                else:
                    text = CORE_XML
                _validate_part(name, text)
                data = text.encode('utf-8')
            elif name.endswith(('.xml', '.rels')):
                _validate_part(name, data.decode('utf-8'))
            parts.append((name, data))

    remaining = {name for name, _ in parts}
    for name in sorted(remaining):
        if _is_unsupported(name):
            raise SystemExit(f'unexpected part remains: {name}')
    if 'macroEnabled' in dict(parts)[CONTENT_TYPES_PATH].decode('utf-8'):
        raise SystemExit('macro-enabled content type remains')

    with zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED) as out:
        for name, data in parts:
            info = zipfile.ZipInfo(name, FIXED_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            out.writestr(info, data)
    print(f'wrote {dst} ({len(parts)} parts, no images/drawings/macros)')


def main(argv: list[str]) -> int:
    if len(argv) not in (2, 3):
        print(__doc__.strip(), file=sys.stderr)
        return 64
    src = argv[1]
    dst = argv[2] if len(argv) == 3 else argv[1]
    sanitize(src, dst)
    return 0


if __name__ == '__main__':
    raise SystemExit(main(sys.argv))
