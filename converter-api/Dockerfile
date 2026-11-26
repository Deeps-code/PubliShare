FROM python:3.12-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

# PDF -> Word only needs Python packages (pdf2docx + PyMuPDF ship their
# own binaries), so no LibreOffice or system fonts are installed.
WORKDIR /srv
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app ./app

# Run as non-root
RUN useradd -m appuser && chown -R appuser /srv
USER appuser

# Cloud Run and Render set PORT; 8000 is the local default.
ENV PORT=8000
EXPOSE 8000
CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT} --workers 1"]
