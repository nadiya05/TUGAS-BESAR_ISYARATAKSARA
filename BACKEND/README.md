# ISYARATAKSARA: APLIKASI DETEKSI ABJAD BISINDO (A–Z) MENGGUNAKAN EKSTRAKSI FITUR CITRA HIBRIDA DAN KLASIFIKASI RANDOM FOREST BERBASIS MOBILE

## 1. Deskripsi Sistem
**IsyaratAksara** adalah aplikasi mobile berbasis Android (Flutter) yang dirancang untuk mendeteksi dan menerjemahkan gestur tangan abjad Bahasa Isyarat Indonesia (**BISINDO A–Z**) secara *real-time* serta merangkainya menjadi sebuah kata tunggal yang dapat dilafalkan melalui keluaran suara (**Text-to-Speech**)[cite: 10].

Sistem ini menerapkan arsitektur **Hybrid Image Processing & Machine Learning** yang dipadukan dengan **Sistem Pendukung Keputusan (SPK)**:
1. **Image Processing & Lokalisasi ROI Tangan:** Menggunakan *MediaPipe Hands* untuk melokalisasi area tangan (*Region of Interest / ROI*) serta melakukan prapemrosesan citra (*cropping*, konversi ruang warna Grayscale & RGB, segmentasi kontur kulit tangan, dan deteksi tepi Canny).
2. **Ekstraksi Fitur Citra Multi-Domain (Feature Vector):** Mengekstrak fitur citra konvensional dari area ROI tangan—meliputi **fitur intensitas**, **fitur warna (RGB)**, **fitur tepi (Canny Edge Density)**, **fitur tekstur (GLCM)**, dan **fitur geometris/bentuk**—yang digabungkan bersama koordinat spasial sendi tangan ke dalam satu tabel *feature vector* terstruktur (`1 baris = 1 citra`).
3. **Klasifikasi Abjad & Rekomendasi Kata Otomatis (SPK + `wordfreq`):** Model **Random Forest Classifier** mengklasifikasikan gestur ke dalam 26 kelas abjad (`A–Z`). Selanjutnya, modul **Sub-Anagram Matching + Simple Additive Weighting (SAW)** yang didukung kamus besar Bahasa Indonesia hasil generasi otomatis pustaka **`wordfreq`** menyusun dan merekomendasikan kata tunggal paling relevan secara otomatis, meskipun urutan huruf yang dipindai acak atau terdapat kelebihan huruf. Seluruh pemindaian kamera berjalan 100% *on-device* (*offline* tanpa mengirim *frame* video ke server)[cite: 11].

---

## 2. Teknologi yang Digunakan
- **Mobile Frontend:** Flutter & Dart dengan penerapan **Clean Architecture** (*Presentation, Domain, Data Layer*) dan **Cubit (`flutter_bloc`)** sebagai *state management*[cite: 11, 12].
- **Backend Server:** FastAPI (Python) sebagai *Model Registry & Distribution Server* melalui REST API (`GET /api/v1/model/latest`) untuk mengecek versi dan mengunduh paket model terlatih beserta kamus kata ke penyimpanan lokal perangkat[cite: 11].
- **Image Processing & Feature Extraction:** Python, OpenCV (`cv2`), Scikit-Image (`skimage.feature.graycomatrix`, `graycoprops`), NumPy, dan Pandas.
- **Hand Localization & Machine Learning:** MediaPipe Hands (`hand_landmarker.task`) untuk lokalisasi ROI tangan & koordinat sendi, serta **Scikit-Learn (`RandomForestClassifier`)**[cite: 11].
- **Decision Support System (SPK), Korpus Kamus & Audio:** Python **`wordfreq`** untuk generasi otomatis kamus frekuensi Bahasa Indonesia, modul *Word Predictor* berbasis **Sub-Anagram Matching + SAW** (Python & Dart), serta **Text-to-Speech (TTS)** Bahasa Indonesia[cite: 11].

---

## 3. Pipeline & Algoritma yang Digunakan

