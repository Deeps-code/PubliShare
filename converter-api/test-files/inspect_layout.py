"""Shows the layout structures inside a .docx that affect pagination.
Test helper: python inspect_layout.py file.docx"""

import re
import sys
import zipfile

xml = zipfile.ZipFile(sys.argv[1]).read("word/document.xml").decode("utf8")
body = xml[xml.index("<w:body>"):]

checks = {
    "paragraphs": r"<w:p[ >]",
    "tables": r"<w:tbl>",
    "table rows": r"<w:tr[ >]",
    "rows with exact height": r'<w:trHeight[^>]*w:hRule="exact"',
    "rows that can't split": r"<w:cantSplit",
    "section breaks": r"<w:sectPr",
    "page breaks": r'<w:br w:type="page"',
    "floating pictures/shapes": r"<wp:anchor",
    "inline pictures": r"<wp:inline",
    "text frames": r"<w:framePr",
    "exact line spacing": r'w:lineRule="exact"',
    "spacing before (twips > 400)": r'w:before="([4-9]\d\d|\d{4,})"',
}
for label, pat in checks.items():
    print(f"{label:30} {len(re.findall(pat, body))}")

for m in re.finditer(r"<w:pgSz[^>]*/>|<w:pgMar[^>]*/>", body):
    print(m.group(0))

# Biggest "space before" values, which push content down the page.
befores = sorted({int(v) for v in re.findall(r'w:before="(\d+)"', body)}, reverse=True)[:6]
print("largest space-before (pt):", [b / 20 for b in befores])
