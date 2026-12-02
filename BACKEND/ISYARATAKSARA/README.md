# ISYARATAKSARA

ISYARATAKSARA menerjemahkan gestur abjad BISINDO menjadi huruf, lalu memberi rekomendasi kata Bahasa Indonesia dari urutan huruf yang terkumpul. Sistem memakai pendekatan hybrid: computer vision untuk mengenali huruf dan SPK non-deep-learning untuk memilih kata. Prediksi huruf dan kata dapat dijalankan offline di aplikasi Flutter; text-to-speech (TTS) dapat membacakan hasil melalui integrasi aplikasi.

## Teknologi

- Flutter/Dart: ekstraksi fitur, klasifikasi Random Forest hasil konversi ke Dart, dan prediksi kata offline. Kode ML dapat ditempatkan pada layer domain/data aplikasi Clean Architecture dan dipanggil dari Cubit.
- MediaPipe Hands: mendeteksi hingga dua tangan, masing-masing 21 landmark.
- Random Forest scikit-learn: klasifikasi abjad A–Z berdasarkan 126 koordinat.
- Sub-Anagram Matching dan Simple Additive Weighting (SAW): menyaring dan merangking kata.
- FastAPI + Uvicorn: registry metadata dan distribusi ZIP model.
- TTS: keluaran suara disediakan oleh integrasi Flutter di aplikasi.

## Algoritma

### Klasifikasi gestur (pipeline Visikom)

MediaPipe menghasilkan 21 titik `(x,y,z)` untuk tiap tangan. Tangan diurutkan berdasarkan posisi Wrist kiri ke kanan. Untuk tiap tangan koordinat dikurangi Wrist, lalu dibagi dengan jarak Euclidean maksimum dari Wrist. Hasilnya 63 fitur per tangan; tangan kedua diisi nol jika hanya satu tangan terdeteksi. Gabungan 126 fitur masuk ke Random Forest untuk memperoleh label dan probabilitas A–Z. Algoritma ekstraksi dan classifier yang ada dipertahankan.

### Prediksi kata (SPK)

1. **Sub-Anagram Matching**: setiap kata kamus diterima bila jumlah setiap hurufnya tidak melebihi stok huruf hasil scan. Urutan huruf tidak berpengaruh; huruf ekstra boleh tidak dipakai.
2. Kandidat dirangking dengan SAW. Semua kriteria adalah benefit:
   - `C1 = panjang kata / jumlah huruf hasil scan`.
   - `C2 = log(1 + frekuensi kamus) / nilai C2 maksimum kandidat`.
   - `C3 = rata-rata confidence Random Forest untuk huruf penyusun kata` (memperhitungkan huruf berulang).
   - `Skor = 0.4*C1 + 0.3*C2 + 0.3*C3` (bobot dapat diubah, total harus 1).

Kamus awal di `2_model_mobile/kamus_indonesia.json` berisi kata umum dan frekuensi relatif untuk demonstrasi. Frekuensi ini adalah bobot heuristik, bukan statistik korpus terukur; kamus dapat diperluas dengan sumber yang sesuai lisensinya.

## Alur sistem

1. `2_model_mobile/train_export.py` mengambil dataset BISINDO, menjalankan preprocessing dan ekstraksi landmark MediaPipe, melatih serta mengevaluasi Random Forest, lalu mengekspor model Dart/ONNX, metadata, test vectors, dan kamus ke `output/mobile_package/` serta `mobile_package.zip`.
2. FastAPI menyajikan metadata model terbaru dan ZIP untuk diunduh ke aplikasi.
3. Aplikasi Flutter mengunduh paket saat tersedia koneksi, lalu memuat kode Dart model dan kamus lokal. Ekstraksi fitur, klasifikasi, Sub-Anagram, SAW, dan rekomendasi selanjutnya berjalan on-device/offline. Cubit dapat mengelola state kamera/buffer/rekomendasi; TTS membaca hasil sesuai integrasi UI aplikasi.

## Struktur direktori

```text
ISYARATAKSARA/
├── README.md
├── requirements.txt
├── backend/
│   └── main.py
├── 1_uji_kamera/                 # opsional: uji lokal laptop/webcam
│   ├── README.md
│   └── webcam_test.py
└── 2_model_mobile/               # pipeline training dan aset mobile
    ├── train_export.py
    ├── word_predictor.py
    ├── kamus_indonesia.json
    ├── test_word_predictor.py
    ├── output/                   # hasil training, tidak semuanya untuk mobile
    │   └── mobile_package/       # model Dart, ONNX, metadata, kamus, vectors
    └── dart/
        ├── assets/kamus_indonesia.json
        ├── lib/                  # fitur, classifier, model RF, predictor kata
        ├── test/                 # tes fitur, classifier, dan SPK
        └── pubspec.yaml
```

## Menjalankan

Persiapkan Python 3.10/3.11 dan environment virtual:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Training dan ekspor (memerlukan akses Kaggle atau dataset lokal yang dikonfigurasi pada skrip):

```bash
python3 2_model_mobile/train_export.py
```

Jalankan server setelah paket model tersedia:

```bash
uvicorn backend.main:app --host 0.0.0.0 --port 8000
```

- Metadata: `GET http://localhost:8000/api/v1/model/latest`
- Unduh: `GET http://localhost:8000/api/v1/model/download`
- Direktori paket dan ZIP dapat diarahkan dengan `ISYARATAKSARA_PACKAGE_DIR` dan `ISYARATAKSARA_PACKAGE_ZIP`.

Uji webcam (opsional; perlu kamera, izin OS, dan model penuh hasil training):

```bash
python3 1_uji_kamera/webcam_test.py --use-compact
```

Gestur stabil baru ditambahkan sekali ke buffer ketika label berubah; angkat tangan atau ubah gestur untuk menangkap huruf berikutnya. Tombol `r` mereset buffer, `Backspace` menghapus huruf terakhir, `m` mirror, `e` toggle enhancement, `s` screenshot, dan `q` keluar.

Tes Python dan Dart:

```bash
python3 -m unittest discover -s 2_model_mobile -p 'test_*.py'
cd 2_model_mobile/dart
dart pub get
dart test
```

Untuk Flutter, pindahkan `dart/lib` ke modul ML aplikasi dan tambahkan aset kamus melalui konfigurasi assets. Kode kamera/plugin MediaPipe dan UI utama Flutter berada di aplikasi host, di luar repositori ini.
