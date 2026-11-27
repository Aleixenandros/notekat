# Iconos de Notekat

El icono es el gato geométrico con el símbolo `>_` del paquete proporcionado por el propietario del proyecto. Se conservan sus colores originales: carbón `#171D23` y marfil `#FBF5E8`. La variante oscura es la principal de las aplicaciones instaladas; el tema violeta de la interfaz es independiente.

## Recursos originales

`recursos/iconos/` conserva los maestros SVG y PNG, con variantes clara, oscura, cuadrada, de símbolo, adaptativa, monocroma y tintada. No se ha redibujado ni recoloreado el diseño. Los PNG `notekat_oscuro.png` y `notekat_claro.png` están declarados como recursos Flutter y se muestran en Acerca de y en las licencias según el tema de la aplicación.

## Integración por plataforma

| Plataforma | Ubicación y comportamiento |
|---|---|
| Android | `android/app/src/main/res/`: cinco densidades, icono adaptativo desde API 26 y capa monocroma desde API 33. El fondo está en `values/colores_notekat.xml`. |
| iOS | `ios/Runner/Assets.xcassets/AppIcon.appiconset/`: catálogo de 1024 px con apariencia normal opaca, oscura y tintada. Las apariencias necesitan Xcode 16 o posterior y un sistema compatible. |
| macOS | `macos/Runner/Assets.xcassets/AppIcon.appiconset/`: catálogo completo, de 16 a 1024 px. |
| Windows | `windows/runner/resources/app_icon.ico`: ICO de varias resoluciones, utilizado por la aplicación, MSI, instalador EXE y portable. |
| Linux | `linux/icons/hicolor/`: PNG de varios tamaños y SVG. DEB/RPM instalan el árbol; el portable lleva una copia en `data/icons/` que puede cargar la ventana GTK. |
| Web | `web/icons/`: iconos PWA normales y maskable. `web/index.html` enlaza el ICO de respaldo, los SVG según la apariencia del navegador y el icono Apple touch de 180 px. |

El favicon utiliza un símbolo oscuro sobre pestañas claras y uno claro sobre pestañas oscuras. El icono PWA instalado es fijo. En Android, el icono monocromo sigue las preferencias de un lanzador compatible; cambiar el tema dentro de Notekat no cambia el icono del lanzador. El escritorio o compositor determina cómo muestra el icono de la ventana Linux.

Para actualizar los iconos, conservar los nombres referenciados por los catálogos y el manifiesto. Sustituir los catálogos Apple completos, comprobar las dimensiones y mantener opaco el icono principal de iOS. Las compilaciones del CI validan los recursos nativos. No se necesita una dependencia generadora de iconos para compilar el proyecto.

Referencias: [catálogo de iconos de Apple](https://developer.apple.com/documentation/xcode/configuring-your-app-icon), [iconos adaptativos Android](https://developer.android.com/develop/ui/views/launch/icon_design_adaptive) e [icono de ventana GTK](https://docs.gtk.org/gtk3/method.Window.set_icon_name.html).
