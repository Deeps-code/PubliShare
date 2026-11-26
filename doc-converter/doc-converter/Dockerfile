FROM python:3.12-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DEBIAN_FRONTEND=noninteractive

# LibreOffice Writer + fonts.
# FONTS ARE THE #1 FACTOR FOR "PERFECT" WORD -> PDF. If a font in the .docx
# isn't installed, LibreOffice substitutes another one and text reflows.
#   Carlito  = metric-compatible with Calibri (Word's default)
#   Caladea  = metric-compatible with Cambria
#   Liberation = metric-compatible with Arial, Times New Roman, Courier New
#   Noto     = covers almost every language + emoji
RUN echo "deb http://deb.debian.org/debian bookworm contrib" > /etc/apt/sources.list.d/contrib.list \
 && apt-get update \
 && echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections \
 && apt-get install -y --no-install-recommends \
      libreoffice-writer-nogui \
      fonts-crosextra-carlito fonts-crosextra-caladea \
      fonts-liberation fonts-liberation2 fonts-dejavu \
      fonts-noto-core fonts-noto-cjk fonts-noto-color-emoji \
      ttf-mscorefonts-installer \
      fontconfig \
 && fc-cache -f \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app
COPY static ./static

# Run as non-root
RUN useradd -m appuser && chown -R appuser /srv
USER appuser

ENV PORT=8000
EXPOSE 8000
CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT} --workers 1"]
