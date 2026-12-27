# Config kernel untuk Droidspaces

Tambahan untuk ABK supaya semua cek di Droidspaces tercentang di kernel GKI android12-5.10
(diuji pada sumber 5.10.236, patch level 2025-05).

- `droidspaces.config`: daftar opsi kernel. Isinya dipakai sebagai input `custom_kernel_options` di ABK.
- `patches/5.10/`: dua patch yang dibutuhkan `CONFIG_CFS_BANDWIDTH` (batas CPU) dan `CONFIG_CGROUP_PIDS`
  (batas proses). Tanpa patch ini, keduanya mengubah ukuran struct kernel dan modul bawaan HP ditolak
  atau rusak. Alamat repo ini dipakai sebagai input `nyasu_modules` di ABK.
- `tools/`: uji otomatis. Kernel stok dan kernel yang sudah dipatch dibandingkan (CRC semua simbol dan posisi
  anggota struct), lalu kernel dipasang di QEMU untuk menguji kedua batas itu.

Workflow siap pakai ada di fork ABK: **Poco F5 Droidspaces**.
