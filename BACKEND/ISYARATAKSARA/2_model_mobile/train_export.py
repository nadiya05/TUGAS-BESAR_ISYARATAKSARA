# %% [markdown]
# # ISYARATAKSARA - Pipeline Model (Tugas Besar Visi Komputer)
# **Folder 2 - model yang dikirim ke mobile.** Skrip ini menjalankan seluruh pipeline:
# dataset -> preprocessing -> ekstraksi landmark -> training -> evaluasi -> ekspor model mobile.
#
# Jalankan per sel di VS Code (ekstensi Python + Jupyter, tombol *Run Cell*), atau penuh dengan
# `python3 train_export.py`. Persiapan (sekali saja, di folder ISYARATAKSARA):
# ```
# python3 -m venv .venv
# source .venv/bin/activate
# pip install -r requirements.txt
# ```
# Hasil ada di folder `output/`; yang dikirim ke tim mobile ada di `output/mobile_package/`.

# %% [markdown]
# ## Sel 1 - Instalasi Library
# Library diinstal lewat `requirements.txt` (lihat petunjuk di atas), bukan `!pip`. Versi dikunci agar kompatibel (`mediapipe 0.10.21` membutuhkan `numpy<2`).

# %%
# Library diinstal lewat: pip install -r requirements.txt  (sel ini sengaja dikosongkan)
print('Pastikan library sudah terpasang dari requirements.txt')

# %% [markdown]
# ### Sel 1b - Cek Versi & Konfigurasi Folder

# %%
import os, string, random, json
import numpy as np, pandas as pd
import matplotlib
if __name__ == "__main__" and not os.environ.get("MPLBACKEND"):
    # Full CLI runs may not have a GUI display (e.g. terminal/CI); figures are still saved.
    matplotlib.use("Agg")
import matplotlib.pyplot as plt
from IPython.display import display
import cv2, sklearn, mediapipe, onnx, onnxruntime, skl2onnx, m2cgen, seaborn
from pathlib import Path
from feature_extractor import (
    extract_feature_vector,
    extract_image_features,
    get_feature_names,
)

for name, mod in [("numpy", np), ("pandas", pd), ("scikit-learn", sklearn), ("opencv", cv2),
                  ("mediapipe", mediapipe), ("onnx", onnx), ("onnxruntime", onnxruntime), ("skl2onnx", skl2onnx)]:
    print(f"{name:14s}: {mod.__version__}")
assert np.__version__.startswith("1."), "numpy masih 2.x -> pastikan library diinstal dari requirements.txt di virtual environment!"

# ----- Folder kerja: ./output di sebelah file ini -----
HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
WORK_DIR = os.path.join(HERE, "output")
os.makedirs(WORK_DIR, exist_ok=True)
VIS_DIR = os.path.join(WORK_DIR, "visualisasi_pipeline")
os.makedirs(VIS_DIR, exist_ok=True)
ASSET_DIR = os.path.join(WORK_DIR, "report_assets")
os.makedirs(ASSET_DIR, exist_ok=True)
CSV_PATH = os.path.join(WORK_DIR, "dataset_fitur_bisindo.csv")
LOG_PATH = os.path.join(WORK_DIR, "extraction_log.csv")

def save_fig(name, dpi=300):
    """Simpan figure aktif ke report_assets (untuk laporan PDF)."""
    plt.savefig(os.path.join(ASSET_DIR, name), dpi=dpi, bbox_inches="tight")
print("Folder kerja:", WORK_DIR)

# %% [markdown]
# ## Sel 2 — Image Acquisition & Eksplorasi Dataset *(Bahan Bab 2)*
# **Cara A (disarankan): `kagglehub`.**

# %%
import kagglehub
dataset_override = os.environ.get("ISYARATAKSARA_DATASET_PATH")
cache_root = Path.home() / ".cache/kagglehub/datasets/meisyavira/abjad-bahasa-isyarat-indonesia-bisindo"
cached_datasets = sorted(cache_root.glob("versions/*/dataset_merged"))
if dataset_override:
    dataset_path = dataset_override
elif cached_datasets:
    dataset_path = str(cached_datasets[-1])
else:
    dataset_path = kagglehub.dataset_download("meisyavira/abjad-bahasa-isyarat-indonesia-bisindo")
print("Dataset tersimpan di:", dataset_path)

# %% [markdown]
# **Cara B (alternatif): `kaggle.json`** — pakai jika Cara A gagal. Hapus tanda `#` untuk menjalankan.

# %%
# Alternatif jika kagglehub minta autentikasi: simpan kaggle.json di ~/.kaggle/kaggle.json
# (Kaggle -> Settings -> API -> Create New Token), lalu jalankan ulang Sel 2.
# Atau unduh manual dari halaman dataset, ekstrak, lalu isi:
# dataset_path = "/path/ke/folder/dataset"

# %% [markdown]
# Scan semua gambar. Label = nama folder induk (struktur folder dataset tidak diasumsikan).

# %%
IMG_EXT = (".jpg", ".jpeg", ".png", ".bmp", ".webp")

def list_images(root):
    rows = []
    for dp, _, fns in os.walk(root):
        for f in sorted(fns):
            if f.lower().endswith(IMG_EXT):
                rows.append((os.path.join(dp, f), os.path.basename(dp).strip().upper()))
    return pd.DataFrame(rows, columns=["path", "label"])

df_img = list_images(dataset_path)
print("Total gambar ditemukan:", len(df_img))
valid = set(string.ascii_uppercase)
bad = df_img[~df_img["label"].isin(valid)]
if len(bad):
    print("PERINGATAN: label non A-Z (dibuang):", bad["label"].unique()[:20])
df_img = df_img[df_img["label"].isin(valid)].sort_values(["label", "path"]).reset_index(drop=True)

counts = df_img["label"].value_counts().sort_index()
print(f"\n=== STATISTIK DATASET ===")
print(f"Total citra       : {len(df_img)}")
print(f"Jumlah kelas      : {df_img['label'].nunique()} (target 26)")
print(f"Min / Median / Max per kelas: {counts.min()} / {int(counts.median())} / {counts.max()}")
print(f"Rasio kelas terbesar : terkecil = {counts.max() / counts.min():.2f}")

