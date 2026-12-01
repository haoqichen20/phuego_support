#!/usr/bin/env python3
"""Degree-preserving, connected random networks (Haoqi Chen's generate_random_net.py, seeded).

Each network keeps the reference network's degree sequence (igraph Degree_Sequence, method "vl",
which gives simple graphs) and is redrawn until it is connected. Network i is drawn with seed
base_seed + i, so a run is reproducible and any index can be regenerated on its own.

Usage: generate_random_networks.py <network.tsv> <first index> <last index> <base seed>
Writes <i>.txt (two columns, no header) for i in [first, last].
"""
import random
import sys

import igraph as ig


def main():
    network_path, first, last, base_seed = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    network = ig.Graph.Read_Ncol(network_path, directed=False, weights=False)
    names = network.vs["name"]
    degree = network.degree(network.vs, mode="all", loops=False)
    for i in range(first, last + 1):
        random.seed(base_seed + i)  # python-igraph draws from Python's random module
        while True:
            net = ig.Graph.Degree_Sequence(degree, method="vl")
            if len(net.connected_components()) == 1:
                break
        with open(f"{i}.txt", "w") as out:
            for e in net.es:
                out.write(f"{names[e.source]}\t{names[e.target]}\n")


if __name__ == "__main__":
    main()
