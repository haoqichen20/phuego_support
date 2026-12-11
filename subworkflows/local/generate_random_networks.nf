nextflow.enable.types = true

include { GENERATE_RANDOM_NETWORKS as DRAW_RANDOM_NETWORKS } from '../../modules/local/generate_random_networks'

/*
Draw the degree-preserving random networks in batches; network i uses seed base_seed + i.
*/
workflow GENERATE_RANDOM_NETWORKS {
    take:
    reference_network: Value<Path>
    n_random_networks: Integer
    networks_per_task: Integer
    base_seed: Integer

    main:
    index_ranges = channel.fromList(
        (0..<n_random_networks).toList().collate(networks_per_task).collect { batch -> tuple(batch.first(), batch.last()) }
    )
    drawn = DRAW_RANDOM_NETWORKS(index_ranges, reference_network, base_seed)

    emit:
    drawn.flatMap { files -> files }.collect().map { bag -> bag.toList() }
}