# Resolusi citra (sampel 200 gambar)
samp = df_img.sample(min(200, len(df_img)), random_state=42)
sizes = np.array([cv2.imread(p).shape[:2] for p in samp["path"]])
print(f"Resolusi (tinggi x lebar) pada sampel: min {sizes.min(0)}, median {np.median(sizes, 0).astype(int)}, max {sizes.max(0)}")
display(counts.to_frame("jumlah_gambar").T)
counts.to_csv(os.path.join(ASSET_DIR, "distribusi_kelas.csv"))

# %%
plt.figure(figsize=(14, 4))
bars = plt.bar(counts.index, counts.values, color="#4C72B0")
plt.bar_label(bars, fontsize=8)
plt.title("Distribusi Jumlah Citra per Kelas (BISINDO A-Z)")
plt.xlabel("Huruf"); plt.ylabel("Jumlah citra")
plt.tight_layout(); save_fig("01_distribusi_kelas.png"); plt.show()

# Grid contoh citra asli, 1 per kelas
random.seed(42)
letters = sorted(df_img["label"].unique())
cols = 7; rows_n = int(np.ceil(len(letters) / cols))
fig, axes = plt.subplots(rows_n, cols, figsize=(cols * 2.4, rows_n * 2.4))
for ax in axes.ravel(): ax.axis("off")
for ax, L in zip(axes.ravel(), letters):
    p = random.choice(df_img[df_img["label"] == L]["path"].tolist())
    ax.imshow(cv2.cvtColor(cv2.imread(p), cv2.COLOR_BGR2RGB)); ax.set_title(f"Kelas {L}", fontsize=13)
plt.suptitle("Contoh Citra Asli per Kelas", fontsize=15)
plt.tight_layout(); save_fig("02_contoh_citra_asli.png"); plt.show()

# %% [markdown]
# ## Sel 3 — Image Preprocessing *(Bahan Bab 3)*
# Tahapan (urutan tetap, dipakai identik saat training dan inference):
#
# 1. **Resize + Padding (letterbox) ke 512×512** — ukuran seragam tanpa mengubah rasio. Bonus: citra jadi persegi sehingga koordinat `x` dan `y` MediaPipe (dinormalisasi terhadap lebar/tinggi) berada pada skala yang sama, sehingga *scale normalization* nanti tidak bias.
# 2. **Gaussian Blur (3×3)** — filter *low-pass* untuk meredam *noise* sensor kamera. Tiap piksel diganti rata-rata berbobot tetangganya dengan bobot Gaussian $G(x,y)=\frac{1}{2\pi\sigma^2}e^{-\frac{x^2+y^2}{2\sigma^2}}$. Dibuat ringan agar tepi jari tidak kabur.
# 3. **CLAHE pada channel L (ruang warna LAB)** — *Contrast Limited Adaptive Histogram Equalization*. Citra dibagi tile 8×8, histogram tiap tile diratakan, tetapi tinggi histogram dipotong (`clipLimit=2.0`) agar noise tidak ikut diperkuat. Dikerjakan di channel **L (luminance)** saja supaya kontras terstabilkan tanpa merusak warna kulit (channel a, b tidak diubah).
# 4. **BGR → RGB** — OpenCV membaca gambar dalam urutan BGR, sedangkan MediaPipe mengharapkan RGB.
#
# **Mengapa membantu deteksi landmark?** Detektor tangan MediaPipe sensitif terhadap kontras tepi jari/telapak. Pencahayaan yang tidak merata (bayangan, terlalu gelap/terang) membuat tangan menyatu dengan latar; CLAHE memulihkan kontras lokal, dan blur ringan mengurangi bintik noise yang bisa mengganggu deteksi.

# %%
# ---------------- Parameter preprocessing (dicatat juga ke metadata) ----------------
USE_ENHANCEMENT = True       # False = hanya resize+padding (tanpa blur & CLAHE), untuk perbandingan
TARGET_SIZE = 512
BLUR_KSIZE, BLUR_SIGMA = (3, 3), 0      # sigma=0 -> dihitung otomatis dari ukuran kernel
CLAHE_CLIP, CLAHE_TILE = 2.0, (8, 8)

def resize_with_padding(img, size=TARGET_SIZE):
    """Resize menjaga rasio, sisa area diisi hitam (letterbox) -> citra persegi size x size."""
    h, w = img.shape[:2]
    s = size / max(h, w)
    nh, nw = int(round(h * s)), int(round(w * s))
    resized = cv2.resize(img, (nw, nh), interpolation=cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC)
    top = (size - nh) // 2; bottom = size - nh - top
    left = (size - nw) // 2; right = size - nw - left
    return cv2.copyMakeBorder(resized, top, bottom, left, right, cv2.BORDER_CONSTANT, value=(0, 0, 0))

def denoise(img_bgr):
    return cv2.GaussianBlur(img_bgr, BLUR_KSIZE, BLUR_SIGMA)

def apply_clahe(img_bgr):
    """BGR -> LAB, CLAHE pada channel L saja, lalu kembali ke BGR."""
    lab = cv2.cvtColor(img_bgr, cv2.COLOR_BGR2LAB)
    l, a, b = cv2.split(lab)
    l2 = cv2.createCLAHE(clipLimit=CLAHE_CLIP, tileGridSize=CLAHE_TILE).apply(l)
    return cv2.cvtColor(cv2.merge((l2, a, b)), cv2.COLOR_LAB2BGR)

def preprocess_image(img_bgr, use_enhancement=None, return_steps=False):
    """Output tetap BGR (konversi ke RGB dilakukan tepat sebelum MediaPipe)."""
    use_enhancement = USE_ENHANCEMENT if use_enhancement is None else use_enhancement
    resized = resize_with_padding(img_bgr)
    if not use_enhancement:
        return (resized, resized, resized) if return_steps else resized
    blurred = denoise(resized)
    enhanced = apply_clahe(blurred)
    return (resized, blurred, enhanced) if return_steps else enhanced

# %% [markdown]
# **Bukti visualisasi: Citra Asli → Hasil Denoising → Hasil CLAHE, beserta histogram intensitas.** Contoh dipilih dari citra dengan kontras paling rendah agar efek CLAHE terlihat jelas.

# %%
def gray_hist(img_bgr):
    g = cv2.cvtColor(img_bgr, cv2.COLOR_BGR2GRAY)
    return cv2.calcHist([g], [0], None, [256], [0, 256]).ravel(), g.std()

