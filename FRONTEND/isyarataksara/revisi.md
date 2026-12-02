# Revisi Bug Prediksi Masuk ke Kotak, Audio TTS Android, Spacing Layout, & Posisi/Ukuran Logo "IsyaratAksara"

Dokumen ini berisi perbaikan prioritas tinggi untuk memastikan seluruh fitur inti dan tampilan aplikasi berjalan mulus di perangkat Android:
1. Perbaikan Text-to-Speech (TTS) Android agar **pasti mengeluarkan suara Bahasa Indonesia** saat tombol mikrofon diklik.
2. Penurunan posisi `assets/images/logo.png` (tidak menabrak garis/status bar atas meskipun menimpa `background.png`), sedikit memperbesar ukuran logo, dan menggesernya lebih rapi ke sisi kiri.
3. Pemisahan ikon launcher (`assets/images/launcher_icon.png` berukuran `1024x1024 px`) agar tidak *stretch*.
4. Huruf hasil deteksi dengan confidence tinggi langsung masuk ke kotak `Prediksi:` dan memperbarui rekomendasi kata SAW.
5. Perbaikan spacing, margin, dan padding container/card di seluruh halaman agar anti-mepet dan anti-overflow.

> **Catatan:** Jangan ubah algoritma ekstraksi landmark MediaPipe Hands maupun model Random Forest ONNX yang sudah akurat mendeteksi huruf.

---

## 1. Perbaikan Total Text-to-Speech (TTS) Android Agar Benar-Benar Mengeluarkan Suara

Tombol mikrofon/audio di `result_page.dart` saat ini masih belum mengeluarkan suara saat diklik. Perbaiki secara menyeluruh dari Android Native hingga Flutter UI:

1. **Periksa & Perbaiki Pipeline Native Android `TextToSpeech` (`MainActivity.kt` & `AndroidManifest.xml`):**
   - Pastikan `AndroidManifest.xml` memiliki blok `<queries>` untuk `android.intent.action.TTS_SERVICE`.
   - Di `MainActivity.kt` (via `MethodChannel` `isyarataksara/tts`), pastikan inisialisasi `android.speech.tts.TextToSpeech` menunggu `OnInitListener` (`status == TextToSpeech.SUCCESS`). Jika `speak` dipanggil sebelum init selesai, simpan teks dalam antrean (`pendingText`) dan langsung jalankan saat `onInit` selesai.
   - Atur bahasa ke `Locale("id", "ID")` dengan fallback otomatis ke `Locale("id")` atau `Locale.getDefault()` jika `LANG_MISSING_DATA` / `LANG_NOT_SUPPORTED` sehingga suara tetap keluar dan tidak pernah gagal diam-diam.
   - Pastikan `AudioManager` stream musik perangkat tidak mute (cek/peringatkan jika volume media 0) dan sertakan `Bundle` dengan `TextToSpeech.Engine.KEY_PARAM_VOLUME = 1.0f`, `setSpeechRate(0.9f)`, dan `setPitch(1.0f)`.
2. **Pastikan Tombol Audio di `result_page.dart` Terklik & Mengirim Kata Utuh:**
   - Pastikan tombol mikrofon/speaker di pojok kiri bawah kotak Teal memiliki area sentuh (`GestureDetector` / `InkWell` dengan `HitTestBehavior.opaque`) di lapisan paling atas (`Stack`) sehingga tidak tertutup layer transparan apa pun.
   - Pastikan teks yang dikirim ke TTS adalah **kata utuh tanpa spasi antar-huruf** (contoh: di kotak tampil `"I   K   A   N"`, kirim `"IKAN"` ke TTS) dan tidak kosong.

---

## 2. Penurunan Posisi Logo, Sedikit Perbesaran, & Geser ke Samping Kiri (`assets/images/logo.png`)

Pada seluruh halaman yang menampilkan `assets/images/logo.png` (Onboarding 1 & 2, Beranda/Home, Kamera Deteksi, dan Hasil Terjemahan):

1. **Turunkan Posisi Logo dari Garis Atas Layar:**
   - Tambahkan padding/margin atas yang lebih lega di dalam `SafeArea` (misalnya `top: 36` hingga `42` px) agar logo tidak menabrak garis atas layar / status bar.
   - **Diperbolehkan menimpa (`Stack` / overlay) di atas `assets/images/background.png`**, yang terpenting tetap berada di bagian atas layar namun turun dari batas tepi atas.
2. **Perbesar Sedikit & Geser ke Samping Kiri:**
   - Perbesar ukuran `logo.png` sedikit dari sebelumnya (misalnya `height: 44`–`48` px, dengan `fit: BoxFit.contain` agar tidak gepeng).
   - Geser posisinya lebih rapi ke samping kiri (`left: 16` px) dan pastikan posisi serta ukurannya **100% seragam** di semua halaman (Onboarding 1 & 2, Beranda, Kamera Deteksi, dan Hasil Terjemahan).
   - Pada `onboarding_page.dart`, sesuaikan jarak ilustrasi `icon1.png` di bawahnya agar tetap proporsional dan tidak bertabrakan dengan logo.

---

## 3. Konfigurasi Launcher Icon (`assets/images/launcher_icon.png` 1024x1024)

- Pastikan `pubspec.yaml` menggunakan `assets/images/launcher_icon.png` (yang sudah disiapkan berukuran `1024x1024 px` rasio 1:1) pada `flutter_launcher_icons:` (`image_path` dan `adaptive_icon_foreground`) agar ikon aplikasi di HP tidak *stretch* dan terpisah dari `assets/images/logo.png` yang dipakai di UI.

---

## 4. Perbaiki Alur Masuknya Huruf ke Kotak `Prediksi:` (`DetectionCubit`)

1. **Stabilisasi Frame & Threshold Penerimaan Huruf:**
   - Perbaiki logika di `DetectionCubit` agar huruf yang sudah terdeteksi dengan confidence tinggi langsung otomatis masuk ke bar `Prediksi:` (gunakan window toleransi realistis: **6–8 frame konsisten** dengan toleransi 1–2 frame drop, threshold confidence `>= 0.50`, serta *cooldown* singkat ~1.0–1.2 detik setelah huruf masuk agar tidak duplikat berlebihan namun cepat menerima gestur huruf berikutnya).
2. **Sinkronisasi ke Rekomendasi Kata SAW:**
   - Setiap huruf yang masuk ke `Prediksi:` otomatis memperbarui daftar card rekomendasi kata SAW di bawahnya.

---

## 5. Perbaiki Spacing, Margin, & Padding Container/Card di Semua Halaman (Anti-Mepet & Anti-Overflow)

- Gunakan padding horizontal (`EdgeInsets.symmetric(horizontal: 20)`) dan jarak vertikal (`SizedBox(height: 14–18)`) yang konsisten di semua halaman agar tidak ada container, banner, card menu, kotak kamera, maupun tombol yang mepet ke tepi layar atau saling menumpuk (*overline*/overflow).
- Beri padding bawah (`bottom: 100`) pada area scroll agar konten terbawah tidak tertutup Floating Bottom Navigation Bar.