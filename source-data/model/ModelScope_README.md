# CTranslate2-LF models: OPUS-MT en-zh / zh-en (CTranslate2 int8)

This repository hosts the two local translation models downloaded by the CTranslate2-LF project (CTranslate2 inference service exposed through LingoFuse to Pascal clients). The models are CTranslate2 conversions of the OPUS-MT Marian models, published here as a China-friendly ModelScope mirror.

Repository layout: `opus-mt-en-zh/` holds the English-to-Chinese model and `opus-mt-zh-en/` holds the Chinese-to-English model. Each directory contains eight files: `model.bin`, `config.json`, `generation_config.json`, `shared_vocabulary.json`, `vocab.json`, `source.spm`, `target.spm` and `tokenizer_config.json`. Root `SHA256SUMS.txt` records the SHA-256 digest of all sixteen files.

Source and license: `opus-mt-en-zh` is converted from `gaudi/opus-mt-en-zh-ctranslate2` (OPUS-MT en-zh, Apache-2.0); `opus-mt-zh-en` is converted from `gaudi/opus-mt-zh-en-ctranslate2` (OPUS-MT zh-en, CC-BY-4.0). The upstream OPUS-MT models were released by the University of Helsinki NLP group. Keep the upstream model licenses and attribution when redistributing these files.

Usage: run the CTranslate2-LF downloader (`python download_models.py`, default source ModelScope) to fetch both model directories into the local model cache, or point the service to them with `--models <dir>` / `CT2LF_MODELS`. This model repository contains weights and checksums only; no source code, credentials or API tokens.