# Pilih 1 gambar kontras rendah dari sampel + 1 gambar acak
cand = df_img.sample(min(60, len(df_img)), random_state=3)["path"].tolist()
stds = [cv2.cvtColor(cv2.imread(p), cv2.COLOR_BGR2GRAY).std() for p in cand]
demo_paths = [cand[int(np.argmin(stds))], cand[0]]

for dp in demo_paths:
    img = cv2.imread(dp)
    resized, blurred, enhanced = preprocess_image(img, use_enhancement=True, return_steps=True)
    steps = [("1. Citra Asli (resize+padding)", resized), ("2. Hasil Denoising (Gaussian)", blurred), ("3. Hasil CLAHE (Enhancement)", enhanced)]
    fig, axes = plt.subplots(2, 3, figsize=(15, 8), gridspec_kw={"height_ratios": [3, 1.6]})
    for k, (title, im) in enumerate(steps):
        axes[0, k].imshow(cv2.cvtColor(im, cv2.COLOR_BGR2RGB)); axes[0, k].set_title(title); axes[0, k].axis("off")
        h, sd = gray_hist(im)
        axes[1, k].plot(h, color="k"); axes[1, k].fill_between(range(256), h, alpha=0.3)
        axes[1, k].set_xlim(0, 255); axes[1, k].set_title(f"Histogram intensitas (std = {sd:.1f})")
        axes[1, k].set_xlabel("Intensitas"); axes[1, k].set_ylabel("Jumlah piksel")
    plt.tight_layout()
    save_fig(f"03_preprocessing_{os.path.basename(dp).split('.')[0]}.png"); plt.show()

# %% [markdown]
# **Demonstrasi ruang warna LAB**: pemisahan channel L (terang-gelap) dari a, b (warna). CLAHE hanya mengubah channel L.

# %%
img = cv2.imread(demo_paths[0])
_, blurred, _ = preprocess_image(img, True, True)
lab = cv2.cvtColor(blurred, cv2.COLOR_BGR2LAB); L, A, B = cv2.split(lab)
L2 = cv2.createCLAHE(clipLimit=CLAHE_CLIP, tileGridSize=CLAHE_TILE).apply(L)

fig, ax = plt.subplots(1, 4, figsize=(16, 4))
for a_, im, t in zip(ax, [L, L2, A, B], ["Channel L (sebelum CLAHE)", "Channel L (sesudah CLAHE)", "Channel a (tidak diubah)", "Channel b (tidak diubah)"]):
    a_.imshow(im, cmap="gray"); a_.set_title(t); a_.axis("off")
plt.tight_layout(); save_fig("04_ruang_warna_LAB.png"); plt.show()

# %% [markdown]
# ## Sel 4 — Feature Extraction MediaPipe Hands *(Bahan Bab 3 + Luaran CSV)*
#
# ### Konsep dan proses manual (bisa dikutip ke laporan)
# Untuk tiap tangan, MediaPipe memberi 21 landmark $p_i=(x_i,y_i,z_i)$, $i=0..20$ ($p_0$ = Wrist). $x,y$ dinormalisasi terhadap lebar/tinggi citra, $z$ adalah kedalaman relatif terhadap Wrist.
#
# **1) Translasi ke Wrist** (invarian posisi tangan di citra):
# $$\tilde p_i = p_i - p_0$$
#
# **2) Scale normalization** (invarian jarak tangan ke kamera). Skala $s$ = jarak Euclidean terjauh dari Wrist:
# $$s=\max_{j}\ \lVert \tilde p_j\rVert_2=\max_j\sqrt{\tilde x_j^2+\tilde y_j^2+\tilde z_j^2},\qquad \hat p_i=\frac{\tilde p_i}{s}$$
#
# Hasilnya $\hat p_0=(0,0,0)$ dan semua titik berada dalam bola satuan. Wrist selalu 0 sehingga fitur Wrist tidak informatif (normal).
#
# **3) Urutan tangan**: tangan diurutkan menurut $x$ Wrist **mentah** (kiri→kanan di citra), sebelum normalisasi.
#
# **4) Vektor akhir (126 fitur)**: `[tangan-1 (63) | tangan-2 (63)]`. Jika hanya 1 tangan, 63 fitur kedua = `0.0` (*zero-padding*). Jika 0 tangan, citra dilewati dan dicatat.

# %%
import mediapipe as mp
mp_hands = mp.solutions.hands
mp_draw, mp_styles = mp.solutions.drawing_utils, mp.solutions.drawing_styles
hands_static = mp_hands.Hands(static_image_mode=True, max_num_hands=2, min_detection_confidence=0.5)

N_FEATURES = len(get_feature_names())

def normalize_hand(lm):
    """lm: (21,3) -> 63 fitur. p_hat = (p - p0) / max ||p - p0||"""
    rel = lm - lm[0]
    scale = np.max(np.linalg.norm(rel, axis=1))
    if scale < 1e-6:
        scale = 1.0
    return (rel / scale).flatten()

def extract_hand_features(image_bgr, use_enhancement=None, return_details=False):
    """
    Pipeline: preprocessing -> BGR2RGB -> MediaPipe -> urut kiri-kanan -> normalisasi -> padding (126 fitur).
    return_details=False : vektor 126 float32 atau None (tak ada tangan)
    return_details=True  : (vektor/None, citra_preprocessing_BGR, hasil_mediapipe)
    """
    if image_bgr is None:
        return (None, None, None) if return_details else None
    proc = preprocess_image(image_bgr, use_enhancement)
    res = hands_static.process(cv2.cvtColor(proc, cv2.COLOR_BGR2RGB))     # BGR -> RGB
    vec = None
    if res.multi_hand_landmarks:
        hl = [np.array([[p.x, p.y, p.z] for p in h.landmark], dtype=np.float32) for h in res.multi_hand_landmarks[:2]]
        hl.sort(key=lambda a: a[0, 0])                 # urut kiri -> kanan berdasarkan x Wrist (mentah)
        vec = np.zeros(N_FEATURES, dtype=np.float32)   # zero-padding otomatis
        for i, lm in enumerate(hl):
            vec[i * 63:(i + 1) * 63] = normalize_hand(lm)
    return (vec, proc, res) if return_details else vec

