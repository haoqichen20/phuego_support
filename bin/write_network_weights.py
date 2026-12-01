#!/usr/bin/env python3
"""Weight the reference and random networks with one similarity type.

Follows Thodoris Koutsandreas's semantics/src/12 and 21-22 (support_data_045):
- edges are grouped by their first protein (sorted), keeping file order within a group;
- the raw weight is the pair's similarity;
- the normalised weight is raw / sqrt(degree_a * degree_b).

Haoqi Chen's original pipeline behaviour is available as options:
--zero-similarity-fill min_over_10 replaces similarities <= 0 by a tenth of the smallest positive
edge similarity (calculate_min.py), and --normalisation strength divides by
sqrt(strength_a * strength_b) instead (normalization.py).

Usage:
  write_network_weights.py --type gic --rows-dir rows/ --reference network.tsv \
      --random-dir random/ [--normalisation degree|strength] [--zero-similarity-fill none|min_over_10]

--rows-dir holds the <type>_rows*.npy and chunk_proteins*.txt files written by protein_similarity.py
(or sml_rows.py), in matching pairs named <type>_rows.<k>.npy / chunk_proteins.<k>.txt.
Writes networks/<type>_raw.txt, networks/<type>.txt and networks/<type>_random/<i>.txt.
"""
import argparse
import glob
import os
import re

import numpy as np
import pandas as pd


def load_similarity(rows_dir, ss):
    proteins, blocks = [], []
    for npy in sorted(glob.glob(os.path.join(rows_dir, f"{ss}_rows.*.npy"))):
        key = re.search(r"\.(\d+)\.npy$", npy).group(1)
        chunk = [p for p in open(os.path.join(rows_dir, f"chunk_proteins.{key}.txt")).read().split() if p]
        proteins.extend(chunk)
        blocks.append(np.load(npy))
    sim = np.vstack(blocks)
    order = {p: i for i, p in enumerate(proteins)}
    # columns follow protein_terms.tsv order (sorted accessions); rows follow chunk order
    columns = sorted(proteins)
    if sim.shape[1] != len(columns):
        raise SystemExit(f"{ss}: {sim.shape[1]} columns but {len(columns)} proteins")
    sim = sim[[order[p] for p in columns]]
    return {p: i for i, p in enumerate(columns)}, sim


def read_network(path):
    net = pd.read_csv(path, sep="\t", header=None, usecols=[0, 1], names=["from", "to"], dtype=str)
    # src/12: groupby('from') then concat -> grouped by sorted first protein, file order kept within
    return net.sort_values("from", kind="stable").reset_index(drop=True)


def weights(net, idx, sim, ss, normalisation, fill):
    a = net["from"].map(idx)
    b = net["to"].map(idx)
    if a.isna().any() or b.isna().any():
        missing = set(net["from"][a.isna()]) | set(net["to"][b.isna()])
        raise SystemExit(f"proteins without similarity rows: {sorted(missing)[:5]}")
    raw = sim[a.to_numpy(), b.to_numpy()]
    if fill is not None:
        raw = np.where(raw <= 0, fill, raw)
    out = pd.DataFrame({"from": net["from"], "to": net["to"], f"{ss}_sim": raw})
    nodes = pd.concat([out["from"], out["to"]])
    if normalisation == "degree":
        size = nodes.value_counts()
    else:
        size = pd.concat([out[f"{ss}_sim"], out[f"{ss}_sim"]]).groupby(nodes.to_numpy()).sum()
    d1 = out["from"].map(size).to_numpy()
    d2 = out["to"].map(size).to_numpy()
    norm = out[["from", "to"]].copy()
    norm["weight"] = out[f"{ss}_sim"] / np.sqrt(d1 * d2)
    return out, norm


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--type", required=True)
    ap.add_argument("--rows-dir", required=True)
    ap.add_argument("--reference", required=True)
    ap.add_argument("--random-dir", required=True)
    ap.add_argument("--normalisation", choices=["degree", "strength"], default="degree")
    ap.add_argument("--zero-similarity-fill", choices=["none", "min_over_10"], default="none")
    args = ap.parse_args()
    ss = args.type

    idx, sim = load_similarity(args.rows_dir, ss)
    reference = read_network(args.reference)
    random_files = sorted(glob.glob(os.path.join(args.random_dir, "*.txt")),
                          key=lambda f: int(os.path.basename(f)[:-4]))
    randoms = [(os.path.basename(f), read_network(f)) for f in random_files]

    fill = None
    if args.zero_similarity_fill == "min_over_10":
        positive = []
        for net in [reference] + [n for _, n in randoms]:
            v = sim[net["from"].map(idx).to_numpy(), net["to"].map(idx).to_numpy()]
            if (v > 0).any():
                positive.append(v[v > 0].min())
        fill = min(positive) / 10.0

    os.makedirs(f"networks/{ss}_random", exist_ok=True)
    raw, norm = weights(reference, idx, sim, ss, args.normalisation, fill)
    raw.to_csv(f"networks/{ss}_raw.txt", sep="\t", header=False, index=False)
    norm.to_csv(f"networks/{ss}.txt", sep="\t", header=False, index=False)
    for name, net in randoms:
        _, norm = weights(net, idx, sim, ss, args.normalisation, fill)
        norm.to_csv(f"networks/{ss}_random/{name}", sep="\t", header=False, index=False)


if __name__ == "__main__":
    main()
