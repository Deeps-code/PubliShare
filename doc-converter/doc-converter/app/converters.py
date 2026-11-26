"""
Conversion engines.

Word -> PDF : LibreOffice (headless). This is the highest-fidelity free engine
              available. Fidelity depends heavily on fonts being installed
              (see Dockerfile).
PDF -> Word : pdf2docx. Rebuilds paragraphs, tables, images and layout from the
              PDF. Works great for PDFs that came from Word; scanned PDFs (pure
              images) come out as images, because there is no text to recover.

Both run in a separate process with a hard timeout so one bad file can never
freeze the server.
"""

import asyncio
import os
import shutil
import sys
import uuid
from pathlib import Path

SOFFICE = shutil.which("soffice") or shutil.which("libreoffice") or "soffice"
TIMEOUT_SECONDS = int(os.getenv("CONVERT_TIMEOUT", "120"))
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
    # Each job gets its own LibreOffice profile, otherwise parallel jobs
    # fight over the same profile lock and fail silently.
    profile = out_dir / f"lo-profile-{uuid.uuid4().hex}"
    cmd = [
        SOFFICE,
        f"-env:UserInstallation=file://{profile}",
        "--headless",
        "--norestore",
        "--nolockcheck",
        "--convert-to",
        # Export options: embed fonts, keep bookmarks/links, full quality images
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
    code, log = await _run(cmd, TIMEOUT_SECONDS)
    shutil.rmtree(profile, ignore_errors=True)

    out = out_dir / (src.stem + ".pdf")
    if code != 0 or not out.exists() or out.stat().st_size == 0:
        raise ConversionError(
            "LibreOffice could not convert this file. "
            "It may be corrupted or password-protected."
            + (f"\n{log.strip()[-500:]}" if log.strip() else "")
        )
    return out


async def pdf_to_word(src: Path, out_dir: Path) -> Path:
    """Convert PDF to .docx with pdf2docx (run in a child process)."""
    out = out_dir / (src.stem + ".docx")
    cmd = [sys.executable, "-m", "app.pdf_worker", str(src), str(out)]
    code, log = await _run(cmd, TIMEOUT_SECONDS)

    if code == 3:
        raise ConversionError("This PDF is password-protected. Remove the password and try again.")
    if code != 0 or not out.exists() or out.stat().st_size == 0:
        raise ConversionError(
            "Could not convert this PDF."
            + (f"\n{log.strip()[-500:]}" if log.strip() else "")
        )
    return out
