"""Manual ranking evaluation for the existing SAW word predictor.

This script only imports and calls word_predictor.predict_words; it does not
modify the predictor or the Random Forest training/evaluation artifacts.
"""
import csv
import json
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from word_predictor import load_dictionary, predict_words  # noqa: E402

WEIGHTS = (0.4, 0.3, 0.3)
# Test inputs are unordered letter buffers: each target must be constructible
# from its buffer under the predictor's sub-anagram rule.
TEST_CASES = [
    ("DI", "DI"), ("YA", "YA"), ("IA", "IA"), ("SI", "SI"), ("KU", "KU"),
    ("AKU", "AKU"), ("ADA", "ADA"), ("DAN", "DAN"), ("INI", "INI"),
    ("DARI", "DARI"), ("KITA", "KITA"), ("SAYA", "SAYA"), ("KAMU", "KAMU"),
    ("BUKA", "BUKA"), ("BAJU", "BAJU"), ("BUKU", "BUKU"), ("CINTA", "CINTA"),
    ("RUMAH", "RUMAH"), ("MAKAN", "MAKAN"), ("MINUM", "MINUM"),
    ("JALAN", "JALAN"), ("TEMAN", "TEMAN"), ("KASIH", "KASIH"),
    ("HIDUP", "HIDUP"), ("KERJA", "KERJA"), ("WAKTU", "WAKTU"),
    ("MALAM", "MALAM"), ("PAGI", "PAGI"), ("BESAR", "BESAR"),
    ("KOTA", "KOTA"), ("HARI", "HARI"), ("AIR", "AIR"), ("MATA", "MATA"),
    ("TIDUR", "TIDUR"), ("BAIK", "BAIK"),
]
# Keep short 1–2 letter buffers in the manual set; add a noise letter to longer
# buffers to create competing sub-anagram candidates while preserving targets.
TEST_CASES = [(buffer if index < 5 else buffer + "N", target)
              for index, (buffer, target) in enumerate(TEST_CASES)]


