nextflow.enable.types = true

/*
Compute one simona term-versus-term similarity matrix over every GO term used by the network proteins.
*/
process TERM_SIMILARITY {
    tag "${measure}"
    label 'process_high_memory'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    measure: String
    go_dag: Path
    terms: Path

    output:
    matrix: Path = file("${measure}.bin")

    topic:
    tuple('simona', eval('Rscript -e "cat(as.character(packageVersion(\'simona\')))"')) >> 'versions'

    script:
    """
    term_similarity.R ${go_dag} ${terms} ${measure}
    """

    stub:
    """
    touch ${measure}.bin
    """
}