_extract_landmark_vector = extract_hand_features
def extract_hand_features(image_bgr, use_enhancement=None, return_details=False):
    _, proc, res = _extract_landmark_vector(image_bgr, use_enhancement, True)
    vector = None if not res or not res.multi_hand_landmarks else extract_feature_vector(proc, res.multi_hand_landmarks)
    return (vector, proc, res) if return_details else vector

# %% [markdown]
# **Pembuktian keputusan desain (ablation singkat):** apakah Blur+CLAHE benar-benar menaikkan tingkat keberhasilan deteksi MediaPipe? Dicoba pada sampel citra yang sama dengan dan tanpa enhancement. Angka ini bisa dikutip di laporan; apa pun hasilnya (naik/turun/sama) adalah temuan yang sah.

# %%
from tqdm.auto import tqdm
abl = df_img.sample(min(150, len(df_img)), random_state=11)["path"].tolist()
rate = {}
for flag in (False, True):
    ok = sum(extract_hand_features(cv2.imread(p), use_enhancement=flag) is not None for p in tqdm(abl, desc=f"enhancement={flag}"))
    rate[flag] = ok / len(abl) * 100
display(pd.DataFrame({"Preprocessing": ["Resize+Padding saja", "Resize+Padding+Blur+CLAHE"],
                      "Tingkat deteksi (%)": [rate[False], rate[True]]}).round(1))

# %% [markdown]
# ### Ekstraksi seluruh dataset → `bisindo_landmarks.csv` (checkpoint)

# %%
if os.path.exists(CSV_PATH) and os.path.exists(LOG_PATH) and len(pd.read_csv(CSV_PATH, nrows=1).columns) == N_FEATURES + 1:
    df = pd.read_csv(CSV_PATH); log = pd.read_csv(LOG_PATH)
    print("Checkpoint ditemukan, dimuat ulang:", df.shape)
else:
    feats, labels, rows_log = [], [], []
    visualized_labels = set()
    for path, label in tqdm(zip(df_img["path"], df_img["label"]), total=len(df_img)):
        source_image = cv2.imread(path)
        v, processed_image, res = extract_hand_features(source_image, return_details=True)
        n_h = 0 if v is None else min(len(res.multi_hand_landmarks), 2)
        rows_log.append((path, label, n_h))
        if v is not None:                       # 0 tangan -> dilewati, tercatat di log (n_hands=0)
            feats.append(v); labels.append(label)
            if label not in visualized_labels:
                _, stages = extract_image_features(processed_image, res.multi_hand_landmarks[0].landmark, True)
                original = cv2.resize(source_image, (128, 128))
                cv2.imwrite(os.path.join(VIS_DIR, f"{label}_original.png"), original)
                for stage, image in stages.items():
                    cv2.imwrite(os.path.join(VIS_DIR, f"{label}_{stage}.png"), image)
                visualized_labels.add(label)
    df = pd.DataFrame(np.vstack(feats), columns=get_feature_names())
    df["label"] = labels
    log = pd.DataFrame(rows_log, columns=["path", "label", "n_hands"])
    df.to_csv(CSV_PATH, index=False); log.to_csv(LOG_PATH, index=False)
    log[log["n_hands"] == 0].to_csv(os.path.join(WORK_DIR, "failed_images.csv"), index=False)
    print("CSV disimpan:", CSV_PATH)

assert (log["n_hands"] > 0).sum() == len(df), "Log dan CSV tidak sinkron - hapus keduanya lalu ulangi ekstraksi."
df["n_hands"] = log.loc[log["n_hands"] > 0, "n_hands"].values      # kolom bantu analisis (tidak dipakai training)

# %% [markdown]
# **Statistik keberhasilan deteksi MediaPipe** (bahan laporan)

# %%
n_total, n_ok = len(log), int((log["n_hands"] > 0).sum())
print(f"Total citra diproses : {n_total}")
print(f"Berhasil terdeteksi  : {n_ok} ({n_ok / n_total * 100:.2f}%)")
print(f"Gagal (0 tangan)     : {n_total - n_ok} ({(n_total - n_ok) / n_total * 100:.2f}%)")
print(f"Terdeteksi 1 tangan  : {(log['n_hands'] == 1).sum()} | 2 tangan: {(log['n_hands'] == 2).sum()}")

stat = log.groupby("label")["n_hands"].agg(
    total="count", gagal=lambda s: (s == 0).sum(),
    satu_tangan=lambda s: (s == 1).sum(), dua_tangan=lambda s: (s == 2).sum())
stat["sukses_%"] = ((stat["total"] - stat["gagal"]) / stat["total"] * 100).round(1)
display(stat.T)
stat.to_csv(os.path.join(ASSET_DIR, "statistik_deteksi_mediapipe.csv"))

fig, ax = plt.subplots(figsize=(14, 4))
ax.bar(stat.index, stat["satu_tangan"], label="1 tangan", color="#55A868")
ax.bar(stat.index, stat["dua_tangan"], bottom=stat["satu_tangan"], label="2 tangan", color="#4C72B0")
ax.bar(stat.index, stat["gagal"], bottom=stat["satu_tangan"] + stat["dua_tangan"], label="Gagal", color="#C44E52")
ax.set_title("Hasil Deteksi MediaPipe per Kelas"); ax.set_ylabel("Jumlah citra"); ax.legend()
plt.tight_layout(); save_fig("05_statistik_deteksi.png"); plt.show()

# %% [markdown]
# **Bukti visualisasi landmark** (skeleton 21 titik) untuk contoh 1 tangan dan 2 tangan, diambil dari citra hasil preprocessing.

# %%
def draw_skeleton(proc_bgr, res):
    out = cv2.cvtColor(proc_bgr, cv2.COLOR_BGR2RGB).copy()
    if res is not None and res.multi_hand_landmarks:
        for h in res.multi_hand_landmarks:
            mp_draw.draw_landmarks(out, h, mp_hands.HAND_CONNECTIONS,
                                   mp_styles.get_default_hand_landmarks_style(),
                                   mp_styles.get_default_hand_connections_style())
    return out

# Cari 1 contoh 1-tangan dan 1 contoh 2-tangan dari log
ex = {}
for n in (1, 2):
    cand = log[log["n_hands"] == n]
    if len(cand):
        ex[n] = cand.sample(1, random_state=5).iloc[0]