def main():
    dictionary_path = HERE / "kamus_indonesia.json"
    dictionary = load_dictionary(dictionary_path)
    dictionary_words = {word for word, _ in dictionary}
    for number, (buffer, target) in enumerate(TEST_CASES, 1):
        if target not in dictionary_words:
            raise ValueError(f"Test case {number}: target {target!r} tidak ada di kamus")
        if not Counter(target) <= Counter(buffer):
            raise ValueError(f"Test case {number}: {target!r} tidak terbentuk dari buffer {buffer!r}")

    # Stable per-letter confidence values stand in for classifier probabilities.
    # Keeping them fixed makes these manual SAW cases reproducible.
    confidences = {chr(letter): 0.70 + ((letter * 7) % 29) / 100 for letter in range(65, 91)}
    details = []
    examples = []
    ranking_sample = None
    top_k_hits = {1: 0, 3: 0, 5: 0}
    reciprocal_sum = 0.0

    for number, (buffer, target) in enumerate(TEST_CASES, 1):
        ranked = predict_words(list(buffer), confidences, dictionary,
                               limit=len(dictionary), weights=WEIGHTS)
        if number == 6:
            ranking_sample = {"buffer": buffer, "candidates": ranked[:15]}
        rank = next((i for i, row in enumerate(ranked, 1) if row["word"] == target), None)
        reciprocal = 1 / rank if rank else 0.0
        reciprocal_sum += reciprocal
        for k in top_k_hits:
            top_k_hits[k] += int(rank is not None and rank <= k)
        predictions = [row["word"] for row in ranked[:5]]
        details.append({
            "no": number, "buffer_huruf": buffer, "target_kata": target,
            "top_predictions": json.dumps(predictions, ensure_ascii=False),
            "posisi_rank": rank if rank is not None else "tidak_ditemukan",
            "reciprocal_rank": round(reciprocal, 8),
            "status_top1": bool(rank is not None and rank <= 1),
            "status_top3": bool(rank is not None and rank <= 3),
            "status_top5": bool(rank is not None and rank <= 5),
        })
        if len(examples) < 3:
            # Rows expose the same normalized criteria (R) and weighted value (V)
            # returned by the production prediction function.
            examples.append({
                "no": number, "buffer_huruf": buffer, "target_kata": target,
                "candidates": [{"rank": i, "word": row["word"],
                                "R": {"C1_panjang": row["c1"], "C2_frekuensi": row["c2"],
                                      "C3_confidence": row["c3"]},
                                "V": row["score"]}
                               for i, row in enumerate(ranked[:5], 1)],
            })

    n = len(TEST_CASES)
    metrics = {f"top_{k}_accuracy": top_k_hits[k] / n for k in top_k_hits}
    metrics["mrr"] = reciprocal_sum / n
    criteria = [
        {"kode": "C1", "kriteria": "Panjang kata / jumlah huruf buffer", "jenis": "benefit", "bobot": WEIGHTS[0]},
        {"kode": "C2", "kriteria": "Frekuensi kamus (C2 ternormalisasi, atau log1p/max untuk kamus lama)", "jenis": "benefit", "bobot": WEIGHTS[1]},
        {"kode": "C3", "kriteria": "Rata-rata confidence RF huruf penyusun kata", "jenis": "benefit", "bobot": WEIGHTS[2]},
    ]
    output_dir = HERE / "output" / "saw_evaluation"
    output_dir.mkdir(parents=True, exist_ok=True)
    with (output_dir / "test_case_results.csv").open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(details[0]))
        writer.writeheader()
        writer.writerows(details)
    summary = {
        "metode": "SAW word_predictor.predict_words", "jumlah_test_case": n,
        "kamus": str(dictionary_path.name), "bobot": criteria,
        "catatan": "Confidence huruf deterministik (0.70–0.98); tidak berasal dari inferensi model RF. Ranking diambil sampai seluruh kamus.",
        "metrics": metrics, "contoh_matriks_R_dan_nilai_V": examples,
    }
    (output_dir / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # Random Forest assets are stored as PNG/CSV under output/report_assets;
    # keep the SAW artifacts in their own output subfolder.
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    import numpy as np

    # Graph 1: SAW preference ranking for the first manual buffer.
    figure, axis = plt.subplots(figsize=(12, 6))
    sample_candidates = ranking_sample["candidates"]
    bars = axis.bar([row["word"] for row in sample_candidates],
                    [row["score"] for row in sample_candidates],
                    color="cornflowerblue", edgecolor="#243447", linewidth=0.8)
    axis.set_title(f'Ranking Prediksi Kata Terbaik - Metode SAW (Sampel Buffer: "{ranking_sample["buffer"]}")')
    axis.set_xlabel("Alternatif Kandidat Kata")
    axis.set_ylabel("Nilai Preferensi (V)")
    axis.set_ylim(0.0, 1.1)
    axis.grid(axis="y", linestyle="--", alpha=0.55)
    axis.set_axisbelow(True)
    axis.tick_params(axis="x", labelrotation=45)
    for bar in bars:
        axis.annotate(f"{bar.get_height():.3f}",
                      (bar.get_x() + bar.get_width() / 2, bar.get_height()),
                      xytext=(0, 3), textcoords="offset points", ha="center", va="bottom", fontsize=8)
    figure.tight_layout()
    figure.savefig(output_dir / "saw_ranking_preferensi.png", dpi=160, bbox_inches="tight")
    plt.close(figure)

    # Graph 2: normalized criteria for the five highest ranked alternatives.
    top_five = examples[0]["candidates"][:5]
    names = [row["word"] for row in top_five]
    criteria_names = [("C1_panjang", "C1 Panjang"),
                      ("C2_frekuensi", "C2 Frekuensi"),
                      ("C3_confidence", "C3 Confidence")]
    x = np.arange(len(names))
    width = 0.24
    figure, axis = plt.subplots(figsize=(10, 6))
    for index, (key, label) in enumerate(criteria_names):
        values = [row["R"][key] for row in top_five]
        axis.bar(x + (index - 1) * width, values, width, label=label)
    axis.set_title("Perbandingan Kriteria Kandidat Kata (Sampel Top 5)")
    axis.set_xlabel("Kandidat Kata")
    axis.set_ylabel("Nilai Kriteria Ternormalisasi")
    axis.set_xticks(x, names)
    axis.set_ylim(0.0, 1.1)
    axis.grid(axis="y", linestyle="--", alpha=0.55)
    axis.set_axisbelow(True)
    axis.legend(loc="upper right")
    figure.tight_layout()
    figure.savefig(output_dir / "saw_perbandingan_kriteria_top5.png", dpi=160, bbox_inches="tight")
    plt.close(figure)

    # Graph 3: metric scores and SAW criterion weights in one readable image.
    figure, (metric_axis, weight_axis) = plt.subplots(1, 2, figsize=(12, 5))
    metric_names = ["Top-1 Accuracy", "Top-3 Accuracy", "Top-5 Accuracy", "MRR"]
    metric_values = [metrics["top_1_accuracy"], metrics["top_3_accuracy"],
                     metrics["top_5_accuracy"], metrics["mrr"]]
    metric_bars = metric_axis.bar(metric_names, metric_values,
                                  color=["#4C78A8", "#72B7B2", "#54A24B", "#F2CF5B"])
    metric_axis.set_title("Skor Evaluasi")
    metric_axis.set_ylabel("Skor")
    metric_axis.set_ylim(0, 1.12)
    metric_axis.tick_params(axis="x", labelrotation=25)
    metric_axis.grid(axis="y", linestyle="--", alpha=0.55)
    metric_axis.set_axisbelow(True)
    for bar in metric_bars:
        metric_axis.annotate(f"{bar.get_height():.3f}",
                             (bar.get_x() + bar.get_width() / 2, bar.get_height()),
                             xytext=(0, 3), textcoords="offset points", ha="center", va="bottom")
    weight_bars = weight_axis.bar([item["kode"] for item in criteria],
                                  [item["bobot"] for item in criteria],
                                  color=["#4C78A8", "#F58518", "#54A24B"])
    weight_axis.set_title("Bobot Kriteria SAW (W)")
    weight_axis.set_ylabel("Bobot")
    weight_axis.set_ylim(0, 0.5)
    weight_axis.grid(axis="y", linestyle="--", alpha=0.55)
    weight_axis.set_axisbelow(True)
    for bar in weight_bars:
        weight_axis.annotate(f"{bar.get_height():.1f}",
                             (bar.get_x() + bar.get_width() / 2, bar.get_height()),
                             xytext=(0, 3), textcoords="offset points", ha="center", va="bottom")
    figure.suptitle("Ringkasan Evaluasi Akurasi & Pembobotan SAW")
    figure.tight_layout()
    figure.savefig(output_dir / "saw_evaluasi_akurasi_mrr.png", dpi=160, bbox_inches="tight")
    if plt.isinteractive():
        plt.show()
    plt.close(figure)
    lines = ["Evaluasi Ranking SAW", f"Jumlah test case: {n}", "", "Pembobotan (semua benefit):"]
    lines.extend(f"{x['kode']} | {x['kriteria']} | W={x['bobot']:.1f}" for x in criteria)
    lines.extend(["", "Metrik:"])
    lines.extend(f"{name}: {value:.4f} ({value:.2%})" for name, value in metrics.items())
    lines.extend(["", "Contoh matriks R dan V (5 kandidat teratas per sampel):"])
    for sample in examples:
        lines.append(f"#{sample['no']} buffer={sample['buffer_huruf']} target={sample['target_kata']}")
        for candidate in sample["candidates"]:
            r = candidate["R"]
            lines.append(f"  {candidate['rank']}. {candidate['word']} R=({r['C1_panjang']:.4f}, {r['C2_frekuensi']:.4f}, {r['C3_confidence']:.4f}) V={candidate['V']:.4f}")
    lines.extend(["", "Hasil per test case:", "no | buffer | target | rank | top-5"])
    lines.extend(f"{x['no']} | {x['buffer_huruf']} | {x['target_kata']} | {x['posisi_rank']} | {x['top_predictions']}" for x in details)
    (output_dir / "summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")

    print("Pembobotan SAW")
    for item in criteria:
        print(f"{item['kode']} | {item['kriteria']} | W={item['bobot']:.1f}")
    print("\nContoh R dan V")
    for sample in examples:
        print(f"#{sample['no']} buffer={sample['buffer_huruf']} target={sample['target_kata']}")
        for candidate in sample["candidates"]:
            r = candidate["R"]
            print(f"  {candidate['rank']}. {candidate['word']} R=({r['C1_panjang']:.4f}, {r['C2_frekuensi']:.4f}, {r['C3_confidence']:.4f}) V={candidate['V']:.4f}")
    print("\nHasil per test case")
    print("no | buffer | target | rank | top-5")
    for x in details:
        print(f"{x['no']} | {x['buffer_huruf']} | {x['target_kata']} | {x['posisi_rank']} | {x['top_predictions']}")
    print("\nMetrik akhir")
    for name, value in metrics.items():
        print(f"{name}: {value:.4f} ({value:.2%})")
    print(f"\nFile hasil: {output_dir}")
    print("- summary.txt\n- summary.json\n- test_case_results.csv")
    print("- saw_ranking_preferensi.png\n- saw_perbandingan_kriteria_top5.png\n- saw_evaluasi_akurasi_mrr.png")


if __name__ == "__main__":
    main()
