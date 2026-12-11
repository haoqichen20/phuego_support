nextflow.enable.types = true

include { TERM_SIMILARITY } from '../../modules/local/term_similarity'
include { PROTEIN_SIMILARITY } from '../../modules/local/protein_similarity'

/*
simona engine: compute each term measure once over all terms used, then the protein similarity rows
in chunks of proteins.
*/
workflow COMPUTE_SIMONA_SIMILARITIES {
    take:
    go_dag: Value<Path>
    protein_terms: Value<Path>
    term_ic: Value<Path>
    terms: Value<Path>
    semsim_types: List<String>
    consensus_measures: List<String>
    proteins_per_task: Integer

    main:
    // term measures needed: resnikbma uses Resnik; consensus uses its measures; gic needs none
    needed = semsim_types.collectMany { t ->
        t == 'consensus' ? consensus_measures : (t == 'resnikbma' ? ['Sim_Resnik_1999'] : [])
    }.findAll { m -> m != 'GIC' }.unique()
    matrices = TERM_SIMILARITY(channel.fromList(needed), go_dag, terms).collect().map { bag -> bag.toList() }

    protein_chunks = protein_terms.flatMap { table ->
        def proteins = table.splitCsv(header: true, sep: '\t').collect { row -> row.protein }
        proteins.collate(proteins_per_task).withIndex().collect { chunk, i -> tuple(i, chunk) }
    }
    rows = PROTEIN_SIMILARITY(
        protein_chunks, protein_terms, term_ic, terms, matrices,
        semsim_types.join(','), consensus_measures.join(',')
    )

    emit:
    similarity_files = rows.similarity_files.flatMap { files -> files }
    mean_std = rows.mean_std.flatMap { files -> files }.collect().map { bag -> bag.toList() }
    weight_inputs = rows.rows.flatMap { files -> files }.mix(rows.chunk_proteins).collect().map { bag -> bag.toList() }
}
