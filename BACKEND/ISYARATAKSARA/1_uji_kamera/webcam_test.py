"""
ISYARATAKSARA - Folder 1: uji coba real-time dengan kamera (sebelum implementasi mobile).

Prasyarat: 2_model_mobile/train_export.py sudah dijalankan sampai selesai, sehingga ada
2_model_mobile/output/ berisi rf_bisindo_model.joblib, rf_bisindo_compact.joblib, model_metadata.json.

Jalankan dari folder ISYARATAKSARA (virtual environment aktif):
    python3 1_uji_kamera/webcam_test.py
Opsi:
    --use-compact   pakai model ringkas (SAMA dengan model Dart yang dikirim ke mobile)
    --no-enhance    matikan Blur+CLAHE (meniru mobile yang tidak memakainya)
    --camera 1      indeks kamera lain jika kamera yang terbuka salah
    --model-dir     lokasi model (default: ../2_model_mobile/output)

Tombol:  q/ESC keluar | m mirror gambar ke model | e hidupkan/matikan Blur+CLAHE | s simpan screenshot
"""
import argparse, json, os, sys, time
from collections import Counter, deque

import cv2
import joblib
import numpy as np
import mediapipe as mp

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "2_model_mobile"))
from word_predictor import load_dictionary, predict_words
from feature_extractor import extract_feature_vector, extract_image_features


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model-dir", default=os.path.join(HERE, "..", "2_model_mobile", "output"))
    ap.add_argument("--camera", type=int, default=0)
    ap.add_argument("--use-compact", action="store_true")
    ap.add_argument("--no-enhance", action="store_true")
    args = ap.parse_args()

    model_file = "rf_bisindo_compact.joblib" if args.use_compact else "rf_bisindo_model.joblib"
    model_path = os.path.join(args.model_dir, model_file)
    meta_path = os.path.join(args.model_dir, "model_metadata.json")
    if not (os.path.exists(model_path) and os.path.exists(meta_path)):
        print(f"Model belum ada di {os.path.abspath(args.model_dir)}.\n"
              "Jalankan dulu 2_model_mobile/train_export.py sampai selesai."); return
    model = joblib.load(model_path)
    meta = json.load(open(meta_path))
    pp = meta["preprocessing"]
    N_FEATURES = meta["n_features"]
    print(f"Model: {model_file} | akurasi uji (notebook): "
          f"{meta['test_accuracy_compact_mobile' if args.use_compact else 'test_accuracy_full']}")
    dictionary_path = os.path.join(args.model_dir, "mobile_package", "kamus_indonesia.json")
    if not os.path.isfile(dictionary_path):
        dictionary_path = os.path.join(HERE, "..", "2_model_mobile", "kamus_indonesia.json")
    dictionary = load_dictionary(dictionary_path)
    captured_letters, captured_confidence = [], {}
    last_stable = None

    # ---------- Preprocessing: parameter dari metadata (sama dengan training) ----------
    SIZE = pp["resize"]["target_size"]
    BLUR_K, BLUR_S = tuple(pp["gaussian_blur"]["ksize"]), pp["gaussian_blur"]["sigma"]
    clahe = cv2.createCLAHE(clipLimit=pp["clahe"]["clipLimit"], tileGridSize=tuple(pp["clahe"]["tileGridSize"]))
    state = {"enhance": bool(pp["enabled"]) and not args.no_enhance, "mirror": False}

    def resize_with_padding(img):
        h, w = img.shape[:2]
        s = SIZE / max(h, w)
        nh, nw = int(round(h * s)), int(round(w * s))
        r = cv2.resize(img, (nw, nh), interpolation=cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC)
        top = (SIZE - nh) // 2; bottom = SIZE - nh - top
        left = (SIZE - nw) // 2; right = SIZE - nw - left
        return cv2.copyMakeBorder(r, top, bottom, left, right, cv2.BORDER_CONSTANT, value=(0, 0, 0))

    def preprocess(img):
        r = resize_with_padding(img)
        if not state["enhance"]:
            return r
        r = cv2.GaussianBlur(r, BLUR_K, BLUR_S)
        l, a, b = cv2.split(cv2.cvtColor(r, cv2.COLOR_BGR2LAB))
        return cv2.cvtColor(cv2.merge((clahe.apply(l), a, b)), cv2.COLOR_LAB2BGR)

    # ---------- MediaPipe (mode video: tracking antar-frame, lebih halus & cepat) ----------
    mp_hands = mp.solutions.hands
    mp_draw, mp_styles = mp.solutions.drawing_utils, mp.solutions.drawing_styles
    hands = mp_hands.Hands(static_image_mode=False, max_num_hands=2,
                           min_detection_confidence=0.5, min_tracking_confidence=0.5)

    def normalize_hand(lm):
        rel = lm - lm[0]
        scale = np.max(np.linalg.norm(rel, axis=1))
        return (rel / (scale if scale > 1e-6 else 1.0)).flatten()

    def extract(frame_bgr):
        proc = preprocess(frame_bgr)
        res = hands.process(cv2.cvtColor(proc, cv2.COLOR_BGR2RGB))
        if not res.multi_hand_landmarks:
            return None, proc, res
        hl = [np.array([[p.x, p.y, p.z] for p in h.landmark], dtype=np.float32) for h in res.multi_hand_landmarks[:2]]
        hl.sort(key=lambda a: a[0, 0])
        vec = extract_feature_vector(proc, res.multi_hand_landmarks)
        return vec, proc, res

    # ---------- Kamera ----------
    cap = cv2.VideoCapture(args.camera, cv2.CAP_AVFOUNDATION) if sys.platform == "darwin" else cv2.VideoCapture(args.camera)
    if not cap.isOpened():
        print("Kamera tidak bisa dibuka. macOS: System Settings > Privacy & Security > Camera,"
              " izinkan Visual Studio Code (atau Terminal), lalu jalankan ulang.")
        return

    shot_dir = os.path.join(HERE, "hasil_uji"); os.makedirs(shot_dir, exist_ok=True)
    H = 720
    history = deque(maxlen=7)
    prev_t, fps, n_shot = time.time(), 0.0, 0
    print("Kamera aktif. q=keluar, m=mirror, e=Blur+CLAHE on/off, s=screenshot")

    while True:
        ok, frame = cap.read()
        if not ok:
            print("Gagal membaca frame."); break
        if state["mirror"]:
            frame = cv2.flip(frame, 1)

        vec, proc, res = extract(frame)
        # Existing released artifacts may still be the legacy landmark-only RF (126 columns).
        # New training exports the complete 144-column vector in the same leading-landmark order.
        model_features = getattr(model, "n_features_in_", N_FEATURES)
        if vec is not None and len(vec) != model_features:
            if model_features == 126 and len(vec) == 144:
                vec = vec[:126]
            else:
                raise ValueError(f"Model mengharapkan {model_features} fitur; extractor menghasilkan {len(vec)}")
        view_proc = proc.copy()
        if res.multi_hand_landmarks:
            for h in res.multi_hand_landmarks:
                mp_draw.draw_landmarks(view_proc, h, mp_hands.HAND_CONNECTIONS,
                                       mp_styles.get_default_hand_landmarks_style(),
                                       mp_styles.get_default_hand_connections_style())

        top3 = []
        if vec is not None:
            _, visuals = extract_image_features(proc, res.multi_hand_landmarks[0].landmark, True)
            roi_view = cv2.cvtColor(visuals["roi"], cv2.COLOR_BGR2RGB)
            canny_view = cv2.cvtColor(visuals["canny"], cv2.COLOR_GRAY2RGB)
            cv2.imshow("ROI Tangan | Canny Edge", np.hstack([roi_view, canny_view]))
            proba = model.predict_proba(vec.reshape(1, -1))[0]
            idx = np.argsort(proba)[::-1][:3]
            top3 = [(str(model.classes_[i]), float(proba[i])) for i in idx]
            history.append(top3[0][0] if top3[0][1] >= 0.5 else "?")
        else:
            history.clear()

        stable = "-"
        if history:
            lab, cnt = Counter(history).most_common(1)[0]
            if cnt >= 4 and lab != "?":
                stable = lab

        # Tangkap satu huruf saat hasil stabil berubah. Angkat tangan/ubah gestur untuk huruf berikutnya.
        if stable != "-" and stable != last_stable:
            captured_letters.append(stable)
            captured_confidence.setdefault(stable, []).append(dict(top3).get(stable, 0.0))
        last_stable = stable if stable != "-" else None
        suggestions = predict_words(captured_letters, captured_confidence, dictionary, limit=12)

        left = cv2.resize(frame, (int(frame.shape[1] * H / frame.shape[0]), H))
        right = cv2.resize(view_proc, (H, H))
        panel = np.hstack([left, right])
        now = time.time(); fps = 0.9 * fps + 0.1 / max(now - prev_t, 1e-6); prev_t = now
        cv2.putText(panel, f"Huruf: {stable}", (15, 60), cv2.FONT_HERSHEY_SIMPLEX, 1.8, (0, 255, 0), 4)
        if vec is None:
            cv2.imshow("ROI Tangan | Canny Edge", np.zeros((128, 256, 3), dtype=np.uint8))
            cv2.putText(panel, "Tangan tidak terdeteksi", (15, 100), cv2.FONT_HERSHEY_SIMPLEX, 0.8, (0, 0, 255), 2)
        for k, (lab, p) in enumerate(top3):
            cv2.putText(panel, f"{k + 1}. {lab}  {p * 100:5.1f}%", (15, 140 + 32 * k),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.8, (255, 255, 255), 2)
        cv2.putText(panel, "Buffer: " + (" ".join(captured_letters) or "-"), (15, 265),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.75, (0, 255, 255), 2)
        cv2.putText(panel, "Kata (SAW):", (15, 300), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 255), 2)
        for k, suggestion in enumerate(suggestions):
            cv2.putText(panel, f"{k + 1}. {suggestion['word']}  {suggestion['score']:.3f}",
                        (15, 332 + 27 * k), cv2.FONT_HERSHEY_SIMPLEX, 0.65, (255, 255, 0), 2)
        n_h = len(res.multi_hand_landmarks) if res.multi_hand_landmarks else 0
        cv2.putText(panel, f"FPS {fps:4.1f} | tangan {n_h} | mirror {'ON' if state['mirror'] else 'OFF'} | "
                           f"Blur+CLAHE {'ON' if state['enhance'] else 'OFF'}",
                    (15, H - 15), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 0), 2)

        cv2.imshow("ISYARATAKSARA - Uji Kamera (q keluar | r reset | backspace hapus | m mirror | e CLAHE | s foto)", panel)
        key = cv2.waitKey(1) & 0xFF
        if key in (ord("q"), 27):
            break
        elif key == ord("m"):
            state["mirror"] = not state["mirror"]; history.clear()
        elif key == ord("e"):
            state["enhance"] = not state["enhance"]; history.clear()
        elif key == ord("r"):
            captured_letters.clear(); captured_confidence.clear(); history.clear(); last_stable = None
        elif key in (8, 127):
            if captured_letters:
                removed = captured_letters.pop()
                if captured_confidence.get(removed):
                    captured_confidence[removed].pop()
                    if not captured_confidence[removed]:
                        del captured_confidence[removed]
                history.clear(); last_stable = None
        elif key == ord("s"):
            n_shot += 1
            path = os.path.join(shot_dir, f"uji_{time.strftime('%H%M%S')}_{stable}_{n_shot}.png")
            cv2.imwrite(path, panel); print("Disimpan:", path)

    cap.release(); cv2.destroyAllWindows(); hands.close()


if __name__ == "__main__":
    main()
