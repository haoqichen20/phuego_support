#!/usr/bin/env Rscript
# Compute one simona term-versus-term similarity matrix over the given terms.
#
# The values are those group_sim(method = "GroupSim_pairwise_BMA",
# control = list(IC_method = "IC_annotation", term_sim_method = <measure>)) uses internally
# (Thodoris Koutsandreas, semantics/src/06). For these measures a term pair's value does not depend
# on the other terms passed, so one matrix serves every protein pair. The exception is
# Sim_Resnik_1999, which divides by the largest IC among the terms passed: the raw IC of the most
# informative common ancestor is written here (norm_method = "none") and protein_similarity.py
# divides by each pair's own maximum.
#
# Usage: term_similarity.R <go_dag.rds> <terms.txt> <measure>
# Writes <measure>.bin: float64 matrix, row-major, rows and columns in terms.txt order.

suppressPackageStartupMessages(library(simona))

args <- commandArgs(trailingOnly = TRUE)
go_dag <- readRDS(args[1])
terms <- readLines(args[2])
measure <- args[3]

control <- if (measure == "Sim_Resnik_1999") {
  list(norm_method = "none")
} else {
  list(IC_method = "IC_annotation")
}
sim <- term_sim(go_dag, terms, method = measure, control = control, verbose = FALSE)

missing <- setdiff(terms, rownames(sim))
if (length(missing)) {
  stop(length(missing), " terms have no similarity (no annotation?): ", paste(head(missing), collapse = ", "))
}
sim <- sim[terms, terms, drop = FALSE]

if (measure == "Sim_XGraSM_2013") {
  # simona's XGraSM (cpp_common_ancestor_mean_IC_XGraSM) skips a common ancestor whose offspring,
  # within the ancestors of the terms passed, is only itself. For two different terms this never
  # happens, but for a term shared by both proteins it drops the term itself whenever no other
  # passed term descends from it. Each protein keeps only its most specific terms, so in
  # group_sim that is always the case: the shared term's value is the mean IC of its strict
  # ancestors (IC > 0), over 2 * its IC. Reproduce that on the diagonal, summing in the same
  # order as the C++ code (ascending node index).
  ic <- term_IC(go_dag, method = "IC_annotation", verbose = FALSE)
  ic[is.na(ic)] <- 0
  node_index <- setNames(seq_along(go_dag@terms), go_dag@terms)
  for (t in terms) {
    anc <- dag_ancestors(go_dag, term = t, include_self = FALSE)
    anc <- anc[order(node_index[anc])]
    total <- 0
    n_pos <- 0L
    for (a in anc) {
      total <- total + ic[[a]]
      if (ic[[a]] > 0) n_pos <- n_pos + 1L
    }
    score <- if (n_pos == 0L) 0 else total / n_pos
    value <- score / (ic[[t]] + ic[[t]]) * 2
    sim[t, t] <- if (is.na(value)) 0 else value
  }
}
con <- file(paste0(measure, ".bin"), "wb")
writeBin(as.vector(t(sim)), con, size = 8)
close(con)
