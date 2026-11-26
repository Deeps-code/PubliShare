# PubliShare converter API (Word ⇄ PDF)

The converter behind the **Convert** tab on https://publishare.web.app
(and the "Convert" action on files in document folders):

- **Word → PDF** with LibreOffice (headless) + Microsoft-compatible fonts
- **PDF → Word** with [pdf2docx](https://github.com/ArtifexSoftware/pdf2docx)

API only — it doesn't serve any web pages.

| Endpoint | What it does |
|---|---|
| `POST /api/word-to-pdf` | Form field `file` = `.docx`, `.doc`, `.odt` or `.rtf`. Returns the `.pdf`. |
| `POST /api/pdf-to-word` | Form field `file` = a `.pdf`. Returns the `.docx`. |
| `GET /api/health` | `{"ok": true, "max_mb": 25}` |

The converted file's name is in `Content-Disposition`. Errors come back as
`{"error": "..."}`.

**Fonts matter for Word → PDF.** The Dockerfile installs Microsoft core
fonts (Arial, Times New Roman, …), Carlito/Caladea (same metrics as
Calibri/Cambria), Liberation, DejaVu and Noto. A document using another
font gets a similar-looking substitute; to add a font, put its `.ttf` files
in a `fonts/` folder and add `COPY fonts/ /usr/share/fonts/truetype/custom/`
+ `RUN fc-cache -f` to the Dockerfile.

**Layout repairs** (`app/docx_fixes.py`). Files made by PDF → Word
converters often lay out differently in LibreOffice than in Word: side-by-side
areas become two-column sections with "next column" breaks (LibreOffice starts
a new page instead), table grids are page-wide while their cells are narrow,
and sizes are written as decimals. The API fixes these, without changing what
the document means, after every PDF → Word conversion and before every
.docx → PDF conversion. Regression samples are in `test-files/`
(`real.pdf` → `real_roundtrip.docx` used to come out as 3 pages; now 1).

Built-in safety: file extension **and** file signature checked,
size limit enforced while the upload streams in, each conversion runs in
its own process with a timeout, temp files deleted right after the
response (or straight away on errors), runs as a non-root user.

## Settings (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `ALLOWED_ORIGINS` | `https://publishare.web.app` | Sites allowed to call the API from a browser (comma-separated) |
| `MAX_UPLOAD_MB` | `25` | Max PDF size |
| `CONVERT_TIMEOUT` | `55` | Seconds before a conversion is stopped. Keep it under 60: Firebase Hosting gives up on Cloud Run requests after 60 s. |
| `MAX_PARALLEL_JOBS` | `2` | Conversions at once per instance |
| `PORT` | `8000` | Port (Cloud Run sets this itself) |

If you change `MAX_UPLOAD_MB`, also change `kConverterMaxUploadMb` in
`lib/features/convert/converter_api_config.dart`.

## Run locally

Needs Python 3.10+.

```powershell
cd converter-api
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
$env:ALLOWED_ORIGINS = "http://localhost:5000"
.\.venv\Scripts\python.exe -m uvicorn app.main:app --reload
```

Check it: http://localhost:8000/api/health — API docs: http://localhost:8000/api/docs

Then run the site against it, in another terminal from the project root:

```powershell
flutter run -d chrome --web-port 5000 --dart-define=CONVERTER_API=http://localhost:8000
```

Quick test without the site:

```powershell
curl.exe -F "file=@test-files/sample2.pdf" http://localhost:8000/api/pdf-to-word -o out.docx
```

## Deploy to Google Cloud Run (with Firebase Hosting)

The site calls `/api/...` on its own domain. `firebase.json` forwards
`/api/**` to a Cloud Run service named **`converter-api`** in
**`asia-southeast1`** (Singapore). Deploy the service **before** deploying
Hosting — Firebase refuses a rewrite to a service that doesn't exist yet.

### One-time setup

1. **Turn on the Blaze plan** for Firebase project `sample-ef4ef`:
   Firebase console → ⚙ Project settings → Usage and billing → Modify plan.
   Cloud Run has a free monthly allowance; light use usually costs nothing,
   but a billing account is required. Tip: set a budget alert in Google
   Cloud console → Billing → Budgets & alerts.
2. **Install the Google Cloud CLI**: https://cloud.google.com/sdk/docs/install
   (Windows installer), then open a new terminal.
3. **Log in and pick the project**:
   ```powershell
   gcloud auth login
   gcloud config set project sample-ef4ef
   ```
4. **Enable the services** Cloud Run needs to build and run the container:
   ```powershell
   gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com
   ```

### Deploy (and every time you change the backend)

From the `converter-api` folder:

```powershell
gcloud run deploy converter-api --source . --region asia-southeast1 --allow-unauthenticated --memory 2Gi --cpu 1 --timeout 60 --concurrency 4 --max-instances 3 --set-env-vars "ALLOWED_ORIGINS=https://publishare.web.app,CONVERT_TIMEOUT=55,MAX_UPLOAD_MB=25"
```

- `--source .` builds the Dockerfile in the cloud — no Docker needed on
  your computer. If asked to create an Artifact Registry repository, say yes.
- `--allow-unauthenticated` lets the website reach it.
- `--max-instances 3` caps how many copies can run, which caps cost.
- It prints a `Service URL` like `https://converter-api-xxxxx.a.run.app`.

Check it:

```powershell
curl.exe https://converter-api-xxxxx.a.run.app/api/health
```

### Deploy the site

From the project root:

```powershell
flutter build web
firebase deploy --only hosting
```

Then check the rewrite: https://publishare.web.app/api/health should show
`{"ok":true,"max_mb":25}`. Open the **Convert** tab and convert a PDF.

### Good to know

- **Image cleanup is automatic**: `cleanup-policy.json` (already applied to
  the `cloud-run-source-deploy` repository) keeps only the 2 newest backend
  images, so storage stays around the free 0.5 GB. To re-apply it:
  `gcloud artifacts repositories set-cleanup-policies cloud-run-source-deploy --location asia-southeast1 --policy cleanup-policy.json --no-dry-run`
- **Build permission**: the build account
  (`340353837436-compute@developer.gserviceaccount.com`) needs the
  **Cloud Run Builder** role. It has it already.

- **First request after a quiet spell is slower** (a few seconds) while
  Cloud Run starts the container. Add `--min-instances 1` to avoid that, but
  it costs money even when idle.
- **60-second limit**: Firebase Hosting stops waiting for Cloud Run after
  60 s, so very large or complex PDFs may fail with "took too long".
- **Logs**: Google Cloud console → Cloud Run → converter-api → Logs.