### A. Tahap 1 — Image Acquisition, Preprocessing & Segmentasi ROI Tangan
1. **Lokalisasi ROI Tangan:** Mendeteksi keberadaan 1 hingga 2 tangan pada citra input menggunakan *MediaPipe Hands* untuk memperoleh koordinat *bounding box* tangan (dengan margin *padding*) serta **21 titik sendi (*landmarks*)** per tangan[cite: 11].
2. **Preprocessing & Segmentasi Kontur:**
   - Memotong (*crop*) area citra tangan berdasarkan *bounding box* ROI dan menyeragamkan ukurannya (*resize* ke $128 \times 128$ piksel).
   - Mengonversi citra ROI ke ruang warna **Grayscale** dan **YCrCb/HSV** untuk melakukan segmentasi area tangan, diikuti operasi morfologi (*opening* dan *closing*) guna membersihkan *noise* latar belakang sehingga diperoleh kontur bentuk tangan yang bersih.

### B. Tahap 2 — Ekstraksi Fitur Citra (Modul Praktikum 8 & 9)
Setiap citra ROI tangan diekstraksi menjadi satu baris **feature vector** terstruktur dan disimpan ke dalam tabel dataset tabular (`output/dataset_fitur_bisindo.csv`) dengan rincian kelompok fitur berikut:

1. **Fitur Intensitas (Citra Grayscale):**
   - **Mean ($\mu$):** Nilai rata-rata intensitas kecerahan piksel pada ROI tangan.
   - **Standard Deviation ($\sigma$):** Sebaran/simpangan baku intensitas piksel (menggambarkan tingkat kontras).
   - **Minimum ($\min$):** Nilai intensitas piksel tergelap pada ROI.
   - **Maximum ($\max$):** Nilai intensitas piksel paling terang pada ROI.
2. **Fitur Warna (Ruang Warna RGB):**
   - **Mean Red ($\mu_R$), Mean Green ($\mu_G$), Mean Blue ($\mu_B$):** Rata-rata nilai intensitas kanal warna Merah, Hijau, dan Biru pada area ROI tangan.
3. **Fitur Tepi (*Canny Edge Detection*):**
   - Menerapkan operator deteksi tepi **Canny** (`cv2.Canny`) pada citra *grayscale* ROI tangan untuk mengekstrak struktur garis batas jari dan lipatan telapak tangan.
   - **Edge Density:** Menghitung rasio jumlah piksel tepi bernilai putih ($> 0$) terhadap total luas piksel ROI:
     $$\text{Edge Density} = \frac{\sum \text{Piksel Tepi (Canny > 0)}}{\text{Lebar} \times \text{Tinggi ROI}}$$
4. **Fitur Tekstur (*Gray-Level Co-occurrence Matrix / GLCM*):**
   - Menghitung matriks kookurensi tingkat keabuan pada jarak $d = 1$ dengan 4 arah sudut ($0^\circ, 45^\circ, 90^\circ, 135^\circ$) yang dirata-ratakan agar invarian terhadap rotasi tangan, lalu mengekstrak 4 properti tekstur:
     - **Contrast:** Mengukur variasi lokal intensitas antar piksel bertetangga.
     - **Homogeneity:** Mengukur kedekatan distribusi elemen GLCM terhadap diagonal utama (kehalusan tekstur).
     - **Energy:** Mengukur keseragaman pola tekstur citra.
     - **Correlation:** Mengukur ketergantungan linear tingkat keabuan antar piksel bertetangga.
5. **Fitur Geometris & Bentuk (Praktikum 8 — Analisis Kontur Tangan):**
   - Dari kontur terbesar hasil segmentasi biner tangan, diekstrak fitur morfologi dan geometris bentuk gestur:
     - **Area ($A$) & Perimeter ($P$):** Luas area kontur tangan dan keliling batas luar tangan.
     - **Aspect Ratio:** Rasio lebar terhadap tinggi *bounding box* kontur ($\frac{w}{h}$).
     - **Extent:** Rasio luas kontur tangan terhadap luas *bounding box* ($\frac{A}{w \times h}$).
     - **Solidity:** Rasio luas kontur tangan terhadap luas *Convex Hull* ($\frac{A}{A_{\text{convex}}}$) untuk membedakan gestur jari mengepal (*solidity* tinggi) vs jari terbuka (*solidity* rendah).
     - **Circularity / Compactness:** Tingkat kebulatan bentuk kontur tangan ($\frac{4 \pi A}{P^2}$).
6. **Fitur Spasial Sendi Tangan (MediaPipe Landmarks):**
   - **126 fitur** koordinat spasial $(x, y, z)$ dari $21 \text{ titik} \times 3 \text{ sumbu} \times 2 \text{ tangan}$ yang dinormalisasi terhadap posisi pergelangan tangan agar tahan terhadap perbedaan jarak dan posisi tangan.
