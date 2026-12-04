nextflow.enable.types = true

/*
Copy the static support files (gene sets, layer definitions, ID mapping) into the run so they are
published with the support data.
*/
process COPY_PREDEFINED_FILES {
    label 'process_single'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    predefined: Path

    stage:
    stageAs predefined, '.predefined'

    output:
    files: Set<Path> = files('*')

    script:
    """
    cp -rL .predefined/. .
    """

    stub:
    """
    touch pfam_domains.txt
    """
}
