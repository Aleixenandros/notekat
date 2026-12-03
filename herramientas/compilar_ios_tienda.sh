#!/usr/bin/env bash
# Compila el IPA de Notekat para App Store. Se ejecuta en un Mac, desde la
# raíz del proyecto, con la firma de distribución ya configurada en Xcode.
#
# Comprueba antes lo que no se nota hasta tener la aplicación en el iPhone:
# sin el identificador de Google para iOS, Drive y Calendar salen desactivados.
set -euo pipefail

configuracion=configuracion/google_drive.json
if [[ ! -f "$configuracion" ]]; then
  echo "Falta $configuracion: copia configuracion/google_drive.ejemplo.json y rellénalo." >&2
  exit 1
fi

id_ios=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("NOTEKAT_GOOGLE_IOS_ID", ""))' "$configuracion")
if [[ "$id_ios" != *.apps.googleusercontent.com ]]; then
  echo "Falta NOTEKAT_GOOGLE_IOS_ID en $configuracion: la aplicación saldría sin acceso a Google." >&2
  exit 1
fi

# Esquema de retorno de Google: el identificador, invertido.
echo "NOTEKAT_GOOGLE_IOS_ESQUEMA=com.googleusercontent.apps.${id_ios%.apps.googleusercontent.com}" > ios/Flutter/Google.xcconfig

flutter build ipa --release \
  --dart-define-from-file="$configuracion" \
  --dart-define=NOTEKAT_TIENDA=true "$@"

# El paquete compilado debe llevar el esquema: es lo que Google usa para volver.
plist=build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app/Info.plist
if ! plutil -p "$plist" | grep -q "com.googleusercontent.apps.${id_ios%.apps.googleusercontent.com}"; then
  echo "El IPA no incluye el esquema de retorno de Google: no lo subas." >&2
  exit 1
fi
echo "IPA con acceso a Google en build/ios/ipa/."
