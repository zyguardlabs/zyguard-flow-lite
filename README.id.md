# Zyguard Flow Lite — Panel Kontrol Android (Versi 1 Umum, Edisi PowerShell)

**[English](README.md)** | **[Bahasa Indonesia](README.id.md)**

Alat desktop ringan **tanpa instalasi** untuk mengendalikan, mencadangkan, dan menampilkan layar **HP Android apa saja (Android 5–15+)** di Windows 10/11 menggunakan **ADB** dan **scrcpy** via USB, Wi-Fi Lokal, maupun Tailscale.

> **100% Pemrosesan Lokal:** Seluruh tampilan layar (*screen mirroring*), kontrol tombol/input, dan transfer file berjalan **langsung antara komputer Anda dan HP Anda melalui kabel USB atau Wi-Fi/Tailscale lokal Anda sendiri** tanpa server relay milik pengembang.

---

## Fitur Utama
- **Panel Kontrol 4 Tab (`Panel Kontrol Android (Umum).bat`):**
  - **Kontrol:** Navigasi `Recent | Home | Back` (+ tukar urutan), **Bar Melayang (Floating Nav Bar)**, tombol Volume/Power/Kamera/Kunci, dan kontrol jendela layar (`Layar Off/On`, `Pin`, `Fullscreen`, `Putar`, `Pas-kan`).
  - **File & Backup:** Penjelajah Penyimpanan Internal (`/sdcard`) & Kartu SD, **Kirim / Ambil File**, **Screenshot**, **Rekam Layar (MP4)**, serta **Backup DCIM / Download / Full**.
  - **Alat & Info:** Ketik teks ke HP, buka link, instal/cadangkan APK, info penyimpanan/IP, dan Restart HP.
  - **Koneksi:** **USB Normal**, **USB Layar HP Mati**, **Wi-Fi + USB**, dan **Tailscale Dinamis** (otomatis mendeteksi IP dari USB atau meminta input bebas).
- **Tanpa Instal Aplikasi Permanen di HP:** Memakai **Debugging USB** bawaan Android (`scrcpy-server` hanya berjalan sementara di memori selama sesi aktif).

---

## Prasyarat (Prerequisites)

Repositori ini **tidak membundel biner pihak ketiga** (`scrcpy.exe`, `adb.exe`, FFmpeg/libusb). Siapkan prasyarat berikut sebelum menjalankan aplikasi:

1. **Windows 10 / 11** dengan Windows PowerShell 5.1+.
2. **scrcpy & Android Platform Tools (`adb`):**
   - Jalankan skrip **`setup.ps1`** untuk mengunduh otomatis rilis resmi dari [Genymobile/scrcpy Releases](https://github.com/Genymobile/scrcpy/releases) ke folder `.\scrcpy\`, **atau** ekstrak manual ke `.\scrcpy\`.
3. *(Opsional untuk jarak jauh beda jaringan)* **Tailscale** terpasang di PC dan HP memakai akun yang sama: https://tailscale.com/download

---

## Cara Cepat Pasang & Jalankan (Mendukung Otomatisasi AI Agent)

Jika Anda mengunduh dari GitHub (atau meminta asisten AI membaca link repositori ini untuk memasang dan menjalankannya secara otomatis), jalankan perintah berikut di PowerShell:

```powershell
# 1. Unduh repositori
git clone https://github.com/zyguardlabs/zyguard-flow-lite.git
cd zyguard-flow-lite

# 2. Pasang scrcpy + adb resmi ke folder .\scrcpy\
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1

# 3. Buka Panel Kontrol Android Umum
Start-Process ".\Panel Kontrol Android (Umum).bat"
```

---

## Langkah Menghubungkan HP Anda

### 1. Aktifkan Debugging USB di HP Android
- **Samsung (One UI):** Buka **Pengaturan > Tentang ponsel > Informasi perangkat lunak**, ketuk **Nomor versi / Build number** 7 kali, kembali ke **Pengaturan > Pilihan pengembang**, lalu aktifkan **Debugging USB**.
- **Xiaomi / Redmi / POCO (HyperOS & MIUI):** Buka **Setelan > Tentang telepon**, ketuk **Versi OS / MIUI** 7 kali, buka **Setelan tambahan > Opsi pengembang**, lalu nyalakan **Debugging USB**, **Instal melalui USB**, dan **Debugging USB (Setelan keamanan)**.
- **Oppo / Realme / Vivo:** Buka **Tentang perangkat > Versi**, ketuk **Nomor kompilasi** 7 kali, lalu aktifkan **Debugging USB** (dan **Nonaktifkan pemantauan izin** pada ColorOS).

### 2. Hubungkan via USB
1. Buka kunci layar HP Anda lalu colokkan kabel data USB ke PC.
2. Centang **Selalu izinkan dari komputer ini** pada pop-up di layar HP, lalu ketuk **Izinkan**.
3. Klik dua kali **`Panel Kontrol Android (Umum).bat`** atau **`Buka Layar Android (Layar HP Mati).bat`**.

### 3. Hubungkan via Wi-Fi Lokal atau Tailscale
1. Pastikan PC dan HP tersambung ke Wi-Fi yang sama (atau jalankan Tailscale dengan akun yang sama di kedua perangkat).
2. Colok kabel USB 1 kali, lalu jalankan **`Buka Layar Android (WiFi + USB).bat`** atau **`Buka Layar Android (Tailscale).bat`**.
3. Cabut kabel USB setelah jendela layar HP terbuka.

---

## Kebijakan Privasi, Lisensi, & Kontak Resmi
- **Lisensi Skrip:** [MIT License](LICENSE)
- **Atribusi Pihak Ketiga:** [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
- **Kebijakan Privasi, Syarat Penggunaan & Disclaimer:** [PRIVACY_AND_TERMS.md](PRIVACY_AND_TERMS.md)
- **Kebijakan Keamanan:** [SECURITY.md](SECURITY.md)

**Kontak Resmi Pengembang:**
- **Pengembang:** Zyguard
- **Email Resmi:** zyguard.id@gmail.com
- **Telepon / WhatsApp:** +6285155010163
- **Lokasi:** Garut, Jawa Barat, Indonesia
