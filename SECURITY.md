# Keamanan

## Lapor celah

Jangan buka issue publik. Pakai [laporan privat](https://github.com/kamilalaidirrohman-prog/notchku/security/advisories/new) (butuh akun GitHub). Tulis versi NotchKu, versi macOS, dan langkah buat ngulang masalahnya.

Proyek ini dikerjakan satu orang di waktu luang, jadi nggak ada janji waktu balasan.

*Found a vulnerability? Please use the private report link above instead of a public issue. English is fine.*

## Versi yang didukung

Cuma rilis terbaru.

## Yang perlu diketahui

- Riwayat clipboard disimpan tanpa enkripsi di `~/Library/Application Support/NotchKu`, dengan izin baca cuma buat akun Mac pemiliknya. App lain yang jalan di akun yang sama tetap bisa membacanya.
- App ini nggak jalan di dalam App Sandbox, karena butuh izin Aksesibilitas buat baca jumlah chat WhatsApp.
- Installer ditandatangani sertifikat buatan sendiri, bukan sertifikat Apple, dan belum dinotarisasi. Cocokkan SHA-256 file unduhan dengan yang tertulis di halaman rilis.
