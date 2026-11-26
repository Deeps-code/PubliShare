"""
Puts back horizontal lines ("rules") that pdf2docx drops.

pdf2docx turns a drawn line into either a table border or a text
underline. A stand-alone line — e.g. the line under a name on a form, or a
signature line — is neither, so it's silently lost. We find those lines in
the original PDF, work out which text they sit under (or above), and add
them to that paragraph in the .docx as a bottom (or top) border, which is
how Word itself draws such lines.
"""

import re

import pymupdf
from docx import Document
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

MIN_RULE_WIDTH = 40.0   # pt; shorter lines are usually decoration/underlines
MAX_RULE_HEIGHT = 1.5   # pt; thicker shapes are bars/boxes, not lines
MAX_GAP_ABOVE = 6.0     # pt between the text's bottom and the line
MAX_GAP_BELOW = 10.0    # pt between the line and the text's top


def _norm(s: str) -> str:
    return re.sub(r"\s+", " ", s).strip()


def _hex(color) -> str:
    if not color:
        return "000000"
    return "".join(f"{round(c * 255):02X}" for c in color[:3])


def find_rules(pdf_path: str) -> list[dict]:
    """Stand-alone horizontal lines in reading order, each with the text
    line it belongs to: {"text", "side": "bottom"|"top", "color", "pt"}."""
    rules = []
    with pymupdf.open(pdf_path) as pdf:
        for page in pdf:
            drawings = page.get_drawings()
            # Thin vertical pieces: the sides of boxes. A horizontal line that
            # touches one is part of a box (pdf2docx keeps those), not a rule.
            verticals = [
                d["rect"] for d in drawings
                if d["rect"].width < 2 and d["rect"].height > 3
            ]
            lines = []
            for block in page.get_text("dict")["blocks"]:
                for line in block.get("lines", []):
                    text = _norm("".join(s["text"] for s in line["spans"]))
                    if text:
                        lines.append((pymupdf.Rect(line["bbox"]), text))

            for d in drawings:
                r = d["rect"]
                thickness = max(r.height, d.get("width") or 0)
                if r.width < MIN_RULE_WIDTH or thickness > MAX_RULE_HEIGHT:
                    continue
                if any(
                    v.y0 - 1 <= r.y0 <= v.y1 + 1
                    and (abs(v.x0 - r.x0) < 3 or abs(v.x1 - r.x1) < 3)
                    for v in verticals
                ):
                    continue

                def overlaps(b):
                    return min(b.x1, r.x1) - max(b.x0, r.x0) > min(b.width, r.width) * 0.5

                above = [
                    (r.y0 - b.y1, t) for b, t in lines
                    if overlaps(b) and -1 <= r.y0 - b.y1 <= MAX_GAP_ABOVE
                ]
                below = [
                    (b.y0 - r.y1, t) for b, t in lines
                    if overlaps(b) and -1 <= b.y0 - r.y1 <= MAX_GAP_BELOW
                ]
                if above:
                    text, side = min(above)[1], "bottom"
                elif below:
                    text, side = min(below)[1], "top"
                else:
                    continue
                rules.append({
                    "y": r.y0,
                    "x0": r.x0,
                    "x1": r.x1,
                    "page": page.number,
                    "text": text,
                    "side": side,
                    "color": _hex(d.get("fill") or d.get("color")),
                    "pt": thickness,
                })
    rules.sort(key=lambda x: (x["page"], x["y"]))
    return rules


# Order of children in <w:pPr> (the .docx format requires it). A paragraph
# border must be inserted before any of the elements that follow it.
_AFTER_PBDR = [
    "shd", "tabs", "suppressAutoHyphens", "kinsoku", "wordWrap",
    "overflowPunct", "topLinePunct", "autoSpaceDE", "autoSpaceDN", "bidi",
    "adjustRightInd", "snapToGrid", "spacing", "ind", "contextualSpacing",
    "mirrorIndents", "suppressOverlap", "jc", "textDirection", "textAlignment",
    "textboxTightWrap", "outlineLvl", "divId", "cnfStyle", "rPr", "sectPr",
    "pPrChange",
]


def _pbdr(paragraph):
    ppr = paragraph.get_or_add_pPr()
    existing = ppr.find(qn("w:pBdr"))
    if existing is not None:
        return existing
    pbdr = OxmlElement("w:pBdr")
    after = {qn(f"w:{t}") for t in _AFTER_PBDR}
    for i, child in enumerate(ppr):
        if child.tag in after:
            ppr.insert(i, pbdr)
            break
    else:
        ppr.append(pbdr)
    return pbdr


def _table_has_border(tbl, side: str) -> bool:
    for b in tbl.iter(qn(f"w:{side}")):
        if b.getparent().tag in (qn("w:tcBorders"), qn("w:tblBorders")) and \
                b.get(qn("w:val")) not in (None, "nil", "none"):
            return True
    return False


def _is_blank(el) -> bool:
    return el.tag == qn("w:p") and not "".join(t.text or "" for t in el.iter(qn("w:t"))).strip()


def _neighbour_table(p, forward: bool):
    """The table right after (or before) paragraph [p], skipping empty
    spacer paragraphs, or None."""
    el = p.getnext() if forward else p.getprevious()
    while el is not None and _is_blank(el):
        el = el.getnext() if forward else el.getprevious()
    return el if el is not None and el.tag == qn("w:tbl") else None


def _twips(el, attr: str, default: float = 0.0) -> float:
    try:
        return float(el.get(qn(attr)))
    except (TypeError, ValueError, AttributeError):
        return default


