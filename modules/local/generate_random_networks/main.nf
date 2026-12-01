nextflow.enable.types = true

/*
Draw degree-preserving, connected random networks first..last (seed = base seed + index).
*/
process GENERATE_RANDOM_NETWORKS {
    tag "${first}-${last}"
    label 'process_single'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    tuple(first: Integer, last: Integer)
    network: Path
    base_seed: Integer

    output:
    networks: Set<Path> = files('*.txt')

    topic:
    tuple('python-igraph', eval('python -c "import igraph; print(igraph.__version__)"')) >> 'versions'

    script:
    """
    generate_random_networks.py ${network} ${first} ${last} ${base_seed}
    """

    stub:
    """
    for i in \$(seq ${first} ${last}); do touch \$i.txt; done
    """
}
