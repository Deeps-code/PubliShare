"""
DocSwap — Word <-> PDF converter API + website.

Run locally:   uvicorn app.main:app --reload
Then open:     http://localhost:8000
"""

import asyncio
import os
import re
import shutil
import tempfile
from pathlib import Path

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from starlette.background import BackgroundTask

from .converters import ConversionError, pdf_to_word, word_to_pdf

MAX_MB = int(os.getenv("MAX_UPLOAD_MB", "25"))
MAX_BYTES = MAX_MB * 1024 * 1024
MAX_PARALLEL = int(os.getenv("MAX_PARALLEL_JOBS", "2"))

WORD_EXTS = {".docx", ".doc", ".odt", ".rtf"}
PDF_EXTS = {".pdf"}

# Magic bytes so a renamed .exe can't pretend to be a .docx
MAGIC = {
    ".pdf": [b"%PDF"],
    ".docx": [b"PK\x03\x04"],
    ".odt": [b"PK\x03\x04"],
    ".doc": [b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"],
    ".rtf": [b"{\\rtf"],
}

ROOT = Path(__file__).resolve().parent.parent
STATIC = ROOT / "static"

app = FastAPI(title="DocSwap", docs_url="/api/docs", redoc_url=None)
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("ALLOWED_ORIGINS", "*").split(","),
    allow_methods=["POST", "GET"],
    allow_headers=["*"],
    expose_headers=["Content-Disposition"],
)

job_slots = asyncio.Semaphore(MAX_PARALLEL)


def safe_stem(name: str) -> str:
    stem = Path(name or "document").stem
    stem = re.sub(r"[^\w\-. ]+", "_", stem).strip(" ._") or "document"
    return stem[:100]


async def save_upload(file: UploadFile, dest: Path) -> None:
    size = 0
    with dest.open("wb") as f:
        while chunk := await file.read(1024 * 1024):
            size += len(chunk)
            if size > MAX_BYTES:
                raise HTTPException(413, f"File is larger than {MAX_MB} MB.")
            f.write(chunk)
    if size == 0:
        raise HTTPException(400, "The file is empty.")


def check_magic(path: Path, ext: str) -> None:
    with path.open("rb") as f:
        head = f.read(16)
    if not any(head.startswith(m) for m in MAGIC.get(ext, [])):
        raise HTTPException(400, f"This doesn't look like a real {ext} file.")


async def handle(file: UploadFile, allowed: set[str], target_ext: str, convert):
    ext = Path(file.filename or "").suffix.lower()
    if ext not in allowed:
        raise HTTPException(400, f"Please upload one of: {', '.join(sorted(allowed))}")

    work = Path(tempfile.mkdtemp(prefix="docswap-"))
    cleanup = BackgroundTask(shutil.rmtree, work, ignore_errors=True)
    try:
        stem = safe_stem(file.filename)
        src = work / f"{stem}{ext}"
        await save_upload(file, src)
        check_magic(src, ext)

        async with job_slots:
            out = await convert(src, work)

        return FileResponse(
            out,
            filename=f"{stem}{target_ext}",
            media_type=(
                "application/pdf"
                if target_ext == ".pdf"
                else "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            ),
            background=cleanup,
        )
    except HTTPException:
        shutil.rmtree(work, ignore_errors=True)
        raise
    except ConversionError as e:
        shutil.rmtree(work, ignore_errors=True)
        raise HTTPException(422, str(e).split("\n")[0])
    except Exception:
        shutil.rmtree(work, ignore_errors=True)
        raise HTTPException(500, "Something went wrong while converting.")


@app.post("/api/word-to-pdf")
async def api_word_to_pdf(file: UploadFile = File(...)):
    return await handle(file, WORD_EXTS, ".pdf", word_to_pdf)


@app.post("/api/pdf-to-word")
async def api_pdf_to_word(file: UploadFile = File(...)):
    return await handle(file, PDF_EXTS, ".docx", pdf_to_word)


@app.get("/api/health")
async def health():
    return {"ok": True, "max_mb": MAX_MB}


@app.exception_handler(HTTPException)
async def http_error(_, exc: HTTPException):
    return JSONResponse({"error": exc.detail}, status_code=exc.status_code)


# Serve the website (must be mounted last)
app.mount("/", StaticFiles(directory=STATIC, html=True), name="static")
