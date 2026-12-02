#!/usr/bin/env Rscript
# Build (or load) the annotated GO DAG and each network protein's GO term sets.
#
# Follows Thodoris Koutsandreas's simona scripts (semantics/src/01, 03, 04) used for support_data_045:
#   - GO DAG from an OBO file with the is_a and part_of relations;
#   - annotations keyed by UniProt accession, obsolete terms dropped; IC_annotation is computed over
#     every annotated protein, not only the network proteins;
#   - each protein keeps its most specific terms (a term is dropped when another of its terms is a
#     descendant of it).
#
# Usage:
#   prepare_go_annotations.R --network network.tsv --obo go-basic.obo --annotation goa.gaf.gz [--taxon 9606]
#   prepare_go_annotations.R --network network.tsv --go-dag-rds go_dag.rds --gene-annotations-rds gene_annotations.rds
# The network's first two (tab-separated) columns give the proteins.
#
# Writes:
#   go_dag.rds            the annotated DAG (input to the term similarity step)
#   gene_annotations.rds  list: protein -> most specific terms (when built here)
#   protein_terms.tsv     protein, most specific terms, terms plus all ancestors (';'-separated)
#   term_ic.tsv           term, IC_annotation, for every term listed in protein_terms.tsv
#   terms.txt             every most specific term used by a network protein (term matrix order)

suppressPackageStartupMessages(library(simona))

parse_args <- function(args) {
  out <- list()
  i <- 1
  while (i <= length(args)) {
    key <- sub("^--", "", args[i])
    out[[gsub("-", "_", key)]] <- args[i + 1]
    i <- i + 2
  }
  out
}
opt <- parse_args(commandArgs(trailingOnly = TRUE))
if (is.null(opt$network)) stop("--network is required")
taxon <- if (is.null(opt$taxon)) "9606" else opt$taxon

read_annotation <- function(path, taxon) {
  con <- if (grepl("\\.gz$", path)) gzfile(path) else file(path)
  first <- readLines(con, n = 1)
  is_gaf <- grepl("^!gaf-version", first) || grepl("\\.gaf(\\.gz)?$", path)
  if (is_gaf) {
    gaf <- read.delim(path, comment.char = "!", header = FALSE, quote = "",
                      stringsAsFactors = FALSE, colClasses = "character")
    keep <- sub("\\|.*", "", gaf$V13) == paste0("taxon:", taxon) & !grepl("NOT", gaf$V4)
    data.frame(uniprot_id = gaf$V2[keep], go_id = gaf$V5[keep], stringsAsFactors = FALSE)
  } else {
    tab <- read.delim(path, stringsAsFactors = FALSE, colClasses = "character")
    if (!all(c("uniprot_id", "go_id") %in% names(tab))) {
      tab <- read.delim(path, header = FALSE, stringsAsFactors = FALSE, colClasses = "character")
      names(tab)[1:2] <- c("uniprot_id", "go_id")
    }
    tab[, c("uniprot_id", "go_id")]
  }
}


edges <- read.delim(opt$network, header = FALSE, colClasses = "character", quote = "")
nodes <- sort(unique(c(edges$V1, edges$V2)), method = "radix")  # byte order, as Python sorted()
nodes <- nodes[nodes != ""]

if (!is.null(opt$go_dag_rds)) {
  # exact recreation: the objects Thodoris saved (src/01 and src/04)
  go_dag <- readRDS(opt$go_dag_rds)
  annotations <- readRDS(opt$gene_annotations_rds)
  invisible(file.copy(opt$go_dag_rds, "go_dag.rds", overwrite = TRUE))
} else {
  go_dag <- import_obo(opt$obo, relation_type = c("is_a", "part_of"), verbose = FALSE)
  ann <- read_annotation(opt$annotation, taxon)
  ann <- unique(ann[ann$go_id %in% dag_all_terms(go_dag), ])
  go_dag <- add_annotation(go_dag, lapply(split(ann$uniprot_id, ann$go_id), as.character))
  saveRDS(go_dag, "go_dag.rds")
  # each protein's annotated terms, in DAG order; annotated_terms() per protein takes about a second
  all_terms_dag <- dag_all_terms(go_dag)
  protein_terms <- lapply(split(ann$go_id, ann$uniprot_id), function(t) t[order(match(t, all_terms_dag))])
  annotated <- intersect(nodes, names(protein_terms))
  used <- unique(unlist(protein_terms[annotated], use.names = FALSE))
  ancestors <- lapply(used, function(t) dag_ancestors(go_dag, term = t, include_self = FALSE))
  names(ancestors) <- used
  # a term is dropped when another of the protein's terms is a descendant of it
  annotations <- lapply(protein_terms[annotated], function(t) setdiff(t, unlist(ancestors[t], use.names = FALSE)))
  saveRDS(annotations, "gene_annotations.rds")
}

leaf <- lapply(nodes, function(p) if (is.null(annotations[[p]])) character(0) else annotations[[p]])
names(leaf) <- nodes
# src/06 extends each term set with the ancestors of every term before computing GIC
extended <- lapply(leaf, function(t) {
  if (!length(t)) return(character(0))
  unique(c(t, dag_ancestors(go_dag, term = t)))
})

missing <- nodes[lengths(leaf) == 0]
if (length(missing) == length(nodes)) {
  stop("none of the network proteins has a GO annotation: check that the network and the annotation ",
       "use the same identifiers (UniProt accessions) and the --taxon")
}
if (length(missing)) {
  message(length(missing), " of ", length(nodes), " network proteins have no GO annotation; ",
          "their similarities are written as 0")
}

write.table(data.frame(protein = nodes,
                       terms = vapply(leaf, paste, "", collapse = ";"),
                       extended_terms = vapply(extended, paste, "", collapse = ";")),
            "protein_terms.tsv", sep = "\t", quote = FALSE, row.names = FALSE)

all_terms <- sort(unique(unlist(extended)))
ic <- term_IC(go_dag, method = "IC_annotation", terms = all_terms, verbose = FALSE)
write.table(data.frame(term = all_terms, ic = sprintf("%.17g", ic)),
            "term_ic.tsv", sep = "\t", quote = FALSE, row.names = FALSE)
writeLines(sort(unique(unlist(leaf))), "terms.txt")
