# Folder 1 - Uji Kamera
Menguji model secara real-time dengan webcam laptop. Hasilnya bukti uji nyata untuk laporan
(tombol `s` menyimpan screenshot ke `hasil_uji/`).

Tombol: `q`/Esc keluar | `m` mirror gambar ke model | `e` Blur+CLAHE on/off | `r` reset buffer kata | `Backspace` hapus huruf terakhir | `s` screenshot

Huruf stabil ditambahkan satu kali ketika label berubah. Angkat tangan/ubah gestur untuk huruf selanjutnya. Panel menampilkan buffer dan rekomendasi kata Sub-Anagram + SAW secara langsung.

Yang perlu diuji sebelum implementasi mobile:
1. **Mirror (`m`)** - orientasi mana yang memberi hasil benar? Catat; ini menentukan `mirrorX` di Dart.
2. **Blur+CLAHE (`e` atau `--no-enhance`)** - CLAHE hanya membantu mendeteksi landmark saat membuat data latih;
   classifier hanya memakai landmark. Jika tanpa CLAHE hasil tetap baik, mobile tidak perlu CLAHE.
3. **`--use-compact`** - model ini identik dengan yang dikirim ke mobile.
4. Coba pencahayaan, jarak, dan latar berbeda; catat huruf yang sering salah (bahan analisis keterbatasan).

Izin kamera macOS: System Settings > Privacy & Security > Camera > aktifkan Visual Studio Code / Terminal.