fig, axes = plt.subplots(1, len(ex), figsize=(6.5 * len(ex), 6.5))
axes = np.atleast_1d(axes)
for ax, (n, row) in zip(axes, ex.items()):
    _, proc, res = extract_hand_features(cv2.imread(row["path"]), return_details=True)
    ax.imshow(draw_skeleton(proc, res)); ax.axis("off")
    ax.set_title(f"Huruf {row['label']} - {n} tangan terdeteksi", fontsize=14)
plt.tight_layout(); save_fig("06_visualisasi_landmark.png"); plt.show()

# %% [markdown]
# **Tabel fitur numerik** (5 baris pertama; kolom lain disingkat oleh pandas) dan ringkasan CSV.

# %%
pd.set_option("display.max_columns", 12)
display(df.drop(columns="n_hands").head())
feat_cols = get_feature_names()
print("Shape CSV:", df[feat_cols + ["label"]].shape, "(126 fitur + label)")
df.drop(columns="n_hands").head(20).to_csv(os.path.join(ASSET_DIR, "contoh_tabel_fitur_20_baris.csv"), index=False)

# %% [markdown]
# ## Sel 5 — Pelatihan Model Random Forest *(Bahan Bab 3 & 4)*
# Split 80/20 dengan `stratify=y`, `random_state=42`; tuning ringan `RandomizedSearchCV` (3-fold stratified CV **hanya** pada data latih, sehingga data uji tetap bersih).

# %%
from sklearn.model_selection import train_test_split, RandomizedSearchCV, StratifiedKFold
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score

X = df[feat_cols].values.astype(np.float32)
y = df["label"].values
X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, stratify=y, random_state=42)
print("Train:", X_train.shape, "| Test:", X_test.shape)

rf_base = RandomForestClassifier(n_estimators=200, random_state=42, n_jobs=-1).fit(X_train, y_train)

param_dist = {"n_estimators": [100, 200, 300, 500],
              "max_depth": [None, 10, 20, 30],
              "min_samples_split": [2, 5, 10]}
search = RandomizedSearchCV(RandomForestClassifier(random_state=42, n_jobs=-1), param_distributions=param_dist,
                            n_iter=15, cv=StratifiedKFold(3, shuffle=True, random_state=42),
                            scoring="accuracy", random_state=42, n_jobs=1, verbose=1)
search.fit(X_train, y_train)
best_rf = search.best_estimator_

print("\n=== PARAMETER TERBAIK ===")
for k, v in search.best_params_.items():
    print(f"{k:20s}: {v}")
print(f"Akurasi CV terbaik   : {search.best_score_:.4f}")
pd.DataFrame(search.cv_results_).sort_values("rank_test_score")[["params", "mean_test_score", "std_test_score", "rank_test_score"]] \
  .head(10).to_csv(os.path.join(ASSET_DIR, "hasil_tuning_top10.csv"), index=False)

# %% [markdown]
# ## Sel 6 — Pengujian, Evaluasi & Analisis Kesalahan *(Bahan Bab 4)*
# ### 6a. Train vs Test (cek overfitting/underfitting)
# Random Forest hampir selalu ~100% pada data latih, jadi yang menentukan adalah **akurasi uji dan selisihnya**. Selisih kecil + akurasi uji tinggi → generalisasi baik; akurasi train dan test sama-sama rendah → *underfitting*.

# %%
y_pred_train, y_pred = best_rf.predict(X_train), best_rf.predict(X_test)
acc_tr, acc_te = accuracy_score(y_train, y_pred_train), accuracy_score(y_test, y_pred)
bt, be = accuracy_score(y_train, rf_base.predict(X_train)), accuracy_score(y_test, rf_base.predict(X_test))

cmp_df = pd.DataFrame({"Model": ["Baseline RF (200 pohon)", "RF Hasil Tuning"],
                       "Akurasi Train": [bt, acc_tr], "Akurasi Test": [be, acc_te],
                       "Selisih": [bt - be, acc_tr - acc_te]}).round(4)
display(cmp_df); cmp_df.to_csv(os.path.join(ASSET_DIR, "perbandingan_train_test.csv"), index=False)

plt.figure(figsize=(5, 4))
plt.bar(["Train", "Test"], [acc_tr * 100, acc_te * 100], color=["#55A868", "#4C72B0"])
for i, v in enumerate([acc_tr * 100, acc_te * 100]): plt.text(i, v + 0.3, f"{v:.2f}%", ha="center")
plt.ylim(0, 105); plt.ylabel("Akurasi (%)"); plt.title("Akurasi Train vs Test")
plt.tight_layout(); save_fig("07_akurasi_train_vs_test.png"); plt.show()

# %% [markdown]
# ### 6b. Classification Report

# %%
from sklearn.metrics import classification_report, confusion_matrix
print(classification_report(y_test, y_pred, digits=4))
with open(os.path.join(WORK_DIR, "evaluation_report.txt"), "w", encoding="utf-8") as report_file:
    report_file.write(f"Accuracy: {accuracy_score(y_test, y_pred):.6f}\n\nClassification Report\n")
    report_file.write(classification_report(y_test, y_pred, digits=4))
    report_file.write("\nConfusion Matrix\n")
    report_file.write(np.array2string(confusion_matrix(y_test, y_pred, labels=best_rf.classes_)))
pd.DataFrame(classification_report(y_test, y_pred, output_dict=True)).T.to_csv(os.path.join(ASSET_DIR, "classification_report.csv"))

# %% [markdown]
# ### 6c. Confusion Matrix (heatmap, 300 dpi)

# %%
import seaborn as sns
from sklearn.metrics import confusion_matrix

labels_sorted = list(best_rf.classes_)
cm = confusion_matrix(y_test, y_pred, labels=labels_sorted)
plt.figure(figsize=(16, 14))
sns.heatmap(cm, annot=True, fmt="d", cmap="Blues", xticklabels=labels_sorted, yticklabels=labels_sorted,
            linewidths=0.4, linecolor="white", cbar_kws={"label": "Jumlah sampel"})
plt.title("Confusion Matrix - Random Forest (Data Uji)", fontsize=16)
plt.xlabel("Prediksi", fontsize=13); plt.ylabel("Label Sebenarnya", fontsize=13)
plt.tight_layout(); save_fig("08_confusion_matrix.png", dpi=300); plt.show()

