"""
PubliShare converter API — PDF -> Word only. API only, no website.

Endpoints:
    POST /api/pdf-to-word   multipart form field "file" (a .pdf) -> .docx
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

from .converters import ConversionError, pdf_to_word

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

PDF_MAGIC = b"%PDF"  # so a renamed .exe can't pretend to be a .pdf
DOCX_TYPE = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"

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


def check_magic(path: Path) -> None:
    with path.open("rb") as f:
        head = f.read(16)
    if not head.startswith(PDF_MAGIC):
        raise HTTPException(400, "This doesn't look like a real .pdf file.")


@app.post("/api/pdf-to-word")
async def api_pdf_to_word(file: UploadFile = File(...)):
    if Path(file.filename or "").suffix.lower() != ".pdf":
        raise HTTPException(400, "Please upload a .pdf file.")

    work = Path(tempfile.mkdtemp(prefix="publishare-"))
    # Temp files are deleted after the response has been sent...
    cleanup = BackgroundTask(shutil.rmtree, work, ignore_errors=True)
    try:
        stem = safe_stem(file.filename)
        src = work / f"{stem}.pdf"
        await save_upload(file, src)
        check_magic(src)

        async with job_slots:
            out = await pdf_to_word(src, work)

        return FileResponse(
            out,
            filename=f"{stem}.docx",
            media_type=DOCX_TYPE,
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


@app.get("/api/health")
async def health():
    return {"ok": True, "max_mb": MAX_MB}


@app.exception_handler(HTTPException)
async def http_error(_, exc: HTTPException):
    return JSONResponse({"error": exc.detail}, status_code=exc.status_code)
