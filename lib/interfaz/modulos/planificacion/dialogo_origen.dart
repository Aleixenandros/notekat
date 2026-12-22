// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../dominio/tablero_remoto.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../sincronizacion/almacen_secreto.dart';
import '../../../sincronizacion/gestor_origenes_tareas.dart';
import '../../componentes/selector_espacio.dart';
import '../../tema_aplicacion.dart';
import 'ayuda_formato_origen.dart';

/// Añade un origen de tareas o cambia el que se le pase. Solo se guarda si la
/// conexión funciona. Devuelve si se ha guardado.
Future<bool> editarOrigenTareas(
  BuildContext context,
  GestorOrigenesTareas gestor, {
  OrigenTareas? origen,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoOrigenTareas(gestor: gestor, origen: origen),
    ) ??
    false;

class _DialogoOrigenTareas extends StatefulWidget {
  const _DialogoOrigenTareas({required this.gestor, this.origen});
  final GestorOrigenesTareas gestor;
  final OrigenTareas? origen;

  @override
  State<_DialogoOrigenTareas> createState() => _EstadoDialogoOrigenTareas();
}

class _EstadoDialogoOrigenTareas extends State<_DialogoOrigenTareas> {
  late final _nombre = TextEditingController(text: widget.origen?.nombre);
  late final _direccion = TextEditingController(text: widget.origen?.direccion);
  late final _usuario = TextEditingController(text: widget.origen?.usuario);
  final _contrasena = TextEditingController();
  late String _espacio =
      widget.origen?.espacio ?? widget.gestor.controlador.espacioActivo;
  bool _recordar = true;
  bool _probando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _direccion.dispose();
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_probando) return;
    setState(() {
      _probando = true;
      _error = null;
    });
    final error = await widget.gestor.guardar(
      id: widget.origen?.id,
      nombre: _nombre.text,
      direccion: _direccion.text,
      usuario: _usuario.text,
      contrasena: _contrasena.text,
      recordar: _recordar,
      espacio: _espacio,
    );
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() {
      _probando = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final espacios = widget.gestor.controlador.espacios;
    return AlertDialog(
      title: Text(
        t(widget.origen == null ? 'Añadir origen de datos' : 'Editar origen'),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: AutofillGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                TextField(
                  key: const Key('origen-nombre'),
                  controller: _nombre,
                  enabled: !_probando,
                  decoration: InputDecoration(labelText: t('Nombre')),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  key: const Key('origen-espacio'),
                  // Vacío si su espacio se ha eliminado: hay que elegir otro.
                  initialValue: espacios.any((e) => e.id == _espacio)
                      ? _espacio
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t('Espacio'),
                    helperText: t('Solo se verá en este espacio.'),
                  ),
                  items: [
                    for (final espacio in espacios)
                      DropdownMenuItem(
                        value: espacio.id,
                        child: Text(
                          nombreEspacio(espacio),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _probando
                      ? null
                      : (valor) => setState(() => _espacio = valor ?? _espacio),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('origen-direccion'),
                  controller: _direccion,
                  enabled: !_probando,
                  autofocus: widget.origen == null,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: t('Dirección'),
                    hintText: 'https://ejemplo.es/api/tareas',
                  ),
                ),
                TextButton.icon(
                  key: const Key('ayuda-formato'),
                  onPressed: () => mostrarFormatoOrigen(context),
                  icon: const Icon(Icons.help_outline_rounded, size: 18),
                  label: Text(t('Cómo debe responder su API')),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('origen-usuario'),
                  controller: _usuario,
                  enabled: !_probando,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  decoration: InputDecoration(labelText: t('Usuario')),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('origen-contrasena'),
                  controller: _contrasena,
                  enabled: !_probando,
                  autofocus: widget.origen != null,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _guardar(),
                  decoration: InputDecoration(
                    labelText: t('Contraseña'),
                    helperMaxLines: 2,
                    helperText: widget.origen == null
                        ? null
                        : t('Déjala en blanco para conservar la que hay.'),
                  ),
                ),
                if (AlmacenSecretoSistema.disponible) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    key: const Key('origen-recordar'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(t('Recordar el acceso en este dispositivo')),
                    value: _recordar,
                    onChanged: _probando
                        ? null
                        : (valor) => setState(() => _recordar = valor),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      key: const Key('origen-error'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  )
                else if (_probando)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      t('Comprobando la conexión…'),
                      style: TextStyle(
                        fontSize: 13,
                        color: TemaAplicacion.tenue(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('guardar-origen'),
          onPressed: _probando ? null : _guardar,
          child: Text(t('Conectar')),
        ),
      ],
    );
  }
}
