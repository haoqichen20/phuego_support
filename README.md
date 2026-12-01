# phuego_support

A Nextflow pipeline that builds the support data that [phuEGO](https://github.com/haoqichen20/phuego) reads:

- a reference protein network;
- 1,000 degree-preserving random networks;
- each protein's GO semantic similarity with every other protein, with its mean and standard deviation;
- the networks weighted by those similarities.

The pipeline can:

- **recreate support_data_045** exactly, from its network, random networks and GO objects;
- **build a new dataset** from public data: an IntAct/OmniPath network, GO and GOA;
- **use your own data**: your own network, random networks or GO annotation, for any species;
- **run the original method**: SML toolkit gic with the original weighting (used for the legacy slim dataset).

## Requirements

- Nextflow 26.04 or later.
- Docker or Singularity. Every step runs in a pinned container from Seqera Containers.

## Quick start

```bash
nextflow run jvfe/phuego_support -profile test,docker --outdir results_test
```

This runs a toy network with 10 random networks and the GO release used for support_data_045. It downloads about 45 MB and takes a few minutes. The output goes to `results_test/support_data`.

## Usage

### Recreate support_data_045

The 045 similarities were computed with [simona](https://bioconductor.org/packages/simona/) from a GO DAG and protein annotations saved as `go_dag.rds` and `gene_annotations.rds`. With those objects and the 045 networks, the pipeline reproduces the 045 files exactly:

```bash
nextflow run jvfe/phuego_support -profile singularity,slurm \
    --network support_data_045/networks/gic_raw.txt \
    --random_networks support_data_045/networks/gic_random \
    --go_dag_rds go_dag.rds --gene_annotations_rds gene_annotations.rds \
    --outdir support_data_045_rebuilt
```

The two `.rds` files aren't distributed with the pipeline.

### Build a new dataset from public data

Leave out `--network` and the reference network is built in four steps:

1. human-human IntAct interactions with an intact-miscore of at least 0.45;
2. plus the OmniPath kinase-substrate interactions;
3. restricted to Swiss-Prot proteins;
4. keeping the largest connected component.

Then 1,000 random networks are drawn, and the similarities are computed from GO and GOA release 2025-07-22:

```bash
nextflow run jvfe/phuego_support -profile singularity,slurm --outdir support_data_new
```

To pin the input releases, or to work offline, pass local copies:

- `--intact_file intact-micluster.zip`
- `--omnipath_enzsub_file enzsub.tsv`
- `--reviewed_proteins_file reviewed.txt`
- `--go_obo go-basic.obo`
- `--go_annotation goa_human.gaf.gz`

### Bring your own data

| You have | Pass |
|---|---|
| a network (tab-separated; the first two columns are UniProt accessions) | `--network my_network.tsv` |
| random networks (`0.txt` … `999.txt`) | `--random_networks dir/` |
| a GO annotation (GAF, or a TSV with `uniprot_id` and `go_id` columns) | `--go_annotation my_annotation.gaf.gz` |
| another species | `--taxon <NCBI id>` plus that species' network and annotation |
| other similarity types | `--semsim_types gic` (any of `gic,resnikbma,consensus`) |

### The original SML method

```bash
nextflow run jvfe/phuego_support -profile singularity --network my_network.tsv \
    --semsim_engine sml --semsim_types gic \
    --edge_weight_normalisation strength --zero_similarity_fill min_over_10 \
    --outdir support_data_sml
```

## How the similarities are computed (simona engine)

The engine follows Thodoris Koutsandreas's scripts for support_data_045:

- **GO DAG and IC:** GO from an OBO file, with the `is_a` and `part_of` relations. The information content is `IC_annotation`, computed over every annotated protein.
- **Term sets:** each protein keeps its most specific GO terms.
- **resnikbma:** the best-match average of `Sim_Resnik_1999`.
- **gic:** the summed IC of the shared terms over the summed IC of all terms, after adding every ancestor to both term sets.
- **consensus:** the mean of 7 values: the best-match average of `Sim_Resnik_1999`, `Sim_SimIC_2010`, `Sim_XGraSM_2013`, `Sim_AIC_2014`, `Sim_GOGO_2018` and `Sim_Ancestor`, plus gic.
- **Rounding:** every value is rounded to 4 decimals. A protein's similarity with itself is 1.

The original scripts ran simona's `group_sim` once per protein pair. Here each term-versus-term matrix is computed once, and the best-match and GIC steps run vectorised over chunks of proteins. The results are identical, including two simona details that are reproduced:

- Resnik is normalised by the largest IC in each pair;
- XGraSM treats a GO term shared by both proteins differently.

**Edge weights:** an edge's raw weight is the pair's similarity. Its normalised weight is `raw / sqrt(degree_a * degree_b)`.

## Output

```
<outdir>/
├── support_data/                 # pass this folder to phuEGO (-sf)
│   ├── networks/<ss>.txt, <ss>_raw.txt, <ss>_random/<i>.txt
│   ├── <ss>_sim/<protein>.txt    # e1 e2 <ss>_sim
│   ├── <ss>_mean_std.txt         # protein <ss> / mean|std
│   └── pfam_domains.txt, receptor_tf.txt, uniprot_to_gene.tab, intact/, proteome/
└── pipeline_info/                # versions, execution report, the built network and its log
```

## Resources

The heavy steps are the term matrices: one task per measure, needing memory of about 8 × (number of terms)² bytes, roughly 3 GB per measure for the human network. The protein-similarity chunks are lighter. Adjust the `process_*` labels in `conf/base.config`, or pass a site config with `-c`.

## Tests

```bash
nf-test test --verbose     # simona (public GO), SML, and network-build profiles, with Docker
```

## Credits

- **Haoqi Chen:** the original pipeline (SML engine, random networks).
- **Thodoris Koutsandreas:** the simona similarities of support_data_045.
- **João Vitor Cavalcante:** version 2.

## Licence

GPL-3.0.
