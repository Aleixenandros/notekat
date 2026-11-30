// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/cuenta_google.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../componentes/pie_sincronizacion.dart';
import '../tema_aplicacion.dart';

class PanelSincronizacion extends StatefulWidget {
  const PanelSincronizacion({super.key, required this.gestor});
  final GestorSincronizacion gestor;
  @override
  State<PanelSincronizacion> createState() => _EstadoPanelSincronizacion();
}

class _EstadoPanelSincronizacion extends State<PanelSincronizacion> {
  GestorSincronizacion get _gestor => widget.gestor;
  late final _direccion = TextEditingController(text: _gestor.direccion);
  late final _usuario = TextEditingController(text: _gestor.usuario);
  late final _contrasena = TextEditingController(text: _gestor.contrasena);

  @override
  void initState() {
    super.initState();
    _gestor.prepararCuenta();
  }

  @override
  void dispose() {
    _direccion.dispose();
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _gestor,
    builder: (context, _) => ListView(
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
    ),
  );

  List<Widget> _contenido(BuildContext context) {
    final tipo = _gestor.tipo;
    final ocupado = _gestor.ocupado;
    final ultima = _gestor.ultima;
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
          'Sincronización manual de notas, carpetas, espacios y adjuntos. Los conflictos se conservan como copias.',
        ),
        style: explicacion,
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('WebDAV'),
            selected: tipo == 'webdav',
            onSelected: ocupado ? null : (_) => _gestor.elegirTipo('webdav'),
          ),
          ChoiceChip(
            key: const Key('sincronizacion-google-drive'),
            label: const Text('Google Drive'),
            selected: tipo == 'google_drive',
            onSelected: ocupado
                ? null
                : (_) => _gestor.elegirTipo('google_drive'),
          ),
          if (GestorSincronizacion.hayCarpetas)
            ChoiceChip(
              label: Text(t('Carpeta / NAS')),
              selected: tipo == 'carpeta',
              onSelected: ocupado ? null : (_) => _gestor.elegirTipo('carpeta'),
            ),
        ],
      ),
      const SizedBox(height: 24),
      if (tipo == 'webdav') ...[
        TextField(
          controller: _direccion,
          onChanged: (v) => _gestor.configurar('webdav_url', v.trim()),
          enabled: !ocupado,
          decoration: InputDecoration(
            labelText: t('URL de la carpeta WebDAV'),
            hintText: 'https://servidor/remote.php/dav/files/usuario/Notekat/',
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _usuario,
          onChanged: (v) => _gestor.configurar('webdav_usuario', v),
          enabled: !ocupado,
          decoration: InputDecoration(labelText: t('Usuario')),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _contrasena,
          onChanged: (v) => _gestor.contrasena = v,
          enabled: !ocupado,
          obscureText: true,
          decoration: InputDecoration(labelText: t('Contraseña de aplicación')),
        ),
        const SizedBox(height: 12),
        Text(
          t(
            'La contraseña se conserva en memoria hasta cerrar Notekat. Usa HTTPS para proteger las credenciales.',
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
      ] else if (tipo == 'google_drive') ...[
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
        else if (_gestor.correoGoogle != null)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                t('Conectado como {correo}', {'correo': _gestor.correoGoogle!}),
              ),
              TextButton(
                onPressed: ocupado ? null : _gestor.desconectarGoogle,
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
          _gestor.carpeta.isEmpty
              ? t('Ninguna carpeta seleccionada')
              : _gestor.carpeta,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: ocupado
              ? null
              : () async {
                  final ruta = await FilePicker.getDirectoryPath();
                  if (ruta != null && mounted) {
                    _gestor.configurar('carpeta_sincronizacion', ruta);
                  }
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
              ocupado || (tipo == 'google_drive' && !cuentaGoogle.disponible)
              ? null
              : _gestor.sincronizar,
          icon: ocupado
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync),
          label: Text(t(ocupado ? 'Sincronizando…' : 'Sincronizar ahora')),
        ),
      ),
      if (_gestor.mensaje != null)
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: SelectableText(_gestor.mensaje!),
        ),
      const SizedBox(height: 20),
      Text(
        t('Última sincronización: {fecha}', {
          'fecha': ultima == null
              ? t('Nunca')
              : fechaSincronizacion(context, ultima),
        }),
        style: explicacion,
      ),
    ];
  }
}
