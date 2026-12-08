nextflow.enable.types = true

include { PREPARE_GO_ANNOTATIONS as BUILD_GO_TERM_SETS } from '../../modules/local/prepare_go_annotations'

/*
Build the annotated GO DAG and each network protein's term sets.
*/
workflow PREPARE_GO_ANNOTATIONS {
    take:
    reference_network: Value<Path>
    go_obo: Path
    go_annotation: Path
    taxon: Integer

    main:
    go = BUILD_GO_TERM_SETS(reference_network, go_obo, go_annotation, taxon)

    emit:
    go_dag = go.go_dag
    protein_terms = go.protein_terms
    term_ic = go.term_ic
    terms = go.terms
}
