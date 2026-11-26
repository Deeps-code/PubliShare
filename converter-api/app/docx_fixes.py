"""
Small repairs to .docx files that make them lay out the same in
LibreOffice as in Word.

merge_next_column_sections
    pdf2docx rebuilds side-by-side areas of a PDF (e.g. a title next to a
    box) as a two-column *section*, and starts the right-hand column with a
    section break of type "nextColumn". Word continues in the next column;
    LibreOffice doesn't support that break type and starts a NEW PAGE
    instead, scattering one page over several. We rewrite each such pair of
    sections into one two-column section with an ordinary column break,
    which means exactly the same thing and works in both programs.

fix_table_grids
    pdf2docx often writes a table's column grid as the full page width even
    when its cells are narrower (e.g. a small box). Word sizes the table by
    its cells; LibreOffice by the grid, so the box becomes page-wide and
    sticks out past the margin. We set the grid to the cells' widths.

round_decimal_measurements
    pdf2docx writes some sizes as decimals ("1262.0000000000005"); the
    .docx format only allows whole numbers there, and programs disagree on
    how to read them. We round them.

fix_white_text_backgrounds
    A coloured bar drawn as two stacked rectangles becomes two tables in
    pdf2docx, and only the first gets the colour — so white text in the
    second (e.g. a subtitle inside the bar) ends up white-on-white and
    invisible. A table whose text is all white and that has no background,
    sitting right under a coloured one, gets that colour too.

repair_docx runs them all.
"""

import os
import re

from docx import Document
from docx.oxml import OxmlElement
from docx.oxml.ns import qn


def _type_of(sect):
    t = sect.find(qn("w:type"))
    return None if t is None else t.get(qn("w:val"))


def _columns(sect) -> int:
    cols = sect.find(qn("w:cols"))
    if cols is None:
        return 1
    return int(cols.get(qn("w:num")) or 1)


def repair_docx(path: str) -> int:
    """Applies every repair to the file at [path] in place. Returns how many
    things it changed (0 = nothing to do, file left untouched)."""
    doc = Document(path)
    changed = (
        merge_next_column_sections(doc)
        + fix_table_grids(doc)
        + round_decimal_measurements(doc)
        + fix_white_text_backgrounds(doc)
    )
    if changed:
        # Write next to it, then swap in, so a failure can never leave a
        # half-written file behind.
        tmp = f"{path}.repaired"
        doc.save(tmp)
        os.replace(tmp, path)
    return changed


def merge_next_column_sections(doc) -> int:
    body = doc.element.body

    # Every section break in document order: (paragraph holding it, sectPr).
    # The final section's sectPr sits directly in <w:body> (paragraph None).
    sections = []
    for el in body.iter(qn("w:p"), qn("w:sectPr")):
        if el.tag == qn("w:sectPr") and el.getparent() is body:
            sections.append((None, el))
        elif el.tag == qn("w:p"):
            ppr = el.find(qn("w:pPr"))
            sect = ppr.find(qn("w:sectPr")) if ppr is not None else None
            if sect is not None:
                sections.append((el, sect))

    fixed = 0
    for i in range(1, len(sections)):
        prev_para, prev_sect = sections[i - 1]
        _, sect = sections[i]
        if (
            _type_of(sect) != "nextColumn"
            or prev_para is None
            or _columns(sect) < 2
            or _columns(prev_sect) != _columns(sect)
        ):
            continue

        # The merged section starts the way the previous one did.
        prev_type = _type_of(prev_sect)
        type_el = sect.find(qn("w:type"))
        if prev_type is None:
            sect.remove(type_el)
        else:
            type_el.set(qn("w:val"), prev_type)

        # Drop the earlier break; a column break takes its place.
        prev_para.find(qn("w:pPr")).remove(prev_sect)
        run = OxmlElement("w:r")
        br = OxmlElement("w:br")
        br.set(qn("w:type"), "column")
        run.append(br)
        prev_para.append(run)
        fixed += 1
    return fixed


def _dxa(el, attr="w:w"):
    """A width in twentieths of a point, or None if it isn't one."""
    if el is None or el.get(qn("w:type"), "dxa") != "dxa":
        return None
    try:
        return float(el.get(qn(attr)))
    except (TypeError, ValueError):
        return None


def fix_table_grids(doc) -> int:
    fixed = 0
    for tbl in doc.element.body.iter(qn("w:tbl")):
        grid = tbl.find(qn("w:tblGrid"))
        if grid is None:
            continue
        cols = grid.findall(qn("w:gridCol"))
        # Use the first row that has one cell per grid column (no merges)
        # and a fixed width on every cell.
        for tr in tbl.findall(qn("w:tr")):
            cells = tr.findall(qn("w:tc"))
            if len(cells) != len(cols):
                continue
            widths = []
            for tc in cells:
                tcpr = tc.find(qn("w:tcPr"))
                if tcpr is not None and tcpr.find(qn("w:gridSpan")) is not None:
                    widths = []
                    break
                widths.append(_dxa(tcpr.find(qn("w:tcW")) if tcpr is not None else None))
            if not widths or None in widths:
                continue
            for col, w in zip(cols, widths):
                current = _dxa(col)
                if w > 0 and (current is None or abs(current - w) > 20):
                    col.set(qn("w:w"), str(round(w)))
                    fixed += 1
            break
    return fixed


