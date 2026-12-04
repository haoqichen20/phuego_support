nextflow.enable.types = true

/*
Weight the reference and random networks with one similarity type (raw and normalised weights).
*/
process WRITE_NETWORK_WEIGHTS {
    tag "${semsim_type}"
    label 'process_high_memory'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    tuple(semsim_type: String, similarity_rows: List<Path>)
    reference_network: Path
    random_networks: List<Path>
    normalisation: String
    zero_similarity_fill: String

    stage:
    stageAs similarity_rows, 'rows/*'
    stageAs reference_network, 'reference_network.tsv'
    stageAs random_networks, 'random/*'

    output:
    raw_network: Path = file("networks/${semsim_type}_raw.txt")
    weighted_network: Path = file("networks/${semsim_type}.txt")
    weighted_random_networks: Set<Path> = files("networks/${semsim_type}_random/*.txt")

    topic:
    tuple('pandas', eval('python -c "import pandas; print(pandas.__version__)"')) >> 'versions'

    script:
    """
    write_network_weights.py \\
        --type ${semsim_type} \\
        --rows-dir rows \\
        --reference reference_network.tsv \\
        --random-dir random \\
        --normalisation ${normalisation} \\
        --zero-similarity-fill ${zero_similarity_fill}
    """

    stub:
    """
    mkdir -p networks/${semsim_type}_random
    touch networks/${semsim_type}_raw.txt networks/${semsim_type}.txt networks/${semsim_type}_random/0.txt
    """
}
