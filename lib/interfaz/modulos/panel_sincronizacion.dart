// ignore_for_file: deprecated_member_use
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import '../../sincronizacion/cuenta_google.dart';
import '../../sincronizacion/servicio_sincronizacion.dart';
import '../../sincronizacion/transporte.dart';
import '../../sincronizacion/transporte_carpeta.dart';
import '../../sincronizacion/transporte_google_drive.dart';

class PanelSincronizacion extends StatefulWidget {
  const PanelSincronizacion({super.key, required this.controlador});
  final ControladorBoveda controlador;
  @override
  State<PanelSincronizacion> createState() => _EstadoPanelSincronizacion();
}

class _EstadoPanelSincronizacion extends State<PanelSincronizacion> {
  late final _direccion = TextEditingController(
    text: widget.controlador.preferencias['webdav_url'] as String? ?? '',
  );
  late final _usuario = TextEditingController(
    text: widget.controlador.preferencias['webdav_usuario'] as String? ?? '',
  );
  final _contrasena = TextEditingController();
  final _servicio = ServicioSincronizacion();
  late String _carpeta =
      widget.controlador.preferencias['carpeta_sincronizacion'] as String? ??
      '';
  late String _tipo = _tipoInicial();
  late String? _correoGoogle =
      widget.controlador.preferencias['google_drive_correo'] as String?;
  bool _ocupado = false;
  String? _resultado;

