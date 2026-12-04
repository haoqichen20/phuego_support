nextflow.enable.types = true

/*
Compute the similarity rows (gic, resnikbma, consensus) of a chunk of proteins against every protein.
*/
process PROTEIN_SIMILARITY {
    tag "chunk ${chunk_id}"
    label 'process_high_memory'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    tuple(chunk_id: Integer, proteins: List<String>)
    protein_terms: Path
    term_ic: Path
    terms: Path
    matrices: List<Path>
    semsim_types: String
    consensus_measures: String

    output:
    similarity_files: Set<Path> = files('*_sim/*.txt')
    mean_std: Set<Path> = files('*_mean_std.*.part')
    rows: Set<Path> = files('*_rows.*.npy')
    chunk_proteins: Path = file("chunk_proteins.${chunk_id}.txt")

    topic:
    tuple('numpy', eval('python -c "import numpy; print(numpy.__version__)"')) >> 'versions'
    tuple('pandas', eval('python -c "import pandas; print(pandas.__version__)"')) >> 'versions'

    script:
    def matrix_args = matrices.collect { m -> "--matrix ${m.baseName}=${m}" }.join(' ')
    """
    printf '%s\\n' ${proteins.join(' ')} > chunk.txt
    protein_similarity.py \\
        --protein-terms ${protein_terms} \\
        --term-ic ${term_ic} \\
        --terms ${terms} \\
        ${matrix_args} \\
        --chunk chunk.txt \\
        --chunk-id ${chunk_id} \\
        --types ${semsim_types} \\
        --consensus-measures ${consensus_measures}
    """

    stub:
    """
    for t in \$(echo ${semsim_types} | tr ',' ' '); do
        mkdir -p \${t}_sim; touch \${t}_mean_std.${chunk_id}.part \${t}_rows.${chunk_id}.npy
        for p in ${proteins.join(' ')}; do touch \${t}_sim/\$p.txt; done
    done
    touch chunk_proteins.${chunk_id}.txt
    """
}
