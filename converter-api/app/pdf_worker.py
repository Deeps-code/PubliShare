"""
Child-process worker for PDF -> DOCX.
Usage: python -m app.pdf_worker input.pdf output.docx

Exit codes: 0 ok, 2 bad args, 3 encrypted PDF, 1 any other failure.
Running this in its own process lets the server enforce a hard timeout
and protects the server from crashes inside the PDF library.
"""

import logging
import sys
import warnings

warnings.filterwarnings("ignore")
logging.disable(logging.WARNING)


# PDFs made from Word often draw bullets with Symbol/Wingdings glyphs stored in
# the Unicode Private Use Area (e.g. U+F0B7). Those show up as empty boxes in
# Word, so we swap them for real Unicode characters.
PUA_MAP = {
    0xF0B7: "•", 0xF0A7: "▪", 0xF06E: "■", 0xF06F: "□", 0xF0A8: "◆",
    0xF0D8: "➢", 0xF076: "❖", 0xF0FC: "✓", 0xF0E0: "→", 0xF0D7: "▸",
    0xF02D: "–", 0xF0B0: "°", 0xF0A9: "♦", 0xF0AE: "→", 0xF071: "❑",
}


def fix_symbol_glyphs(path: str) -> None:
    from docx import Document
    from docx.oxml.ns import qn

    doc = Document(path)
    changed = False
    parts = [doc.element.body]
    for s in doc.sections:
        for hf in (s.header, s.footer):
            parts.append(hf._element)

    for part in parts:
        for r in part.iter(qn("w:r")):
            texts = r.findall(qn("w:t"))
            fixed_run = False
            for t in texts:
                if not t.text:
                    continue
                new = "".join(
                    PUA_MAP.get(ord(c), "•") if 0xF020 <= ord(c) <= 0xF0FF else c
                    for c in t.text
                )
                if new != t.text:
                    t.text = new
                    fixed_run = True
            if fixed_run:
                # Use a normal font so the new character renders everywhere
                rpr = r.find(qn("w:rPr"))
                fonts = rpr.find(qn("w:rFonts")) if rpr is not None else None
                if fonts is not None:
                    for attr in ("w:ascii", "w:hAnsi", "w:cs", "w:eastAsia"):
                        fonts.set(qn(attr), "Arial")
                changed = True
    if changed:
        doc.save(path)


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: pdf_worker <in.pdf> <out.docx>")
        return 2
    src, dst = sys.argv[1], sys.argv[2]

    import pymupdf

    with pymupdf.open(src) as doc:
        if doc.needs_pass:
            return 3

    from pdf2docx import Converter

    cv = Converter(src)
    try:
        cv.convert(
            dst,
            start=0,
            end=None,
            # Tuned for fidelity: detect tables from both borders and text
            # alignment, keep images, keep multi-column layouts.
            parse_lattice_table=True,
            parse_stream_table=True,
            multi_processing=False,
        )
    finally:
        cv.close()

    try:
        fix_symbol_glyphs(dst)
    except Exception as e:  # noqa: BLE001 - cosmetic step, never fail the job
        print(f"symbol fix skipped: {e}")

    # Make the .docx lay out the same in LibreOffice (and our Word -> PDF)
    # as in Word: side-by-side areas, table widths, decimal sizes, bars.
    try:
        from app.docx_fixes import repair_docx

        repair_docx(dst)
    except Exception as e:  # noqa: BLE001 - best-effort, never fail the job
        print(f"docx repair skipped: {e}")

    # Put back stand-alone lines pdf2docx drops (form lines, signature
    # lines). After the repair, which turns side-by-side areas into column
    # breaks that this step uses to place lines in the right column.
    try:
        from app.pdf_rules import add_missing_rules

        add_missing_rules(src, dst)
    except Exception as e:  # noqa: BLE001 - best-effort, never fail the job
        print(f"rule restore skipped: {e}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # noqa: BLE001
        print(f"error: {e}")
        sys.exit(1)
