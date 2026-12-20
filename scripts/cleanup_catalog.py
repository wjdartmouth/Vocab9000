#!/usr/bin/env python3
"""Patch bundled catalog gloss leftovers without changing stable IDs.

Cleans ECDICT artifacts (domain tags, abbr./morphology notes, ASCII ellipses)
and applies editor overrides for starter words and known sense mismatches.
Traditional Chinese is regenerated with OpenCC.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

from opencc import OpenCC

ROOT = Path(__file__).resolve().parents[1]
CATALOG_PATH = ROOT / "Vocab9000/Resources/longman9000.json"

DOMAIN_RE = re.compile(r"\[[^\]]+\]")
ABBR_RE = re.compile(r"^abbr\.\s*", re.I)
AUX_RE = re.compile(r"(^|；)\s*aux\.\s*", re.I)
NOTE_RE = re.compile(r"[（(][^）)]*(?:的复数|等于)[^）)]*[)）]")
MORPH_RE = re.compile(
    r"[（(]?\s*[A-Za-z][A-Za-z\-']*\s*的(?:现在分词|过去分词|过去式和过去分词|过去式|复数)\s*[)）]?"
)
BARE_MORPH_RE = re.compile(
    r"^[A-Za-z][A-Za-z\-']*的(?:现在分词|过去分词|过去式和过去分词|过去式)$"
)

# (word, sense or "", pos primary or "") -> gloss
ZH_OVERRIDES: dict[tuple[str, str, str], str] = {
    ("a", "", "article"): "一个；不定冠词",
    ("abbreviate", "", "verb"): "缩写；使简略；缩短",
    ("aboard", "1", "preposition"): "在船（飞机、火车）上",
    ("about", "1", "preposition"): "关于；大约；在周围",
    ("about", "2", "adverb"): "大约；到处；在附近",
    ("about", "3", "adjective"): "即将的；大约的",
    ("above", "1", "adverb"): "在上面；超过",
    ("above", "2", "adjective"): "上述的；上面的",
    ("abroad", "", "adverb"): "在国外；到国外",
    ("abstract", "2", "noun"): "摘要；抽象概念",
    ("academic", "2", "noun"): "学者；大学教师",
    ("access", "1", "noun"): "通道；机会；使用权",
    ("access", "2", "verb"): "访问；使用；接近",
    ("accident", "", "noun"): "事故；意外",
    ("according", "", "preposition"): "根据；按照",
    ("born", "1", "verb"): "出生的；天生的",
    ("burger", "", "noun"): "汉堡包",
    ("cannot", "", ""): "无法；不能",
    ("cosmetics", "", "noun"): "化妆品",
    ("could", "", ""): "可以；能",
    ("bow", "1", "verb"): "鞠躬；弯腰",
    ("bow", "2", "noun"): "弓；蝴蝶结；船头",
    ("burnt", "2", "adjective"): "烧焦的；烧伤的",
    ("chewing", "", "noun"): "咀嚼",
    ("close", "1", "verb"): "关闭；结束；靠近",
    ("close", "4", "noun"): "结束；终止",
    ("content", "1", "noun"): "内容；目录",
    ("content", "2", "adjective"): "满足的；满意的",
    ("contract", "2", "verb"): "订约；收缩；感染",
    ("CV", "", "noun"): "简历",
    ("desert", "1", "noun"): "沙漠；荒漠",
    ("DVD", "", "noun"): "数字激光视盘",
    ("focussed", "", "adjective"): "专注的；聚焦的",
    ("focused", "", "adjective"): "专注的；聚焦的",
    ("frying", "", "noun"): "油炸；煎炒",
    ("hard-working", "", "adjective"): "勤奋的；努力工作的",
    ("lead", "2", "noun"): "领先；主角；铅",
    ("may", "1", "modal"): "可以；可能",
    ("might", "1", "modal"): "可能；也许",
    ("might", "2", "noun"): "力量；权力",
    ("let's", "", ""): "让我们",
    ("live", "1", "verb"): "居住；生活；活着",
    ("live", "3", "adverb"): "现场直播地",
    ("megabyte", "", "noun"): "兆字节",
    ("ought", "", ""): "应该",
    ("poised", "", "adjective"): "沉着的；准备好的",
    ("present", "1", "adjective"): "现在的；出席的",
    ("present", "2", "verb"): "赠送；介绍；呈现",
    ("present", "3", "noun"): "礼物；现在",
    ("present", "", "noun"): "礼物；现在",
    ("produce", "2", "noun"): "农产品；物产",
    ("proven", "1", "adjective"): "被证明的；经过验证的",
    ("record", "2", "verb"): "记录；记载；录音",
    ("shall", "", ""): "将；会",
    ("should", "", ""): "应该",
    ("stolen", "2", "adjective"): "被偷的；偷来的",
    ("stuck", "2", "adjective"): "卡住的；动不了的",
    ("tear", "1", "noun"): "眼泪；泪珠",
    ("the", "2", "adverb"): "越…越…",
    ("timescale", "", "noun"): "时间范围；时间尺度",
    ("wi-fi", "", "noun"): "无线网络；Wi-Fi",
    ("wind", "2", "verb"): "缠绕；蜿蜒；上发条",
    ("would", "", ""): "会；愿意",
}

JA_OVERRIDES: dict[tuple[str, str, str], str] = {
    ("about", "1", "preposition"): "…について,およそ,…の周りに",
    ("about", "2", "adverb"): "およそ,あちこち,近くに",
    ("about", "3", "adjective"): "もうすぐ…する,およそ",
    ("above", "1", "adverb"): "…の上に,上方に,超えて",
    ("above", "2", "adjective"): "上述の,上記の",
    ("abstract", "2", "noun"): "要約,抽象概念",
    ("access", "1", "noun"): "利用する権利,接近,入手",
    ("access", "2", "verb"): "利用する,アクセスする",
    ("accident", "", "noun"): "事故,偶然",
    ("bow", "1", "verb"): "おじぎをする,身をかがめる",
    ("bow", "2", "noun"): "弓,ちょう結び,船首",
    ("close", "1", "verb"): "閉じる,閉める,終える",
    ("close", "4", "noun"): "終わり,終結",
    ("content", "2", "adjective"): "満足している",
    ("lead", "2", "noun"): "先頭,主導権;鉛",
    ("live", "1", "verb"): "住む,生きる,暮らす",
    ("live", "3", "adverb"): "生で,実況で",
    ("present", "1", "adjective"): "出席している,現在の",
    ("present", "2", "verb"): "贈る,紹介する,示す",
    ("present", "3", "noun"): "贈り物,現在",
    ("present", "", "noun"): "贈り物,現在",
    ("produce", "2", "noun"): "農産物,生産物",
    ("record", "2", "verb"): "記録する,録音する",
    ("tear", "1", "noun"): "涙",
    ("the", "2", "adverb"): "…すればするほど",
    ("wind", "2", "verb"): "巻く,曲がりくねる,ねじを巻く",
}


def primary_pos(pos: str | None) -> str:
    if not pos:
        return ""
    return pos.split(",")[0].strip().lower()


def lookup(table: dict[tuple[str, str, str], str], entry: dict) -> str | None:
    word = entry["word"]
    sense = entry.get("sense") or ""
    pos = primary_pos(entry.get("pos"))
    keys = [
        (word, sense, pos),
        (word, sense, ""),
        (word.lower(), sense, pos),
        (word.lower(), sense, ""),
    ]
    if not sense:
        keys.extend([
            (word, "", pos),
            (word, "", ""),
            (word.lower(), "", pos),
            (word.lower(), "", ""),
        ])
    for key in keys:
        if key in table:
            return table[key]
    return None


def clean_zh(text: str) -> str:
    text = (text or "").replace("...", "…").strip()
    text = ABBR_RE.sub("", text)
    text = AUX_RE.sub(r"\1", text)
    text = DOMAIN_RE.sub("", text)
    text = NOTE_RE.sub("", text)
    text = MORPH_RE.sub("", text)
    text = BARE_MORPH_RE.sub("", text)
    text = text.replace("（）", "").replace("()", "")
    text = re.sub(r"[；;]{2,}", "；", text)
    text = re.sub(r"\s+", "", text) if re.search(r"[\u4e00-\u9fff]", text) else text
    return text.strip(" ；;，,")


def apply_cleanup(entries: list[dict]) -> dict[str, int]:
    cc = OpenCC("s2tw")
    stats = {"zh_override": 0, "ja_override": 0, "zh_cleaned": 0}
    for entry in entries:
        zh_override = lookup(ZH_OVERRIDES, entry)
        ja_override = lookup(JA_OVERRIDES, entry)
        if ja_override:
            entry["ja"] = ja_override
            stats["ja_override"] += 1
        original = entry.get("zhHans") or ""
        cleaned = zh_override or clean_zh(original)
        if not cleaned:
            cleaned = original
        if cleaned != original:
            stats["zh_cleaned"] += 1
        if zh_override:
            stats["zh_override"] += 1
        entry["zhHans"] = cleaned
        entry["zhHant"] = cc.convert(cleaned) if cleaned else (entry.get("zhHant") or "")
    return stats


def main() -> None:
    entries = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    stats = apply_cleanup(entries)
    CATALOG_PATH.write_text(
        json.dumps(entries, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print("wrote", CATALOG_PATH, "entries", len(entries), stats)
    leftovers = []
    for entry in entries:
        zh = entry.get("zhHans") or ""
        if (
            "..." in zh
            or "[" in zh
            or zh.lower().startswith("abbr")
            or "的过去" in zh
            or "的现在分词" in zh
        ):
            leftovers.append((entry["word"], zh))
    print("remaining flagged", len(leftovers))
    for row in leftovers[:20]:
        print(" ", row)
    for word in ("a", "about", "close", "lead", "present"):
        print(word, [e for e in entries if e["word"] == word])


if __name__ == "__main__":
    main()
