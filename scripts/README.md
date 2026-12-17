# README - `./scripts`

`./scripts` is where all code scripts, regardless of language (e.g. R, python), are to be stored.

## Python environment

In the project root we create and activate the environment:

```sh
python3 -m venv .venv
source .venv/bin/activate
```

We then upgrade the `pip` tool and install the packages required for the scripts

```sh
pip install --upgrade pip
pip install pyprojroot
pip install jupyterlab
```

Once these steps are completed we save the requirements file. This file can be used to replicate the installation of all components.

```sh
pip freeze > requirements.txt

```

And now install from requirements in another computer

```sh
pip install -r requirements.txt
```

## Execution order and run instructions

Run commands from the repository root with the repository open as the Positron
project/workspace. The R scripts use `here` for project-relative paths.

To run the documented ALUM and NSW workflows from a shell, use
`bash scripts/run-pipeline.sh` from any directory. It requires the project
`.venv` with the packages in `requirements.txt` plus `ipykernel`, `Rscript`
with the packages used by the R scripts, GDAL command-line tools, internet
access, and `ZENODO_TOKEN` in `~/.Renviron`. The runner executes the crosswalk
notebook without modifying it and refreshes the checksum manifest recursively
for files under `data/source-data/` and `results/`.

### ALUM overlay

1. **Download the ALUM source data** by running `source("scripts/source-01-ALUM-data.R")`
   in the R console. This downloads and unpacks the ALUM V8 data under
   `data/source-data/`. The script downloads the archive each time it runs.
2. **Download the crosswalk** by executing `scripts/source-02-NEAP-IUCN-layers.ipynb`,
   selecting the project `.venv` as its Python kernel, and then `jupyter execute scripts/source-02-NEAP-IUCN-layers.ipynb` or running the cells in a jupyter lab session. The notebook saves
   `Crosswalks/ALUM-IUCNGET.xlsx` under `data/source-data/`. Its Python environment
   needs `pyprojroot`, `requests`, and `ipykernel` in addition to the packages
   installed above; install any missing packages with
   `python -m pip install requests ipykernel` while the `.venv` is active.
3. **Prepare the checksum file** at `data/metadata/data-checksums.txt` before
   running the overlay. `workflow-01-overlay-layer.R` checks its input files
   against this manifest and stops if they are missing or do not match.
   `00_md5sum_checks.sh` generates the manifest, but it uses the GNU `md5sum`
   command (not included by default on macOS); ensure that command is available
   before running `bash scripts/00_md5sum_checks.sh`.
4. **Create the ALUM overlay** by running
   `source("scripts/workflow-01-overlay-layer.R")`. It writes the tables, style
   files, and raster to `results/output1-landuse-overlay/`.

`functions.R` contains helpers used by the workflows; it is sourced by the R
workflows and is not a standalone step. `csiro/encodeID.py` is imported by the
notebook; `csiro/useEncodeID.py` is an example, not a workflow step.

### NSW extant layer (additional workflow)

1. **Download the NSW/territory source files** by running
   `source("scripts/source-03-state-and-territories.R")`. This requires
   `ZENODO_TOKEN` in `~/.Renviron` and the `zen4R`, `httr`, and `here` R packages.
   The script downloads files into `data/source-data/EIW-XREF/`.
2. **Prepare aligned rasters** with `bash scripts/workflow-03-NSW-layer.sh`.
   This also requires GDAL command-line tools. Before running it, verify that its
   expected NSW raster exists at
   `data/source-data/EIW-XREF/id24398849/NSWPCT-xref-target.tiff` and that the
   ALUM output from the previous workflow exists. The source-download script
   chooses its subfolder from the Zenodo concept ID, so that folder may need to
   be reconciled with the shell script's hard-coded `id24398849` path.
3. **Create the NSW extant raster and lookup/style files** by running
   `source("scripts/workflow-03-NSW-layer.R")`. It writes to
   `results/output2-NSW-extant/`.
4. **Write dataset metadata** by running
   `source("scripts/metadata-03-NSW-layer.R")` after the output files exist and
   the checksum manifest includes their current checksums. It reads
   `results/template-zenodo.json` and `results/template-datapackage.json`, then
   writes the metadata JSON files into `results/output2-NSW-extant/`.

The shell step writes aligned rasters to
`results/preliminaries/NSWPCT-xref-target.tiff` and
`results/preliminaries/ALUM-xref-target-NSW.tiff`, which are the inputs read by
`workflow-03-NSW-layer.R`. The shell script's optional final combine command
remains commented out; the R workflow performs that combination.
`metadata-03-NSW-layer.R` checks the final output files against the checksum
manifest, so refresh that manifest after generating or changing those files.

## R dependencies

If you the following error `Error in library(geco) : there is no package called ‘geco’`, start an R session and install the development version of `geco` from GitHub:

```
pak::pak("Global-Ecosystems-Atlas/geco")
```