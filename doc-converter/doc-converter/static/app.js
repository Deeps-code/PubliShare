// If you host the frontend separately (e.g. Firebase Hosting / GitHub Pages),
// set this to your backend URL, e.g. "https://docswap-api.onrender.com".
const API_BASE = "";

const MODES = {
  "word-to-pdf": {
    endpoint: "/api/word-to-pdf",
    accept: ".docx,.doc,.odt,.rtf",
    label: "Word file",
    types: ".docx .doc .odt .rtf",
    inBadge: "DOCX", outBadge: "PDF",
    outClass: "pdf",
  },
  "pdf-to-word": {
    endpoint: "/api/pdf-to-word",
    accept: ".pdf",
    label: "PDF file",
    types: ".pdf",
    inBadge: "PDF", outBadge: "DOCX",
    outClass: "",
  },
};

let mode = "word-to-pdf";
let maxMb = 25;
let lastUrl = null;
let xhr = null;

const $ = (id) => document.getElementById(id);
const drop = $("drop"), input = $("file"), status = $("status"), error = $("error");
const bar = $("bar"), fileName = $("file-name"), fileSub = $("file-sub"), badge = $("file-badge");
const download = $("download"), again = $("again");

fetch(API_BASE + "/api/health")
  .then((r) => r.json())
  .then((d) => { maxMb = d.max_mb || maxMb; $("max").textContent = maxMb; })
  .catch(() => {});

function setMode(m) {
  if (xhr) return; // don't switch mid-conversion
  mode = m;
  document.querySelectorAll(".mode").forEach((b) => {
    const on = b.dataset.mode === m;
    b.classList.toggle("active", on);
    b.setAttribute("aria-selected", on);
  });
  const cfg = MODES[m];
  input.accept = cfg.accept;
  $("accept-label").textContent = cfg.label;
  $("types").textContent = cfg.types;
  reset();
}

function reset() {
  if (lastUrl) URL.revokeObjectURL(lastUrl);
  lastUrl = null;
  status.hidden = true;
  error.hidden = true;
  drop.hidden = false;
  download.hidden = true;
  again.hidden = true;
  bar.className = "bar-fill";
  bar.style.width = "0";
  input.value = "";
}

function showError(msg) {
  error.textContent = msg;
  error.hidden = false;
  status.hidden = true;
  drop.hidden = false;
  input.value = "";
}

function fmtSize(b) {
  return b < 1024 * 1024 ? `${(b / 1024).toFixed(0)} KB` : `${(b / 1024 / 1024).toFixed(1)} MB`;
}

function filenameFrom(header, fallback) {
  if (!header) return fallback;
  const star = /filename\*=UTF-8''([^;]+)/i.exec(header);
  if (star) return decodeURIComponent(star[1]);
  const plain = /filename="?([^";]+)"?/i.exec(header);
  return plain ? plain[1] : fallback;
}

function start(file) {
  if (!file) return;
  const cfg = MODES[mode];
  const ext = "." + file.name.split(".").pop().toLowerCase();

  // Auto-switch mode if the user dropped the "other" type
  if (!cfg.accept.split(",").includes(ext)) {
    const other = Object.entries(MODES).find(([, c]) => c.accept.split(",").includes(ext));
    if (other) { setMode(other[0]); return start(file); }
    return showError(`Unsupported file type. Use ${cfg.types}`);
  }
  if (file.size > maxMb * 1024 * 1024) return showError(`File is larger than ${maxMb} MB.`);

  error.hidden = true;
  drop.hidden = true;
  status.hidden = false;
  fileName.textContent = file.name;
  fileSub.textContent = `${fmtSize(file.size)} · Uploading…`;
  badge.textContent = cfg.inBadge;
  badge.className = "file-badge" + (cfg.inBadge === "PDF" ? " pdf" : "");
  bar.className = "bar-fill";
  bar.style.width = "0";

  const form = new FormData();
  form.append("file", file);

  xhr = new XMLHttpRequest();
  xhr.open("POST", API_BASE + cfg.endpoint);
  xhr.responseType = "blob";

  xhr.upload.onprogress = (e) => {
    if (e.lengthComputable) bar.style.width = `${(e.loaded / e.total) * 100}%`;
  };
  xhr.upload.onload = () => {
    fileSub.textContent = `${fmtSize(file.size)} · Converting…`;
    bar.style.width = "";
    bar.className = "bar-fill indeterminate";
  };
  xhr.onerror = () => { xhr = null; showError("Network error. Check your connection and try again."); };
  xhr.onload = async () => {
    const req = xhr; xhr = null;
    if (req.status !== 200) {
      let msg = "Conversion failed.";
      try { msg = JSON.parse(await req.response.text()).error || msg; } catch {}
      return showError(msg);
    }
    const base = file.name.replace(/\.[^.]+$/, "");
    const outName = filenameFrom(
      req.getResponseHeader("Content-Disposition"),
      base + (cfg.outBadge === "PDF" ? ".pdf" : ".docx")
    );
    lastUrl = URL.createObjectURL(req.response);
    download.href = lastUrl;
    download.download = outName;
    download.textContent = `Download ${cfg.outBadge}`;
    download.hidden = false;
    again.hidden = false;
    fileName.textContent = outName;
    fileSub.textContent = `${fmtSize(req.response.size)} · Ready`;
    badge.textContent = cfg.outBadge;
    badge.className = "file-badge " + cfg.outClass;
    bar.className = "bar-fill done";
  };
  xhr.send(form);
}

document.querySelectorAll(".mode").forEach((b) => b.addEventListener("click", () => setMode(b.dataset.mode)));
input.addEventListener("change", () => start(input.files[0]));
again.addEventListener("click", reset);
drop.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); input.click(); } });

["dragenter", "dragover"].forEach((ev) =>
  drop.addEventListener(ev, (e) => { e.preventDefault(); drop.classList.add("over"); })
);
["dragleave", "drop"].forEach((ev) =>
  drop.addEventListener(ev, (e) => { e.preventDefault(); drop.classList.remove("over"); })
);
drop.addEventListener("drop", (e) => { e.stopPropagation(); if (!xhr) start(e.dataTransfer.files[0]); });
// Allow dropping anywhere on the page
window.addEventListener("dragover", (e) => e.preventDefault());
window.addEventListener("drop", (e) => { e.preventDefault(); if (!xhr) start(e.dataTransfer.files[0]); });

setMode(mode);
