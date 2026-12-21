#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Unified model download entry for CTranslate2-LF.

Thin wrapper around scripts/download_models.py.  Default source is the
project's ModelScope repository PassByYou888/ctranslate2-lf-models; all
flags (--check, --dest, --source, --model, --force) are forwarded unchanged.
"""
from __future__ import annotations

import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "scripts", "download_models.py")


def main(argv=None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if not os.path.isfile(SCRIPT):
        sys.stderr.write("[download_models] missing %s\n" % SCRIPT)
        return 2
    return subprocess.call([sys.executable, SCRIPT] + args)


if __name__ == "__main__":
    sys.exit(main())