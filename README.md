# Config kernel untuk Droidspaces

Tambahan untuk ABK supaya semua cek di Droidspaces tercentang di kernel GKI android12-5.10
(diuji pada sumber 5.10.236, patch level 2025-05).

- `droidspaces.config`: daftar opsi kernel. Isinya dipakai sebagai input `custom_kernel_options` di ABK.
- `patches/5.10/`: patch untuk `CONFIG_CFS_BANDWIDTH` (batas CPU) dan `CONFIG_CGROUP_PIDS` (batas proses),
  sekaligus cgroup devices, perf, dan net_cls. Tanpa patch ini, opsi itu mengubah ukuran struct kernel dan
  modul bawaan HP ditolak atau rusak. Asalnya dari
  [Goldzxcbug/Droidspaces_Kernel_patch](https://github.com/Goldzxcbug/Droidspaces_Kernel_patch), buatan OneFeiFan.
  Alamat repo ini dipakai sebagai input `nyasu_modules` di ABK.
- `own/5.10/`: patch pembanding yang lebih kecil, hanya batas CPU dan batas proses. Tidak ikut dipakai ABK.
- `tools/`: uji otomatis. Kernel stok dan kernel yang sudah dipatch dibandingkan (CRC semua simbol dan posisi
  anggota struct), lalu kernel dipasang di QEMU untuk menguji kedua batas itu.

Workflow siap pakai ada di fork ABK: **Poco F5 Droidspaces**.
