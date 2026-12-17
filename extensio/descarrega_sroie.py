"""Descarrega exemples de SROIE (imatge + JSON). Vegeu README.md."""

import argparse
import json
from pathlib import Path

from datasets import load_dataset

DATASET = "jsdnrs/ICDAR2019-SROIE"


def descarrega(n, split, sortida):
    sortida.mkdir(parents=True, exist_ok=True)
    dataset = load_dataset(DATASET, split=f"{split}[:{n}]")

    for tiquet in dataset:
        clau = tiquet["key"]
        tiquet["image"].convert("RGB").save(sortida / f"{clau}.jpg", quality=95)

        anotacio = {
            "key": clau,
            "image_size": dict(tiquet["image_size"]),
            "entities": dict(tiquet["entities"]),
            "words": list(tiquet["words"]),
            "bboxes": [list(map(int, caixa)) for caixa in tiquet["bboxes"]],
        }
        with open(sortida / f"{clau}.json", "w", encoding="utf-8") as f:
            json.dump(anotacio, f, ensure_ascii=False, indent=2)

    print(f"S'han desat {len(dataset)} exemples de {split} a {sortida}")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--n", type=int, default=20)
    parser.add_argument("--split", default="train", choices=["train", "test"])
    parser.add_argument("--sortida", type=Path,
                        default=Path(__file__).resolve().parent / "dataset_anotat")
    args = parser.parse_args()
    descarrega(args.n, args.split, args.sortida)


if __name__ == "__main__":
    main()
