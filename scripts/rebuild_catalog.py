#!/usr/bin/env python3
"""Rebuild Vocab9000/Resources/longman9000.json from open sources.

Sources (downloaded separately, not committed):
- Existing catalog JSON (stable IDs + Japanese glosses)
- Longman Communication 9000 txt/PDF (POS + High/Medium/Low bands)
- Longman Communication 3000 JSON (S1–W3 markers)
- ECDICT CSV (learner Chinese glosses + IPA)
"""

from __future__ import annotations

import csv
import json
import re
import sys
import unicodedata
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from opencc import OpenCC
import pymupdf

from cleanup_catalog import apply_cleanup

ROOT = Path(__file__).resolve().parents[1]
DATA = Path("/tmp/vocab-data")
CATALOG_PATH = ROOT / "Vocab9000/Resources/longman9000.json"

POS_TOKEN = (
    r"(?:indefinite article|definite article|modal verb|auxiliary verb|"
    r"predeterminer|determiner|preposition|conjunction|interjection|"
    r"adjective|pronoun|adverb|number|noun|verb|article|modal|auxiliary)"
)
ENTRY_RE = re.compile(
    rf"([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ\-\'./]*(?:\s+[A-Za-zÀ-ÿ][A-Za-zÀ-ÿ\-\'./]*)*)(\d)?\s*"
    rf"({POS_TOKEN}(?:\s*,\s*{POS_TOKEN})*)",
    re.I,
)
TXT_RE = re.compile(r"^(\S+)(?:\s+(\d+))?\s+(.+)$")

POS_PREFIX = {
    "noun": ("n.", "n "),
    "verb": ("v.", "vt.", "vi.", "v ", "vt ", "vi "),
    "adjective": ("a.", "adj.", "a ", "adj ", "s."),
    "adverb": ("adv.", "ad.", "adv ", "ad ", "r."),
    "preposition": ("prep.", "prep "),
    "pronoun": ("pron.", "pron "),
    "conjunction": ("conj.", "conj "),
    "determiner": ("art.", "det.", "art ", "det "),
    "article": ("art.", "art "),
    "interjection": ("int.", "interj.", "int "),
    "number": ("num.", "num "),
    "pronounoun": (),
}

DOMAIN_RE = re.compile(r"^\[.+?\]")
SENSE_SPLIT = re.compile(r"[,，;；/、]+")
IPA_MAP = str.maketrans({
    "ә": "ə",
    "ɛ": "e",
    ":": "ː",
    "'": "ˈ",
    ",": "ˌ",
})
GLOSS_OVERRIDES = {
    ("it", "noun", ""): "信息技术",
    ("IT", "noun", ""): "信息技术",
    ("kilo", "noun", ""): "千克；公斤",
    ("about", "adjective", "3"): "即将的；大约的",
    ("dear", "interjection", ""): "哎呀；天哪",
}


def fold(word: str) -> str:
    nfkd = unicodedata.normalize("NFKD", word)
    return "".join(ch for ch in nfkd if not unicodedata.combining(ch)).lower()


def parse_txt_pos() -> dict[tuple[str, str], str]:
    out: dict[tuple[str, str], str] = {}
    path = DATA / "lc9000.txt"
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line:
            continue
        m = TXT_RE.match(line)
        if not m:
            continue
        word, sense, pos = m.group(1), m.group(2) or "", m.group(3).strip()
        pos = pos.replace(" ,", ",").replace(", ", ",")
        if pos and pos != "-":
            out[(word.lower(), sense)] = pos
            out.setdefault((word.lower(), ""), pos)
    return out