# %% [markdown]
# ### 6d. Top-15 Feature Importance
# Menunjukkan koordinat landmark mana yang paling berpengaruh. Nama fitur: `T1` = tangan paling kiri di citra, `T2` = tangan kanan (slot ke-2).

# %%
LM_NAMES = ["Wrist", "Thumb_CMC", "Thumb_MCP", "Thumb_IP", "Thumb_Tip", "Index_MCP", "Index_PIP", "Index_DIP", "Index_Tip",
            "Middle_MCP", "Middle_PIP", "Middle_DIP", "Middle_Tip", "Ring_MCP", "Ring_PIP", "Ring_DIP", "Ring_Tip",
            "Pinky_MCP", "Pinky_PIP", "Pinky_DIP", "Pinky_Tip"]
def feature_name(i):
    return f"T{i // 63 + 1}-{LM_NAMES[(i % 63) // 3]}-{'xyz'[i % 3]}"

imp = pd.Series(best_rf.feature_importances_, index=feat_cols)
top15 = imp.sort_values(ascending=False).head(15)
display(top15.to_frame("importance").round(4))

plt.figure(figsize=(9, 6))
plt.barh(top15.index[::-1], top15.values[::-1], color="#4C72B0")
plt.xlabel("Feature importance (Gini)"); plt.title("Top-15 Fitur Terpenting")
plt.tight_layout(); save_fig("09_feature_importance_top15.png"); plt.show()

# Ringkasan per bagian jari (jumlah importance seluruh koordinat)
image_feature_names = set(feat_cols[126:])
part = lambda name: "Citra" if name in image_feature_names else name.split("_")[1]
by_part = imp.groupby([part(n) for n in imp.index]).sum().sort_values(ascending=False)
print("Importance per bagian jari:\n", by_part.round(4).to_string())

# %% [markdown]
# ### 6e. 5 Pasangan Huruf Paling Sering Tertukar + Analisis Penyebab
# Kode menghitung pasangan dari confusion matrix, lalu menambah **indikator berbasis data**:
# - **Jarak centroid**: jarak rata-rata fitur antar kelas (kecil = bentuk/posisi jari mirip).
# - **Inkonsistensi deteksi (%)**: persentase citra suatu huruf yang jumlah tangan terdeteksinya berbeda dari mayoritas (indikasi oklusi / 2 tangan yang tumpang tindih).
# - **Mode jumlah tangan**: apakah kedua huruf sama-sama 1 tangan atau 2 tangan.
#
# Kolom "Indikasi penyebab" dibuat otomatis dengan aturan sederhana sebagai **titik awal**. Konfirmasi dengan melihat gambar di bawah tabel, lalu tulis analisis akhirnya dengan kata-katamu sendiri.

# %%
cent = {c: X[y == c].mean(axis=0) for c in labels_sorted}
dist = lambda a, b: float(np.linalg.norm(cent[a] - cent[b]))
all_d = np.array([dist(a, b) for i, a in enumerate(labels_sorted) for b in labels_sorted[i + 1:]])
median_d = np.median(all_d)

mode_hands = df.groupby("label")["n_hands"].agg(lambda s: s.mode().iloc[0])
incons = df.groupby("label")["n_hands"].agg(lambda s: (s != s.mode().iloc[0]).mean() * 100)

pairs = []
for i, a in enumerate(labels_sorted):
    for j in range(i + 1, len(labels_sorted)):
        b = labels_sorted[j]
        tot = cm[i, j] + cm[j, i]
        if tot > 0:
            pairs.append((a, b, cm[i, j], cm[j, i], tot))
top_pairs = sorted(pairs, key=lambda t: t[4], reverse=True)[:5]

rows = []
for a, b, ab, ba, tot in top_pairs:
    d = dist(a, b); notes = []
    if d < median_d: notes.append("kemiripan bentuk/posisi jari (centroid dekat)")
    if mode_hands[a] == mode_hands[b]: notes.append(f"sama-sama {mode_hands[a]} tangan")
    if max(incons[a], incons[b]) > 15: notes.append("deteksi tidak konsisten / kemungkinan oklusi")
    if not notes: notes.append("perlu analisis manual (lihat gambar)")
    rows.append((a, b, ab, ba, tot, round(d, 3), mode_hands[a], mode_hands[b],
                 round(incons[a], 1), round(incons[b], 1), "; ".join(notes)))
pair_df = pd.DataFrame(rows, columns=["Huruf 1", "Huruf 2", "1->2", "2->1", "Total", "Jarak centroid",
                                      "Tangan(1)", "Tangan(2)", "Inkons.(1)%", "Inkons.(2)%", "Indikasi penyebab"])
print(f"(median jarak centroid antar semua kelas = {median_d:.3f})")
display(pair_df); pair_df.to_csv(os.path.join(ASSET_DIR, "lima_pasangan_tertukar.csv"), index=False)

def show_pair(a, b, k=2):
    fig, axes = plt.subplots(1, 2 * k, figsize=(3.2 * 2 * k, 3.4))
    for idx, L in enumerate([a, b]):
        paths = df_img[df_img["label"] == L]["path"].sample(k, random_state=1).tolist()
        for m, p in enumerate(paths):
            ax = axes[idx * k + m]
            ax.imshow(cv2.cvtColor(cv2.imread(p), cv2.COLOR_BGR2RGB)); ax.set_title(f"Huruf {L}", fontsize=13); ax.axis("off")
    plt.suptitle(f"Pasangan {a} vs {b}"); plt.tight_layout()
    save_fig(f"10_pasangan_{a}_{b}.png"); plt.show()
for a, b, *_ in top_pairs: show_pair(a, b)

# %% [markdown]
# **Kerangka penulisan sub-bab "Analisis Keberhasilan, Kesalahan, dan Keterbatasan Sistem"** (isi dengan temuanmu):
# - *Keberhasilan*: huruf dengan F1 tertinggi, apa ciri gestur dan jumlah tangannya.
# - *Kesalahan*: untuk tiap pasangan, jelaskan perbedaan visual yang sangat kecil (posisi jari/ibu jari), atau tangan yang saling menutupi (oklusi) pada huruf 2 tangan.
# - *Keterbatasan sistem*: koordinat $z$ MediaPipe adalah estimasi dari citra 2D (kurang akurat), tangan yang tumpang tindih sulit dideteksi, variasi pencahayaan/latar, jumlah data per kelas, dan dataset yang berasal dari satu sumber (generalisasi ke pengguna baru belum teruji).

