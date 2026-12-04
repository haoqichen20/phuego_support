nextflow.enable.types = true

include { WRITE_NETWORK_WEIGHTS as WEIGHT_NETWORKS } from '../../modules/local/write_network_weights'
include { MERGE_MEAN_STD } from '../../modules/local/merge_mean_std'

/*
For each similarity type: weight the reference and random networks, and join the mean|std rows.
*/
workflow WRITE_NETWORK_WEIGHTS {
    take:
    weight_inputs: Value<List<Path>>
    mean_std_parts: Value<List<Path>>
    reference_network: Value<Path>
    random_networks: Value<List<Path>>
    semsim_types: List<String>
    normalisation: String
    zero_similarity_fill: String

    main:
    rows_per_type = channel.fromList(semsim_types).combine(weight_inputs).map { semsim_type, files ->
        tuple(semsim_type, files.findAll { f -> f.name.startsWith("${semsim_type}_rows.") || f.name.startsWith('chunk_proteins.') })
    }
    weighted = WEIGHT_NETWORKS(rows_per_type, reference_network, random_networks, normalisation, zero_similarity_fill)

    parts_per_type = channel.fromList(semsim_types).combine(mean_std_parts).map { semsim_type, files ->
        tuple(semsim_type, files.findAll { f -> f.name.startsWith("${semsim_type}_mean_std.") })
    }
    merged = MERGE_MEAN_STD(parts_per_type)

    emit:
    networks = weighted.raw_network.mix(weighted.weighted_network)
    random_networks = weighted.weighted_random_networks.flatMap { files -> files }
    mean_std = merged
}
