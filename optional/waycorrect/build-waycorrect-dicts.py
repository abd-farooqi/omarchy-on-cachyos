#!/usr/bin/env python3
"""
Build curated validation and misspelling dictionaries for waycorrect from
SCOWL (en_US-large via unmunch) and Streetside Software's cspell-dicts.
"""

from __future__ import annotations

import re
import subprocess
import sys
import tempfile
import urllib.request
from importlib.resources import files
from pathlib import Path

from symspellpy import SymSpell, Verbosity

BASE = "https://raw.githubusercontent.com/streetsidesoftware/cspell-dicts/main/dictionaries"
OUT_DIR = Path.home() / ".local" / "share" / "waycorrect"

CURATED_FILES = [
    "en_US/src/additional_words.txt",
    "en_GB/src/additional_words.txt",
    "en_shared/src/shared-additional-words.txt",
    "en_shared/src/shared-additional-words-ize.txt",
    "en_shared/src/shared-additional-words-ise.txt",
    "en-slang/src/en-slang.txt",
    "people-names/src/names.txt",
    "companies/src/companies.txt",
    "software-terms/src/coding-terms.txt",
    "software-terms/src/software-terms.txt",
    "software-terms/src/software-tools.txt",
    "software-terms/src/software-services.txt",
    "software-terms/src/network-os.txt",
    "software-terms/src/network-protocols.txt",
    "software-terms/src/cybersecurity-terms.txt",
    "software-terms/src/computing-acronyms.txt",
    "fullstack/src/fullstack.txt",
    "fullstack/src/tools-and-services.txt",
    "git/src/terms.txt",
    "git/src/additional_words.txt",
    "docker/src/docker-words.txt",
    "shell/src/command-words.txt",
    "shell/src/shell-bash-words.txt",
    "shell/src/shell-sh-words.txt",
    "shell/src/shell-zsh-words.txt",
    "typescript/src/typescript.txt",
    "typescript/src/ecosystem-terms.txt",
    "node/src/node.txt",
    "npm/src/npm.txt",
    "npm/src/tools.txt",
    "python/src/additional_words.txt",
    "python/src/common_packages.txt",
]

MISSPELLING_FILES = [
    "en-common-misspellings/src/dict-en.txt",
    "en-common-misspellings/src/dict-en-us.txt",
    "en-common-misspellings/src/fromCrateTypos/dict-en.txt",
    "en-common-misspellings/src/fromCrateTypos/dict-en-us.txt",
    "en-common-misspellings/src/wikipedia/dict-en.txt",
    "en-common-misspellings/src/wikipedia/dict-en-us.txt",
]


def fetch(rel: str) -> str:
    with urllib.request.urlopen(f"{BASE}/{rel}", timeout=20) as resp:
        return resp.read().decode("utf-8", errors="ignore")


def parse_wordlist(text: str) -> set[str]:
    words: set[str] = set()
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or line.startswith(("!", "+", "~", "*")):
            continue
        for tok in re.split(r"[\s,/]+", line):
            w = tok.strip().lower()
            if len(w) >= 3 and w.isascii() and w.isalpha():
                words.add(w)
    return words


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    valid: set[str] = set()

    with tempfile.TemporaryDirectory() as td:
        td_path = Path(td)
        dic = td_path / "en_US-large.dic"
        aff = td_path / "en_US-large.aff"
        dic.write_text(fetch("en_US/src/hunspell/en_US-large.dic"), encoding="utf-8")
        aff.write_text(fetch("en_US/src/hunspell/en_US-large.aff"), encoding="utf-8")
        res = subprocess.run(["unmunch", str(dic), str(aff)], capture_output=True, text=True, check=False)
        for line in res.stdout.splitlines():
            w = line.strip().lower()
            if len(w) >= 3 and w.isascii() and w.isalpha():
                valid.add(w)

    for rel in CURATED_FILES:
        try:
            valid |= parse_wordlist(fetch(rel))
        except Exception as exc:
            print(f"Warning: failed fetching {rel}: {exc}", file=sys.stderr)

    sym = SymSpell(max_dictionary_edit_distance=2, prefix_length=7)
    sym.load_dictionary(str(files("symspellpy") / "frequency_dictionary_en_82_765.txt"), 0, 1)

    misspellings: dict[str, str] = {}
    for rel in MISSPELLING_FILES:
        try:
            txt = fetch(rel)
        except Exception as exc:
            print(f"Warning: failed fetching {rel}: {exc}", file=sys.stderr)
            continue
        for line in txt.splitlines():
            line = line.split("#", 1)[0].strip()
            if not line or "->" not in line:
                continue
            left, right = line.split("->", 1)
            left = left.lstrip("!~+*").strip().lower()
            choices = [c.strip().lower() for c in right.split(",") if c.strip()]
            if len(choices) != 1:
                continue
            target = choices[0]
            if not (len(left) >= 3 and left.isascii() and left.isalpha()):
                continue
            if not (len(target) >= 2 and target.isascii() and target.isalpha()):
                continue
            if left == target:
                continue
            ex = sym.lookup(left, Verbosity.TOP, max_edit_distance=0)
            if ex and ex[0].count >= 2_000_000:
                continue
            misspellings.setdefault(left, target)

    valid -= set(misspellings.keys())

    (OUT_DIR / "valid_words.txt").write_text("\n".join(sorted(valid)) + "\n", encoding="utf-8")
    (OUT_DIR / "misspellings.tsv").write_text(
        "\n".join(f"{k}\t{v}" for k, v in sorted(misspellings.items())) + "\n",
        encoding="utf-8",
    )
    print(f"Built dictionaries: valid_words={len(valid):,}, misspellings={len(misspellings):,}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
