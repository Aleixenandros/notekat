// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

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

abstract final class TemaAplicacion {
  /// Alto de la barra superior en pantallas anchas.
  static const altoCabecera = 36.0;

  static const accent = Color(0xFFA693F5);

  /// Color de origen de cada tema; también se muestra al elegirlo.
  static const semillas = {
    'amatista': Color(0xFF8062D6),
    'bosque': Color(0xFF428B67),
    'oceano': Color(0xFF297FA8),
    'ambar': Color(0xFF9C6C21),
  };

  static const cifrasTabulares = [FontFeature.tabularFigures()];

  static ThemeData build(Brightness brightness, {String tema = 'amatista'}) {
    final dark = brightness == Brightness.dark;
    final semilla = semillas[tema] ?? semillas['amatista']!;
    // Los neutros se tiñen con el matiz del tema para que toda la interfaz
    // pertenezca al mismo color y no solo los acentos.
    final matiz = HSLColor.fromColor(semilla).hue;
    Color neutro(int oscuro, int claro) {
      final base = Color(dark ? oscuro : claro);
      return tema == 'amatista' || !semillas.containsKey(tema)
          ? base
          : HSLColor.fromColor(base).withHue(matiz).toColor();
    }

    final superficie = neutro(0xFF1C1C21, 0xFFFAF9FD);
    final lateral = neutro(0xFF18181D, 0xFFF3F1F8);
    final carril = neutro(0xFF131317, 0xFFEAE7F0);
    final elevada = neutro(0xFF26262D, 0xFFFFFFFF);
    final divisor = neutro(0xFF303036, 0xFFE5E2EC);
    final campo = neutro(0xFF25252C, 0xFFF0EDF5);
    final cuerpo = neutro(0xFFDAD9E0, 0xFF303039);
    final titulos = neutro(0xFFF1EFF7, 0xFF24212F);
    final icono = neutro(0xFF9B98A7, 0xFF77717E);
    final tenue = neutro(0xFF9B98A7, 0xFF6B6573);
    final aviso = neutro(0xFF3A3A44, 0xFF2B2933);

    final scheme = ColorScheme.fromSeed(
      seedColor: semilla,
      brightness: brightness,
      surface: superficie,
      primary: tema == 'amatista'
          ? dark
                ? accent
                : const Color(0xFF7154BF)
          : null,
    ).copyWith(outlineVariant: divisor);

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
    final dark = tema.brightness == Brightness.dark;
    return tema.extension<ColoresNotekat>() ??
        ColoresNotekat(
          lateral: Color(dark ? 0xFF18181D : 0xFFF3F1F8),
          carril: Color(dark ? 0xFF131317 : 0xFFEAE7F0),
          elevada: Color(dark ? 0xFF26262D : 0xFFFFFFFF),
          tenue: Color(dark ? 0xFF9B98A7 : 0xFF6B6573),
          exito: Color(dark ? 0xFF85AB99 : 0xFF3F7D64),
        );
  }

  static Color sidebar(BuildContext context) => _colores(context).lateral;
  static Color rail(BuildContext context) => _colores(context).carril;
  static Color elevada(BuildContext context) => _colores(context).elevada;
  static Color tenue(BuildContext context) => _colores(context).tenue;
  static Color exito(BuildContext context) => _colores(context).exito;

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
