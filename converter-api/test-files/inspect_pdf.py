"""Shows how a PDF draws its lines/boxes and where given text sits.
Test helper: python inspect_pdf.py file.pdf "TEXT TO FIND" ..."""

import sys

import pymupdf

doc = pymupdf.open(sys.argv[1])
page = doc[0]
print(f"page size: {page.rect.width:.0f} x {page.rect.height:.0f}")

print("\n-- drawings (lines, boxes, bars) --")
for d in page.get_drawings():
    r = d["rect"]
    kind = "line" if min(r.width, r.height) < 2 else "box/bar"
    fill = d.get("fill")
    stroke = d.get("color")
    print(
        f"{kind:8} x={r.x0:6.1f}-{r.x1:6.1f} y={r.y0:6.1f}-{r.y1:6.1f} "
        f"w={r.width:6.1f} h={r.height:5.2f} fill={fill} stroke={stroke} "
        f"width={d.get('width')} items={[i[0] for i in d['items']]}"
    )

print("\n-- text --")
for needle in sys.argv[2:]:
    for inst in page.search_for(needle):
        spans = [
            s
            for b in page.get_text("dict", clip=inst)["blocks"]
            for l in b.get("lines", [])
            for s in l["spans"]
        ]
        s = spans[0] if spans else {}
        print(
            f"{needle!r}: y={inst.y0:.1f}-{inst.y1:.1f} x={inst.x0:.1f} "
            f"size={s.get('size', 0):.1f} color=#{s.get('color', 0):06X} font={s.get('font')}"
        )