# %% [markdown]
# ## Sel 7 — Simulasi Pengujian Citra Baru (End-to-End)
# `predict_bisindo(image_path)` menjalankan: **Load → Preprocessing (Resize+Blur+CLAHE) → MediaPipe → Normalisasi 126 fitur → Random Forest**, dan menampilkan 4 panel: input, hasil preprocessing, overlay skeleton, Top-3 probabilitas.

# %%
def predict_bisindo(image_path, model=None, save_name=None):
    model = model or best_rf
    img = cv2.imread(image_path)
    if img is None:
        print("Gambar tidak bisa dibaca:", image_path); return None

    feat, proc, res = extract_hand_features(img, return_details=True)   # pipeline identik dengan training
    fig, ax = plt.subplots(1, 4, figsize=(21, 5), gridspec_kw={"width_ratios": [1, 1, 1, 1.1]})
    ax[0].imshow(cv2.cvtColor(img, cv2.COLOR_BGR2RGB)); ax[0].set_title("(1) Citra Input")
    ax[1].imshow(cv2.cvtColor(proc, cv2.COLOR_BGR2RGB)); ax[1].set_title("(2) Hasil Preprocessing")
    ax[2].imshow(draw_skeleton(proc, res)); ax[2].set_title("(3) Overlay Skeleton MediaPipe")
    for a in ax[:3]: a.axis("off")

    if feat is None:
        ax[3].axis("off"); ax[3].text(0.5, 0.5, "Tangan tidak terdeteksi", ha="center", va="center", fontsize=14)
        plt.tight_layout(); plt.show(); return None

    proba = model.predict_proba(feat.reshape(1, -1))[0]
    top3 = np.argsort(proba)[::-1][:3]
    result = [(str(model.classes_[i]), float(proba[i])) for i in top3]
    ax[3].barh([r[0] for r in result][::-1], [r[1] * 100 for r in result][::-1], color="#4C72B0")
    ax[3].set_xlim(0, 100); ax[3].set_xlabel("Probabilitas (%)")
    ax[3].set_title(f"(4) Top-3 | Prediksi: {result[0][0]} ({result[0][1] * 100:.1f}%)")
    plt.tight_layout()
    if save_name: save_fig(save_name)
    plt.show()
    return result

# Simulasi pada 3 citra acak dari dataset
for k, (_, r) in enumerate(df_img.sample(3, random_state=21).iterrows()):
    print("Label sebenarnya:", r["label"])
    print(predict_bisindo(r["path"], save_name=f"11_inference_contoh{k + 1}.png"))

# %% [markdown]
# ## Sel 8 - Ekspor Model untuk Aplikasi Mobile
# Semua yang perlu dikirim ke tim/aplikasi mobile dikumpulkan di **`output/mobile_package/`**:
#
# | File | Fungsi |
# |---|---|
# | `rf_bisindo_model.dart` | Model Random Forest (ringkas) sebagai kode Dart murni - **offline, tanpa plugin ML** (Opsi A, m2cgen) |
# | `bisindo_labels.dart` | Daftar label sesuai urutan output model |
# | `rf_bisindo_model.onnx` | Alternatif model standar untuk `onnxruntime` (Opsi B) |
# | `model_metadata.json` | Spesifikasi pipeline fitur (126 fitur, normalisasi, preprocessing, label) |
# | `test_vectors.json` | 25 vektor uji + hasil yang diharapkan, untuk memverifikasi kode Dart == Python |
#
# Opsi C (server/API): `output/rf_bisindo_model.joblib` + `model_metadata.json`.
#
# File Dart dan test vector juga otomatis disalin ke `../dart/` agar paket Dart di sana langsung bisa di-test.

# %%

import shutil, joblib
import m2cgen as m2c

PKG_DIR = os.path.join(WORK_DIR, "mobile_package")
os.makedirs(PKG_DIR, exist_ok=True)
shutil.copy(os.path.join(HERE, "kamus_indonesia.json"), os.path.join(PKG_DIR, "kamus_indonesia.json"))

# Model ringkas khusus mobile: RF penuh bisa jadi kode puluhan MB.
compact_rf = RandomForestClassifier(n_estimators=30, max_depth=12, min_samples_split=5,
                                    random_state=42, n_jobs=-1).fit(X_train, y_train)
acc_compact = accuracy_score(y_test, compact_rf.predict(X_test))
print(f"Akurasi Test model ringkas (untuk mobile): {acc_compact:.4f} | model penuh: {acc_te:.4f}")
labels = [str(c) for c in compact_rf.classes_]

# ---- Opsi A: Dart murni ----
dart_code = m2c.export_to_dart(compact_rf)          # List<double> score(List<double> input)
open(os.path.join(PKG_DIR, "rf_bisindo_model.dart"), "w").write(dart_code)
labels_dart = ("// Urutan label = indeks output score() pada rf_bisindo_model.dart\n"
               "const List<String> kBisindoLabels = [" + ", ".join(f"'{l}'" for l in labels) + "];\n")
open(os.path.join(PKG_DIR, "bisindo_labels.dart"), "w").write(labels_dart)
print(f"Dart: {len(dart_code) / 1024:.0f} KB | label: {labels}")

# Verifikasi terjemahan m2cgen: jalankan versi Python dari generator yang sama & bandingkan dengan scikit-learn
ns = {}
exec(m2c.export_to_python(compact_rf), ns)
sub = X_test[:300]
pred_m2c = np.array([labels[int(np.argmax(ns["score"]([float(v) for v in row])))] for row in sub])
print(f"Kecocokan m2cgen vs scikit-learn (300 sampel uji): {np.mean(pred_m2c == compact_rf.predict(sub)) * 100:.2f}%")

# %%

# ---- Test vectors: 25 sampel + keluaran yang diharapkan dari model ringkas (untuk uji Dart) ----
rng = np.random.RandomState(42)
idx = rng.choice(len(X_test), size=min(25, len(X_test)), replace=False)
tv = [{"features": [float(v) for v in X_test[i]],
       "expected_label": str(compact_rf.predict(X_test[i:i + 1])[0]),
       "expected_proba": [float(p) for p in compact_rf.predict_proba(X_test[i:i + 1])[0]],
       "true_label": str(y_test[i])} for i in idx]
