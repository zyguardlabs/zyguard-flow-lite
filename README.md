# Zyguard Flow Lite — Android Control Panel (Universal v1, PowerShell Edition)

**[English](README.md)** | **[Bahasa Indonesia](README.id.md)**

A lightweight, zero-install Windows desktop control panel and screen-mirroring launcher for **any Android phone (Android 5–15+)** using **ADB** and **scrcpy** over USB, Local Wi-Fi, or Tailscale.

Available in **two complete language editions** inside this repository (all filenames, menus, buttons, dialogs, and console messages fully localized):
- **`en/`** — **Full English Edition** (`en/Android Control Panel.bat`, `en/Open Android Screen*.bat`)
- **`id/`** — **Full Indonesian Edition** (`id/Panel Kontrol Android (Umum).bat`, `id/Buka Layar Android*.bat`)

> **100% Local Processing:** All screen mirroring, file transfers, backups, screenshots, and screen recordings run directly between your PC and your Android device over USB or your local/Tailscale network. No remote relay server is used.

---

## Repository Editions (`en/` & `id/`)

| Edition | Folder | Main Launcher | Direct Launchers |
|---|---|---|---|
| **English (Full EN)** | [`en/`](en/) | [`en/Android Control Panel.bat`](en/Android%20Control%20Panel.bat) | `Open Android Screen.bat`, `Open Android Screen (Screen Off).bat`, `Open Android Screen (WiFi + USB).bat`, `Open Android Screen (Tailscale).bat` |
| **Indonesia (Full ID)** | [`id/`](id/) | [`id/Panel Kontrol Android (Umum).bat`](id/Panel%20Kontrol%20Android%20%28Umum%29.bat) | `Buka Layar Android.bat`, `Buka Layar Android (Layar HP Mati).bat`, `Buka Layar Android (WiFi + USB).bat`, `Buka Layar Android (Tailscale).bat` |

---

## Key Features
- **4-Tab Control Panel (`en/Android Control Panel.bat` / `id/Panel Kontrol Android (Umum).bat`):**
  - **Control:** Navigation keys (`Recent | Home | Back`), **Floating Navigation Bar**, volume/power/lock/camera keys, and `scrcpy` window controls (`Screen Off`, `Screen On`, `Pin Screen`, `Fullscreen`, `Rotate`, `Fit Window`).
  - **Files & Backup:** Internal Storage (`/sdcard`) & SD Card explorer with image preview, **Send to Phone / Pull from Phone**, one-click **Phone Screenshot**, **Record Screen (MP4)**, and **DCIM / Downloads & Docs / FULL Backup**.
  - **Tools & Info:** Type text to phone, open clipboard URL, Phone App Manager (APK backup/launch), APK installer, Storage & IP info, and Phone Reboot.
  - **Connection:** **USB Normal**, **USB Screen Off**, **WiFi + USB**, and **Dynamic Tailscale (auto-detects IP or prompts)**.
- **Zero Permanent Phone App Installation:** Works using Android's built-in **USB Debugging** (`scrcpy-server` runs only in temporary RAM during an active session).

---

## Prerequisites

Because this open-source repository **does not bundle third-party binaries**, prepare the following external components separately before running:

1. **Windows 10 / 11** with Windows PowerShell 5.1+
2. **scrcpy & Android Platform Tools (`adb`):**
   - Run **`setup.ps1`** at the repository root once to download official binaries into `.\scrcpy\` (shared automatically by both `en/` and `id/`), OR download manually from [Genymobile/scrcpy Releases](https://github.com/Genymobile/scrcpy/releases) and extract into `.\scrcpy\`.
3. *(Optional for Remote Access across networks)* **Tailscale** installed on both your PC and phone using the same account: https://tailscale.com/download

---

## Quick Setup & Run (Human & AI-Agent Friendly)

If you clone this repository (or ask an AI coding assistant to set up and run it from this GitHub link), run these commands in PowerShell:

```powershell
# 1. Clone the repository
git clone https://github.com/zyguardlabs/zyguard-flow-lite.git
cd zyguard-flow-lite

# 2. Download official scrcpy + adb binaries into .\scrcpy\ (shared by both en/ and id/)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1

# 3a. Launch Full English Edition
Start-Process ".\en\Android Control Panel.bat"

# 3b. Or launch Full Indonesian Edition
# Start-Process ".\id\Panel Kontrol Android (Umum).bat"
```

---

## How to Connect Your Phone

### 1. Enable USB Debugging on Android
- **Samsung (One UI):** Open **Settings > About phone > Software information**, tap **Build number** 7 times, go back to **Settings > Developer options**, and turn on **USB debugging**.
- **Xiaomi / Redmi / POCO (HyperOS / MIUI):** Open **Settings > About phone**, tap **OS version / MIUI version** 7 times, then open **Settings > Additional settings > Developer options** and turn on **USB debugging**, **Install via USB**, and **USB debugging (Security settings)**.
- **Oppo / Realme / Vivo / Pixel:** Open **About device / About phone**, tap **Build number** 7 times, open **Developer options**, enable **USB debugging** (and **Disable permission monitoring** on ColorOS).

### 2. Connect via USB
1. Unlock your phone screen and plug in a data USB cable.
2. Check **Always allow from this computer** on your phone and tap **Allow**.
3. Double-click **`en\Android Control Panel.bat`** or **`en\Open Android Screen (Screen Off).bat`**.

### 3. Connect via Local Wi-Fi or Tailscale
1. Connect your PC and phone to the same Wi-Fi network (or enable Tailscale on both devices with the same account).
2. Plug in USB once, then run **`en\Open Android Screen (WiFi + USB).bat`** or **`en\Open Android Screen (Tailscale).bat`**.
3. Unplug the USB cable once the phone window appears.

---

## Legal, Privacy & Support
- **License:** [MIT License](LICENSE)
- **Third-Party Credits:** [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
- **Privacy Policy, Terms & Disclaimer:** [PRIVACY_AND_TERMS.md](PRIVACY_AND_TERMS.md)
- **Security Policy:** [SECURITY.md](SECURITY.md)

**Official Developer Support:**
- **Developer:** Zyguard
- **Email:** zyguard.id@gmail.com
- **Phone / WhatsApp:** +6285155010163
- **Location:** Garut, West Java, Indonesia
