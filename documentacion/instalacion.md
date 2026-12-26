# Instalación

Los paquetes están en [Releases](https://github.com/Aleixenandros/notekat/releases). `SHA256SUMS.txt` permite comprobar su integridad.

- **Linux x64:** usar `.deb` en Ubuntu 24.04 o posterior y Debian compatible, o `.rpm` en Fedora 44 o posterior. `sudo apt install ./notekat_0.10.0_amd64.deb` o `sudo dnf install ./notekat-0.10.0-1.x86_64.rpm` resuelven las dependencias GTK 3, libmpv y libsecret. La aplicación se instala en `/opt/notekat`, con el comando `notekat` y una entrada de menú. Se desinstala con `sudo apt remove notekat` o `sudo dnf remove notekat`. El portable `.tar.gz` requiere esas bibliotecas ya instaladas; hay que conservar juntos el ejecutable, `data/` y `lib/`.
- **Windows x64:** abrir el instalador `.exe` o `.msi`, que instala en Archivos de programa y añade un acceso al menú Inicio. Ambos incluyen la aplicación completa y las DLL de Visual C++; el EXE contiene el mismo MSI. Desinstalar desde Aplicaciones de Windows. Los instaladores no tienen firma de editor.
- **Windows portable:** abrir directamente `notekat-0.10.0-windows-x64_portable.exe` desde una carpeta con permiso de escritura. Un único EXE incluye la aplicación y sus DLL, sin instalación ni permisos de administrador. Guarda una bóveda independiente en `datos/boveda`, junto al EXE original. Cierra la aplicación y copia el EXE con `datos/` para trasladarla; al actualizar, sustituye únicamente el EXE. Los binarios se extraen a una carpeta temporal que se elimina al cerrar. El CI comprueba el arranque autónomo, la limpieza temporal y la conservación de datos al moverla.
- **macOS:** abrir el `.dmg` y arrastrar Notekat a Aplicaciones, o ejecutar el `.pkg` para instalar en `/Applications`. Se conserva también el ZIP de la aplicación. La aplicación y el instalador no están notarizados ni firmados con un certificado de distribución de Apple.
- **Android:** APK de pruebas firmado con una clave de desarrollo. Para distribución estable o Play Store hay que configurar una clave de publicación y conservarla entre versiones.
- **iOS:** aplicación compilada sin firma. Requiere certificado, perfil de aprovisionamiento y empaquetado IPA desde Xcode para instalar o distribuir.
- **Web:** servir los archivos con un servidor estático. Los datos son locales al navegador y al origen; conviene mantener la misma dirección entre versiones.

No se crean certificados, claves de firma ni cuentas de tiendas automáticamente. El comprobador de actualizaciones muestra las GitHub Releases publicadas y no instala ejecutables.
