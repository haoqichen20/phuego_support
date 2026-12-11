# Changelog

## 2.0.0 - 2026-12-11

The pipeline was rewritten for Nextflow 26.04: strict syntax, typed processes and workflow outputs.

### Added

- **simona engine (default).** It computes gic, resnikbma and consensus as for support_data_045, and reproduces the 045 values exactly. Each term matrix is computed once, so it is much faster than running simona per protein pair.
- **`support_data_045` profile** and the GO annotation table that 045 was built from (`assets/`), so 045 can be rebuilt exactly.
- **`support_data_03` profile** for the mouse dataset, with its GO annotation table and static files (GO, KEGG and Reactome gene sets, kinases, receptors and transcription factors). `scripts/build_static_files.py` builds the gene sets and kinase list for a species.
- **Optional network build** from IntAct (miscore cutoff), OmniPath enzyme-substrate interactions and Swiss-Prot. It runs when `--network` is not given.
- **Other species** (`--taxon`): the OmniPath and UniProt downloads follow the taxon; the GO annotation and static files are required for species other than human. `--reviewed_only false` keeps unreviewed proteins.
- **`--random_networks`**, to weight existing random networks instead of drawing new ones.
- **Seeded random networks** (`--random_seed`): network *i* is drawn with seed + *i*.
- **phuEGO's file formats:**
  - an `e1 e2 <ss>_sim` header on the similarity rows;
  - `protein <ss>` / `mean|std` in the mean/std file;
  - the static files copied into `support_data`.
- **Parameter schema** (`nextflow_schema.json`, validated with nf-schema).
- **Test profiles** (`test`, `test_sml`, `test_build`) and nf-test tests.
- **Pinned containers** from Seqera Containers.

### Changed

- **Default edge weights:**
  - normalised by node degree, not strength;
  - zero similarities kept, not replaced by min/10.

  The original behaviour is available through `--edge_weight_normalisation strength --zero_similarity_fill min_over_10`.
- **SML engine** (`--semsim_engine sml`):
  - it computes all protein pairs in chunks, not one task per protein;
  - the separate edge-pair run is gone, since all pairs already cover every edge.
- **Defaults:**
  - GO and GOA default to release 2025-07-22;
  - GOA human replaces the 29 GB `goa_uniprot_all`.

### Removed

- The `go.obo` and `goa_uniprot_all` downloads hardcoded into the processes. These are now the `--go_obo` and `--go_annotation` parameters.
