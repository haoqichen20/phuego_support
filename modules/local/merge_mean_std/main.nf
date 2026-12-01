nextflow.enable.types = true

/*
Join the per-chunk mean|std rows of one similarity type into <type>_mean_std.txt (phuEGO's format).
*/
process MERGE_MEAN_STD {
    tag "${semsim_type}"
    label 'process_single'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    tuple(semsim_type: String, parts: List<Path>)

    output:
    mean_std: Path = file("${semsim_type}_mean_std.txt")

    script:
    """
    { printf 'protein\\t%s\\n' ${semsim_type}; cat ${parts.join(' ')} | LC_ALL=C sort; } > ${semsim_type}_mean_std.txt
    """

    stub:
    """
    touch ${semsim_type}_mean_std.txt
    """
}
