"""
PDF -> Word with pdf2docx.

pdf2docx rebuilds paragraphs, tables, images and layout from the PDF. It
works best for PDFs that came from Word/Docs; scanned PDFs (pure images)
come out as images, because there is no text to recover.

The conversion runs in a separate process with a hard timeout so one bad
file can never freeze the server.
"""

import asyncio
import os
import sys
from pathlib import Path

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
