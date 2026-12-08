#!/usr/bin/env python3
"""Build the static files phuEGO needs for a species (the folder for --predefined_support_data).

Writes into --outdir:
- proteome/ and intact/: gene sets in phuEGO's format. <code>.txt (protein, terms), <code>_count.txt
  (proteins per term), <code>_descr.txt (term names). intact/ keeps the proteins of the network only.
  P, F, C: GO terms, as annotated; K: KEGG pathways; R: Reactome pathways (lowest level); RT: all levels.
- pfam_domains.txt: tyrosine (yk) and other (stk) kinases, by Pfam domain (reviewed and network proteins).

receptor_tf.txt and uniprot_to_gene.tab are not built here.

Usage (mouse): build_static_files.py --network networks/resnikbma_raw.txt --go-annotation annotation.tsv.gz
    --obo go-basic.obo --taxon 10090 --kegg mmu --reactome "Mus musculus" --outdir static_files

KEGG data may only be downloaded through its API for academic use: https://www.kegg.jp/kegg/legal.html
"""
import argparse
import collections
import csv
import gzip
import os
import time
import urllib.error
import urllib.parse
import urllib.request

TYROSINE_KINASE = "PF07714"
# catalytic domains of the other kinases: protein, lipid, alpha, inositol phosphate and small-molecule kinases
OTHER_KINASES = ["PF00069", "PF00454", "PF01504", "PF01636", "PF02816", "PF03109",
                 "PF03770", "PF03881", "PF06090", "PF06702", "PF16474"]


def lines(url):
    """Lines of a URL, streamed; retried when the server is busy."""
    request = urllib.request.Request(url, headers={"User-Agent": "phuego_support"})
    for attempt in range(5):
        try:
            response = urllib.request.urlopen(request, timeout=120)
            break
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 502, 503) or attempt == 4:
                raise
            time.sleep(20 * (attempt + 1))
    with response:
        for line in response:
            yield line.decode("utf-8").rstrip("\r\n")


def go_sets(annotation, obo):
    names, term = {}, None
    with open(obo) as handle:
        for line in handle:
            if line.startswith("["):
                term = None
                is_term = line.startswith("[Term]")
            elif line.startswith("id: ") and is_term:
                term = line[4:].strip()
            elif line.startswith("name: ") and term:
                names[term] = line[6:].strip()
    sets = {c: collections.defaultdict(set) for c in "PFC"}
    with (gzip.open if annotation.endswith(".gz") else open)(annotation, "rt") as handle:
        for row in csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE):
            if row["go_id"] in names:
                sets[row["go_domain"]][row["uniprot_id"]].add(row["go_id"])
    return {c: (s, names) for c, s in sets.items()}


def kegg_sets(organism):
    names = {}
    for line in lines(f"https://rest.kegg.jp/list/pathway/{organism}"):
        pathway, name = line.split("\t")
        names[pathway] = name.rsplit(" - ", 1)[0]
    proteins = collections.defaultdict(set)
    for line in lines(f"https://rest.kegg.jp/conv/uniprot/{organism}"):
        gene, protein = line.split("\t")
        proteins[gene].add(protein.split(":")[1])
    sets = collections.defaultdict(set)
    for line in lines(f"https://rest.kegg.jp/link/pathway/{organism}"):
        gene, pathway = line.split("\t")
        for protein in proteins[gene]:
            sets[protein].add(pathway.split(":")[1])
    return {"K": (sets, names)}


def reactome_sets(species):
    out = {}
    for code, name in (("R", "UniProt2Reactome"), ("RT", "UniProt2Reactome_All_Levels")):
        sets, names = collections.defaultdict(set), {}
        for line in lines(f"https://reactome.org/download/current/{name}.txt"):
            if not line.endswith("\t" + species):
                continue
            protein, pathway, _, description = line.split("\t")[:4]
            sets[protein.split("-")[0]].add(pathway)
            names[pathway] = description
        out[code] = (sets, names)
    return out


def write_sets(folder, code, sets, names, keep=None):
    os.makedirs(folder, exist_ok=True)
    sets = {p: sorted(t) for p, t in sorted(sets.items()) if t and (keep is None or p in keep)}
    counts = collections.Counter(t for terms in sets.values() for t in terms)
    with open(f"{folder}/{code}.txt", "w") as out:
        out.writelines("\t".join([p, *terms]) + "\n" for p, terms in sets.items())
    with open(f"{folder}/{code}_count.txt", "w") as out:
        out.writelines(f"{t}\t{counts[t]}\n" for t in sorted(counts))
    with open(f"{folder}/{code}_descr.txt", "w") as out:
        out.writelines(f"{t}\t{names[t]}\n" for t in sorted(counts))
    print(f"{folder}/{code}: {len(sets)} proteins, {len(counts)} terms", flush=True)


def write_kinases(path, taxon, network):
    query = " OR ".join(f"xref:pfam-{d}" for d in [TYROSINE_KINASE, *OTHER_KINASES])
    url = "https://rest.uniprot.org/uniprotkb/stream?" + urllib.parse.urlencode(
        {"query": f"organism_id:{taxon} AND ({query})", "fields": "accession,reviewed,xref_pfam", "format": "tsv"})
    kinases = {"yk": set(), "stk": set()}
    for i, line in enumerate(lines(url)):
        protein, reviewed, domains = line.split("\t")
        if i and (reviewed == "reviewed" or protein in network):
            kinases["yk" if TYROSINE_KINASE in domains else "stk"].add(protein)
    with open(path, "w") as out:
        out.writelines("\t".join([k, *sorted(v)]) + "\n" for k, v in kinases.items())
    print(f"{path}: {', '.join(f'{k} {len(v)}' for k, v in kinases.items())}", flush=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--network", required=True, help="reference network (first two columns: UniProt accessions)")
    ap.add_argument("--go-annotation", required=True, help="TSV with uniprot_id, go_id and go_domain (P, F, C) columns")
    ap.add_argument("--obo", required=True)
    ap.add_argument("--taxon", required=True, type=int)
    ap.add_argument("--kegg", required=True, help="KEGG organism code, e.g. mmu")
    ap.add_argument("--reactome", required=True, help="Reactome species name, e.g. 'Mus musculus'")
    ap.add_argument("--outdir", required=True)
    args = ap.parse_args()

    with open(args.network) as handle:
        network = {p for line in handle for p in line.split()[:2]}
    os.makedirs(args.outdir, exist_ok=True)
    for build in (lambda: go_sets(args.go_annotation, args.obo), lambda: kegg_sets(args.kegg),
                  lambda: reactome_sets(args.reactome)):
        for code, (sets, names) in build().items():
            write_sets(f"{args.outdir}/proteome", code, sets, names)
            write_sets(f"{args.outdir}/intact", code, sets, names, keep=network)
    write_kinases(f"{args.outdir}/pfam_domains.txt", args.taxon, network)


if __name__ == "__main__":
    main()
