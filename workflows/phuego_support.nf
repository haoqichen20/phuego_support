nextflow.enable.types = true

include { BUILD_REFERENCE_NETWORK } from '../subworkflows/local/build_reference_network'
include { GENERATE_RANDOM_NETWORKS } from '../subworkflows/local/generate_random_networks'
include { PREPARE_GO_ANNOTATIONS } from '../subworkflows/local/prepare_go_annotations'
include { COMPUTE_SIMONA_SIMILARITIES } from '../subworkflows/local/compute_simona_similarities'
include { COMPUTE_SML_SIMILARITIES } from '../subworkflows/local/compute_sml_similarities'
include { WRITE_NETWORK_WEIGHTS } from '../subworkflows/local/write_network_weights'

/*
Build phuEGO support data: reference and random networks weighted by GO semantic similarity,
per-protein similarity rows and their mean|std.
*/
workflow PHUEGO_SUPPORT {
    take:
    user_network: Path?
    network_build: Map
    user_random_networks: List<Path>
    random_network_options: Map
    go_inputs: Map
    similarity_options: Map
    weight_options: Map

    main:
    /*
    Reference network: the user's network, or one built from IntAct and OmniPath.
    */
    if( user_network ) {
        reference_network = channel.value(user_network)
        build_log = channel.empty()
    }
    else {
        built = BUILD_REFERENCE_NETWORK(
            network_build.intact, network_build.enzsub, network_build.reviewed,
            network_build.miscore, network_build.taxon
        )
        reference_network = built.network
        build_log = built.build_log
    }

    /*
    Random networks: reuse the user's (e.g. those of an existing dataset) or draw new ones.
    */
    if( user_random_networks ) {
        random_networks = channel.value(user_random_networks)
    }
    else {
        random_networks = GENERATE_RANDOM_NETWORKS(
            reference_network, random_network_options.n, random_network_options.per_task, random_network_options.seed
        )
    }

    /*
    Similarity rows for every protein pair, with the selected engine.
    */
    if( similarity_options.engine == 'simona' ) {
        go = PREPARE_GO_ANNOTATIONS(
            reference_network, go_inputs.obo, go_inputs.annotation,
            go_inputs.go_dag_rds, go_inputs.gene_annotations_rds, go_inputs.taxon
        )
        similarities = COMPUTE_SIMONA_SIMILARITIES(
            go.go_dag, go.protein_terms, go.term_ic, go.terms,
            similarity_options.types, similarity_options.consensus_measures, similarity_options.proteins_per_task
        )
    }
    else {
        similarities = COMPUTE_SML_SIMILARITIES(
            reference_network, go_inputs.obo, go_inputs.annotation,
            similarity_options.sml_xml_template, similarity_options.sml_jar, go_inputs.taxon,
            similarity_options.proteins_per_task
        )
    }

    /*
    Weighted networks and mean|std for each similarity type.
    */
    weights = WRITE_NETWORK_WEIGHTS(
        similarities.weight_inputs, similarities.mean_std, reference_network, random_networks,
        similarity_options.types, weight_options.normalisation, weight_options.zero_similarity_fill
    )

    emit:
    similarity_files = similarities.similarity_files
    mean_std = weights.mean_std
    networks = weights.networks
    random_networks = weights.random_networks
    reference_network = reference_network
    build_log = build_log
}
