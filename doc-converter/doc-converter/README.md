# DocSwap — Word ⇄ PDF Converter

A website that converts **Word → PDF** and **PDF → Word**.

| Direction | Engine | Quality |
|---|---|---|
| Word → PDF (.docx .doc .odt .rtf) | LibreOffice (headless) | Near-identical to Word, **if the fonts are installed** |
| PDF → Word (.docx) | pdf2docx + PyMuPDF | Excellent for PDFs exported from Word; scanned PDFs come back as images |

## Project structure

```
doc-converter/
├── app/
│   ├── main.py         # FastAPI server: upload, validation, download, serves the site
│   ├── converters.py   # LibreOffice + pdf2docx wrappers (timeouts, isolation)
│   └── pdf_worker.py   # PDF→DOCX child process + bullet/symbol fix
├── static/
│   ├── index.html      # Website
│   ├── style.css
│   └── app.js          # Drag & drop, upload progress, download
├── requirements.txt
└── Dockerfile          # LibreOffice + all the fonts that matter
```

## Run locally

**Requirements:** Python 3.10+ and LibreOffice installed.

- Windows: install LibreOffice, then add `C:\Program Files\LibreOffice\program` to your PATH (so `soffice` works in a terminal).
- Ubuntu: `sudo apt install libreoffice-writer fonts-crosextra-carlito fonts-crosextra-caladea fonts-liberation`

```bash
cd doc-converter
python -m venv .venv
.venv\Scripts\activate          # Windows  (macOS/Linux: source .venv/bin/activate)
pip install -r requirements.txt
uvicorn app.main:app --reload
```

Open http://localhost:8000. API docs: http://localhost:8000/api/docs

## Run with Docker (recommended — same result everywhere)

```bash
docker build -t docswap .
docker run -p 8000:8000 docswap
```

## Deploy

Firebase Hosting / GitHub Pages / Netlify **can't** run LibreOffice, so the
backend has to run somewhere that accepts a Docker container.

### Option A — Render (easiest, free tier)
1. Push this folder to a GitHub repo.
2. Render → New → Web Service → pick the repo → it auto-detects the Dockerfile.
3. Done. The website and the API are on the same URL.

> Free instances sleep after 15 min, so the first conversion after that takes ~30–60 s.

### Option B — Google Cloud Run (good if you already use Firebase)
```bash
gcloud run deploy docswap --source . --region asia-southeast1 \
  --memory 2Gi --cpu 2 --timeout 300 --allow-unauthenticated
```
To keep the site on Firebase Hosting, add this to `firebase.json` so `/api/**`
goes to Cloud Run:
```json
"rewrites": [{ "source": "/api/**", "run": { "serviceId": "docswap", "region": "asia-southeast1" } }]
```

### Hosting the frontend separately
Set `API_BASE` at the top of `static/app.js` to your backend URL and set the
`ALLOWED_ORIGINS` env var on the server to your frontend's domain.

## Settings (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `MAX_UPLOAD_MB` | 25 | Max file size |
| `MAX_PARALLEL_JOBS` | 2 | Conversions at once (each LibreOffice uses ~200–400 MB RAM) |
| `CONVERT_TIMEOUT` | 120 | Seconds before a conversion is stopped |
| `ALLOWED_ORIGINS` | `*` | CORS origins, comma-separated |
| `PORT` | 8000 | Port (Render/Cloud Run set this for you) |

## Getting "perfect" results

**Word → PDF**
- Fonts are everything. If a document uses a font the server doesn't have,
  LibreOffice swaps in a different one and lines/pages shift. The Dockerfile
  installs Microsoft core fonts (Arial, Times New Roman, Verdana…) plus
  metric-compatible clones of Calibri (Carlito) and Cambria (Caladea).
- Need a custom font (e.g. your school's)? Put the `.ttf` files in a `fonts/`
  folder and add to the Dockerfile:
  `COPY fonts/ /usr/share/fonts/truetype/custom/` then `RUN fc-cache -f`.
- Things LibreOffice may still render slightly differently: SmartArt, some
  WordArt, complex text boxes floating over images, very new Word features.

**PDF → Word**
- A PDF has no paragraphs — just characters at positions. The converter rebuilds
  paragraphs, tables, lists and images, which works very well for PDFs made from
  Word/Docs, and less well for designed PDFs (brochures, posters, multi-layer layouts).
- Scanned PDFs need OCR to become editable text. That's not included; a good
  next step would be `ocrmypdf` before conversion.

## Security built in
- File type checked by extension **and** file signature (renamed files are rejected)
- Size limit enforced while streaming the upload
- Each conversion runs in its own process with a timeout
- Each LibreOffice job gets its own profile (safe parallel jobs)
- All files deleted right after the response is sent
- Container runs as a non-root user
