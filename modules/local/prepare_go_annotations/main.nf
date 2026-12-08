nextflow.enable.types = true

/*
Build the annotated GO DAG from an OBO file and an annotation file (GAF or uniprot_id/go_id TSV),
and export each network protein's GO term sets and the IC table.
*/
process PREPARE_GO_ANNOTATIONS {
    label 'process_medium'
    container 'community.wave.seqera.io/library/bioconductor-simona_r-base_python_numpy_pruned:5a5409282f25a33b'

    input:
    network: Path
    go_obo: Path
    go_annotation: Path
    taxon: Integer

    output:
    go_dag: Path = file('go_dag.rds')
    protein_terms: Path = file('protein_terms.tsv')
    term_ic: Path = file('term_ic.tsv')
    terms: Path = file('terms.txt')

    topic:
    tuple('simona', eval('Rscript -e "cat(as.character(packageVersion(\'simona\')))"')) >> 'versions'

    script:
    """
    prepare_go_annotations.R --network ${network} --obo ${go_obo} --annotation ${go_annotation} --taxon ${taxon}
    """

    stub:
    """
    touch go_dag.rds protein_terms.tsv term_ic.tsv terms.txt
    """
}
