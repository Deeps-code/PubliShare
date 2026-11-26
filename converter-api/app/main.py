"""
PubliShare converter API. API only, no website.

Endpoints:
    POST /api/pdf-to-word   form field "file" (.pdf)                    -> .docx
    POST /api/word-to-pdf   form field "file" (.docx .doc .odt .rtf)    -> .pdf
    GET  /api/health        {"ok": true, "max_mb": 25}

Run locally:   uvicorn app.main:app --reload
API docs:      http://localhost:8000/api/docs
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
from starlette.background import BackgroundTask

from .converters import ConversionError, pdf_to_word, word_to_pdf

MAX_MB = int(os.getenv("MAX_UPLOAD_MB", "25"))
MAX_BYTES = MAX_MB * 1024 * 1024
MAX_PARALLEL = int(os.getenv("MAX_PARALLEL_JOBS", "2"))

# Only the PubliShare site may call this API from a browser. Add more
# comma-separated origins via the env var (e.g. for local testing).
ALLOWED_ORIGINS = [
    o.strip()
    for o in os.getenv("ALLOWED_ORIGINS", "https://publishare.web.app").split(",")
    if o.strip()
]

WORD_EXTS = {".docx", ".doc", ".odt", ".rtf"}
PDF_EXTS = {".pdf"}

# File signatures, so a renamed .exe can't pretend to be a document.
MAGIC = {
    ".pdf": [b"%PDF"],
    ".docx": [b"PK\x03\x04"],
    ".odt": [b"PK\x03\x04"],
    ".doc": [b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"],
    ".rtf": [b"{\\rtf"],
}

MEDIA_TYPES = {
    ".pdf": "application/pdf",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
}

app = FastAPI(title="PubliShare converter API", docs_url="/api/docs", redoc_url=None)
app.add_middleware(
    CORSMiddleware,
    allow_origins=ALLOWED_ORIGINS,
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
    """Stream the upload to disk, stopping as soon as it's too big."""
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

    work = Path(tempfile.mkdtemp(prefix="publishare-"))
    # Temp files are deleted after the response has been sent...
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
            media_type=MEDIA_TYPES[target_ext],
            background=cleanup,
        )
    # ...or straight away if anything goes wrong.
    except HTTPException:
        shutil.rmtree(work, ignore_errors=True)
        raise
    except ConversionError as e:
        shutil.rmtree(work, ignore_errors=True)
        raise HTTPException(422, str(e).split("\n")[0])
    except Exception:
        shutil.rmtree(work, ignore_errors=True)
        raise HTTPException(500, "Something went wrong while converting.")


@app.post("/api/pdf-to-word")
async def api_pdf_to_word(file: UploadFile = File(...)):
    return await handle(file, PDF_EXTS, ".docx", pdf_to_word)


@app.post("/api/word-to-pdf")
async def api_word_to_pdf(file: UploadFile = File(...)):
    return await handle(file, WORD_EXTS, ".pdf", word_to_pdf)


@app.get("/api/health")
async def health():
    return {"ok": True, "max_mb": MAX_MB}


@app.exception_handler(HTTPException)
async def http_error(_, exc: HTTPException):
    return JSONResponse({"error": exc.detail}, status_code=exc.status_code)
