#!/bin/bash
# One-command setup and run. Downloads about 3.6 GB of model weights on first run
# (GECToR roberta-base ~0.5 GB, CoEdIT-large ~3.1 GB) into the Hugging Face cache.
set -euo pipefail
cd "$(dirname "$0")"

# The GECToR package needs Python 3.11 or newer; macOS ships 3.9.
PY=""
for c in python3.13 python3.12 python3.11 python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3,11) else 1)'; then
    PY="$c"; break
  fi
done
if [ -z "$PY" ]; then
  echo "Need Python 3.11+. Install it with:  brew install python@3.12" >&2
  exit 1
fi
echo "Using $($PY --version)"

if [ ! -d .venv ]; then
  "$PY" -m venv .venv
fi
# shellcheck disable=SC1091
source .venv/bin/activate
pip install --quiet --upgrade pip
pip install --quiet torch "transformers>=4.49,<5" sentencepiece protobuf onnx onnxruntime \
  "gector @ git+https://github.com/gotutiyan/gector"

# GECToR needs Grammarly's verb table (Apache 2.0); fetched once.
if [ ! -f verb-form-vocab.txt ]; then
  curl -fsSL -o verb-form-vocab.txt https://github.com/grammarly/gector/raw/master/data/verb-form-vocab.txt
fi

python bakeoff.py "$@" 2> >(tee results-log.txt >&2)
echo
echo "Done. Send back results/results.md (and results-log.txt if anything failed)."
