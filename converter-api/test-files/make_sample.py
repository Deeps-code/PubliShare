"""Builds sample2.pdf: a normal, Word-like PDF (real space characters,
bold/italic, a bulleted list and a bordered table). Test helper."""

import pymupdf

HTML = """
<h1>Business Permit</h1>
<p>Pursuant to the provisions of the <b>2026 Revised Revenue Code</b> of
Cotabato City, and the <i>Local Government Code of 1991</i>, this permit is
hereby granted to the business named below.</p>
<h2>Conditions</h2>
<ul>
  <li>This permit must be displayed at all times in the business premises.</li>
  <li>This permit is non-transferable.</li>
</ul>
<table border="1" cellpadding="4">
  <tr><th>Field</th><th>Value</th></tr>
  <tr><td>Business name</td><td>Boarding House</td></tr>
  <tr><td>Receipt No.</td><td>OR-2026-118823</td></tr>
</table>
"""

doc = pymupdf.open()
page = doc.new_page(width=612, height=792)
page.insert_htmlbox(pymupdf.Rect(72, 72, 540, 720), HTML)
doc.save("sample2.pdf")
print("wrote sample2.pdf")
