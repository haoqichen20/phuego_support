nextflow.enable.types = true

include { PREPARE_GO_ANNOTATIONS as BUILD_GO_TERM_SETS } from '../../modules/local/prepare_go_annotations'

/*
Build the annotated GO DAG (or load the prebuilt simona objects) and each network protein's term sets.
*/
workflow PREPARE_GO_ANNOTATIONS {
    take:
    reference_network: Value<Path>
    go_obo: Path?
    go_annotation: Path?
    go_dag_rds: Path?
    gene_annotations_rds: Path?
    taxon: String

    main:
    go = BUILD_GO_TERM_SETS(reference_network, go_obo, go_annotation, go_dag_rds, gene_annotations_rds, taxon)

    emit:
    go_dag = go.go_dag
    protein_terms = go.protein_terms
    term_ic = go.term_ic
    terms = go.terms
}