_DECIMAL = re.compile(r"^-?\d+\.\d+$")
_MEASURE_ATTRS = {qn(a) for a in ("w:w", "w:sz", "w:val", "w:space", "w:line",
                                  "w:before", "w:after", "w:left", "w:right",
                                  "w:start", "w:end", "w:firstLine",
                                  "w:hanging", "w:pos")}


def round_decimal_measurements(doc) -> int:
    fixed = 0
    for el in doc.element.body.iter():
        for attr, value in el.attrib.items():
            if attr in _MEASURE_ATTRS and _DECIMAL.match(value):
                el.set(attr, str(round(float(value))))
                fixed += 1
    return fixed


_WHITE = {"FFFFFF", "#FFFFFF"}
_NO_FILL = {None, "", "auto", "FFFFFF", "#FFFFFF"}


def _cell_fill(tc):
    tcpr = tc.find(qn("w:tcPr"))
    shd = tcpr.find(qn("w:shd")) if tcpr is not None else None
    return None if shd is None else shd.get(qn("w:fill"))


def _all_text_white(tc) -> bool:
    runs = [r for r in tc.iter(qn("w:r")) if "".join(t.text or "" for t in r.iter(qn("w:t"))).strip()]
    if not runs:
        return False
    for r in runs:
        color = r.find(qn("w:rPr") + "/" + qn("w:color")) if r.find(qn("w:rPr")) is not None else None
        if color is None or (color.get(qn("w:val")) or "").upper() not in _WHITE:
            return False
    return True


def _is_empty_paragraph(el) -> bool:
    return el.tag == qn("w:p") and not "".join(t.text or "" for t in el.iter(qn("w:t"))).strip()


def _match_single_cell_width(tbl, like) -> None:
    """Give one-cell table [tbl] the same position and width as [like]."""
    if len(list(tbl.iter(qn("w:tc")))) != 1 or len(list(like.iter(qn("w:tc")))) != 1:
        return
    src_ind = like.find(qn("w:tblPr") + "/" + qn("w:tblInd"))
    dst_pr = tbl.find(qn("w:tblPr"))
    dst_ind = dst_pr.find(qn("w:tblInd")) if dst_pr is not None else None
    if src_ind is not None and dst_ind is not None:
        dst_ind.set(qn("w:w"), src_ind.get(qn("w:w"), "0"))
    for path in (qn("w:tblGrid") + "/" + qn("w:gridCol"),
                 ".//" + qn("w:tcPr") + "/" + qn("w:tcW")):
        src, dst = like.find(path), tbl.find(path)
        if src is not None and dst is not None and src.get(qn("w:w")):
            dst.set(qn("w:w"), src.get(qn("w:w")))


def fix_white_text_backgrounds(doc) -> int:
    fixed = 0
    previous_fill = None  # fill of the coloured table just above, if any
    previous_tbl = None
    for el in doc.element.body:
        if el.tag == qn("w:tbl"):
            cells = list(el.iter(qn("w:tc")))
            fills = {_cell_fill(tc) for tc in cells}
            if previous_fill and fills <= _NO_FILL and cells and all(_all_text_white(tc) for tc in cells):
                # Same bar: same width and position as the coloured part.
                _match_single_cell_width(el, previous_tbl)
                for tc in cells:
                    tcpr = tc.find(qn("w:tcPr"))
                    if tcpr is None:
                        tcpr = OxmlElement("w:tcPr")
                        tc.insert(0, tcpr)
                    shd = tcpr.find(qn("w:shd"))
                    if shd is None:
                        shd = OxmlElement("w:shd")
                        # tcPr order: … tcBorders, shd, noWrap, tcMar, …
                        after = {qn(f"w:{t}") for t in ("noWrap", "tcMar", "textDirection", "tcFitText", "vAlign", "hideMark")}
                        for i, child in enumerate(tcpr):
                            if child.tag in after:
                                tcpr.insert(i, shd)
                                break
                        else:
                            tcpr.append(shd)
                    shd.set(qn("w:val"), "clear")
                    shd.set(qn("w:color"), "auto")
                    shd.set(qn("w:fill"), previous_fill)
                    fixed += 1
                # keep previous_fill: a bar may continue for several tables
                continue
            solid = fills - _NO_FILL
            previous_fill = solid.pop() if len(solid) == 1 and None not in fills else None
            previous_tbl = el if previous_fill else None
        elif not _is_empty_paragraph(el):
            previous_fill = previous_tbl = None
    return fixed
