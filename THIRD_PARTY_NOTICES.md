# Third-Party Notices & Credits

This repository (**Android Control Panel v1 — Universal Edition**) contains only PowerShell & Batch automation scripts licensed under the MIT License (`LICENSE`). It **does not bundle** third-party binaries inside Git.

When you run `setup.ps1` or prepare the runtime tools manually, the following external components are used directly on your computer under their own respective licenses:

1. **scrcpy** — Apache License 2.0  
   - Official Source: https://github.com/Genymobile/scrcpy  
   - Copyright (C) 2018 Genymobile, Copyright (C) 2018-2026 Romain Vimont

2. **Android SDK Platform Tools (`adb`)** — Apache License 2.0 & Android SDK Terms  
   - Official Source: https://developer.android.com/tools/releases/platform-tools

3. **FFmpeg Libraries & libusb** (included inside upstream official Windows `scrcpy` release archives)  
   - **FFmpeg** (`avcodec`, `avformat`, `avutil`, `swresample`): LGPLv2.1+ / upstream notice included in `scrcpy\LICENSE.txt`  
   - **libusb**: LGPL-2.1  
   - **SDL**: zlib License

4. **Tailscale** *(Optional, for remote cross-network access)* — BSD-3-Clause / Proprietary Client  
   - Official Source: https://tailscale.com/download

All trademarks (**Android**, **Windows**, **Samsung**, **Xiaomi**, **Oppo**, **Vivo**, **Tailscale**, **scrcpy**) belong to their respective owners and are used solely to describe compatibility.
