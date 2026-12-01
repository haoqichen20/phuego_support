# phuego_support v2: planning document

This file follows the `build-nextflow-pipeline` planning phases. It records how the pipeline is designed and why.

## Goal

Build the support data that phuEGO reads (`support_data/`). This includes:

- the reference network;
- 1,000 degree-preserving random networks;
- per-protein semantic similarity rows;
- per-protein mean and standard deviation;
- edge weights for every network.

The pipeline has to do two things:

1. **Recreate support_data_045 exactly** when given its inputs.
   - **Network:** the 045 network and its random networks come from the phuego2 IntAct build.
   - **Similarities:** Thodoris Koutsandreas's simona scripts (`semantics/src/01–23`).
2. **Build a new dataset** from public data, or from the user's own network or GO annotation.

## Source material

| Source | What it does | Status |
|---|---|---|
| `haoqichen20/phuego_support` (this repository, 2024) | SML toolkit gic for all pairs and for edge pairs; min/10 zero fill; strength normalisation | Ported as the `sml` engine |
| Thodoris's `semantics/src/01–07` (R/simona) | GO DAG plus Swiss-Prot annotation; most specific terms per protein; 6 BMA measures plus gic; consensus mean | Reimplemented as the `simona` engine (vectorised; same formulas) |
| Thodoris's `semantics/src/09–13, 20–23` (Python) | Per-protein sim files, reference and random network weights, mean/std | Reimplemented in `write_network_weights.py` / `protein_similarity.py` |
| Reconstruction of the 045 network (phuEGO docs, `support_data.rst`) | IntAct micluster with miscore ≥ 0.45, plus OmniPath enzsub, reviewed proteins, largest connected component | `build_network.py` (optional step) |

**Audit (blockers):**

- Thodoris's annotation table (`swissprot_ids_go_annotation.tsv`) is gone. His `go_dag.rds` and `gene_annotations.rds` hold the same information, so the pipeline accepts them through `--go_dag_rds` / `--gene_annotations_rds`. They aren't public, so they aren't bundled.
- The 045 network was built by a script that isn't available. The build step reproduces 97% of its edges, so exact recreation uses `--network` together with `--random_networks`.

## Data flow

1. **Reference network**: `--network`, or `BUILD_REFERENCE_NETWORK`. This step establishes a single undirected, simple, connected network of UniProt accessions.
2. **Random networks**: `--random_networks`, or `GENERATE_RANDOM_NETWORKS`. These are the null model for phuEGO's propagation. The generator keeps the degree sequence, requires each network to be connected, and is seeded.
3. **GO annotations**: `--go_dag_rds` plus `--gene_annotations_rds`, or `PREPARE_GO_ANNOTATIONS`. This step produces the annotated DAG and each protein's most specific GO terms, which every similarity measure uses.
4. **Term similarity** (`simona` engine): `COMPUTE_TERM_SIMILARITY`, one task per term measure. It computes each term × term matrix once, instead of once per protein pair.
5. **Protein similarity**:
   - `simona` engine: `COMPUTE_PROTEIN_SIMILARITY`, over protein chunks. It writes the per-protein rows for gic, resnikbma and consensus, plus mean|std.
   - `sml` engine: `SML_ALLVSALL`, per protein.
6. **Network weights**: `WRITE_NETWORK_WEIGHTS`, one task per similarity type and chunk of networks. It writes raw similarity and normalised weights for the reference and random networks.
7. **Static files**: the gene sets, layer files and ID mapping come from `dataset/predefined_support_data`. They are published with workflow outputs, so no task is needed.

**Outputs.** phuEGO's `support_data` layout, in which every `<ss>` is one similarity type:

- `networks/<ss>.txt`, `networks/<ss>_raw.txt` and `networks/<ss>_random/<i>.txt`;
- `<ss>_sim/<P>.txt` and `<ss>_mean_std.txt`;
- `pfam_domains.txt`, `receptor_tf.txt`, `uniprot_to_gene.tab`, `intact/` and `proteome/`.

**Critique:**

- **No samplesheet.** The unit of work is a protein chunk or a network chunk, not a sample, so all inputs are parameters.
- **Term similarity is split per measure.** Each measure is independent, needs a lot of memory, and is used by every protein chunk.
- **Protein chunks keep all measures together.** The consensus needs all 7 rounded values of a pair, and splitting by measure would only re-read the same inputs.
- **No separate edge-pair similarity step.** The old pipeline ran SML twice; here every edge's value is read from the all-pairs rows.
- **Mean/std uses `collectFile` rather than a task.** Each chunk emits its rows, and the operator joins them.

## Channel shapes

- `network: Path`; `random_networks: List<Path>`, chunked as `Tuple<Integer, List<Path>>`.
- `go_dag_rds: Path`, `protein_terms: Path` (TSV: protein, most specific terms, all ancestors), `term_ic: Path`.
- `term_matrices: List<Path>`. Each item is a `<measure>.bin` double matrix plus a shared `terms.txt`.
- `protein_chunks: Tuple<Integer, Path>`, a list of the proteins in each chunk.
- `similarity_rows: Tuple<String ss, List<Path>>`, grouped per type, as published `<ss>_sim/`.
- `mean_std_lines: Tuple<String ss, Path>`, passed to `collectFile` to make `<ss>_mean_std.txt`.
- `network_weights: Tuple<String ss, List<Path>>`.

