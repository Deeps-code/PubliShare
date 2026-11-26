"""Prints what's inside a .docx: paragraphs, tables, images. Test helper."""

import sys
import zipfile

from docx import Document

path = sys.argv[1]
doc = Document(path)
paras = [p.text for p in doc.paragraphs if p.text.strip()]
print(f"paragraphs with text: {len(paras)}")
for t in paras[:12]:
    print("  |", t[:90])
print(f"tables: {len(doc.tables)}")
for t in doc.tables:
    print("  table cells:", [c.text for row in t.rows for c in row.cells])
with zipfile.ZipFile(path) as z:
    media = [n for n in z.namelist() if n.startswith("word/media/")]
print(f"images: {len(media)} {media}")
print(f"sections/pages setup: {len(doc.sections)}")