def parse_pdf_bands() -> tuple[dict[tuple[str, str], tuple[str, str]], dict[str, list]]:
    doc = pymupdf.open(DATA / "lc9000.pdf")
    exact: dict[tuple[str, str], tuple[str, str]] = {}
    by_word: dict[str, list] = defaultdict(list)

    def add(word: str, sense: str | None, pos: str | None, band: str) -> None:
        key = (word.lower(), sense or "")
        exact[key] = (band, pos or "")
        by_word[word.lower()].append((sense or "", band, pos or ""))
        folded = fold(word)
        if folded != word.lower():
            exact.setdefault((folded, sense or ""), (band, pos or ""))
            by_word[folded].append((sense or "", band, pos or ""))

    for page in doc:
        raw = []
        for block in page.get_text("dict")["blocks"]:
            if block.get("type") != 0:
                continue
            for line in block["lines"]:
                text = "".join(span["text"] for span in line["spans"]).strip()
                if not text or re.search(r"[\u4e00-\u9fff]", text):
                    continue
                x0 = min(span["bbox"][0] for span in line["spans"])
                y0 = min(span["bbox"][1] for span in line["spans"])
                if x0 >= 470:
                    continue
                band = "high" if x0 < 200 else ("medium" if x0 < 360 else "low")
                raw.append((band, y0, x0, text.replace("•", "").strip()))
        raw.sort(key=lambda t: ({"high": 0, "medium": 1, "low": 2}[t[0]], t[1], t[2]))
        stitched: list[tuple[str, float, float, str]] = []
        for band, y0, x0, text in raw:
            if (
                not text
                or text.isdigit()
                or "frequency" in text.lower()
                or text.lower().startswith("longman")
                or text == "3000"
            ):
                continue
            if stitched and stitched[-1][0] == band and (
                stitched[-1][3].endswith(",")
                or (re.match(rf"^{POS_TOKEN}", text, re.I) and not ENTRY_RE.search(text))
            ):
                prev = stitched[-1]
                stitched[-1] = (band, prev[1], prev[2], prev[3] + " " + text)
            else:
                stitched.append((band, y0, x0, text))
        for band, _, _, text in stitched:
            found = list(ENTRY_RE.finditer(text))
            if found:
                for match in found:
                    add(
                        match.group(1).strip(),
                        match.group(2),
                        re.sub(r"\s+", " ", match.group(3).lower()),
                        band,
                    )
                rest = text
                for match in found:
                    rest = rest.replace(match.group(0), " ", 1)
                rest = re.sub(r"\s+", " ", rest).strip(" ,")
                if rest:
                    token = rest.split()[0]
                    add(token, None, None, band)
            else:
                token = text.split()[0]
                add(token, None, None, band)
    return exact, by_word


def load_ecdict() -> dict[str, dict]:
    out: dict[str, dict] = {}
    with (DATA / "ecdict.csv").open(newline="", encoding="utf-8") as handle:
        for row in csv.DictReader(handle):
            word = row["word"].strip()
            out[word.lower()] = row
            out.setdefault(fold(word), row)
    return out


def load_sw_markers() -> dict[str, list[str]]:
    data = json.loads((DATA / "lc3000.json").read_text(encoding="utf-8"))
    out: dict[str, list[str]] = {}
    for row in data:
        word = row["word"].lower()
        freqs = row.get("frequencies") or []
        if freqs:
            out[word] = freqs
            out.setdefault(fold(word), freqs)
    return out


def primary_pos(pos: str | None) -> str:
    if not pos:
        return ""
    return pos.split(",")[0].strip().lower()


def clean_zh_line(line: str) -> str:
    line = line.replace("\\n", "\n").strip()
    line = DOMAIN_RE.sub("", line).strip()
    line = re.sub(r"\[[^\]]+\]", "", line).strip()
    line = re.sub(r"^abbr\.\s*", "", line, flags=re.I)
    line = re.sub(
        r"^(n|v|vt|vi|a|adj|adv|ad|prep|pron|conj|art|det|int|interj|num|pl|s|r)\.\s*",
        "",
        line,
        flags=re.I,
    )
    line = line.replace("...", "…")
    line = line.replace("\\r", "").strip(" ;,")
    return line


def pick_zh(translation: str, pos: str | None) -> tuple[str, bool]:
    if not translation:
        return "", False
    raw_lines = [ln.strip() for ln in translation.replace("\\n", "\n").splitlines() if ln.strip()]
    learner = [ln for ln in raw_lines if not DOMAIN_RE.match(ln)]
    if not learner:
        learner = raw_lines
    wanted = primary_pos(pos)
    prefixes = POS_PREFIX.get(wanted, ())
    matched = []
    if prefixes:
        for ln in learner:
            low = ln.lower()
            if any(low.startswith(p) for p in prefixes):
                matched.append(ln)
    pos_matched = bool(matched)
    chosen = matched or learner
    glosses: list[str] = []
    for ln in chosen[:2]:
        cleaned = clean_zh_line(ln)
        if not cleaned:
            continue
        parts = [p.strip() for p in SENSE_SPLIT.split(cleaned) if p.strip()]
        for part in parts:
            if part not in glosses:
                glosses.append(part)
            if len(glosses) >= 3:
                break
        if len(glosses) >= 3:
            break
    text = "；".join(glosses)
    if len(text) > 24:
        text = "；".join(glosses[:2])
    return text, pos_matched


def format_phonetic(raw: str | None) -> str | None:
    if not raw:
        return None
    text = raw.strip().strip("/").lstrip("'ˈ")
    text = text.translate(IPA_MAP)
    if not text:
        return None
    return f"/{text}/"


def infer_pos_from_ecdict(translation: str) -> str | None:
    mapping = [
        ("n.", "noun"),
        ("vt.", "verb"),
        ("vi.", "verb"),
        ("v.", "verb"),
        ("adj.", "adjective"),
        ("a.", "adjective"),
        ("adv.", "adverb"),
        ("ad.", "adverb"),
        ("prep.", "preposition"),
        ("pron.", "pronoun"),
        ("conj.", "conjunction"),
        ("art.", "determiner"),
        ("int.", "interjection"),
        ("num.", "number"),
    ]
    first = (translation or "").replace("\\n", "\n").splitlines()
    line = next((ln.strip().lower() for ln in first if ln.strip() and not DOMAIN_RE.match(ln.strip())), "")
    for prefix, pos in mapping:
        if line.startswith(prefix):
            return pos
    return None


