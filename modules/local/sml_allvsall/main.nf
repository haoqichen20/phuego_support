nextflow.enable.types = true

/*
Compute SML toolkit gic rows (the original phuego_support engine) for a chunk of proteins.
*/
process SML_ALLVSALL {
    tag "chunk ${chunk_id}"
    label 'process_medium'
    container 'community.wave.seqera.io/library/openjdk_python_numpy_pandas:b4198c7d9eac5e0e'

    input:
    tuple(chunk_id: Integer, proteins: List<String>)
    network: Path
    go_obo: Path
    go_annotation: Path
    xml_template: Path
    sml_jar: Path
    taxon: Integer

    output:
    similarity_files: Set<Path> = files('gic_sim/*.txt')
    mean_std: Set<Path> = files('gic_mean_std.*.part')
    rows: Set<Path> = files('gic_rows.*.npy')
    chunk_proteins: Path = file("chunk_proteins.${chunk_id}.txt")

    topic:
    tuple('sml-toolkit', '0.9.4c') >> 'versions'

    script:
    def memory_mb = task.memory ? (task.memory.toMega() * 0.85) as int : 8000
    """
    printf '%s\\n' ${proteins.join(' ')} > chunk.txt
    sml_allvsall.py \\
        --jar ${sml_jar} \\
        --xml ${xml_template} \\
        --obo ${go_obo} \\
        --gaf ${go_annotation} \\
        --taxon ${taxon} \\
        --network ${network} \\
        --chunk chunk.txt \\
        --chunk-id ${chunk_id} \\
        --memory-mb ${memory_mb}
    """

    stub:
    """
    mkdir -p gic_sim
    touch gic_mean_std.${chunk_id}.part gic_rows.${chunk_id}.npy chunk_proteins.${chunk_id}.txt
    for p in ${proteins.join(' ')}; do touch gic_sim/\$p.txt; done
    """
}