  static bool get _hayCarpetas =>
      !kIsWeb &&
      {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  String _tipoInicial() {
    final guardado =
        widget.controlador.preferencias['tipo_sincronizacion'] as String?;
    if (guardado == 'carpeta' && !_hayCarpetas) return 'webdav';
    return guardado ?? 'webdav';
  }

  @override
  void initState() {
    super.initState();
    // En web el permiso se abre en una ventana emergente que el navegador
    // solo permite durante la pulsación: la librería se carga antes.
    final cuenta = cuentaGoogle;
    if (kIsWeb && cuenta is CuentaGoogleSistema && cuenta.disponible) {
      cuenta.preparar().ignore();
    }
  }

  void _elegir(String tipo) {
    setState(() {
      _tipo = tipo;
      _resultado = null;
    });
    widget.controlador.configurar('tipo_sincronizacion', tipo);
  }

  Future<void> _desconectarGoogle() async {
    setState(() => _ocupado = true);
    try {
      await cuentaGoogle.desconectar();
      widget.controlador.configurar('google_drive_correo', null);
      if (mounted) {
        setState(() {
          _correoGoogle = null;
          _resultado = t(
            'Notekat ha olvidado la cuenta. Puedes retirar el permiso en myaccount.google.com/permissions.',
          );
        });
      }
    } catch (error) {
      if (mounted) setState(() => _resultado = error.toString());
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  void dispose() {
    _direccion.dispose();
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _sincronizar() async {
    setState(() {
      _ocupado = true;
      _resultado = null;
    });
    try {
      final c = widget.controlador;
      final TransporteSincronizacion transporte;
      final String identificador;
      if (_tipo == 'google_drive') {
        final drive = TransporteGoogleDrive(cuentaGoogle.token);
        try {
          final correo = await drive.correo();
          c.configurar('google_drive_correo', correo);
          if (mounted) setState(() => _correoGoogle = correo);
          identificador = 'google_drive:$correo';
        } catch (_) {
          drive.cerrar();
          rethrow;
        }
        transporte = drive;
      } else {
        final destino = _tipo == 'webdav' ? _direccion.text.trim() : _carpeta;
        if (destino.isEmpty) {
          throw FormatException(t('Configura un destino de sincronización.'));
        }
        transporte = _tipo == 'webdav'
            ? TransporteWebDav(destino, _usuario.text, _contrasena.text)
            : crearTransporteCarpeta(destino);
        c.configurar('webdav_url', _direccion.text.trim());
        c.configurar('webdav_usuario', _usuario.text);
        c.configurar('carpeta_sincronizacion', _carpeta);
        identificador = '$_tipo:$destino:${_usuario.text}';
      }
      final conflictos = await _servicio.sincronizar(
        c,
        transporte,
        identificador,
      );
      if (mounted) {
        setState(
          () => _resultado = t(
            'Sincronización completada. Conflictos conservados: {cantidad}',
            {'cantidad': conflictos},
          ),
        );
      }
    } on DioException catch (error) {
      final estado = error.response?.statusCode;
      if (mounted) {
        setState(
          () => _resultado = estado == 412
              ? t('El servidor ha cambiado. Vuelve a sincronizar.')
              : _tipo == 'google_drive'
              ? t('No se pudo conectar con Google Drive.') +
                    (estado == null ? '' : ' HTTP $estado')
              : t(
                      'No se pudo conectar. Revisa la URL, las credenciales y los permisos del servidor.',
                    ) +
                    (estado == null ? '' : ' HTTP $estado'),
        );
      }
    } on CambioRemotoGoogleDrive {
      if (mounted) {
        setState(
          () => _resultado = t(
            'La copia de Google Drive ha cambiado. Vuelve a sincronizar.',
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _resultado = error.toString());
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(32, 32, 32, 40),
    children: [
      Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _contenido(context),
          ),
        ),
      ),
    ],
  );

  List<Widget> _contenido(BuildContext context) {
    final explicacion = TextStyle(
      fontSize: 13,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    );
    return [
      Text(
        t('Tus notas, en tus dispositivos.'),
        style: TemaAplicacion.tituloPagina.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        t(
          'Sincronización manual de notas, carpetas y adjuntos. Los conflictos se conservan como copias.',
        ),
        style: explicacion,
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('WebDAV'),
            selected: _tipo == 'webdav',
            onSelected: _ocupado ? null : (_) => _elegir('webdav'),
          ),
          ChoiceChip(
            key: const Key('sincronizacion-google-drive'),
            label: const Text('Google Drive'),
            selected: _tipo == 'google_drive',
            onSelected: _ocupado ? null : (_) => _elegir('google_drive'),
          ),
          if (_hayCarpetas)
            ChoiceChip(
              label: Text(t('Carpeta / NAS')),
              selected: _tipo == 'carpeta',
              onSelected: _ocupado ? null : (_) => _elegir('carpeta'),
            ),
        ],
      ),
      const SizedBox(height: 24),
      if (_tipo == 'webdav') ...[
        TextField(
          controller: _direccion,
          enabled: !_ocupado,
          decoration: InputDecoration(
            labelText: t('URL de la carpeta WebDAV'),
            hintText: 'https://servidor/remote.php/dav/files/usuario/Notekat/',
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _usuario,
          enabled: !_ocupado,
          decoration: InputDecoration(labelText: t('Usuario')),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _contrasena,
          enabled: !_ocupado,
          obscureText: true,
          decoration: InputDecoration(labelText: t('Contraseña de aplicación')),
        ),
        const SizedBox(height: 12),
        Text(
          t(
            'La contraseña solo se conserva mientras este panel está abierto. Usa HTTPS para proteger las credenciales.',
          ),
          style: explicacion,
        ),
        const SizedBox(height: 12),
        Text(
          t(
            'Compatible con Nextcloud, ownCloud y NAS con WebDAV. Crea primero la carpeta en el servidor.',
          ),
          style: explicacion,
        ),
        if (kIsWeb)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              t(
                'En web, el servidor debe permitir CORS para GET/PUT, Authorization, If-Match e If-None-Match, y exponer ETag.',
              ),
              style: explicacion,
            ),
          ),
      ] else if (_tipo == 'google_drive') ...[
        Text(
          t(
            'Notekat guarda la bóveda en su carpeta privada de tu Google Drive. No puede ver ni modificar el resto de tus archivos.',
          ),
          style: explicacion,
        ),
        const SizedBox(height: 12),
        if (!cuentaGoogle.disponible)
          Text(
            t(
              'Esta compilación de Notekat no incluye acceso a Google Drive en esta plataforma.',
            ),
            style: explicacion.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          )
        else if (_correoGoogle != null)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(t('Conectado como {correo}', {'correo': _correoGoogle!})),
              TextButton(
                onPressed: _ocupado ? null : _desconectarGoogle,
                child: Text(t('Desconectar')),
              ),
            ],
          )
        else
          Text(
            t(
              'Al sincronizar por primera vez se abrirá Google para que elijas la cuenta y concedas el permiso.',
            ),
            style: explicacion,
          ),
      ] else ...[
        SelectableText(
          _carpeta.isEmpty ? t('Ninguna carpeta seleccionada') : _carpeta,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _ocupado
              ? null
              : () async {
                  final ruta = await FilePicker.getDirectoryPath();
                  if (ruta != null && mounted) setState(() => _carpeta = ruta);
                },
          icon: const Icon(Icons.folder_open),
          label: Text(t('Elegir carpeta')),
        ),
        const SizedBox(height: 12),
        Text(
          t(
            'Monta tu recurso SMB/NFS en el sistema y selecciona su carpeta. El NAS debe admitir bloqueos de archivo.',
          ),
          style: explicacion,
        ),
      ],
      const SizedBox(height: 25),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed:
              _ocupado || (_tipo == 'google_drive' && !cuentaGoogle.disponible)
              ? null
              : _sincronizar,
          icon: _ocupado
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync),
          label: Text(t(_ocupado ? 'Sincronizando…' : 'Sincronizar ahora')),
        ),
      ),
      if (_resultado != null)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: SelectableText(_resultado!),
        ),
      const SizedBox(height: 20),
      Text(
        t('Última sincronización: {fecha}', {
          'fecha':
              widget.controlador.preferencias['ultima_sincronizacion']
                  as String? ??
              t('Nunca'),
        }),
        style: explicacion,
      ),
    ];
  }
}
