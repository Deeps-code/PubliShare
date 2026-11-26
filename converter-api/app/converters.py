"""
Conversion engines.

Word -> PDF : LibreOffice (headless) — the highest-fidelity free engine.
              Fidelity depends on the document's fonts being installed
              (see Dockerfile).
PDF -> Word : pdf2docx. Rebuilds paragraphs, tables, images and layout
              from the PDF. Works best for PDFs that came from Word/Docs;
              scanned PDFs (pure images) come out as images.

Both run in a separate process with a hard timeout so one bad file can
never freeze the server.
"""

import asyncio
import os
import shutil
import sys
import uuid
from pathlib import Path

from .docx_fixes import repair_docx

SOFFICE = shutil.which("soffice") or shutil.which("libreoffice") or "soffice"

# Firebase Hosting gives up on requests to Cloud Run after 60 s, so stop
# before that and return a clear error instead of a gateway timeout.
TIMEOUT_SECONDS = int(os.getenv("CONVERT_TIMEOUT", "55"))
PROJECT_ROOT = str(Path(__file__).resolve().parent.parent)


class ConversionError(Exception):
    pass


async def _run(cmd: list[str], timeout: int) -> tuple[int, str]:
    proc = await asyncio.create_subprocess_exec(
        *cmd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.STDOUT,
        cwd=PROJECT_ROOT,  # so "python -m app.pdf_worker" resolves
    )
    try:
        out, _ = await asyncio.wait_for(proc.communicate(), timeout=timeout)
    except asyncio.TimeoutError:
        proc.kill()
        await proc.wait()
        raise ConversionError("Conversion took too long and was stopped.")
    return proc.returncode, out.decode(errors="replace")


async def word_to_pdf(src: Path, out_dir: Path) -> Path:
    """Convert .docx/.doc/.odt/.rtf to PDF with LibreOffice."""
    if src.suffix.lower() == ".docx":
        # Repair layouts LibreOffice reads differently from Word (common in
        # files made by PDF -> Word converters). Best-effort: on any problem
        # the original file is converted as it is.
        try:
            await asyncio.wait_for(asyncio.to_thread(repair_docx, str(src)), 15)
        except Exception:  # noqa: BLE001
            pass

    # Each job gets its own LibreOffice profile, otherwise parallel jobs
    # fight over the same profile lock and fail silently.
    profile = out_dir / f"lo-profile-{uuid.uuid4().hex}"
    cmd = [
        SOFFICE,
        f"-env:UserInstallation={profile.as_uri()}",
        "--headless",
        "--norestore",
        "--nolockcheck",
        "--convert-to",
        # Export options: embed fonts, keep bookmarks/links, full-quality images
        'pdf:writer_pdf_Export:{"EmbedStandardFonts":{"type":"boolean","value":"true"},'
        '"ExportBookmarks":{"type":"boolean","value":"true"},'
        '"ExportLinksRelativeFsys":{"type":"boolean","value":"false"},'
        '"UseLosslessCompression":{"type":"boolean","value":"false"},'
        '"Quality":{"type":"long","value":"95"},'
        '"ReduceImageResolution":{"type":"boolean","value":"false"}}',
        "--outdir",
        str(out_dir),
        str(src),
    ]
    try:
        code, log = await _run(cmd, TIMEOUT_SECONDS)
    finally:
        shutil.rmtree(profile, ignore_errors=True)

    out = out_dir / (src.stem + ".pdf")
    if code != 0 or not out.exists() or out.stat().st_size == 0:
        raise ConversionError(
            "Could not convert this document. "
            "It may be damaged or password-protected."
            + (f"\n{log.strip()[-500:]}" if log.strip() else "")
        )
    return out


async def pdf_to_word(src: Path, out_dir: Path) -> Path:
    """Convert PDF to .docx with pdf2docx (run in a child process)."""
    out = out_dir / (src.stem + ".docx")
    cmd = [sys.executable, "-m", "app.pdf_worker", str(src), str(out)]
    code, log = await _run(cmd, TIMEOUT_SECONDS)

    if code == 3:
        raise ConversionError(
            "This PDF is password-protected. Remove the password and try again."
        )
    if code != 0 or not out.exists() or out.stat().st_size == 0:
        raise ConversionError(
            "Could not convert this PDF."
            + (f"\n{log.strip()[-500:]}" if log.strip() else "")
        )
    return out
