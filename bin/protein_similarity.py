#!/usr/bin/env python3
"""Protein-versus-protein semantic similarity for a chunk of network proteins.

Reimplements Thodoris Koutsandreas's semantics/src/06, 07 and 10 (support_data_045) with the term
matrices from term_similarity.R, so each term pair is computed once instead of once per protein pair:

- best-match average (simona GroupSim_pairwise_BMA) of each term measure over the proteins' most
  specific terms: (mean of row maxima + mean of column maxima) / 2. Sim_Resnik_1999 is normalised
  by the largest IC among the two proteins' terms (simona's default "Nmax"), as group_sim does;
- gic: summed IC_annotation of the shared terms over that of all terms, after extending both term
  sets with every ancestor (src/06 computes this directly, not with simona's GroupSim_SimGIC);
- every value rounded to 4 decimals as R's round() does; consensus is the pandas row mean of the
  rounded values, rounded again (src/07);
- a protein's similarity with itself is 1 (src/10).

Usage:
  protein_similarity.py --protein-terms protein_terms.tsv --term-ic term_ic.tsv --terms terms.txt \
      --matrix Sim_Resnik_1999=Sim_Resnik_1999.bin [--matrix ...] --chunk chunk.txt \
      --types gic,resnikbma,consensus --consensus-measures Sim_Resnik_1999,...,GIC

Writes, for each type <ss>: <ss>_sim/<protein>.txt, <ss>_mean_std.part (protein, mean|std) and
<ss>_rows.<chunk id>.npy (float64, chunk proteins x all proteins, in protein_terms.tsv order) plus
chunk_proteins.<chunk id>.txt, used by write_network_weights.py.
"""
import argparse
import os
import sys

import numpy as np
import pandas as pd

TYPE_MEASURE = {"gic": "GIC", "resnikbma": "Sim_Resnik_1999"}


def r_round4(x):
    """R's round(x, 4) (R >= 4.0, src/nmath/fround.c).

    Takes the 4-decimal candidates below and above x and returns the closer one; when both are
    equally close in double arithmetic, the one with an even last digit. numpy's round (scale,
    rint, unscale) and Python's round (exact binary value) both differ from it on such ties, e.g.
    R rounds 0.44375 to 0.4438 and 0.55625 to 0.5562.
    """
    x = np.asarray(x, dtype=np.float64)
    x10 = 1e4 * x
    i10 = np.floor(x10)
    xd = i10 / 1e4
    xu = np.ceil(x10) / 1e4
    du = xu - x
    dd = x - xd
    return np.where((du < dd) | ((du == dd) & (np.fmod(i10, 2) == 1)), xu, xd)


