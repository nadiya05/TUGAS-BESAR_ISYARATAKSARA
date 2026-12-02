# Pengembangan UI & Integrasi On-Device AI IsyaratAksara (Flutter)

Membangun aplikasi mobile Flutter **"IsyaratAksara"** (Deteksi Abjad BISINDO A–Z Real-Time menggunakan MediaPipe Hands dan Random Forest, dilengkapi Rekomendasi Penyusunan Kata berbasis Metode SAW).

Struktur dan kode menggunakan standar **Clean Architecture + Cubit (`flutter_bloc`)** yang bersih, modular, dan sinkron dengan struktur model serta endpoint pada folder backend FastAPI.

---

## 1. Kondisi Proyek Saat Ini (Sudah Terpasang di `lib/`)

1. `lib/core/constants/api_constants.dart` -> Berisi `ApiConstants.baseUrl` dan `ApiConstants.latestModelEndpoint` ke backend FastAPI.
2. `lib/core/utils/landmark_normalizer.dart` -> Berisi class `LandmarkPoint` dan `LandmarkNormalizer.normalizeHands(...)` yang menghasilkan `Float32List(126)`.
3. `lib/data/datasources/on_device_ai_datasource.dart` -> Berisi `OnDeviceAiDataSource` dengan method `initialize({required String localOnnxPath, required String localMetadataPath})` dan `predictFromCameraImage(CameraImage image, int sensorOrientation, {bool isFrontCamera = true})`.

---

## 2. Aset Gambar & Model Lokal yang Sudah Tersedia di `assets/`

- `assets/images/logo.png` -> Badge/logo miring bertuliskan `"IsyaratAksara"` di pojok kiri atas halaman landing page.
- `assets/images/icon1.png` -> Ilustrasi dua karakter sedang berisyarat di halaman landing page.
- `assets/images/icon2.png` -> Ilustrasi karakter perempuan berjaket kuning-putih pada banner halaman Beranda (Home).
- `assets/images/bisindo.jpeg` -> Poster tabel ilustrasi abjad BISINDO A–Z (dipakai sebagai thumbnail preview di kartu Galeri Kamus pada halaman Home dan tampilan penuh pada halaman detail kamus).
- `assets/models/hand_landmarker.task` -> File model MediaPipe Hands on-device.

---

## 3. Palet Warna Resmi UI (Tetap & Tidak Berubah)

- **Primary Teal / Turquoise:** `#40E0D0` (`Color(0xFF40E0D0)`)
- **Accent Yellow:** `#FAD028` (`Color(0xFFFAD028)`)
- **Background Utama:** `#F5F8FE` (`Color(0xFFF5F8FE)`)
- **Putih Bersih:** `#FFFFFF`
- **Teks Utama:** `#111827`

---

## 4. Rancangan Tampilan & Alur Fitur (6 Halaman — Struktur & Warna Tetap)

Struktur layout dan warna seluruh 6 halaman dipertahankan sesuai desain awal, dengan penyesuaian alur pada bagian kamera deteksi (tambahan container rekomendasi kata SAW yang dapat diklik per kartu kata menuju halaman hasil TTS) serta penanganan rasio aspek kamera agar tidak *stretch*.

### Halaman 1 & 2: Landing Page / Onboarding (`onboarding_page.dart`)
- Menggunakan `PageView` dengan 2 halaman dan latar ilustrasi `assets/images/icon1.png` di bagian atas serta `assets/images/logo.png` di pojok kiri atas (dengan efek pudar/gradasi putih di bagian bawah ilustrasi menyatu ke area teks).
- **Halaman 1:**
  - Judul tebal: `"Hallo Sobat Aksara!"`
  - Subjudul:
    ```text
    Selamat Datang di IsyaratAksara!
    Kenali dan pelajari BISINDO dengan cara
    yang lebih seru dan interaktif langsung
    dari genggamanmu!
    ```
  - Tombol persegi panjang sudut membulat warna Teal (`#40E0D0`) teks putih: `"Ketuk Untuk Lanjut"` (menggeser ke halaman 2).
