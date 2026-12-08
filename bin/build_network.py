#!/usr/bin/env python3
"""Build a reference protein network from IntAct and OmniPath.

The recipe reconstructed for support_data_045 (it reproduces about 97% of its edges with the
2026-01-09 IntAct release; the original build script is not available):

1. IntAct "micluster" (MITAB) interactions where both interactors are of the given taxon and
   intact-miscore >= the cutoff. Each interactor's UniProt accession is taken from the identifier
   column, or else from the alternative identifier column; isoforms (-2) and chains (-PRO_...) are
   collapsed to the canonical accession; self interactions are removed;
2. union with the OmniPath enzyme-substrate interactions (optional), as undirected edges;
3. restriction to reviewed (Swiss-Prot) proteins, when a list is given;
4. the largest connected component.

Usage: build_network.py --intact intact-micluster.zip|.txt --miscore 0.45 --taxon 9606
                        [--enzsub enzsub.tsv] [--reviewed reviewed.txt] --output network.tsv
"""
import argparse
import io
import re
import zipfile

import igraph as ig

MISCORE = re.compile(r"intact-miscore:([0-9.]+)")


def accession(*fields):
    for field in fields:
        for entry in field.split("|"):
            if entry.startswith("uniprotkb:"):
                return entry[len("uniprotkb:"):].split("-")[0]
    return None


def intact_lines(path):
    if path.endswith(".zip"):
        with zipfile.ZipFile(path) as z:
            name = next(n for n in z.namelist() if n.endswith(".txt"))
            with z.open(name) as handle:
                yield from io.TextIOWrapper(handle, encoding="utf-8")
    else:
        with open(path) as handle:
            yield from handle


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--intact", required=True)
    ap.add_argument("--miscore", type=float, required=True)
    ap.add_argument("--taxon", default="9606")
    ap.add_argument("--enzsub")
    ap.add_argument("--reviewed")
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    taxid = f"taxid:{args.taxon}"

    edges = set()
    n_intact = 0
    for line in intact_lines(args.intact):
        if line.startswith("#"):
            continue
        c = line.rstrip("\n").split("\t")
        if not (c[9].split("(")[0] == taxid and c[10].split("(")[0] == taxid):
            continue
        m = MISCORE.search(c[14])
        if not m or float(m.group(1)) < args.miscore:
            continue
        a, b = accession(c[0], c[2]), accession(c[1], c[3])
        if a and b and a != b:
            edges.add(frozenset((a, b)))
            n_intact += 1
    print(f"IntAct: {len(edges)} edges with miscore >= {args.miscore}")

    if args.enzsub:
        with open(args.enzsub) as handle:
            header = handle.readline().rstrip("\n").split("\t")
            e_col, s_col = header.index("enzyme"), header.index("substrate")
            mod_col = header.index("modification") if "modification" in header else None
            before = len(edges)
            for line in handle:
                c = line.rstrip("\n").split("\t")
                if mod_col is not None and c[mod_col] != "phosphorylation":
                    continue
                a, b = c[e_col].split("-")[0], c[s_col].split("-")[0]
                if a != b and not a.startswith("COMPLEX") and not b.startswith("COMPLEX"):
                    edges.add(frozenset((a, b)))
        print(f"OmniPath enzsub: {len(edges) - before} new edges")

    if args.reviewed:
        reviewed = set(open(args.reviewed).read().split())
        edges = {e for e in edges if e <= reviewed}
        print(f"reviewed proteins only: {len(edges)} edges")

    pairs = sorted(tuple(sorted(e)) for e in edges)
    graph = ig.Graph.TupleList(pairs, directed=False)
    largest = graph.connected_components().giant()
    with open(args.output, "w") as out:
        for e in largest.es:
            a, b = sorted((largest.vs[e.source]["name"], largest.vs[e.target]["name"]))
            out.write(f"{a}\t{b}\n")
    print(f"largest connected component: {largest.vcount()} proteins, {largest.ecount()} edges")


if __name__ == "__main__":
    main()
