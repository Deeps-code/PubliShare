"""Lists every paragraph border in a .docx with its paragraph's text and
indents. Test helper: python show_borders.py file.docx"""

import re
import sys
import zipfile

xml = zipfile.ZipFile(sys.argv[1]).read("word/document.xml").decode("utf8")
for p in re.findall(r"<w:p[ >].*?</w:p>", xml):
    bdr = re.search(r"<w:pBdr>(.*?)</w:pBdr>", p)
    if not bdr:
        continue
    ind = re.search(r"<w:ind [^>]*/>", p)
    text = "".join(re.findall(r"<w:t[^>]*>([^<]*)</w:t>", p))
    print(f"{text[:40]!r:44} {bdr.group(1)}  {ind.group(0) if ind else ''}")
