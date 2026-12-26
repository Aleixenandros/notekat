// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import '../dominio/aviso_destacado.dart';
import '../dominio/color_resaltado.dart';
import '../dominio/coloreado_codigo.dart';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Colores propios que Material no cubre: superficies de los paneles y
/// matices de estado. Se adaptan al tema de color y a la apariencia.
@immutable
class ColoresNotekat extends ThemeExtension<ColoresNotekat> {
  const ColoresNotekat({
    required this.lateral,
    required this.carril,
    required this.elevada,
    required this.tenue,
    required this.exito,
  });

  /// Paneles laterales: bóveda y detalles.
  final Color lateral;

  /// Barra de módulos.
  final Color carril;

  /// Menús, diálogos y otras superficies flotantes.
  final Color elevada;

  /// Texto secundario con contraste suficiente sobre cualquier superficie.
  final Color tenue;

  /// Estado correcto: cambios guardados.
  final Color exito;

  @override
  ColoresNotekat copyWith({
    Color? lateral,
    Color? carril,
    Color? elevada,
    Color? tenue,
    Color? exito,
  }) => ColoresNotekat(
    lateral: lateral ?? this.lateral,
    carril: carril ?? this.carril,
    elevada: elevada ?? this.elevada,
    tenue: tenue ?? this.tenue,
    exito: exito ?? this.exito,
  );

  @override
  ColoresNotekat lerp(ColoresNotekat? other, double t) => other == null
      ? this
      : ColoresNotekat(
          lateral: Color.lerp(lateral, other.lateral, t)!,
          carril: Color.lerp(carril, other.carril, t)!,
          elevada: Color.lerp(elevada, other.elevada, t)!,
          tenue: Color.lerp(tenue, other.tenue, t)!,
          exito: Color.lerp(exito, other.exito, t)!,
        );
}

/// Neutros de un tema en una apariencia.
typedef _Neutros = ({
  int superficie,
  int lateral,
  int carril,
  int elevada,
  int divisor,
  int campo,
  int cuerpo,
  int titulos,
  int icono,
  int tenue,
  int aviso,
});

const _Neutros _neutrosClaros = (
  superficie: 0xFFFAF9FD,
  lateral: 0xFFF3F1F8,
  carril: 0xFFEAE7F0,
  elevada: 0xFFFFFFFF,
  divisor: 0xFFE5E2EC,
  campo: 0xFFF0EDF5,
  cuerpo: 0xFF303039,
  titulos: 0xFF24212F,
  icono: 0xFF77717E,
  tenue: 0xFF6B6573,
  aviso: 0xFF2B2933,
);

const _Neutros _neutrosOscuros = (
  superficie: 0xFF1C1C21,
  lateral: 0xFF18181D,
  carril: 0xFF131317,
  elevada: 0xFF26262D,
  divisor: 0xFF303036,
  campo: 0xFF313139,
  cuerpo: 0xFFDAD9E0,
  titulos: 0xFFF1EFF7,
  icono: 0xFF9B98A7,
  tenue: 0xFF9B98A7,
  aviso: 0xFF3A3A44,
);

/// Temas con paleta propia: fondo blanco en claro y acento fijo.
const Map<
  String,
  ({_Neutros claro, _Neutros oscuro, int acentoClaro, int acentoOscuro})
>
_paletas = {
  'zafiro': (
    claro: (
      superficie: 0xFFFFFFFF,
      lateral: 0xFFF6F9FD,
      carril: 0xFFEDF2F9,
      elevada: 0xFFFFFFFF,
      divisor: 0xFFE0E7F1,
      campo: 0xFFEFF3F9,
      cuerpo: 0xFF2A3442,
      titulos: 0xFF10203A,
      icono: 0xFF66748A,
      tenue: 0xFF5A687D,
      aviso: 0xFF1B2A42,
    ),
    oscuro: (
      superficie: 0xFF171B23,
      lateral: 0xFF13171E,
      carril: 0xFF0F1218,
      elevada: 0xFF202631,
      divisor: 0xFF2A313D,
      campo: 0xFF2A3240,
      cuerpo: 0xFFD6DCE6,
      titulos: 0xFFEEF3FB,
      icono: 0xFF94A0B3,
      tenue: 0xFF94A0B3,
      aviso: 0xFF334055,
    ),
    acentoClaro: 0xFF1D4F9E,
    acentoOscuro: 0xFF8FB8F8,
  ),
  'esmeralda': (
    claro: (
      superficie: 0xFFFFFFFF,
      lateral: 0xFFF5FAF7,
      carril: 0xFFEAF3EE,
      elevada: 0xFFFFFFFF,
      divisor: 0xFFDDE9E2,
      campo: 0xFFEEF5F1,
      cuerpo: 0xFF29352F,
      titulos: 0xFF10281C,
      icono: 0xFF63766C,
      tenue: 0xFF56695F,
      aviso: 0xFF1B3328,
    ),
    oscuro: (
      superficie: 0xFF171D1A,
      lateral: 0xFF131916,
      carril: 0xFF0F1412,
      elevada: 0xFF202924,
      divisor: 0xFF2A352F,
      campo: 0xFF2B3630,
      cuerpo: 0xFFD5DED9,
      titulos: 0xFFEDF6F1,
      icono: 0xFF93A59B,
      tenue: 0xFF93A59B,
      aviso: 0xFF31453B,
    ),
    acentoClaro: 0xFF0B6B47,
    acentoOscuro: 0xFF6ED0A3,
  ),
};

