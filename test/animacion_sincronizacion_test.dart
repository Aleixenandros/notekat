// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/interfaz/componentes/animacion_sincronizacion.dart';

Widget _marco(Widget hijo, {bool sinMovimiento = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: sinMovimiento),
    child: Scaffold(body: Center(child: hijo)),
  ),
);

double _giro(WidgetTester p) => p
    .widget<RotationTransition>(
      find.descendant(
        of: find.byType(IconoGirando),
        matching: find.byType(RotationTransition),
      ),
    )
    .turns
    .value;

double _opacidad(WidgetTester p) => p
    .widget<Opacity>(
      find.descendant(
        of: find.byType(IconoEstadoSincronizacion),
        matching: find.byType(Opacity),
      ),
    )
    .opacity;

bool _conHalo(WidgetTester p) {
  final caja = p.widget<DecoratedBox>(
    find.byKey(const Key('halo-sincronizacion')),
  );
  return (caja.decoration as BoxDecoration).boxShadow!.isNotEmpty;
}

void main() {
  testWidgets('El icono gira mientras trabaja y acaba la vuelta derecho', (
    p,
  ) async {
    await p.pumpWidget(
      _marco(const IconoGirando(icono: Icons.sync, activo: true)),
    );
    await p.pump(const Duration(milliseconds: 300));
    expect(_giro(p), greaterThan(0));
    await p.pumpWidget(
      _marco(const IconoGirando(icono: Icons.sync, activo: false)),
    );
    // No salta: sigue girando hasta completar la vuelta.
    await p.pump(const Duration(milliseconds: 50));
    expect(_giro(p), greaterThan(0));
    await p.pumpAndSettle();
    expect(_giro(p), 0);
    expect(find.byIcon(Icons.sync), findsOneWidget);
  });

  testWidgets('Con movimiento reducido el icono no gira', (p) async {
    await p.pumpWidget(
      _marco(
        const IconoGirando(icono: Icons.sync, activo: true),
        sinMovimiento: true,
      ),
    );
    await p.pump(const Duration(milliseconds: 300));
    expect(_giro(p), 0);
    expect(p.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('Late con halo al trabajar y destella al quedar al día', (
    p,
  ) async {
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_sync_outlined,
          tono: Colors.blue,
          trabajando: true,
        ),
      ),
    );
    expect(_conHalo(p), isTrue);
    await p.pump(const Duration(milliseconds: 250));
    expect(_opacidad(p), lessThan(1));
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_done_outlined,
          tono: Colors.green,
          destacar: true,
        ),
      ),
    );
    await p.pump(const Duration(milliseconds: 150));
    expect(_opacidad(p), 1);
    expect(_conHalo(p), isTrue);
    await p.pumpAndSettle();
    // El destello se apaga solo y el icono nuevo se queda.
    expect(_conHalo(p), isFalse);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
    expect(find.byIcon(Icons.cloud_sync_outlined), findsNothing);
  });

  testWidgets('Un estado neutro llega sin destello', (p) async {
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_sync_outlined,
          tono: Colors.blue,
          trabajando: true,
        ),
      ),
    );
    await p.pump(const Duration(milliseconds: 100));
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_off_outlined,
          tono: Colors.grey,
        ),
      ),
    );
    await p.pump(const Duration(milliseconds: 150));
    expect(_conHalo(p), isFalse);
  });

  testWidgets('Con movimiento reducido ni late ni destella', (p) async {
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_sync_outlined,
          tono: Colors.blue,
          trabajando: true,
        ),
        sinMovimiento: true,
      ),
    );
    await p.pump(const Duration(milliseconds: 250));
    expect(_opacidad(p), 1);
    await p.pumpWidget(
      _marco(
        const IconoEstadoSincronizacion(
          icono: Icons.cloud_done_outlined,
          tono: Colors.green,
          destacar: true,
        ),
        sinMovimiento: true,
      ),
    );
    await p.pump(const Duration(milliseconds: 150));
    expect(_conHalo(p), isFalse);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
  });
}
