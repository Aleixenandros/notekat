#!/bin/bash
# Se ejecuta dentro del contenedor Fedora desechable del CI.
set -euo pipefail
dnf install -y --setopt=install_weak_deps=False /paquetes/*.rpm
rpm -q notekat
test -x /usr/bin/notekat
test -f /usr/share/applications/io.github.aleixenandros.notekat.desktop
dependencias=$(LD_LIBRARY_PATH=/opt/notekat/lib ldd /opt/notekat/notekat /opt/notekat/lib/*.so)
case "$dependencias" in
  *"not found"*) printf '%s\n' "$dependencias"; exit 1 ;;
esac
mkdir -p /root/.local/share/io.github.aleixenandros.notekat/vault
printf 'Conservar notas\n' > /root/.local/share/io.github.aleixenandros.notekat/vault/prueba.txt
dnf remove -y notekat
test ! -e /usr/bin/notekat
test -f /root/.local/share/io.github.aleixenandros.notekat/vault/prueba.txt
printf 'RPM instalado y desinstalado; dependencias resueltas y datos conservados.\n'
