"""Comprueba instalación real en los runners desechables del CI."""
from pathlib import Path
import os
import plistlib
import subprocess
import sys

from empaquetar import RAIZ, SALIDA, ejecutar, version

if os.environ.get('GITHUB_ACTIONS') != 'true':
    raise SystemExit('Esta prueba instala paquetes y solo debe ejecutarse en el runner del CI.')

numero = version()
if sys.argv[1] == 'linux':
    paquete = SALIDA / f'notekat_{numero}_amd64.deb'
    ejecutar('sudo', 'apt-get', 'install', '-y', paquete)
    assert Path('/usr/bin/notekat').is_file()
    assert Path('/opt/notekat/lib/libflutter_linux_gtk.so').is_file()
    ejecutar('desktop-file-validate', '/usr/share/applications/io.github.aleixenandros.notekat.desktop')
    resultado = subprocess.run(['timeout', '8s', 'xvfb-run', '-a', '/usr/bin/notekat'],
                               env={**os.environ, 'LIBGL_ALWAYS_SOFTWARE': '1',
                                    'XDG_DATA_HOME': str(RAIZ / 'build/instaladores/datos-prueba')})
    if resultado.returncode != 124:
        raise RuntimeError(f'La aplicación terminó antes de tiempo: {resultado.returncode}')
    # Con Notekat abierto, un archivo que llega de fuera lo recoge esa ventana y
    # el segundo proceso termina.
    datos = RAIZ / 'build/instaladores/datos-entrada'
    nota = RAIZ / 'build/instaladores/Nota de fuera.md'
    nota.write_text('Texto de otro programa')
    orden = f'notekat & sleep 6; timeout 10s notekat "{nota}" || exit 3; sleep 5; kill %1'
    ejecutar('timeout', '40s', 'xvfb-run', '-a', 'dbus-run-session', '--', 'bash', '-c', orden,
             env={**os.environ, 'LIBGL_ALWAYS_SOFTWARE': '1', 'XDG_DATA_HOME': str(datos)})
    assert list(datos.rglob(nota.name)), 'La nota abierta desde fuera no ha llegado a la bóveda'
    ejecutar('sudo', 'apt-get', 'remove', '-y', 'notekat')
    assert not Path('/usr/bin/notekat').exists()
    # Las dependencias automáticas del RPM deben conservar GTK/mpv y no exigir
    # como paquetes separados el motor o los plugins que ya se incluyen.
    requisitos = ejecutar('rpm', '-qpR', SALIDA / f'notekat-{numero}-1.x86_64.rpm',
                          capture_output=True, text=True).stdout
    assert 'libmpv.so.2' in requisitos and 'libsecret-1.so.0' in requisitos and 'libgtk-3.so.0' in requisitos
    assert 'libflutter_linux_gtk.so' not in requisitos
    assert 'libjvm.so' not in requisitos
elif sys.argv[1] == 'macos':
    montaje = RAIZ / 'build/instaladores/montaje'
    montaje.mkdir()
    ejecutar('hdiutil', 'attach', '-readonly', '-nobrowse', '-mountpoint', montaje,
             SALIDA / f'notekat-{numero}-macos.dmg')
    try:
        assert (montaje / 'notekat.app/Contents/MacOS/notekat').is_file()
        assert (montaje / 'Applications').is_symlink()
    finally:
        ejecutar('hdiutil', 'detach', montaje)
    ejecutar('sudo', 'installer', '-pkg', SALIDA / f'notekat-{numero}-macos.pkg', '-target', '/')
    aplicacion = Path('/Applications/notekat.app')
    datos = plistlib.loads((aplicacion / 'Contents/Info.plist').read_bytes())
    assert datos['CFBundleShortVersionString'] == numero
    assert (aplicacion / 'Contents/MacOS/notekat').is_file()
    assert datos['CFBundleDocumentTypes'][0]['LSItemContentTypes'] == ['net.daringfireball.markdown']
    assert any('notekat' in tipo['CFBundleURLSchemes'] for tipo in datos['CFBundleURLTypes'])
else:
    raise SystemExit('Plataforma no compatible.')
print('Instaladores comprobados correctamente.')