def fill_missing_bands(rebuilt: list[dict], ecdict: dict[str, dict]) -> None:
    by_word: dict[str, str] = {}
    for entry in rebuilt:
        if entry.get("band"):
            by_word.setdefault(entry["word"].lower(), entry["band"])
    ranks: list[tuple[int, str]] = []
    seen = set()
    for entry in rebuilt:
        word = entry["word"].lower()
        if word in seen:
            continue
        seen.add(word)
        row = ecdict.get(word) or ecdict.get(fold(word)) or {}
        try:
            frq = int(row.get("frq") or 0)
        except ValueError:
            frq = 0
        if frq > 0:
            ranks.append((frq, word))
    ranks.sort()
    tercile = max(len(ranks) // 3, 1)
    rank_band = {}
    for i, (_, word) in enumerate(ranks):
        if i < tercile:
            rank_band[word] = "high"
        elif i < tercile * 2:
            rank_band[word] = "medium"
        else:
            rank_band[word] = "low"
    for entry in rebuilt:
        if entry.get("band"):
            continue
        word = entry["word"].lower()
        entry["band"] = by_word.get(word) or rank_band.get(word) or "low"


def lookup_band(entry: dict, exact, by_word) -> tuple[str | None, str | None]:
    word = entry["word"]
    sense = entry.get("sense") or ""
    keys = [(word.lower(), sense), (fold(word), sense), (word.lower(), ""), (fold(word), "")]
    for key in keys:
        if key in exact:
            band, pos = exact[key]
            return band, pos or None
    for key in (word.lower(), fold(word)):
        opts = by_word.get(key) or []
        if opts:
            return opts[0][1], opts[0][2] or None
    return None, None


def main() -> None:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    txt_pos = parse_txt_pos()
    exact, by_word = parse_pdf_bands()
    ecdict = load_ecdict()
    sw = load_sw_markers()
    cc = OpenCC("s2tw")

    rebuilt = []
    stats = defaultdict(int)
    for entry in catalog:
        old_pos = entry.get("pos")
        sense = entry.get("sense")
        word = entry["word"]
        band, pdf_pos = lookup_band(entry, exact, by_word)
        row = ecdict.get(word.lower()) or ecdict.get(fold(word))
        pos = (
            old_pos
            or txt_pos.get((word.lower(), sense or ""))
            or txt_pos.get((word.lower(), ""))
            or pdf_pos
            or infer_pos_from_ecdict(row.get("translation", "") if row else "")
        )
        if pos:
            pos = pos.replace(" ,", ",").replace(", ", ",")
        override = GLOSS_OVERRIDES.get((word, primary_pos(pos), sense or "")) or GLOSS_OVERRIDES.get((word, primary_pos(pos), ""))
        zh, pos_matched = pick_zh(row.get("translation", "") if row else "", pos)
        if override:
            zh = override
            stats["zh_override"] += 1
        elif zh and pos_matched:
            stats["zh_ecdict"] += 1
        elif zh:
            stats["zh_ecdict_loose"] += 1
        else:
            zh = entry.get("zhHans") or ""
            stats["zh_fallback"] += 1
        zh_hant = cc.convert(zh) if zh else (entry.get("zhHant") or "")
        phonetic = format_phonetic(row.get("phonetic") if row else None)
        markers = sw.get(word.lower()) or sw.get(fold(word)) or []
        new = {
            "word": word,
            "ja": entry.get("ja"),
            "zhHans": zh,
            "zhHant": zh_hant,
            "keyPos": old_pos or "",
        }
        if pos:
            new["pos"] = pos
            stats["pos"] += 1
        if sense:
            new["sense"] = sense
        if band:
            new["band"] = band
            stats[f"band_{band}"] += 1
        if markers:
            new["freq"] = markers
            stats["freq"] += 1
        if phonetic:
            new["phonetic"] = phonetic
            stats["phonetic"] += 1
        rebuilt.append(new)

    fill_missing_bands(rebuilt, ecdict)
    stats["band_filled"] = sum(1 for e in rebuilt if e.get("band"))
    stats.update(apply_cleanup(rebuilt))

    CATALOG_PATH.write_text(
        json.dumps(rebuilt, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print("wrote", CATALOG_PATH, "entries", len(rebuilt))
    print(dict(stats))
    for sample in ("ability", "abnormal", "abstract", "about", "my", "challenge", "abandon"):
        hits = [e for e in rebuilt if e["word"] == sample]
        print(sample, hits)


if __name__ == "__main__":
    main()
