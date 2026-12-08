# phuego_support

A Nextflow pipeline that builds the support data that [phuEGO](https://github.com/haoqichen20/phuego) reads:

- a reference protein network;
- 1,000 degree-preserving random networks;
- each protein's GO semantic similarity with every other protein, with its mean and standard deviation;
- the networks weighted by those similarities.

The pipeline can:

- **recreate support_data_045 (human) and support_data_03 (mouse)** exactly, from their networks, random networks and the GO annotations they were built from (shipped with the pipeline);
- **build a new dataset** from public data: an IntAct/OmniPath network, GO and GOA;
- **use your own data**: your own network, random networks or GO annotation, for any species;
- **run the original method**: SML toolkit gic with the original weighting (used for the legacy slim dataset).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/metro_map_dark.svg">
  <img alt="phuego_support metro map: networks, GO semantic similarity and support data, for the public-data, existing-dataset and SML routes" src="docs/images/metro_map_light.svg">
</picture>

## Requirements

- Nextflow 26.04 or later.
- Docker or Singularity. Every step runs in a pinned container from Seqera Containers.

## Quick start

```bash
nextflow run haoqichen20/phuego_support -profile test,docker --outdir results_test
```

This runs a toy network with 10 random networks. It downloads about 45 MB of GO data and takes a few minutes.

## Usage

### Recreate support_data_045

Pass the 045 networks and use the `support_data_045` profile. The profile selects the GO release and the GO annotation table that 045 was built from; the table ships with the pipeline (`assets/swissprot_ids_go_annotation_Nov25.tsv.gz`):

```bash
nextflow run haoqichen20/phuego_support -profile support_data_045,singularity,slurm \
    --network support_data_045/networks/gic_raw.txt \
    --random_networks support_data_045/networks/gic_random \
    --outdir support_data_045_rebuilt
```

### Recreate support_data_03 (mouse)

The `support_data_03` profile does the same for the mouse dataset. It selects the taxon, the GO release, the GO annotation table (`assets/uniprot_mouse_go_annotation_Apr26.tsv.gz`) and the mouse static files:

```bash
nextflow run haoqichen20/phuego_support -profile support_data_03,singularity,slurm \
    --network support_data_03/networks/resnikbma_raw.txt \
    --random_networks support_data_03/networks/resnikbma_random \
    --outdir support_data_03_rebuilt
```

The original support_data_03 has resnikbma only; the profile also computes gic and consensus. The mouse static files include the GO (`P`, `F`, `C`), KEGG (`K`) and Reactome (`R`, `RT`) gene sets; the disease, drug and BioPlanet sets are human only.

### Build a new dataset from public data

Leave out `--network` and the reference network is built from IntAct (MI score of at least 0.45) and OmniPath kinase-substrate interactions. The pipeline then draws 1,000 random networks and computes the similarities from GO and GOA:

```bash
nextflow run haoqichen20/phuego_support -profile singularity,slurm --outdir support_data_new
```

#### Restricted or no internet access

By default the pipeline downloads these public references at run time. Each one can be replaced by a local copy, for example one downloaded elsewhere and transferred, or taken from an internal mirror:

| Reference | Parameter | Public source |
|---|---|---|
| IntAct interactions | `--intact_file intact-micluster.zip` | `https://ftp.ebi.ac.uk/pub/databases/intact/current/psimitab/intact-micluster.zip` |
| OmniPath kinase-substrate interactions | `--omnipath_enzsub_file enzsub.tsv` | `https://omnipathdb.org/enzsub?genesymbols=no&organisms=<taxon>&types=phosphorylation` |
| Reviewed (Swiss-Prot) proteins | `--reviewed_proteins_file reviewed.txt` | `https://rest.uniprot.org/uniprotkb/stream?query=organism_id:<taxon>+AND+reviewed:true&format=list` |
| GO ontology | `--go_obo go-basic.obo` | `https://release.geneontology.org/2025-07-22/ontology/go-basic.obo` |
| GO annotation | `--go_annotation goa_human.gaf.gz` | `https://release.geneontology.org/2025-07-22/annotations/goa_human.gaf.gz` |

Local copies also pin the releases you use. The container images (`community.wave.seqera.io/library/...`, listed in the `modules/` files) can be pulled once and copied to an internal registry or a Singularity cache (`singularity.cacheDir`). The nf-schema plugin can be installed beforehand so that the pipeline can run with `NXF_OFFLINE=true`.

#### Another species

With `--taxon`, the OmniPath interactions (human, mouse and rat) and the reviewed proteins are downloaded for that species. The GO annotation and the static files have to be given:

```bash
nextflow run haoqichen20/phuego_support -profile singularity,slurm \
    --taxon 10090 \
    --go_annotation goa_mouse.gaf.gz \
    --predefined_support_data my_mouse_static_files/ \
    --outdir support_data_mouse
```

Use `--reviewed_only false` to keep unreviewed (TrEMBL) proteins in the network. `scripts/build_static_files.py` builds the gene sets and the kinase list of the static files; `receptor_tf.txt` and `uniprot_to_gene.tab` have to be added.

### Bring your own data

| You have | Pass |
|---|---|
| a network (tab-separated; the first two columns are UniProt accessions) | `--network my_network.tsv` |
| random networks (`0.txt` … `999.txt`) | `--random_networks dir/` |
| a GO annotation (GAF, or a TSV with `uniprot_id` and `go_id` columns) | `--go_annotation my_annotation.gaf.gz` |
| another species | `--taxon <NCBI id>` plus that species' network, annotation and static files (`--predefined_support_data`) |
| other similarity types | `--semsim_types gic` (any of `gic,resnikbma,consensus`) |

### The original SML method

```bash
nextflow run haoqichen20/phuego_support -profile singularity --network my_network.tsv \
    --semsim_engine sml --semsim_types gic \
    --edge_weight_normalisation strength --zero_similarity_fill min_over_10 \
    --outdir support_data_sml
```

## Similarity types

- **gic:** graph information content similarity.
- **resnikbma:** best-match average of Resnik similarity.
- **consensus:** the mean of seven measures, gic and resnikbma included.

All three are computed with [simona](https://bioconductor.org/packages/simona/) from the GO terms of each protein. An edge's weight is its similarity divided by `sqrt(degree_a * degree_b)`.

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

A full human dataset needs a cluster: the GO term similarity steps use several GB of memory each. Adjust the `process_*` labels in `conf/base.config`, or pass a site config with `-c`.

## Tests

```bash
nf-test test --verbose     # simona (public GO), SML, and network-build profiles, with Docker
```

## Credits

- **Haoqi Chen:** the original pipeline (SML engine, random networks).
- **Thodoris Koutsandreas:** the simona similarities of support_data_045.
- **João Vitor Cavalcante:** version 2.

## Licence

GPL-3.0. The GO annotation tables in `assets/` are derived from the Gene Ontology annotation (GOA) data of EMBL-EBI, distributed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
