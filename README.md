<div align="center">
  <h1>📱 ABSENSI KARYAWAN</h1>
  <p>Aplikasi presensi karyawan berbasis mobile menggunakan <b>Flutter</b> dan <b>Supabase</b> dengan validasi lokasi GPS, deteksi wajah otomatis, serta login biometrik sidik jari.</p>

  ![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
  ![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)
  ![Supabase](https://img.shields.io/badge/Supabase-Auth%20%26%20Storage-3ECF8E?logo=supabase)
</div>

---

## ✨ Fitur Utama
* **Autentikasi Multi-User:** Login masing-masing karyawan menggunakan email & password melalui Supabase Auth.
* **Login Sidik Jari (Biometrik):** Masuk cepat menggunakan sensor sidik jari perangkat setelah login pertama (`local_auth` & `flutter_secure_storage`).
* **Geofencing & Anti-Fake GPS:** Validasi jarak absensi dalam radius kantor (100 meter) serta deteksi lokasi palsu (*Mock Location*).
* **Deteksi Wajah Otomatis:** Pemindaian wajah secara *real-time* sebelum pengambilan foto absensi menggunakan Google ML Kit.
* **Riwayat & Bukti Foto Server:** Sinkronisasi jadwal masuk/pulang dan pratinjau foto absensi langsung dari server Supabase.

## 🚀 Cara Menjalankan Proyek
1. Pastikan **Flutter SDK** sudah terpasang di komputer.
2. Unduh dependensi proyek:
   ```bash
   flutter pub get