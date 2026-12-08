nextflow.enable.types = true

include { SML_ALLVSALL } from '../../modules/local/sml_allvsall'

/*
SML engine (the original phuego_support method): gic for every protein pair with the SML toolkit.
*/
workflow COMPUTE_SML_SIMILARITIES {
    take:
    reference_network: Value<Path>
    go_obo: Path
    go_annotation: Path
    xml_template: Path
    sml_jar: Path
    taxon: Integer
    proteins_per_task: Integer

    main:
    protein_chunks = reference_network.flatMap { network ->
        def proteins = network.splitCsv(sep: '\t').collectMany { row -> [row[0], row[1]] }.unique().sort()
        proteins.collate(proteins_per_task).withIndex().collect { chunk, i -> tuple(i, chunk) }
    }
    rows = SML_ALLVSALL(protein_chunks, reference_network, go_obo, go_annotation, xml_template, sml_jar, taxon)

    emit:
    similarity_files = rows.similarity_files.flatMap { files -> files }
    mean_std = rows.mean_std.flatMap { files -> files }.collect().map { bag -> bag.toList() }
    weight_inputs = rows.rows.flatMap { files -> files }.mix(rows.chunk_proteins).collect().map { bag -> bag.toList() }
}
