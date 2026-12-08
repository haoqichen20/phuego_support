nextflow.enable.types = true

/*
Build a reference network from IntAct (miscore cutoff) and, optionally, OmniPath enzyme-substrate
interactions, restricted to reviewed proteins and their largest connected component.
*/
process BUILD_NETWORK {
    label 'process_medium'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    intact: Path
    enzsub: Path?
    reviewed: Path?
    miscore: Float
    taxon: Integer

    output:
    network: Path = file('reference_network.tsv')
    build_log: Path = file('build_network.log')

    topic:
    tuple('python-igraph', eval('python -c "import igraph; print(igraph.__version__)"')) >> 'versions'

    script:
    def enzsub_arg = enzsub ? "--enzsub ${enzsub}" : ''
    def reviewed_arg = reviewed ? "--reviewed ${reviewed}" : ''
    """
    build_network.py \\
        --intact ${intact} \\
        --miscore ${miscore} \\
        --taxon ${taxon} \\
        ${enzsub_arg} \\
        ${reviewed_arg} \\
        --output reference_network.tsv | tee build_network.log
    """

    stub:
    """
    touch reference_network.tsv build_network.log
    """
}
