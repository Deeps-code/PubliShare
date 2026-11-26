"""Builds permit.docx: a designed, form-style Word document like the
business permit (shaded bars, a bordered box, tab stops, a check mark,
exact line spacing, bullets, Arial + Calibri). Test helper."""

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_LINE_SPACING, WD_TAB_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

NAVY = RGBColor(0x1F, 0x38, 0x64)
RED = RGBColor(0xB0, 0x00, 0x20)
GREY = RGBColor(0x80, 0x80, 0x80)


def shade(paragraph, hex_fill):
    """Full-width coloured bar behind a paragraph."""
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), hex_fill)
    paragraph._p.get_or_add_pPr().append(shd)


def bottom_border(paragraph):
    pbdr = OxmlElement("w:pBdr")
    bottom = OxmlElement("w:bottom")
    for k, v in {"w:val": "single", "w:sz": "6", "w:space": "1", "w:color": "999999"}.items():
        bottom.set(qn(k), v)
    pbdr.append(bottom)
    paragraph._p.get_or_add_pPr().append(pbdr)


def para(doc, text="", *, size=10, bold=False, italic=False, color=None,
         align=None, font="Arial", before=0, after=2, exact=None):
    p = doc.add_paragraph()
    fmt = p.paragraph_format
    fmt.space_before = Pt(before)
    fmt.space_after = Pt(after)
    if exact:
        fmt.line_spacing_rule = WD_LINE_SPACING.EXACTLY
        fmt.line_spacing = Pt(exact)
    if align:
        p.alignment = align
    if text:
        r = p.add_run(text)
        r.font.name, r.font.size, r.bold, r.italic = font, Pt(size), bold, italic
        if color:
            r.font.color.rgb = color
    return p


doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21.59), Cm(27.94)
sec.left_margin = sec.right_margin = Cm(2.2)
sec.top_margin = sec.bottom_margin = Cm(1.8)

C = WD_ALIGN_PARAGRAPH.CENTER
para(doc, "Republic of the Philippines", size=9, italic=True, align=C, after=0, exact=11)
para(doc, "Province of Maguindanao del Norte", size=9, align=C, after=0, exact=11)
para(doc, "CITY OF COTABATO", size=13, bold=True, color=NAVY, align=C, after=4)

bar = para(doc, "OFFICE OF THE MAYOR", size=11, bold=True, align=C, after=0,
           color=RGBColor(0xFF, 0xFF, 0xFF))
shade(bar, "1F3864")
para(doc, "Fictitious office and seal — sample data for testing purposes",
     size=7, italic=True, color=GREY, align=C, before=4, after=10)

# Title on the left, bordered permit-number box on the right.
t = doc.add_table(rows=1, cols=2)
t.alignment = WD_TABLE_ALIGNMENT.CENTER
left, right = t.rows[0].cells
left.width, right.width = Cm(10.5), Cm(6.5)
r = left.paragraphs[0].add_run("BUSINESS PERMIT")
r.font.name, r.font.size, r.bold, r.font.color.rgb = "Arial", Pt(18), True, RED
box = right.paragraphs[0]
box.alignment = C
r = box.add_run("PERMIT NO:\n")
r.font.name, r.font.size, r.bold, r.font.color.rgb = "Arial", Pt(8), True, RED
r = box.add_run("2026-003214")
r.font.name, r.font.size, r.bold, r.font.color.rgb = "Arial", Pt(11), True, NAVY
tcPr = right._tc.get_or_add_tcPr()
borders = OxmlElement("w:tcBorders")
for side in ("top", "left", "bottom", "right"):
    b = OxmlElement(f"w:{side}")
    for k, v in {"w:val": "single", "w:sz": "12", "w:color": "B00020"}.items():
        b.set(qn(k), v)
    borders.append(b)
tcPr.append(borders)

para(doc,
     "Pursuant to the provisions of the 2026 Revised Revenue Code of Cotabato "
     "City, and the Local Government Code of 1991, this PERMIT is hereby "
     "GRANTED to:", size=10, font="Calibri", before=12, after=10)

for value, label in [("BOARDING HOUSE", "BUSINESS NAME"),
                     ("Boarding House / Room Rental Services", "NATURE OF BUSINESS"),
                     ("MARKLENN AZUELO", "OWNER'S NAME")]:
    para(doc, value, size=13, bold=True, color=NAVY, align=C, after=0, exact=15)
    bottom_border(para(doc, label, size=7, color=GREY, align=C, after=6, exact=9))

# Address on the left, check boxes at a tab stop on the right.
for left_text, right_text, small in [("AT PUROK 4, SINSUAT AVENUE, COTABATO CITY", "[ ✓ ]  New", False),
                                     ("Business Address", "[   ]  Renewal", True)]:
    p = para(doc, after=0)
    p.paragraph_format.tab_stops.add_tab_stop(Cm(12.5), WD_TAB_ALIGNMENT.LEFT)
    r = p.add_run(left_text)
    r.font.name, r.font.size = "Arial", Pt(7 if small else 9)
    if small:
        r.font.color.rgb = GREY
    r = p.add_run("\t" + right_text)
    r.font.name, r.font.size = "Arial", Pt(9)

para(doc, "Signed and sealed this 10th day of November, 2026, at Cotabato City.",
     size=10, font="Calibri", before=10, after=8)
para(doc, "CONDITIONS FOR THE VALIDITY OF THIS PERMIT", size=9, bold=True, color=NAVY, after=4)
for c in ["This permit must be displayed at all times in a conspicuous place in the business premises.",
          "This permit shall be subject to all existing pertinent laws, ordinances, rules and regulations.",
          "In case of transfer of ownership, business location, or change of business name, this permit must be surrendered.",
          "This permit is Non-Transferable."]:
    p = doc.add_paragraph(style="List Bullet")
    p.paragraph_format.space_after = Pt(2)
    r = p.add_run(c)
    r.font.name, r.font.size = "Calibri", Pt(8)

# Receipt details on the left, signature block at a right tab stop.
for left_text, right_text, bold_right in [("Official Receipt No.: OR-2026-118823", "HON. PEDRO REYES", True),
                                          ("Date Issued: November 10, 2026", "City Mayor", False)]:
    p = para(doc, after=0, before=8 if bold_right else 0)
    p.paragraph_format.tab_stops.add_tab_stop(Cm(14), WD_TAB_ALIGNMENT.CENTER)
    r = p.add_run(left_text)
    r.font.name, r.font.size, r.bold = "Arial", Pt(9), bold_right
    r = p.add_run("\t" + right_text)
    r.font.name, r.font.size, r.bold, r.italic = "Arial", Pt(10 if bold_right else 8), bold_right, not bold_right

valid = para(doc, "VALID UNTIL DECEMBER 31, 2026", size=11, bold=True, align=C,
             before=12, color=RGBColor(0xFF, 0xFF, 0xFF))
shade(valid, "B00020")
para(doc, "Generated as sample/placeholder data for admin system testing — not an official record.",
     size=7, italic=True, color=GREY, align=C, before=8)

doc.save("permit.docx")
print("wrote permit.docx")
