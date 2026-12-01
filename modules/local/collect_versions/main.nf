nextflow.enable.types = true

/*
Write the software versions reported by every module to software_versions.yml.
*/
process COLLECT_VERSIONS {
    label 'process_single'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    versions: List<String>

    output:
    report: Path = file('software_versions.yml')

    script:
    def lines = versions.unique().sort().collect { v -> "'${v}'" }.join(' ')
    """
    printf '%s\\n' ${lines} > software_versions.yml
    """

    stub:
    """
    touch software_versions.yml
    """
}