abstract final class TemaAplicacion {
  /// Alto de la barra superior en pantallas anchas.
  static const altoCabecera = 36.0;

  static const accent = Color(0xFFA693F5);

  /// Color de origen de cada tema; también se muestra al elegirlo.
  static const semillas = {
    'zafiro': Color(0xFF1D4F9E),
    'esmeralda': Color(0xFF0B6B47),
    'amatista': Color(0xFF8062D6),
    'bosque': Color(0xFF428B67),
    'oceano': Color(0xFF297FA8),
    'ambar': Color(0xFF9C6C21),
  };

  /// Tema de quien no ha elegido ninguno.
  static const predeterminado = 'zafiro';

  static const cifrasTabulares = [FontFeature.tabularFigures()];

  /// Construir un tema cuesta: la aplicación lo pide en cada aviso del
  /// controlador. Uno igual, además, no obliga a reconstruir lo que depende de él.
  static ThemeData build(
    Brightness brightness, {
    String tema = predeterminado,
  }) {
    if (!semillas.containsKey(tema)) tema = predeterminado;
    // ThemeData guarda la plataforma al construirse; las pruebas la cambian.
    return _construidos[(brightness, tema, defaultTargetPlatform)] ??=
        _construir(brightness, tema);
  }

  static final _construidos =
      <(Brightness, String, TargetPlatform), ThemeData>{};