json.dump({"labels": labels, "vectors": tv}, open(os.path.join(PKG_DIR, "test_vectors.json"), "w"))
print("test_vectors.json:", len(tv), "vektor")

# %% [markdown]
# ### Opsi B - ONNX + verifikasi identik dengan scikit-learn
# ONNX memakai float32: probabilitas boleh beda di digit sangat kecil, **label harus sama persis**.

# %%

from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType
import onnxruntime as ort

onx = convert_sklearn(best_rf, initial_types=[("input", FloatTensorType([None, N_FEATURES]))],
                      options={id(best_rf): {"zipmap": False}}, target_opset=15)
onnx_path = os.path.join(PKG_DIR, "rf_bisindo_model.onnx")
open(onnx_path, "wb").write(onx.SerializeToString())
print(f"ONNX (model penuh): {os.path.getsize(onnx_path) / 1024 / 1024:.2f} MB")

sess = ort.InferenceSession(onnx_path, providers=["CPUExecutionProvider"])
outs = [o.name for o in sess.get_outputs()]
onnx_label, onnx_proba = sess.run(outs, {"input": X_test.astype(np.float32)})
print("Label ONNX == scikit-learn :", np.array_equal(np.asarray(onnx_label).astype(str), best_rf.predict(X_test).astype(str)))
print(f"Selisih probabilitas maks  : {np.abs(onnx_proba - best_rf.predict_proba(X_test)).max():.2e}")

# %% [markdown]
# ### Opsi C - joblib + `model_metadata.json` (spesifikasi pipeline lengkap)

# %%

joblib.dump(best_rf, os.path.join(WORK_DIR, "rf_bisindo_model.joblib"), compress=3)      # model penuh (server / uji kamera)
joblib.dump(compact_rf, os.path.join(WORK_DIR, "rf_bisindo_compact.joblib"), compress=3) # model yang sama dengan versi Dart

metadata = {
    "project": "ISYARATAKSARA - BISINDO A-Z",
    "labels": labels,                                         # urutan = indeks output model
    "n_features": N_FEATURES,
    "feature_names": feat_cols,
    "feature_groups": {"landmarks": feat_cols[:126], "image": feat_cols[126:]},
    "feature_layout": "126 landmark [tangan-1 | tangan-2] diikuti 18 fitur ROI citra = 144; tangan-1 paling kiri",
    "preprocessing": {
        "enabled": bool(USE_ENHANCEMENT),
        "order": ["resize_with_padding", "gaussian_blur", "clahe_on_L_channel_LAB", "BGR2RGB"],
        "resize": {"target_size": TARGET_SIZE, "keep_aspect_ratio": True, "padding": "constant black"},
        "gaussian_blur": {"ksize": list(BLUR_KSIZE), "sigma": BLUR_SIGMA},
        "clahe": {"color_space": "LAB", "channel": "L", "clipLimit": CLAHE_CLIP, "tileGridSize": list(CLAHE_TILE)},
    },
    "mediapipe": {"static_image_mode": True, "max_num_hands": 2, "min_detection_confidence": 0.5},
    "normalization": [
        "Koordinat dibuat isotropik: x,z dikali (W/max(W,H)), y dikali (H/max(W,H)) - setara citra persegi/letterbox",
        "Ambil maksimal 2 tangan pertama dari MediaPipe, urutkan kiri->kanan berdasarkan x Wrist (landmark 0)",
        "Per tangan: p_tilde = p - p_wrist ; s = max ||p_tilde||_2 (3D) ; p_hat = p_tilde / s",
        "1 tangan: tangan itu mengisi fitur 0-62, fitur 63-125 = 0.0 (zero-padding)",
        "0 tangan: tolak input, jangan prediksi",
    ],
    "mobile_notes": [
        "Blur+CLAHE hanya memengaruhi tahap DETEKSI landmark pada data latih; classifier hanya menerima landmark. "
        "Di mobile boleh dilewati - verifikasi dengan 1_uji_kamera/webcam_test.py --no-enhance.",
        "Jika kamera depan menghasilkan gambar mirror, uji dengan tombol 'm' di webcam_test.py lalu samakan di Dart (mirrorX).",
    ],
    "best_params": search.best_params_,
    "test_accuracy_full": round(float(acc_te), 4),
    "test_accuracy_compact_mobile": round(float(acc_compact), 4),
    "sklearn_version": sklearn.__version__,
}
for d in (WORK_DIR, PKG_DIR):
    json.dump(metadata, open(os.path.join(d, "model_metadata.json"), "w"), indent=2)
print("Metadata tersimpan.")

# %% [markdown]
# ### Salin otomatis ke paket Dart & kumpulkan hasil

# %%

DART_DIR = os.path.join(HERE, "dart")
if os.path.isdir(DART_DIR):
    shutil.copy(os.path.join(PKG_DIR, "rf_bisindo_model.dart"), os.path.join(DART_DIR, "lib", "rf_bisindo_model.dart"))
    shutil.copy(os.path.join(PKG_DIR, "bisindo_labels.dart"), os.path.join(DART_DIR, "lib", "bisindo_labels.dart"))
    shutil.copy(os.path.join(PKG_DIR, "test_vectors.json"), os.path.join(DART_DIR, "test", "test_vectors.json"))
    os.makedirs(os.path.join(DART_DIR, "assets"), exist_ok=True)
    shutil.copy(os.path.join(HERE, "kamus_indonesia.json"), os.path.join(DART_DIR, "assets", "kamus_indonesia.json"))
    print("File Dart & test vector disalin ke:", DART_DIR)

shutil.make_archive(os.path.join(WORK_DIR, "mobile_package"), "zip", PKG_DIR)
print("\nIsi mobile_package:", sorted(os.listdir(PKG_DIR)))
print("ZIP untuk dikirim :", os.path.join(WORK_DIR, "mobile_package.zip"))
print("Aset laporan      :", ASSET_DIR)
print("\nLangkah berikut   : jalankan ../1_uji_kamera/webcam_test.py untuk menguji model dengan kamera.")
