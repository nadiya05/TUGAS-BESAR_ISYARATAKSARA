"""Sub-anagram matching and SAW ranking for Indonesian word suggestions."""
from collections import Counter
import json
import math
from pathlib import Path


def load_dictionary(path):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    entries = data.get("words", data)
    if isinstance(entries, dict):
        entries = [{"word": word, "frequency": freq} for word, freq in entries.items()]
    return [(str(row["word"]).upper(), float(row.get("frequency", row.get("c2", 0.1)))) for row in entries]


def predict_words(letters, confidences, dictionary, limit=12, weights=(0.4, 0.3, 0.3)):
    """Return ranked dicts. confidences maps each letter to RF probability (or list)."""
    stock = Counter(str(x).upper() for x in letters if len(str(x)) == 1)
    if not stock:
        return []
    def confidence(letter):
        values = confidences.get(letter, 0.0)
        if isinstance(values, (list, tuple)):
            return sum(values) / len(values) if values else 0.0
        return float(values)
    # Generated wordfreq C2 is already normalized to [0.1, 1.0]. Preserve it;
    # older demo dictionaries with raw counts use the legacy log normalization.
    normalized_c2 = bool(dictionary) and all(0.1 <= frequency <= 1.0 for _, frequency in dictionary)
    found = []
    for word, frequency in dictionary:
        counts = Counter(word)
        if not word or not counts or not counts <= stock:
            continue
        c1 = len(word) / sum(stock.values())
        c2 = max(frequency, 0) if normalized_c2 else math.log1p(max(frequency, 0))
        c3 = sum(confidence(c) * n for c, n in counts.items()) / len(word)
        found.append({"word": word, "c1": c1, "c2_raw": c2, "c3": c3})
    raw = "".join(str(x).upper() for x in letters if len(str(x)) == 1)
    if not found:
        c3 = sum(confidence(c) for c in raw) / len(raw)
        return [{"word": raw, "c1": 1.0, "c2": 0.1, "c3": c3,
                 "score": weights[0] + weights[1] * 0.1 + weights[2] * c3,
                 "fallback": True}] if raw else []
    max_freq = max(x["c2_raw"] for x in found) or 1.0
    for row in found:
        raw_c2 = row.pop("c2_raw")
        row["c2"] = raw_c2 if normalized_c2 else raw_c2 / max_freq
        row["score"] = sum(w * row[c] for w, c in zip(weights, ("c1", "c2", "c3")))
    ranked = sorted(found, key=lambda x: (-x["score"], -len(x["word"]), x["word"]))[:limit]
    if raw and all(row["word"] != raw for row in ranked):
        c3 = sum(confidence(c) for c in raw) / len(raw)
        ranked.append({"word": raw, "c1": 1.0, "c2": 0.1, "c3": c3,
                       "score": weights[0] + weights[1] * 0.1 + weights[2] * c3,
                       "fallback": True})
    return ranked
