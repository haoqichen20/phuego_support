#!/usr/bin/env python3
"""SML toolkit gic (Haoqi Chen's original engine) for a chunk of proteins against every protein.

Writes the same outputs as protein_similarity.py: gic_sim/<protein>.txt, gic_mean_std.<id>.part,
gic_rows.<id>.npy and chunk_proteins.<id>.txt. As in the original pipeline, the GAF is restricted to
the taxon and NOT qualifiers are dropped; SML's "no annotation" value (-1) is written as 0.

Usage: sml_allvsall.py --jar sml.jar --xml template.xml --obo go.obo --gaf goa.gaf[.gz] --taxon 9606
                       --network network.tsv --chunk chunk.txt --chunk-id 0 [--memory-mb 8000]
"""
import argparse
import gzip
import os
import subprocess

import numpy as np
import pandas as pd


def write_gaf(src, dst, taxon):
    opener = gzip.open if src.endswith(".gz") else open
    with opener(src, "rt") as fin, open(dst, "w") as fout:
        fout.write("!gaf-version: 2.1\n")
        for line in fin:
            if line.startswith("!"):
                continue
            c = line.rstrip("\n").split("\t")
            if c[12].split("|")[0] == f"taxon:{taxon}" and "NOT" not in c[3]:
                c[3] = ""
                fout.write("\t".join(c) + "\n")


def main():
    ap = argparse.ArgumentParser()
    for a in ("--jar", "--xml", "--obo", "--gaf", "--network", "--chunk"):
        ap.add_argument(a, required=True)
    ap.add_argument("--taxon", default="9606")
    ap.add_argument("--chunk-id", default="0")
    ap.add_argument("--memory-mb", type=int, default=8000)
    args = ap.parse_args()

    net = pd.read_csv(args.network, sep="\t", header=None, usecols=[0, 1], dtype=str)
    proteins = sorted(set(net[0]) | set(net[1]))
    chunk = [p for p in open(args.chunk).read().split() if p]

    write_gaf(args.gaf, "annotation.gaf", args.taxon)
    with open("queries.tsv", "w") as q:
        for p in chunk:
            for o in proteins:
                q.write(f"{p}\t{o}\n")
    xml = open(args.xml).read()
    xml = xml.replace('path="go.obo"', f'path="{args.obo}"').replace('path="gaf_human.gaf"', 'path="annotation.gaf"')
    xml = xml.replace('file    = ""', 'file    = "queries.tsv"').replace('output  = ""', 'output  = "sml_out.tsv"')
    open("sml.xml", "w").write(xml)
    subprocess.run(["java", f"-Xmx{args.memory_mb}m", "-jar", args.jar, "-t", "sm", "-xmlconf", "sml.xml"], check=True)

    out = pd.read_csv("sml_out.tsv", sep="\t")
    measure = out.columns[2]
    out[measure] = out[measure].clip(lower=0)
    value = {(a, b): v for a, b, v in zip(out["e1"], out["e2"], out[measure])}
    os.makedirs("gic_sim", exist_ok=True)
    rows = np.zeros((len(chunk), len(proteins)))
    with open(f"gic_mean_std.{args.chunk_id}.part", "w") as ms:
        for ci, p in enumerate(chunk):
            row = np.array([value[(p, o)] for o in proteins], dtype=float)
            rows[ci] = row
            pd.DataFrame({"e1": [p] * len(proteins), "e2": proteins, "gic_sim": row}).to_csv(
                os.path.join("gic_sim", f"{p}.txt"), sep="\t", index=False)
            ms.write(f"{p}\t{float(np.mean(row))!r}|{float(np.std(row))!r}\n")
    np.save(f"gic_rows.{args.chunk_id}.npy", rows)
    with open(f"chunk_proteins.{args.chunk_id}.txt", "w") as f:
        f.write("\n".join(chunk) + "\n")


if __name__ == "__main__":
    main()