- **Halaman 2:**
  - Judul tebal: `"Siap Mulai Berkomunikasi!"`
  - Subjudul:
    ```text
    yuk, mulai terjemahkan abjad BISINDO dan
    jembatani komunikasi tanpa batas
    sekarang juga!
    ```
  - Tombol warna Teal (`#40E0D0`) teks putih: `"Mulai Sekarang"` (berpindah ke halaman utama Beranda; terhubung dengan `ModelSyncCubit` agar otomatis mengunduh/menyinkronkan `rf_bisindo_model.onnx`, `model_metadata.json`, serta kamus/parameter SAW dari FastAPI saat aplikasi dibuka).
- **Indikator Halaman (Dots):** 2 lingkaran kecil di bawah tombol. Lingkaran aktif diisi warna Kuning (`#FAD028`) dengan border Teal (`#40E0D0`), lingkaran tidak aktif berwarna putih dengan border Teal (`#40E0D0`).

### Navigasi Utama (Floating Bottom Navigation Bar - `custom_bottom_nav.dart`)
- Kapsul putih melayang (`borderRadius: 32`) dengan bayangan lembut di bagian bawah layar, berisi 2 ikon: **Home** (kiri) dan **Kamera** (kanan).
- Tab yang sedang aktif dibungkus kapsul pill berwarna Kuning (`#FAD028`) dengan ikon putih, sedangkan tab tidak aktif memiliki ikon outline abu-abu gelap.

### Menu 1: Halaman Beranda / Home (`home_page.dart`)
- **Banner Atas:** Kartu sudut membulat warna Teal (`#40E0D0`) dengan ilustrasi `assets/images/icon2.png` di sisi kiri (agak menonjol keluar ke atas kartu) dan teks rata tengah di sisi kanan:
  - Judul tebal: `"Mulai Terjemahan Isyarat"`
  - Deskripsi:
    ```text
    Deteksi abjad BISINDO secara
    real-time lewat kamera HP
    dengan mudah.
    ```
- **Judul Section:** Teks tebal rata kiri `"Menu"`.
- **Kartu Menu 1 (Galeri Kamus BISINDO):**
  - Bagian atas kartu menampilkan preview potongan gambar `assets/images/bisindo.jpeg`.
  - Bagian bawah kartu berupa bar warna Teal (`#40E0D0`) berisi teks putih `"Galeri Kamus BISINDO"` di kiri dan tombol kapsul Kuning (`#FAD028`) bertuliskan `"Buka"` di kanan (membuka halaman Detail Kamus).
- **Kartu Menu 2 (Mulai Deteksi BISINDO):**
  - Kartu besar warna Teal (`#40E0D0`) dengan teks putih `"Mulai Deteksi BISINDO"` di tengah-kiri dan tombol kapsul Kuning (`#FAD028`) bertuliskan `"Mulai"` di pojok kanan bawah (berpindah ke tab Kamera).

### Halaman Detail Kamus (`dictionary_detail_page.dart`)
- Menampilkan gambar penuh `assets/images/bisindo.jpeg` (panduan abjad A–Z) di tengah layar yang mendukung fitur *pinch-to-zoom* (`InteractiveViewer`).
- Di bagian bawah terdapat tombol kapsul Kuning (`#FAD028`) bertuliskan `"Tutup"` untuk kembali ke halaman Beranda.

### Menu 2: Kamera Deteksi Abjad Real-Time (`camera_detection_page.dart`)
- **Kotak Pratinjau Kamera (Anti-Stretch / Proporsional):**
  - Area kotak besar di bagian atas dengan sudut membulat (`ClipRRect`). Sebelum kamera aktif berwarna abu-abu (`#D9D9D9`), dan saat aktif menampilkan `CameraPreview` secara *real-time* yang mengirim frame ke `OnDeviceAiDataSource.predictFromCameraImage(...)`.
  - **Aturan Rasio Aspek Kamera:** `CameraPreview` **wajib menggunakan rasio aspek asli sensor kamera** (menggunakan `FittedBox(fit: BoxFit.cover, child: SizedBox(width: ..., height: ..., child: CameraPreview(controller)))` atau `AspectRatio` dengan orientasi potret yang benar) sehingga tampilan wajah/tangan pengguna tidak gepeng, melar, atau *stretch* mengikuti ukuran container UI.
