#!/usr/bin/env nextflow
/*
phuego_support: build the support data phuEGO reads.

  Reference network ── random networks ─┐
          │                             ├─► weighted networks (raw and normalised)
          └─► GO term sets ─► similarity rows ─► mean|std
*/
nextflow.enable.types = true

include { validateParameters; paramsSummaryLog } from 'plugin/nf-schema'
include { PHUEGO_SUPPORT } from './workflows/phuego_support'
include { COLLECT_VERSIONS } from './modules/local/collect_versions'
include { COPY_PREDEFINED_FILES } from './modules/local/copy_predefined_files'

params {
    // input/output
    network: String?
    random_networks: String?
    outdir: String

    // reference network build (used when --network is not given)
    intact_file: String = 'https://ftp.ebi.ac.uk/pub/databases/intact/current/psimitab/intact-micluster.zip'
    intact_miscore: Float = 0.45f
    include_omnipath_enzsub: Boolean = true
    omnipath_enzsub_file: String?   // default: OmniPath, for --taxon
    reviewed_only: Boolean = true
    reviewed_proteins_file: String? // default: UniProt, for --taxon
    taxon: Integer = 9606

    // random networks (used when --random_networks is not given)
    n_random_networks: Integer = 1000
    random_seed: Integer = 1
    random_networks_per_task: Integer = 50

    // GO
    go_obo: String = 'https://release.geneontology.org/2025-07-22/ontology/go-basic.obo'
    go_annotation: String?          // default for human: GOA 2025-07-22

    // similarity
    semsim_engine: String = 'simona'
    semsim_types: String = 'gic,resnikbma,consensus'
    consensus_measures: String = 'Sim_Resnik_1999,Sim_SimIC_2010,Sim_XGraSM_2013,Sim_AIC_2014,Sim_GOGO_2018,Sim_Ancestor,GIC'
    proteins_per_task: Integer = 250
    sml_xml_template: String = "${projectDir}/assets/sml-xmlconf_gic.xml"
    sml_jar: String = "${projectDir}/assets/sml-toolkit-0.9.4c.jar"

    // edge weights
    edge_weight_normalisation: String = 'degree'
    zero_similarity_fill: String = 'none'

    // static files copied into the support data
    predefined_support_data: String? // default for human: dataset/predefined_support_data
}

workflow {
    main:
    // ----------------------------
    // Parameter setup
    // ----------------------------
    validateParameters()
    log.info paramsSummaryLog(workflow)

    def semsim_types = params.semsim_types.tokenize(',')
    if( params.semsim_engine == 'sml' && semsim_types != ['gic'] ) {
        error "--semsim_engine sml computes gic only: set --semsim_types gic"
    }

    // the default GO annotation and static files are human; OmniPath covers human, mouse and rat
    def is_human = params.taxon == 9606
    if( !is_human && !params.go_annotation ) {
        error "--taxon ${params.taxon} needs that species' GO annotation: set --go_annotation"
    }
    if( !is_human && !params.predefined_support_data ) {
        error "--taxon ${params.taxon} needs that species' static files: set --predefined_support_data"
    }
    if( !params.network && params.include_omnipath_enzsub && !params.omnipath_enzsub_file && !(params.taxon in [9606, 10090, 10116]) ) {
        error "OmniPath has no data for --taxon ${params.taxon}: set --omnipath_enzsub_file, or --include_omnipath_enzsub false"
    }
    def omnipath_enzsub = params.omnipath_enzsub_file
        ?: "https://omnipathdb.org/enzsub?genesymbols=no&organisms=${params.taxon}&types=phosphorylation"
    def reviewed_proteins = params.reviewed_proteins_file
        ?: "https://rest.uniprot.org/uniprotkb/stream?query=organism_id:${params.taxon}+AND+reviewed:true&format=list"
    def go_annotation = params.go_annotation
        ?: 'https://release.geneontology.org/2025-07-22/annotations/goa_human.gaf.gz'
    def predefined_support_data = params.predefined_support_data
        ?: "${projectDir}/dataset/predefined_support_data"

    def protein_network_to_weight = params.network ? file(params.network, checkIfExists: true) : null
    def network_build = [
        intact: file(params.intact_file),
        enzsub: params.include_omnipath_enzsub ? file(omnipath_enzsub) : null,
        reviewed: params.reviewed_only ? file(reviewed_proteins) : null,
        miscore: params.intact_miscore,
        taxon: params.taxon,
    ]
    def existing_random_networks = params.random_networks
        ? files("${params.random_networks}/*.txt", checkIfExists: true).toList()
        : []
    def random_network_options = [n: params.n_random_networks, per_task: params.random_networks_per_task, seed: params.random_seed]
    def go_inputs = [
        obo: file(params.go_obo),
        annotation: file(go_annotation),
        taxon: params.taxon,
    ]
    def similarity_options = [
        engine: params.semsim_engine,
        types: semsim_types,
        consensus_measures: params.consensus_measures.tokenize(','),
        proteins_per_task: params.proteins_per_task,
        sml_xml_template: file(params.sml_xml_template, checkIfExists: true),
        sml_jar: file(params.sml_jar, checkIfExists: true),
    ]
    def weight_options = [normalisation: params.edge_weight_normalisation, zero_similarity_fill: params.zero_similarity_fill]
    def predefined_support_files = file(predefined_support_data, checkIfExists: true)

    // ----------------------------
    // Pipeline run
    // ----------------------------
    /*
    Build the support data: networks, similarity rows, mean|std and weighted networks.
    */
    support = PHUEGO_SUPPORT(
        protein_network_to_weight, network_build, existing_random_networks, random_network_options,
        go_inputs, similarity_options, weight_options
    )

    static_support_files = COPY_PREDEFINED_FILES(predefined_support_files)

    versions = COLLECT_VERSIONS(
        channel.topic('versions').map { tool, version -> "${tool}: ${version}".toString() }.unique().collect()
    )

    publish:
    similarity_files = support.similarity_files
    mean_std = support.mean_std
    networks = support.networks
    random_networks = support.random_networks
    static_files = static_support_files
    reference_network = support.reference_network
    build_log = support.build_log
    versions = versions
}

output {
    // each file keeps its path relative to the task (e.g. gic_sim/P04637.txt, networks/gic.txt)
    similarity_files: Channel<Path> {
        path 'support_data'
    }
    mean_std: Channel<Path> {
        path 'support_data'
    }
    networks: Channel<Path> {
        path 'support_data'
    }
    random_networks: Channel<Path> {
        path 'support_data'
    }
    static_files: Set<Path> {
        path 'support_data'
    }
    reference_network: Path {
        path 'pipeline_info'
    }
    build_log: Channel<Path> {
        path 'pipeline_info'
    }
    versions: Path {
        path 'pipeline_info'
    }
}
