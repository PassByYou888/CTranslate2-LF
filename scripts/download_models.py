#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Download the CTranslate2-LF OPUS-MT models (en-zh and zh-en).

Default source is the project's own public ModelScope repository
``PassByYou888/ctranslate2-lf-models`` (revision ``master``), which is fast
from mainland China.  ``--source hf`` switches to the upstream HuggingFace
conversion repositories through ``hf-mirror.com``; the default source can also
be set with ``CT2LF_MODEL_SOURCE=modelscope|hf``.

Features
--------
* stdlib only (Python 3.8+), no modelscope/huggingface package required; when the optional ``certifi`` package is installed it is used for HTTPS CA verification (helps hf-mirror on some Windows Python builds);
* HTTP Range resume with ``.part`` temporary files and 3 attempts per file;
* local complete files are skipped without any network access;
* ``--check`` verifies file completeness, sizes and embedded SHA-256 values
  offline (exit 0 = ready, exit 1 = missing/corrupt);
* cache root override: ``--dest DIR`` or environment ``CT2LF_MODELS``;
* optional ``--force`` re-download, ``--model en-zh|zh-en|all`` filter;
* when run by ``ct2_lf_service`` at first start it fills missing models only.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

MS_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) ct2lf-download/1.0"
MS_REPO = os.environ.get("CT2LF_MODEL_REPO", "PassByYou888/ctranslate2-lf-models")
MS_REVISION = os.environ.get("CT2LF_MODEL_REVISION", "master")
MS_ENDPOINT = (
    "https://www.modelscope.cn/api/v1/models/{repo}/repo"
    "?Revision={revision}&FilePath={path}"
)
HF_ENDPOINT = os.environ.get("CT2LF_HF_ENDPOINT", "https://hf-mirror.com").rstrip("/")
HF_URL = "{endpoint}/{repo}/resolve/main/{path}"
CHUNK = 1 << 20


def _make_ssl_context():
    try:
        import certifi  # optional; improves CA verification on Windows Python builds
        return ssl.create_default_context(cafile=certifi.where())
    except Exception:  # noqa: BLE001
        return ssl.create_default_context()


SSL_CONTEXT = _make_ssl_context()

# Embedded manifest: size and SHA-256 of every file as served by
# PassByYou888/ctranslate2-lf-models.  Do not edit by hand without updating
# the ModelScope repository's SHA256SUMS.txt as well.
MODELS = {
    "opus-mt-en-zh": {
        "direction": "en-zh",
        "hf_repo": "gaudi/opus-mt-en-zh-ctranslate2",
        "license": "Apache-2.0",
        "files": {
            "model.bin": (155502615, "f24c2bb82368f7de0196882de1d8b644d2aa54ae2439c3142f263de8a64ea2a9"),
            "config.json": (215, "ce02c0c0d02f285d2ff34c80b0867ccb5c4a3b250a275e6d1d2884f5499a6e46"),
            "generation_config.json": (293, "837839ed0534a27084f9b980fc33f47729052dd89cb26cca7ac830765ed30e49"),
            "shared_vocabulary.json": (1303887, "37314a6abb25ed8f8497498aeeb31fcea98de892bf00ff7c2e8c966b26fe0b82"),
            "source.spm": (806435, "5775ddc9e3ff2fae91554da56468ad35ff56edaba870fea74447bc7234bfdaa8"),
            "target.spm": (804600, "81dc94efa84e4025ef38d25d5d07429fe41e3eb29d44003f1db6fe98487b0052"),
            "tokenizer_config.json": (44, "5df181fba586b7cb37d429c13c4f96cb43fb11de7bb6489733d9eded32418179"),
            "vocab.json": (1617791, "f1832ca38f7aa158b9a944ff583e4901e6b37d9d4ad9241f03838e636e9cfb03"),
        },
    },
    "opus-mt-zh-en": {
        "direction": "zh-en",
        "hf_repo": "gaudi/opus-mt-zh-en-ctranslate2",
        "license": "CC-BY-4.0",
        "files": {
            "model.bin": (155502615, "a188bc45bce24635a1eb0cc42ad0b43afdad806b86af9beb3065bba11f3b212c"),
            "config.json": (215, "ce02c0c0d02f285d2ff34c80b0867ccb5c4a3b250a275e6d1d2884f5499a6e46"),
            "generation_config.json": (293, "81f06422302b9f4666f20c6f20f43b904e38ccce9326a208f82ff97c2c9699e5"),
            "shared_vocabulary.json": (1303998, "acbf13516c56af2bb78ebdb770c2e4648fd8232ddd17af75298119cbfa7ee33d"),
            "source.spm": (804677, "e27a3a1b539f4959ec72ea60e453f49156289f95d4e6000b29332efc45616203"),
            "target.spm": (806530, "6a881f4717cd7265f53fea54fd3dc689c767c05338fac7a4590f3088cb2d7855"),
            "tokenizer_config.json": (44, "53cc7a6f05224f287476af4798d96b1b85da2edae60257e58633f092c7b5b823"),
            "vocab.json": (1617902, "c0f79ee4c413ccb24cd808a0c727eec85b2130f23c82802cc1caeb07b5f0d458"),
        },
    },
}