- **Tombol Kamera di Dalam Frame:** Tombol kapsul Kuning (`#FAD028`) dengan ikon kamera dan teks `"Mulai"` (berubah menjadi `"Berhenti"` saat scanning aktif) di bagian tengah bawah kotak kamera.
- **Kotak Prediksi:** Bar horizontal warna Teal (`#40E0D0`) di bawah kotak kamera, berisi teks putih `"Prediksi:"` di sisi kiri dan rangkaian huruf yang terdeteksi di sisi kanan dengan spasi antar-huruf (contoh: `"I  K  A"`). Menggunakan logika stabilisasi frame di `DetectionCubit` (~12–15 frame konsisten) agar huruf tidak terduplikasi beruntun terlalu cepat.
- **Container Rekomendasi Susunan Kata (Metode SAW):**
  - Tepat di bawah kotak Prediksi, terdapat container rekomendasi susunan kata berdasarkan perhitungan metode **Simple Additive Weighting (SAW)** (sinkron dengan bobot, kriteria, dan kamus yang ada di folder backend).
  - Rekomendasi ditampilkan per kata dalam bentuk **card individual (1 kata = 1 card)** yang rapi dan interaktif (mengikuti palet warna resmi UI).
  - **Alur Klik Card Kata:** Ketika pengguna mengklik salah satu card kata rekomendasi (contoh: card `"IKAN"`), kamera langsung berhenti (*stop image stream & dispose/pause camera*) dan aplikasi langsung berpindah ke **Halaman Hasil Terjemahan & TTS (`result_page.dart`)** sambil membawa kata dari card tersebut.
- **4 Tombol Kontrol Sejajar:** Di bawah container rekomendasi kata terdapat 4 tombol kuning (`#FAD028`) sejajar dalam satu baris dengan teks putih:
  1. `"Kembali"` -> Menghentikan kamera dan kembali ke tab Beranda.
  2. `"Reset"` -> Mengosongkan seluruh susunan huruf pada kolom Prediksi serta membersihkan rekomendasi kata SAW.
  3. `"Hapus"` -> Menghapus 1 huruf terakhir pada kolom Prediksi dan memperbarui rekomendasi kata SAW secara otomatis.
  4. `"Selesai"` -> Menghentikan kamera dan berpindah ke Halaman Hasil Terjemahan sambil membawa susunan huruf/kata yang ada di kolom Prediksi (jika pengguna tidak memilih dari card rekomendasi).

### Halaman Hasil Terjemahan & TTS (`result_page.dart`)
- **Kotak Hasil Besar:** Kotak persegi besar warna Teal (`#40E0D0`) di tengah layar yang menampilkan kata hasil ejaan (dari tombol `Selesai`) atau kata terpilih (dari klik card rekomendasi SAW) dengan huruf kapital berjarak (contoh: `"I   K   A   N"`) tepat di tengah kotak.
- **Tombol Audio TTS:** Ikon mikrofon putih (`Icons.mic`) di pojok kiri bawah di dalam kotak Teal tersebut. Ketika ditekan, membunyikan kata tersebut secara utuh menggunakan `flutter_tts` dalam Bahasa Indonesia (`id-ID`).
- **Tombol Kembali:** Tombol warna Kuning (`#FAD028`) bertuliskan `"Kembali"` di bawah kotak Teal untuk kembali ke halaman Kamera.
- Tetap menampilkan Floating Bottom Navigation Bar di bagian paling bawah dengan tab Kamera aktif.

---

## 5. Aturan Penulisan Kode & Keamanan Integrasi Model

- Pisahkan kode ke dalam file-file modular sesuai Clean Architecture (`core/theme/`, `domain/`, `data/`, `presentation/cubit/`, `presentation/widgets/`, `presentation/pages/`, dan `main.dart`).
- Sinkronkan format payload, metadata model, serta rumus perhitungan SAW dengan implementasi yang ada di folder backend FastAPI.
- Pastikan tidak ada error tipe data (`Float32List`, `CameraImage`, `sensorOrientation`, path file lokal model `.onnx` & `.json`) saat menghubungkan `DetectionCubit` dengan `OnDeviceAiDataSource` dan `LandmarkNormalizer` yang sudah ada, serta sediakan fallback aman jika backend sedang offline sehingga model lokal yang sudah terunduh tetap dapat berjalan tanpa crash.