  static ThemeData _construir(Brightness brightness, String tema) {
    final dark = brightness == Brightness.dark;
    final semilla = semillas[tema]!;
    final paleta = _paletas[tema];
    final neutros = switch (paleta) {
      null => dark ? _neutrosOscuros : _neutrosClaros,
      final propia => dark ? propia.oscuro : propia.claro,
    };
    // Los neutros se tiñen con el matiz del tema para que toda la interfaz
    // pertenezca al mismo color y no solo los acentos.
    final matiz = HSLColor.fromColor(semilla).hue;
    Color neutro(int valor) {
      final base = Color(valor);
      return tema == 'amatista' || paleta != null
          ? base
          : HSLColor.fromColor(base).withHue(matiz).toColor();
    }

    final superficie = neutro(neutros.superficie);
    final lateral = neutro(neutros.lateral);
    final carril = neutro(neutros.carril);
    final elevada = neutro(neutros.elevada);
    final divisor = neutro(neutros.divisor);
    final campo = neutro(neutros.campo);
    final cuerpo = neutro(neutros.cuerpo);
    final titulos = neutro(neutros.titulos);
    final icono = neutro(neutros.icono);
    final tenue = neutro(neutros.tenue);
    final aviso = neutro(neutros.aviso);

    final scheme =
        ColorScheme.fromSeed(
          seedColor: semilla,
          brightness: brightness,
          surface: superficie,
          primary: switch (paleta) {
            null when tema == 'amatista' =>
              dark ? accent : const Color(0xFF7154BF),
            null => null,
            final propia => Color(
              dark ? propia.acentoOscuro : propia.acentoClaro,
            ),
          },
        ).copyWith(
          outlineVariant: divisor,
          onSurface: paleta == null ? null : titulos,
        );

    // Inter no necesita el espaciado adicional de la escala de Material.
    TextStyle estilo(
      double tamano,
      FontWeight peso, {
      double alto = 1.45,
      double espaciado = 0,
      Color? color,
    }) => TextStyle(
      fontFamily: 'Inter',
      fontSize: tamano,
      fontWeight: peso,
      height: alto,
      letterSpacing: espaciado,
      color: color ?? cuerpo,
    );
    const normal = FontWeight.w400;
    const medio = FontWeight.w500;
    const seminegrita = FontWeight.w600;
    final textos = TextTheme(
      displayLarge: estilo(44, FontWeight.w700, alto: 1.15, espaciado: -1),
      displayMedium: estilo(36, FontWeight.w700, alto: 1.2, espaciado: -.8),
      displaySmall: estilo(30, FontWeight.w700, alto: 1.2, espaciado: -.6),
      headlineLarge: estilo(28, FontWeight.w700, alto: 1.25, espaciado: -.5),
      headlineMedium: estilo(24, FontWeight.w700, alto: 1.25, espaciado: -.4),
      headlineSmall: estilo(20, seminegrita, alto: 1.3, espaciado: -.3),
      titleLarge: estilo(17, seminegrita, alto: 1.35, espaciado: -.2),
      titleMedium: estilo(15, seminegrita, alto: 1.4),
      titleSmall: estilo(13, seminegrita, alto: 1.4),
      bodyLarge: estilo(14, normal),
      bodyMedium: estilo(14, normal),
      bodySmall: estilo(12, normal, color: tenue),
      labelLarge: estilo(13, seminegrita, alto: 1.3),
      labelMedium: estilo(12, medio, alto: 1.3),
      labelSmall: estilo(11, medio, alto: 1.3),
    ).apply(displayColor: titulos);

    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final formaFlotante = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: divisor),
    );
    // El color lo decide cada botón; aquí solo importa la tipografía.
    final textoBoton = textos.labelLarge!;
    OutlineInputBorder borde(Color? color, [double grosor = 1.5]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: color == null
              ? BorderSide.none
              : BorderSide(color: color, width: grosor),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      fontFamily: 'Inter',
      textTheme: textos,
      extensions: [
        ColoresNotekat(
          lateral: lateral,
          carril: carril,
          elevada: elevada,
          tenue: tenue,
          exito: dark ? const Color(0xFF85AB99) : const Color(0xFF3F7D64),
        ),
      ],
      dividerColor: divisor,
      dividerTheme: DividerThemeData(color: divisor, space: 1, thickness: 1),
      iconTheme: IconThemeData(color: icono, size: 20),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: dark ? .32 : .22),
        selectionHandleColor: scheme.primary,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(3),
        crossAxisMargin: 2,
        thumbColor: WidgetStateProperty.resolveWith(
          (estados) => cuerpo.withValues(
            alpha:
                estados.contains(WidgetState.dragged) ||
                    estados.contains(WidgetState.hovered)
                ? .38
                : .2,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: aviso,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: estilo(12, medio, alto: 1.3, color: const Color(0xFFF1EFF7)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: campo,
        isDense: true,
        hintStyle: estilo(13, normal, color: tenue),
        labelStyle: estilo(13, normal, color: tenue),
        floatingLabelStyle: estilo(13, medio, color: scheme.primary),
        errorStyle: estilo(12, normal, color: scheme.error),
        border: borde(null),
        enabledBorder: borde(null),
        // El foco debe distinguirse también sin mirar el cursor.
        focusedBorder: borde(scheme.primary),
        errorBorder: borde(scheme.error, 1),
        focusedErrorBorder: borde(scheme.error),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: forma,
          textStyle: textoBoton,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: forma,
          side: BorderSide(color: scheme.outline.withValues(alpha: .55)),
          foregroundColor: scheme.onSurface,
          textStyle: textoBoton,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: forma,
          textStyle: textoBoton,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: forma,
          side: BorderSide(color: divisor),
          foregroundColor: scheme.onSurfaceVariant,
          selectedForegroundColor: scheme.primary,
          selectedBackgroundColor: scheme.primary.withValues(alpha: .14),
          textStyle: estilo(13, medio, alto: 1.3),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: forma,
        side: BorderSide(color: divisor),
        labelStyle: estilo(12, medio, alto: 1.3),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: icono, width: 1.5),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: lateral,
        shape: formaFlotante,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: icono,
        selectedColor: scheme.primary,
        horizontalTitleGap: 12,
        titleTextStyle: estilo(13, medio),
        subtitleTextStyle: estilo(12, normal, color: tenue),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(elevada),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(formaFlotante),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 6),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: MenuItemButton.styleFrom(
          minimumSize: const Size(188, 36),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          foregroundColor: cuerpo,
          iconColor: icono,
          textStyle: estilo(13, normal),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: elevada,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: formaFlotante,
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        textStyle: estilo(13, normal),
        labelTextStyle: WidgetStatePropertyAll(estilo(13, normal)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: elevada,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: divisor),
        ),
        titleTextStyle: textos.titleLarge,
        contentTextStyle: estilo(14, normal, alto: 1.6),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: aviso,
        contentTextStyle: estilo(13, normal, color: const Color(0xFFF1EFF7)),
        actionTextColor: dark ? scheme.primary : scheme.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: lateral,
        dividerColor: divisor,
        contentTextStyle: estilo(13, normal),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: lateral,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        clipBehavior: Clip.antiAlias,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: lateral,
        surfaceTintColor: Colors.transparent,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: divisor,
      ),
    );
  }

  static ColoresNotekat _colores(BuildContext context) {
    final tema = Theme.of(context);
    return tema.extension<ColoresNotekat>() ??
        build(tema.brightness).extension<ColoresNotekat>()!;
  }

  static Color sidebar(BuildContext context) => _colores(context).lateral;
  static Color rail(BuildContext context) => _colores(context).carril;
  static Color elevada(BuildContext context) => _colores(context).elevada;
  static Color tenue(BuildContext context) => _colores(context).tenue;
  static Color exito(BuildContext context) => _colores(context).exito;

  /// Color de cada parte del código al leerlo, legible en los dos temas.
  static Map<TipoFicha, TextStyle> estilosCodigo(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    Color c(int claro, int noche) => Color(oscuro ? noche : claro);
    return {
      TipoFicha.palabraClave: TextStyle(color: c(0xFFCF222E, 0xFFFF7B72)),
      TipoFicha.literal: TextStyle(color: c(0xFF0550AE, 0xFF79C0FF)),
      TipoFicha.cadena: TextStyle(color: c(0xFF0A3069, 0xFFA5D6FF)),
      TipoFicha.numero: TextStyle(color: c(0xFF0550AE, 0xFF79C0FF)),
      TipoFicha.comentario: TextStyle(
        color: c(0xFF6E7781, 0xFF8B949E),
        fontStyle: FontStyle.italic,
      ),
      TipoFicha.funcion: TextStyle(color: c(0xFF8250DF, 0xFFD2A8FF)),
      TipoFicha.tipo: TextStyle(color: c(0xFF953800, 0xFFFFA657)),
      TipoFicha.propiedad: TextStyle(color: c(0xFF0550AE, 0xFF79C0FF)),
      TipoFicha.etiqueta: TextStyle(color: c(0xFF116329, 0xFF7EE787)),
    };
  }

  /// Fondo del texto marcado con `==`, en su [color] si lleva uno.
  static Color resaltado(BuildContext context, [ColorResaltado? color]) {
    final elegido = color ?? ColorResaltado.amarillo;
    return Theme.of(context).brightness == Brightness.dark
        ? switch (elegido) {
            ColorResaltado.rojo => const Color(0xFF7A2E2E),
            ColorResaltado.naranja => const Color(0xFF7A4715),
            ColorResaltado.amarillo => const Color(0xFF6B5410),
            ColorResaltado.verde => const Color(0xFF2F5E34),
            ColorResaltado.azul => const Color(0xFF234F7D),
            ColorResaltado.morado => const Color(0xFF583A82),
          }
        : Color(int.parse('FF${elegido.claro}', radix: 16));
  }

  /// La tinta de un aviso destacado. Se lee sobre la nota y sobre su fondo,
  /// que es ella misma muy rebajada.
  static Color aviso(BuildContext context, ClaseAviso clase) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    return Color(switch (clase) {
      ClaseAviso.nota ||
      ClaseAviso.pendiente => oscuro ? 0xFF7DB7FF : 0xFF1D5FB8,
      ClaseAviso.resumen => oscuro ? 0xFF5FD0C5 : 0xFF0B6B64,
      ClaseAviso.consejo => oscuro ? 0xFF6FD3A8 : 0xFF14694A,
      ClaseAviso.importante ||
      ClaseAviso.ejemplo => oscuro ? 0xFFC9A6FF : 0xFF7A3FB5,
      ClaseAviso.hecho => oscuro ? 0xFF8FD39B : 0xFF2F6B3A,
      ClaseAviso.pregunta => oscuro ? 0xFFE8B86B : 0xFF7F4C00,
      ClaseAviso.atencion => oscuro ? 0xFFFFB07A : 0xFFA3450B,
      ClaseAviso.peligro => oscuro ? 0xFFFF9A92 : 0xFFB3261E,
      ClaseAviso.cita => oscuro ? 0xFFA9B6C6 : 0xFF566579,
    });
  }

  /// Rótulo de los grupos de un panel: «CARPETAS», «EN ESTA NOTA»…
  static TextStyle etiquetaSeccion(BuildContext context) => TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w600,
    letterSpacing: .8,
    height: 1.3,
    color: tenue(context),
  );

  /// Encabezado único de cada pantalla: Tareas, Mapa de ideas, Opciones…
  static const tituloPagina = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -.5,
    height: 1.25,
  );

  /// Encabezado de un apartado dentro de una pantalla.
  static const tituloApartado = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
}
