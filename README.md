<p align="center"><img src="docs/ikon.png" width="112" alt="Ikon NotchKu"></p>

# NotchKu

Notch MacBook yang kepake: agenda, tugas, clipboard, file, alarm, dan jadwal sholat, semuanya kebuka pas kursor nyentuh notch.

![File diseret ke notch, ditaruh di Shelf, lalu dipindah ke folder Kuliah](docs/demo-shelf.webp)

*NotchKu is a free macOS notch app (agenda, to-dos, clipboard history, file shelf, alarms, prayer times, system stats). The interface is in Indonesian.*

## Isinya

- **Hari ini**: agenda dari Kalender Mac, daftar tugas per hari, dan 50 salinan clipboard terakhir.
- **Shelf**: seret file ke notch buat ditaruh sebentar, lalu kompres atau ubah format gambar, gabung PDF, atau kirim lewat AirDrop. Di sebelahnya ada folder cepat (Downloads, Desktop, atau sampai 4 folder pilihan lu): file terbaru di atas, bisa dicari, diklik buat buka, atau diseret ke app lain. File yang diseret ke salah satu folder itu dipindah ke sana kayak di Finder (beda disk disalin, tahan ⌥ buat nyalin).
- **Alarm**: alarm harian, pengingat cepat, dan jadwal sholat.
- **Sistem**: CPU dan suhu chip, RAM, jaringan, dan disk.

Pas notch ketutup, info pentingnya muncul sebentar di kiri-kanan kamera: agenda yang mau mulai, waktu sholat, sisa tugas, dan jumlah chat WhatsApp yang belum dibaca.

| Hari ini | Shelf |
|---|---|
| ![Tab Hari ini: agenda, tugas, dan clipboard](docs/hari-ini.png) | ![Shelf](docs/shelf.png) |
| **Alarm & sholat** | **Sistem** |
| ![Alarm dan jadwal sholat](docs/alarm.png) | ![Sistem](docs/sistem.png) |

## Cara pasang

Butuh macOS 14 (Sonoma) ke atas.

1. Unduh `NotchKu-….dmg` dari [Releases](../../releases/latest).
2. Buka filenya, seret **NotchKu** ke folder **Applications**.
3. Buka NotchKu. macOS bakal nolak karena app ini belum didaftarin ke Apple. Tutup peringatannya.
4. Buka **System Settings → Privacy & Security**, gulir ke bawah, klik **Open Anyway**, lalu **Open**. Cukup sekali.

Kalau lu lebih percaya hasil build sendiri, lihat [Build dari kode](#build-dari-kode).

Abis kebuka, arahin kursor ke notch. Pengaturannya ada di ikon NotchKu di menu bar, termasuk **Buka saat login**. Di Mac tanpa notch, arahin kursor ke tengah atas layar.

## Izin yang diminta

Semuanya opsional. Kalau ditolak, cuma fitur itu yang mati.

| Izin | Dipakai buat |
|---|---|
| Kalender | Nampilin agenda |
| Lokasi | Ngitung jadwal sholat. Bisa pilih kota atau dimatiin dari menu bar |
| Aksesibilitas | Baca jumlah dan nama chat WhatsApp yang belum dibaca |
| Folder Downloads, Desktop, Dokumen | Nampilin isi folder cepat di Shelf. macOS nanya sekali per folder |

## Privasi

- Nggak ada akun, iklan, atau pelacakan. Data lu disimpan di Mac lu, di `~/Library/Application Support/NotchKu`.
- Riwayat clipboard disimpan **tanpa enkripsi**, cuma bisa dibaca akun Mac lu, dan nggak ikut Time Machine. Salinan dari pengelola password yang umum dilewati. Riwayatnya bisa dihapus kapan aja dari tombol **Hapus**.
- Lokasi dibulatkan ke sekitar 1 km sebelum disimpan di pengaturan app, dan cuma dipakai buat ngitung jadwal sholat.
- Isi pesan WhatsApp nggak pernah ditampilin atau disimpan.
- Folder cepat baca nama dan tanggal file buat ditampilin. Isi folder cuma berubah kalau lu sendiri nyeret file ke situ. Yang disimpan cuma alamat foldernya.
- Satu-satunya koneksi internet dari app ini adalah cek koneksi ke `1.1.1.1` (Cloudflare), atau `captive.apple.com` (Apple) kalau yang pertama diblokir. Jalannya sekitar semenit sekali di belakang layar dan tiap beberapa detik pas tab Sistem kebuka. App cuma buka sambungan, nggak ngirim data.

## Batasannya

- Jadwal sholat dihitung pakai sudut Kemenag (Subuh 20°, Isya 18°), jadi paling pas buat Indonesia. Selisihnya bisa 1–2 menit dari jadwal resmi.
- Update belum otomatis. Unduh versi baru, lalu timpa yang lama.
- Suhu chip dibaca lewat jalur macOS yang nggak resmi (sama kayak app monitoring lain) dan cuma di Mac Apple Silicon. Kalau nggak kebaca, angkanya nggak ditampilin.

## Build dari kode

Butuh Xcode 16 ke atas.

```bash
./build.sh install   # build, pasang ke ~/Applications, lalu buka
swift test           # jalanin tes
./build.sh dmg       # bikin installer Intel + Apple Silicon di dist/
```

Kalau dipasang lewat `build.sh install`, NotchKu otomatis didaftarin buat kebuka saat login. Bisa dimatiin dari menu bar.

## Lapor masalah

Ada yang rusak atau mau usul fitur? Buka [issue](../../issues/new/choose). Khusus celah keamanan, ikuti [SECURITY.md](SECURITY.md).

## Lisensi

[MIT](LICENSE). NotchKu nggak berafiliasi dengan Apple atau WhatsApp.
