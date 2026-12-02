"""Generate an Indonesian A-Z frequency dictionary from wordfreq."""
import json
import re
from pathlib import Path

from wordfreq import top_n_list, zipf_frequency

OUTPUT = Path(__file__).with_name("kamus_indonesia.json")
WORD_PATTERN = re.compile(r"^[A-Z]{2,15}$")


def generate(output=OUTPUT):
    rows, seen = [], set()
    candidates = top_n_list("id", 25000)
    scores = []
    for raw in candidates:
        word = raw.upper()
        if not WORD_PATTERN.fullmatch(word) or word in seen:
            continue
        score = float(zipf_frequency(raw, "id"))
        if score <= 0:
            continue
        seen.add(word)
        scores.append((word, score))
    low = min((s for _, s in scores), default=0.0)
    high = max((s for _, s in scores), default=1.0)
    for word, score in scores:
        # Linear normalization preserves relative ordering while keeping C2 in [0.1, 1.0].
        normalized = 0.1 + 0.9 * ((score - low) / (high - low) if high > low else 1.0)
        rows.append({"word": word, "frequency": round(normalized, 6)})
    payload = {"language": "id", "source": "wordfreq", "count": len(rows), "words": rows}
    Path(output).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return len(rows)


if __name__ == "__main__":
    print(f"Tersimpan {generate()} kata ke {OUTPUT}")