MODEL_FILTER = {
    "all": ["opus-mt-en-zh", "opus-mt-zh-en"],
    "en-zh": ["opus-mt-en-zh"],
    "zh-en": ["opus-mt-zh-en"],
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(CHUNK), b""):
            h.update(block)
    return h.hexdigest()


def is_valid(path: Path, size: int, sha: str) -> bool:
    try:
        if not path.is_file() or path.stat().st_size != size:
            return False
        return sha256_file(path) == sha
    except OSError:
        return False


def remote_url(source: str, model: str, name: str) -> str:
    if source == "hf":
        repo = MODELS[model]["hf_repo"]
        return HF_URL.format(endpoint=HF_ENDPOINT, repo=repo, path=urllib.parse.quote(name))
    rel = model + "/" + name
    return MS_ENDPOINT.format(
        repo=MS_REPO,
        revision=urllib.parse.quote(MS_REVISION, safe=""),
        path=urllib.parse.quote(rel, safe=""),
    )


def download_one(url: str, dest: Path, size: int, sha: str, label: str, force: bool = False) -> bool:
    if not force and is_valid(dest, size, sha):
        print("    [skip] %s (local file valid)" % label)
        return True
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    if force:
        for p in (dest, part):
            if p.exists():
                p.unlink()
        print("    [force] %s" % label)
    elif dest.exists() and dest.stat().st_size == size and not is_valid(dest, size, sha):
        print("    [corrupt] %s -> re-download" % label)
        dest.unlink()

    last_reason = ""
    for attempt in range(1, 4):
        have = part.stat().st_size if part.is_file() else 0
        if have > size:
            part.unlink()
            have = 0
        if have == size:
            if is_valid(part, size, sha):
                os.replace(part, dest)
                print("    [ok] %s (resumed .part verified)" % label)
                return True
            part.unlink()
            have = 0
        req = urllib.request.Request(url)
        req.add_header("User-Agent", MS_UA)
        if have > 0:
            req.add_header("Range", "bytes=%d-" % have)
        try:
            with urllib.request.urlopen(req, timeout=90, context=SSL_CONTEXT) as resp, \
                    open(part, "ab" if (have > 0 and resp.status == 206) else "wb") as out:
                if have > 0 and resp.status != 206:
                    print("    [range ignored] %s -> restart from byte 0" % label)
                while True:
                    block = resp.read(CHUNK)
                    if not block:
                        break
                    out.write(block)
        except urllib.error.HTTPError as exc:
            last_reason = "HTTP %s" % exc.code
            print("    [error] %s: %s (attempt %d/3)" % (label, last_reason, attempt))
            if exc.code in (401, 403, 404):
                return False
        except Exception as exc:  # noqa: BLE001 - network errors are retried
            last_reason = "%s: %s" % (type(exc).__name__, exc)
            print("    [error] %s: %s (attempt %d/3)" % (label, last_reason, attempt))
        if part.is_file() and part.stat().st_size == size:
            if is_valid(part, size, sha):
                os.replace(part, dest)
                print("    [ok] %s" % label)
                return True
            last_reason = "SHA-256 mismatch after download"
            print("    [error] %s: %s (attempt %d/3)" % (label, last_reason, attempt))
            part.unlink()
        elif part.is_file():
            last_reason = "incomplete (%d/%d bytes)" % (part.stat().st_size, size)
            print("    [warn] %s: %s, will resume (attempt %d/3)" % (label, last_reason, attempt))
        if attempt < 3:
            time.sleep(1.0 * attempt)
    print("    [error] giving up on %s (%s; partial kept as .part)" % (label, last_reason))
    return False