7. **Penggabungan Tabel Feature Vector:**
   - Seluruh hasil ekstraksi di atas digabung menjadi satu tabel *feature vector* (`dataset_fitur_bisindo.csv`), di mana **setiap baris merepresentasikan satu citra** beserta nama kolom fitur yang eksplisit dan kolom label kelas abjad (`A–Z`).

### C. Tahap 3 — Klasifikasi Abjad (`RandomForestClassifier`)
- **Random Forest Classifier** (Ensemble Learning berbasis *bagging* dan *majority voting* dari kumpulan *Decision Trees*) dilatih menggunakan tabel *feature vector* gabungan untuk mengklasifikasikan gestur ke dalam **26 kelas abjad (`A–Z`)** beserta nilai probabilitas keyakinannya (*confidence score*).
- Model dan metadata urutan fitur diekspor ke folder `mobile_package/` agar dapat dijalankan langsung oleh aplikasi mobile secara *on-device*[cite: 11].

### D. Tahap 4 — Prediksi & Rekomendasi Kata Otomatis (Kamus `wordfreq` + SPK SAW)
1. **Generasi Kamus Bahasa Indonesia Otomatis (`wordfreq`):**
   - Skrip `generate_kamus.py` menggunakan pustaka **`wordfreq`** (`top_n_list('id', 25000)` dan `zipf_frequency(kata, 'id')`) untuk membangun file `kamus_indonesia.json` secara otomatis berisi puluhan ribu kosakata Bahasa Indonesia yang valid (huruf `A–Z`, panjang 2–15 huruf) beserta bobot kelaziman penggunaan kata ($C_2 \in [0.1, 1.0]$).
2. **Penyaringan Kandidat (*Sub-Anagram Matching*):**
   - Menghitung frekuensi kemunculan huruf dari *buffer* hasil deteksi kamera (`Counter(kata) <= Counter(buffer)`) dan mencocokkannya terhadap `kamus_indonesia.json` untuk menyaring semua kata valid yang dapat dibentuk meskipun urutan huruf acak atau berlebih (contoh: huruf acak `B, J, K, A, U` menghasilkan kandidat `BAJU`, `BUKA`, `AKU`, `KAU`).
3. **Perangkingan Kata Optimal (*Simple Additive Weighting / SAW*):**
   - Mengevaluasi setiap kandidat kata menggunakan pembobotan multi-kriteria:
     - **$C_1$ (Rasio Kecocokan Huruf):** Proporsi huruf hasil pemindaian yang terpakai membentuk kata ($\frac{\text{Panjang Kata}}{\text{Jumlah Huruf Terdeteksi}}$).
     - **$C_2$ (Frekuensi Kelaziman Kata):** Bobot frekuensi penggunaan kata dalam Bahasa Indonesia dari korpus `wordfreq`.
     - **$C_3$ (Confidence Score Model):** Rata-rata probabilitas prediksi Random Forest untuk huruf-huruf penyusun kata.
   - Nilai akhir dihitung dengan rumus:
     $$V_i = (w_1 \times C_{1i}) + (w_2 \times C_{2i}) + (w_3 \times C_{3i})$$
     Kandidat dengan nilai $V_i$ tertinggi ditampilkan di urutan paling atas sebagai rekomendasi utama, disertai opsi *fallback* susunan huruf asli (*raw buffer*).

---

## 4. Alur Sistem

### A. Alur Pembuatan Kamus, Ekstraksi Fitur & Pelatihan Model (Server / Pengembangan)
1. **Generasi Kamus Bahasa Indonesia:** Jalankan `2_model_mobile/generate_kamus.py` menggunakan `wordfreq` untuk menghasilkan `kamus_indonesia.json` berisi ribuan kata beserta bobot frekuensi $C_2$.
2. **Akuisisi & Preprocessing Citra:** Dataset citra abjad BISINDO (26 kelas A–Z) diproses untuk mendeteksi ROI tangan, konversi Grayscale/RGB, segmentasi kontur, dan deteksi tepi Canny.
3. **Ekstraksi Fitur & Ekspor Tabel CSV:** Skrip mengekstrak seluruh fitur (Intensitas, Warna RGB, Canny Edge Density, GLCM, Geometris Bentuk, dan Landmarks) ke `output/dataset_fitur_bisindo.csv` (`1 baris = 1 citra`) serta menyimpan dokumentasi gambar tahapan ke `output/visualisasi_pipeline/`.
4. **Training, Evaluasi & Distribusi:** Skrip `train_export.py` melatih model **Random Forest**, menyimpan laporan metrik evaluasi ke `output/evaluation_report.txt`, dan memaketkan model + `kamus_indonesia.json` ke `mobile_package.zip` untuk didistribusikan oleh server **FastAPI**[cite: 11].