## Parameter audit

| Name | Source | Default | Decision | Rationale |
|---|---|---|---|---|
| `network` | old `params.network_path` | none | surface | user network (2+ columns; extra columns ignored) |
| `random_networks` | 045 recreation | none | surface | reuse existing nulls for byte-identical weights |
| `outdir` | old `supportDataDir` | none | surface | nf-core convention |
| `build_network` | 045 reconstruction | `false` | surface | optional IntAct and OmniPath build |
| `intact_file` | reconstruction | IntAct `current` micluster URL | surface | pin a release or give a local file (offline clusters) |
| `intact_miscore` | "045" | `0.45` | surface | defines the network |
| `include_omnipath_enzsub` / `omnipath_enzsub_file` | reconstruction | `true` / OmniPath enzsub URL (phosphorylation) | surface | kinase–substrate edges |
| `reviewed_proteins_file` | reconstruction | UniProt REST list URL | surface | Swiss-Prot restriction |
| `taxon` | old `species_ID` | `9606` | surface | IntAct, OmniPath and GAF filters |
| `n_random_networks` | old `0..999` | `1000` | surface | phuEGO expects 1,000 |
| `random_seed` | new (old was unseeded) | `1` | surface | reproducible nulls |
| `random_networks_per_task` | new | `50` | surface | scheduling granularity |
| `go_obo` | Thodoris 01, old `Fetch_obo` | go-basic 2025-07-22 URL | surface | release used for 045 |
| `go_annotation` | Thodoris 01, old `Fetch_uniprot` | GO 2025-07-22 `goa_human.gaf.gz` URL | surface | GAF or 2-column TSV |
| `go_dag_rds` / `gene_annotations_rds` | Thodoris 01/04 outputs | none | surface | exact 045 recreation |
| `semsim_engine` | user decision | `simona` | surface | `sml` keeps the old method |
| `semsim_types` | 045 | `gic,resnikbma,consensus` | surface | which `<ss>` to build |
| `consensus_measures` | Thodoris 06/07 | 6 BMA term measures plus GIC | surface | consensus definition |
| `proteins_per_task` | new | `250` | surface | scheduling granularity |
| `edge_weight_normalisation` | Thodoris 12 vs old `normalization.py` | `degree` | surface | `strength` is legacy |
| `zero_similarity_fill` | old `calculate_min.py` | `none` | surface | `min_over_10` is legacy |
| `sml_xml_template` | old `params.xml_template_path` | `assets/sml-xmlconf_gic.xml` | surface | SML measure definition |
| `predefined_support_data` | old dataset folder | `dataset/predefined_support_data` | surface | static files |
| IC method `IC_annotation`, relations `is_a,part_of`, rounding to 4 decimals | Thodoris 01/06 | fixed | pin | part of the 045 definition |
| Self-similarity 1 | Thodoris 10 | fixed | pin | phuEGO expects it |
| executor, container engine | n/a | n/a | profile | `docker`, `singularity`, `slurm`, `test` |

## Selected tools

| Step | Tool | Why |
|---|---|---|
| GO DAG, term measures, IC | simona 1.8.1 (R 4.5) | the 045 values were computed with it; exact match confirmed |
| Pair aggregation (BMA, GIC, consensus) | NumPy (vectorised) | user decision: fast engine, same formulas as simona |
| Networks (random, LCC) | python-igraph | the old pipeline's generator (`Degree_Sequence`, method `vl`) |
| Legacy gic | SML toolkit 0.9.4c (Java) | the old engine, kept as an option |

## Module sourcing

No nf-core modules exist for simona, the SML toolkit or phuEGO-specific network files, so every module is local (`modules/local/`).

## Test inputs

| Step | Input | Expected |
|---|---|---|
| everything (`test` profile) | `assets/test/network.tsv` (toy network); go-basic 2025-07-22 and GOA human 2025-07-22 (remote, ~45 MB) | the full support_data tree for 3 similarity types and 10 random networks |
| exactness (local only) | a ~200-protein sub-network of 045, with Thodoris's `.rds` files | sim rows and raw weights identical to support_data_045 |
| network build | trimmed IntAct micluster, enzsub and reviewed list fixtures | edges filtered by miscore; largest connected component |
| SML engine | toy network | `gic_sim/` rows plus legacy weights |

## Container verification

| Image | Contents | Status |
|---|---|---|
| `community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b` (simona 1.8.1, R 4.5, numpy 2.3.5, pandas 2.3.3, python-igraph 0.11.9) | GO, term matrices, protein similarity, networks | verified: rows identical to support_data_045 on a 200-protein sub-network (40,000 pairs × 3 types) and raw weights identical on its 1,123 edges |
| `community.wave.seqera.io/library/openjdk_python_numpy_pandas:b4198c7d9eac5e0e` (OpenJDK 17, numpy, pandas) | SML toolkit jar (staged from `assets/`) | verified with the `test_sml` profile |

**Finding during verification.** Simona's `Sim_XGraSM_2013` is not a pure term-pair measure. When the same term appears in both proteins' sets, the term itself is left out of the common ancestors, because no other term passed descends from it. `term_similarity.R` reproduces this on the matrix diagonal. Without that fix, consensus matched only 41% of pairs.