def find_root(arg_dest: str | None) -> Path:
    if arg_dest:
        return Path(arg_dest).resolve()
    env = os.environ.get("CT2LF_MODELS")
    if env:
        return Path(env).resolve()
    base = Path(__file__).resolve().parent.parent
    # Extracted release package: <root>/scripts/download_models.py plus
    # <root>/cpu, <root>/gpu (or ct2_lf_service.exe); models belong in <root>/models.
    if (base / "cpu").is_dir() or (base / "gpu").is_dir() or (base / "ct2_lf_service.exe").is_file():
        return base / "models"
    # Source checkout: models default to <repo>/deploy/models.
    return base / "deploy" / "models"


def write_local_manifest(root: Path, model_names: list[str]) -> None:
    lines = []
    for model in model_names:
        for name, (_, sha) in MODELS[model]["files"].items():
            lines.append("%s  %s/%s" % (sha, model, name))
    try:
        root.mkdir(parents=True, exist_ok=True)
        (root / "SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="ascii")
    except OSError:
        pass


def do_check(root: Path, model_names: list[str]) -> int:
    all_ok = True
    for model in model_names:
        bad = []
        for name, (size, sha) in MODELS[model]["files"].items():
            p = root / model / name
            if not p.is_file():
                bad.append(name + ":missing")
            elif p.stat().st_size != size:
                bad.append("%s:size=%d!=%d" % (name, p.stat().st_size, size))
            elif sha256_file(p) != sha:
                bad.append(name + ":sha256-mismatch")
        if bad:
            all_ok = False
            print("[not ready] %-16s %s" % (model, ", ".join(bad)))
        else:
            print("[ready]     %-16s %s" % (model, root / model))
    print("[check] root=%s result=%s" % (root, "READY" if all_ok else "NOT_READY"))
    return 0 if all_ok else 1


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--model", choices=sorted(MODEL_FILTER), default="all",
                   help="which model group to process (default all)")
    p.add_argument("--target", choices=["service", "all"], default="all",
                   help="engine target (only 'service' exists today; 'all' = same, default)")
    p.add_argument("--source", choices=["modelscope", "hf"],
                   default=os.environ.get("CT2LF_MODEL_SOURCE", "modelscope"),
                   help="modelscope = PassByYou888/ctranslate2-lf-models (default, China-friendly); "
                        "hf = upstream via hf-mirror.com")
    p.add_argument("--dest", default=None,
                   help="model cache root (default: CT2LF_MODELS env, else <repo>/deploy/models "
                        "in a source checkout, or <package>/models in an extracted release)")
    p.add_argument("--check", action="store_true",
                   help="verify local files, sizes and SHA-256 offline; exit 0 only when all ready")
    p.add_argument("--force", action="store_true", help="re-download even if local files are valid")
    a = p.parse_args(argv)
    model_names = MODEL_FILTER[a.model]
    root = find_root(a.dest)

    if a.check:
        if a.model == "all":
            return do_check(root, model_names)
        return do_check(root, model_names)

    print("[ct2lf-download] root=%s source=%s models=%s" % (root, a.source, ",".join(model_names)))
    ok = True
    downloaded_any = False
    for model in model_names:
        info = MODELS[model]
        if a.source == "modelscope":
            src_desc = MS_REPO + "@" + MS_REVISION
        else:
            src_desc = info["hf_repo"] + "@main (" + HF_ENDPOINT + ")"
        print("[%s] %s  <-  %s" % (model, info["direction"], src_desc))
        for name, (size, sha) in info["files"].items():
            dest = root / model / name
            url = remote_url(a.source, model, name)
            if not download_one(url, dest, size, sha, model + "/" + name, force=a.force):
                ok = False
                break
            downloaded_any = True
        if not ok:
            break
    if ok:
        write_local_manifest(root, model_names)
        print("[ct2lf-download] all requested models ready at %s" % root)
        return 0
    print("[ct2lf-download] FAILED; run again to resume from .part files")
    return 1


if __name__ == "__main__":
    sys.exit(main())