def _paragraph_box(p):
    """(left, width) in twips of the area a body paragraph lays out in:
    the page between margins, or its column in a multi-column section."""
    # The section's settings are in the next sectPr after the paragraph.
    sect, el = None, p
    while el is not None:
        ppr = el.find(qn("w:pPr")) if el.tag == qn("w:p") else None
        if el.tag == qn("w:sectPr"):
            sect = el
            break
        if ppr is not None and ppr.find(qn("w:sectPr")) is not None:
            sect = ppr.find(qn("w:sectPr"))
            break
        el = el.getnext()
    if sect is None:
        return None
    pg, mar, cols = sect.find(qn("w:pgSz")), sect.find(qn("w:pgMar")), sect.find(qn("w:cols"))
    left = _twips(mar, "w:left")
    text_width = _twips(pg, "w:w") - left - _twips(mar, "w:right")
    col_defs = cols.findall(qn("w:col")) if cols is not None else []
    if len(col_defs) < 2:
        return left, text_width

    # Which column: count column breaks back to the start of this section.
    index, el = 0, p.getprevious()
    while el is not None:
        ppr = el.find(qn("w:pPr")) if el.tag == qn("w:p") else None
        if ppr is not None and ppr.find(qn("w:sectPr")) is not None:
            break
        index += sum(1 for br in el.iter(qn("w:br")) if br.get(qn("w:type")) == "column")
        el = el.getprevious()
    index = min(index, len(col_defs) - 1)
    for c in col_defs[:index]:
        left += _twips(c, "w:w") + _twips(c, "w:space")
    return left, _twips(col_defs[index], "w:w", text_width)


def _nudge_right_indent(p) -> None:
    ppr = p.get_or_add_pPr()
    ind = ppr.find(qn("w:ind"))
    if ind is None:
        ind = OxmlElement("w:ind")
        spacing = ppr.find(qn("w:spacing"))
        (spacing.addnext if spacing is not None else ppr.append)(ind)
    ind.set(qn("w:right"), str(round(_twips(ind, "w:right")) + 1))


def _fit_indents_to_rule(p, rule) -> None:
    """For centred paragraphs: set the indents so the border spans the same
    width as the line in the PDF (the text stays centred)."""
    if p.getparent().tag != qn("w:body"):
        return
    ppr = p.find(qn("w:pPr"))
    jc = ppr.find(qn("w:jc")) if ppr is not None else None
    if jc is None or jc.get(qn("w:val")) != "center":
        return
    box = _paragraph_box(p)
    if box is None:
        return
    origin, width = box
    left = max(0, round(rule["x0"] * 20 - origin))
    right = max(0, round(origin + width - rule["x1"] * 20))
    if left + right >= width * 0.9:
        return  # wouldn't leave room for the text; leave it alone
    ind = ppr.find(qn("w:ind"))
    if ind is None:
        ind = OxmlElement("w:ind")
        spacing = ppr.find(qn("w:spacing"))
        (spacing.addnext if spacing is not None else ppr.append)(ind)
    ind.set(qn("w:left"), str(left))
    ind.set(qn("w:right"), str(right))
    ind.set(qn("w:firstLine"), "0")


def add_missing_rules(pdf_path: str, docx_path: str) -> int:
    """Adds the PDF's stand-alone lines to the .docx. Returns how many."""
    rules = find_rules(pdf_path)
    if not rules:
        return 0

    doc = Document(docx_path)
    paragraphs = [p for p in doc.element.body.iter(qn("w:p"))]
    texts = [_norm("".join(t.text or "" for t in p.iter(qn("w:t")))) for p in paragraphs]

    added, start = 0, 0
    for rule in rules:
        want = rule["text"]
        for i in range(start, len(paragraphs)):
            text = texts[i]
            if not text:
                continue
            if (rule["side"] == "bottom" and text.endswith(want)) or (
                rule["side"] == "top" and text.startswith(want)
            ):
                p = paragraphs[i]
                start = i + 1
                # Already drawn: a border here, or the edge of the table
                # right below (for a line under text) / above (line over text).
                ppr = p.find(qn("w:pPr"))
                if ppr is not None and ppr.find(qn("w:pBdr")) is not None:
                    break
                if rule["side"] == "bottom":
                    tbl = _neighbour_table(p, forward=True)
                    if tbl is not None and _table_has_border(tbl, "top"):
                        break
                else:
                    tbl = _neighbour_table(p, forward=False)
                    if tbl is not None and _table_has_border(tbl, "bottom"):
                        break
                edge = OxmlElement(f"w:{rule['side']}")
                edge.set(qn("w:val"), "single")
                edge.set(qn("w:sz"), str(max(2, round(rule["pt"] * 8))))
                edge.set(qn("w:space"), "1")
                edge.set(qn("w:color"), rule["color"])
                # Neighbouring paragraphs with the same border and the same
                # indents are drawn as one bordered group, which shows only
                # one of their lines. Word and LibreOffice only group them
                # when the indents match exactly, so a 1-twip (1/20 pt,
                # invisible) difference keeps every line.
                prev = p.getprevious()
                after_bordered = (
                    prev is not None
                    and prev.tag == qn("w:p")
                    and prev.find(qn("w:pPr") + "/" + qn("w:pBdr")) is not None
                )
                pbdr = _pbdr(p)
                if rule["side"] == "top":
                    pbdr.insert(0, edge)
                else:
                    pbdr.append(edge)
                _fit_indents_to_rule(p, rule)
                if after_bordered:
                    _nudge_right_indent(p)
                added += 1
                break

    if added:
        doc.save(docx_path)
    return added