### B. Alur Penggunaan pada Aplikasi Mobile (Runtime)
1. **Sinkronisasi Model & Kamus:** Saat aplikasi dibuka, Flutter mengecek pembaruan paket model ke server FastAPI (`GET /api/v1/model/latest`) dan menyimpannya ke memori lokal perangkat[cite: 11, 13].
2. **Pemindaian & Ekstraksi Fitur Real-Time:** Pengguna membuka halaman **Kamera Deteksi**, menekan **Mulai**, dan memperagakan gestur huruf BISINDO satu per satu (urutan huruf bebas/acak)[cite: 11, 13].
3. **Klasifikasi & Buffer Huruf:** Sistem mengekstrak vektor fitur dari ROI tangan di setiap *frame* dan model Random Forest mengklasifikasikannya menjadi huruf ke dalam *letter buffer*[cite: 13].
4. **Prediksi & Rekomendasi Kata (SPK SAW):** Setiap kali huruf baru masuk, modul **Sub-Anagram Matching + SAW** mencocokkan *buffer* dengan `kamus_indonesia.json` dan menampilkan daftar rekomendasi kata tunggal terbaik di layar.
5. **Konfirmasi & Keluaran Suara (TTS):** Pengguna memilih kata yang dimaksud (atau menekan **Hapus**/**Reset**), lalu menekan **Selesai** untuk menampilkan kata dalam ukuran besar dan membunyikannya menggunakan **Text-to-Speech (TTS)** Bahasa Indonesia[cite: 11, 13].

---

## 5. Struktur Direktori Proyek

```text
ISYARATAKSARA/
├── requirements.txt               # Dependensi Python (OpenCV, Scikit-Image, MediaPipe, Scikit-Learn, Pandas, wordfreq, FastAPI, Uvicorn)
├── README.md                      # Dokumentasi sistem, pipeline ekstraksi fitur, kamus wordfreq, & algoritma
├── backend/                       # Server FastAPI (Model Registry & Distribution Server)
│   └── main.py                    # Endpoint REST API (/api/v1/model/latest & /download) untuk Flutter
├── 1_uji_kamera/                  # Simulasi & pengujian deteksi real-time via webcam laptop
│   └── webcam_test.py             # Uji ekstraksi fitur + klasifikasi RF + simulasi prediksi kata SAW + visualisasi ROI/Canny
├── 2_model_mobile/                # Pipeline pengolahan citra, ekstraksi fitur, training RF, SPK, & ekspor aset mobile
│   ├── generate_kamus.py          # Generator otomatis kamus_indonesia.json berbasis pustaka wordfreq (25.000+ kata + bobot C2)
│   ├── kamus_indonesia.json       # Korpus kamus kata Bahasa Indonesia beserta bobot frekuensi kelaziman
│   ├── feature_extractor.py       # Modul ekstraksi fitur citra (Intensitas, RGB, Canny Edge Density, GLCM, Geometris Bentuk, Landmarks)
│   ├── train_export.py            # Pipeline: dataset -> preprocessing & ekstraksi fitur (CSV) -> training RF -> evaluasi -> ekspor
│   ├── word_predictor.py          # Implementasi SPK (Sub-Anagram Matching + SAW) versi Python
│   └── output/                    # Hasil otomatis:
│       ├── dataset_fitur_bisindo.csv   # Tabel feature vector gabungan (1 baris = 1 citra)
│       ├── visualisasi_pipeline/       # Dokumentasi gambar tahapan (Original, ROI Crop, Grayscale, Segmentasi Kontur, Canny Edge)
│       ├── evaluation_report.txt       # Laporan metrik evaluasi (Accuracy, Precision, Recall, F1-Score, Confusion Matrix)
│       ├── mobile_package/             # Aset model ringan + kamus_indonesia.json untuk Flutter/Dart
│       └── mobile_package.zip          # Paket distribusi model untuk backend FastAPI
└── dart/                          # Kode Dart siap-load ke Flutter (Feature Extractor + RF + SAW + unit test)