def load_inputs(args):
    pt = pd.read_csv(args.protein_terms, sep="\t", dtype=str, keep_default_na=False)
    proteins = pt["protein"].tolist()
    leaf = [t.split(";") if t else [] for t in pt["terms"]]
    extended = [t.split(";") if t else [] for t in pt["extended_terms"]]
    ic_tab = pd.read_csv(args.term_ic, sep="\t", dtype={"term": str, "ic": float})
    ic_of = dict(zip(ic_tab["term"], ic_tab["ic"]))
    terms = [t for t in open(args.terms).read().split("\n") if t]
    return proteins, leaf, extended, ic_of, terms


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--protein-terms", required=True)
    ap.add_argument("--term-ic", required=True)
    ap.add_argument("--terms", required=True)
    ap.add_argument("--matrix", action="append", default=[], help="measure=path")
    ap.add_argument("--chunk", required=True, help="file listing the proteins to compute rows for")
    ap.add_argument("--chunk-id", default="0")
    ap.add_argument("--types", required=True)
    ap.add_argument("--consensus-measures", default="")
    args = ap.parse_args()

    types = [t for t in args.types.split(",") if t]
    consensus = [m for m in args.consensus_measures.split(",") if m]
    proteins, leaf, extended, ic_of, terms = load_inputs(args)
    n = len(proteins)
    pidx = {p: i for i, p in enumerate(proteins)}
    chunk = [p for p in open(args.chunk).read().split() if p]
    unknown = [p for p in chunk if p not in pidx]
    if unknown:
        sys.exit(f"chunk proteins not in protein_terms.tsv: {unknown[:5]}")

    measures = set()
    for t in types:
        measures.update(consensus if t == "consensus" else [TYPE_MEASURE[t]])
    term_measures = sorted(m for m in measures if m != "GIC")

    # most specific terms of every protein, concatenated, for segment-wise maxima and means
    tidx = {t: i for i, t in enumerate(terms)}
    k = np.array([len(x) for x in leaf])
    annotated = k > 0
    cols = np.array([tidx[t] for x in leaf for t in x], dtype=np.int64)
    offsets = np.concatenate([[0], np.cumsum(k)[:-1]])
    seg_start = offsets[annotated]
    k_ann = k[annotated]
    # largest IC among each protein's most specific terms (Resnik "Nmax" normalisation)
    leaf_max_ic = np.array([max(ic_of[t] for t in x) if x else 0.0 for x in leaf])

    mats = {}
    paths = dict(m.split("=", 1) for m in args.matrix)
    for m in term_measures:
        mats[m] = np.memmap(paths[m], dtype=np.float64, mode="r", shape=(len(terms), len(terms)))

    # ancestor-extended term sets as an indicator matrix, for GIC
    if "GIC" in measures:
        all_ext = sorted({t for x in extended for t in x})
        eidx = {t: i for i, t in enumerate(all_ext)}
        ic_ext = np.array([ic_of[t] for t in all_ext], dtype=np.float64)
        ext_rows = [np.array(sorted(eidx[t] for t in x), dtype=np.int64) for x in extended]
        member = np.zeros((n, len(all_ext)), dtype=bool)
        for i, r in enumerate(ext_rows):
            member[i, r] = True
        ext_total = np.array([ic_ext[r].sum() for r in ext_rows])

    rows = {t: np.ones((len(chunk), n)) for t in types}
    for ci, p in enumerate(chunk):
        i = pidx[p]
        values = {}
        if not annotated[i]:
            for t in types:
                rows[t][ci, :] = 0.0
                rows[t][ci, i] = 1.0
            continue
        li = np.array([tidx[t] for t in leaf[i]], dtype=np.int64)
        for m in term_measures:
            a = np.asarray(mats[m][li][:, cols])  # k_i x (all proteins' terms)
            if m == "Sim_Resnik_1999":
                denom = np.maximum(leaf_max_ic[i], leaf_max_ic)  # per protein j
                a = a / np.repeat(denom, k)[None, :]
            a_ann = a  # columns of unannotated proteins are absent (k = 0)
            row_max = np.maximum.reduceat(a_ann, seg_start, axis=1)  # k_i x annotated j
            mean1 = row_max.astype(np.longdouble).sum(axis=0) / len(li)
            col_max = a_ann.max(axis=0)
            mean2 = np.add.reduceat(col_max.astype(np.longdouble), seg_start) / k_ann
            bma = np.zeros(n)
            bma[annotated] = (mean1.astype(np.float64) + mean2.astype(np.float64)) / 2
            values[m] = r_round4(bma)
        if "GIC" in measures:
            ei = ext_rows[i]
            shared = member[:, ei].astype(np.float64) @ ic_ext[ei]
            union = ext_total[i] + ext_total - shared
            gic = np.where(union > 0, shared / np.where(union > 0, union, 1), 0.0)
            gic[~annotated] = 0.0
            values["GIC"] = r_round4(gic)
        for m in values:
            values[m][~annotated] = 0.0
        for t in types:
            if t == "consensus":
                frame = pd.DataFrame({m: values[m] for m in consensus})
                row = frame.mean(axis=1).round(4).to_numpy()
            else:
                row = values[TYPE_MEASURE[t]]
            row = row.copy()
            row[i] = 1.0
            rows[t][ci, :] = row

    for t in types:
        out_dir = f"{t}_sim"
        os.makedirs(out_dir, exist_ok=True)
        with open(f"{t}_mean_std.{args.chunk_id}.part", "w") as ms:
            for ci, p in enumerate(chunk):
                pd.DataFrame({"e1": [p] * n, "e2": proteins, f"{t}_sim": rows[t][ci].round(4)}).to_csv(
                    os.path.join(out_dir, f"{p}.txt"), sep="\t", index=False)
                vals = pd.read_csv(os.path.join(out_dir, f"{p}.txt"), sep="\t")[f"{t}_sim"].to_numpy()
                ms.write(f"{p}\t{float(np.mean(vals))!r}|{float(np.std(vals))!r}\n")
        np.save(f"{t}_rows.{args.chunk_id}.npy", rows[t])
    with open(f"chunk_proteins.{args.chunk_id}.txt", "w") as f:
        f.write("\n".join(chunk) + "\n")


if __name__ == "__main__":
    main()
