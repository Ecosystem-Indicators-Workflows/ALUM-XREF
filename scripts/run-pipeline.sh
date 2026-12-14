#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

PYTHON="${PYTHON:-$PROJECT_ROOT/.venv/bin/python}"
R_SCRIPT="${R_SCRIPT:-Rscript}"
CHECKSUM_FILE="$PROJECT_ROOT/data/metadata/data-checksums.txt"
NSW_RASTER="$PROJECT_ROOT/data/source-data/EIW-XREF/id24398849/NSWPCT-xref-target.tiff"
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/alum-xref-pipeline.XXXXXX")"

cleanup() {
  rm -rf -- "$TEMP_DIR"
}
trap cleanup EXIT

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

command -v "$R_SCRIPT" >/dev/null 2>&1 || die "Rscript is required."
command -v gdalinfo >/dev/null 2>&1 || die "GDAL (gdalinfo) is required for the NSW workflow."
command -v gdalwarp >/dev/null 2>&1 || die "GDAL (gdalwarp) is required for the NSW workflow."
[[ -x "$PYTHON" ]] || die "Python environment not found at $PYTHON; create it and install requirements.txt."
"$PYTHON" -c 'import ipykernel, nbconvert, pyprojroot, requests' ||
  die "The project Python environment needs ipykernel, nbconvert, pyprojroot, and requests."

run_r_script() {
  local script="$1"
  printf '\n==> %s\n' "$script"
  "$R_SCRIPT" -e "source(\"$script\")"
}

refresh_checksums() {
  printf '\n==> Refreshing data checksums\n'
  "$PYTHON" - "$PROJECT_ROOT" "$CHECKSUM_FILE" <<'PY'
import hashlib
import sys
from pathlib import Path

root = Path(sys.argv[1]).resolve()
manifest = Path(sys.argv[2])
files = sorted(
    path
    for base in (root / "data" / "source-data", root / "results")
    if base.exists()
    for path in base.rglob("*")
    if path.is_file()
)

with manifest.open("w", encoding="utf-8", newline="\n") as output:
    for path in files:
        digest = hashlib.md5()
        with path.open("rb") as source:
            for block in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(block)
        output.write(f"{digest.hexdigest()}  {path.relative_to(root).as_posix()}\n")
PY
}

printf '==> Downloading and unpacking ALUM source data\n'
run_r_script "scripts/source-01-ALUM-data.R"

printf '\n==> Downloading the ALUM-IUCN crosswalk\n'
mkdir -p "$TEMP_DIR/kernels" "$TEMP_DIR/executed-notebook"
"$PYTHON" -m ipykernel install \
  --prefix "$TEMP_DIR/kernels" \
  --name alum-xref-pipeline \
  --display-name "ALUM-XREF pipeline" >/dev/null
JUPYTER_PATH="$TEMP_DIR/kernels/share/jupyter${JUPYTER_PATH:+:$JUPYTER_PATH}" \
  "$PYTHON" -m jupyter nbconvert \
    --to notebook \
    --execute \
    --ExecutePreprocessor.kernel_name=alum-xref-pipeline \
    --ExecutePreprocessor.timeout=600 \
    --output-dir "$TEMP_DIR/executed-notebook" \
    "scripts/source-02-NEAP-IUCN-layers.ipynb"

printf '\n==> Downloading the configured state source data\n'
run_r_script "scripts/source-03-state-and-territories.R"

if [[ ! -f "$NSW_RASTER" ]]; then
  die "Expected NSW raster not found at $NSW_RASTER. Check the Zenodo concept ID and downloader output."
fi

refresh_checksums

printf '\n==> Creating the ALUM overlay\n'
run_r_script "scripts/workflow-01-overlay-layer.R"

printf '\n==> Aligning the NSW and ALUM rasters\n'
bash "scripts/workflow-03-NSW-layer.sh"

printf '\n==> Creating the NSW extant layer\n'
run_r_script "scripts/workflow-03-NSW-layer.R"

refresh_checksums

printf '\n==> Writing NSW dataset metadata\n'
run_r_script "scripts/metadata-03-NSW-layer.R"

printf '\nPipeline completed successfully.\n'
