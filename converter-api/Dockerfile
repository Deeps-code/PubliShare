FROM python:3.12-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    DEBIAN_FRONTEND=noninteractive

# LibreOffice Writer (for Word -> PDF) + fonts.
# FONTS ARE THE #1 FACTOR FOR A FAITHFUL WORD -> PDF. If a font used in the
# .docx isn't installed, LibreOffice substitutes another one and text reflows.
#   Microsoft core fonts = Arial, Times New Roman, Verdana, Georgia, …
#   Carlito    = same metrics as Calibri (Word's default)
#   Caladea    = same metrics as Cambria
#   Liberation = same metrics as Arial, Times New Roman, Courier New
#   DejaVu / Noto = symbols (✓ ☐ …) and almost every language
RUN echo "deb http://deb.debian.org/debian bookworm contrib" > /etc/apt/sources.list.d/contrib.list \
 && apt-get update \
 && echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections \
 && apt-get install -y --no-install-recommends \
      libreoffice-writer-nogui \
      fonts-crosextra-carlito fonts-crosextra-caladea \
      fonts-liberation fonts-liberation2 fonts-dejavu \
      fonts-noto-core \
      ttf-mscorefonts-installer \
      fontconfig \
 && fc-cache -f \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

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
