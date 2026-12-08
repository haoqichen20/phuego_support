nextflow.enable.types = true

include { BUILD_NETWORK } from '../../modules/local/build_network'

/*
Build the reference network from IntAct and OmniPath instead of taking a user network.
*/
workflow BUILD_REFERENCE_NETWORK {
    take:
    intact_interactions: Path
    omnipath_enzsub: Path?
    reviewed_proteins: Path?
    intact_miscore: Float
    taxon: Integer

    main:
    built = BUILD_NETWORK(intact_interactions, omnipath_enzsub, reviewed_proteins, intact_miscore, taxon)

    emit:
    network = built.network
    build_log = built.build_log
}
