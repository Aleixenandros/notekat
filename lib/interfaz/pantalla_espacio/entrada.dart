part of '../pantalla_espacio.dart';

/// Lo que llega de otros programas: archivos que se abren con Notekat, texto
/// y archivos compartidos y enlaces `notekat://`.
extension _EntradaPantalla on _EstadoPantallaEspacio {
  Future<void> _atenderEntrada(EntradaExterna entrada) async {
    if (!mounted || !c.cargada) return;
    _cerrarRecordatorio();
    final enlace = entrada.enlace;
    if (enlace != null) return _abrirEnlaceNotekat(enlace);
    try {
      if (entrada.fallidos > 0) {
        _mensaje(t('No se ha podido leer lo que se ha compartido.'));
      }
      final notas = <ArchivoExterno>[];
      final otros = <ArchivoExterno>[];
      for (final archivo in entrada.archivos) {
        final extension = archivo.nombre.split('.').last.toLowerCase();
        (extensionesTexto.contains(extension) ? notas : otros).add(archivo);
      }
      if (notas.isNotEmpty) await _abrirNotasDeFuera(notas);
      if (!mounted) return;
      if (otros.isNotEmpty || entrada.texto.isNotEmpty) {
        await _guardarDeFuera(
          titulo: entrada.titulo,
          texto: _textoCompartido(entrada),
          archivos: otros,
          destinos: [
            DestinoEntrada.nueva,
            DestinoEntrada.hoy,
            if (_notaParaAnadir != null) DestinoEntrada.abierta,
          ],
        );
      }
    } on FormatException catch (error) {
      _mensaje(error.message);
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      for (final archivo in entrada.archivos) {
        await archivo.descartar();
      }
    }
  }

  /// La nota abierta, salvo la de hoy, que ya tiene su propia opción.
  Nota? get _notaParaAnadir {
    final nota = c.notaSeleccionada;
    if (nota == null || nota.eliminada || c.esNotaDeHoy(nota)) return null;
    return nota;
  }

  /// Los navegadores comparten la dirección y, aparte, el título de la página.
  String _textoCompartido(EntradaExterna entrada) {
    final direccion = Uri.tryParse(entrada.texto);
    if (entrada.titulo.isEmpty ||
        entrada.texto.contains(RegExp(r'\s')) ||
        direccion == null ||
        !(direccion.isScheme('https') || direccion.isScheme('http'))) {
      return entrada.texto;
    }
    final titulo = entrada.titulo
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp(r'[\\\[\]]'), (m) => '\\${m[0]}');
    final destino = entrada.texto.replaceAll('(', '%28').replaceAll(')', '%29');
    return '[$titulo]($destino)';
  }

  Future<void> _abrirEnlaceNotekat(String texto) async {
    final enlace = EnlaceNotekat.leer(texto);
    if (enlace == null) {
      _mensaje(t('Notekat no entiende ese enlace.'));
      return;
    }
    switch (enlace.peticion) {
      case PeticionEnlace.nota:
        final nota = enlace.id.isEmpty
            ? c.notaPorTitulo(enlace.titulo)
            : c.notaPorId(enlace.id);
        if (enlace.id.isNotEmpty &&
            (nota == null || !c.espacioDisponible(nota.espacio))) {
          _mensaje(t('Esa nota ya no está en esta bóveda.'));
          return;
        }
        if (nota == null) {
          _mensaje(
            t('No hay ninguna nota que se llame «{titulo}».', {
              'titulo': enlace.titulo,
            }),
          );
          return;
        }
        _verNotas();
        c.seleccionarNota(nota.id);
      case PeticionEnlace.tarea:
        // Sin esperar: lo siguiente que llegue no aguarda a que se cierre.
        unawaited(_abrirRecordatorio(OrigenAviso.tarea, enlace.id));
      case PeticionEnlace.evento:
        unawaited(_abrirRecordatorio(OrigenAviso.evento, enlace.id));
      case PeticionEnlace.nueva
          when enlace.titulo.isEmpty && enlace.texto.isEmpty:
        _verNotas();
        _crearNota();
      case PeticionEnlace.hoy when enlace.texto.isEmpty:
        _abrirNotaDiaria();
      case PeticionEnlace.nueva || PeticionEnlace.hoy:
        await _guardarDeFuera(
          titulo: enlace.titulo,
          texto: enlace.texto,
          destinos: [
            enlace.peticion == PeticionEnlace.hoy
                ? DestinoEntrada.hoy
                : DestinoEntrada.nueva,
          ],
        );
    }
  }

  void _verNotas() {
    _cambiarModulo('notas');
    _estructura.currentState?.closeDrawer();
  }

  /// Un archivo que ya es de la bóveda se abre como la nota que es; los demás
  /// se importan, y si ya se habían importado se abre la que hay.
  Future<void> _abrirNotasDeFuera(List<ArchivoExterno> archivos) async {
    final nuevos = <ArchivoSoltado>[];
    String? conocida;
    for (final archivo in archivos) {
      if (!await archivo.existe()) {
        _mensaje(
          t('No se ha encontrado «{nombre}».', {'nombre': archivo.nombre}),
        );
        continue;
      }
      final propia = archivo.temporal ? null : await _notaDeArchivo(archivo);
      if (propia != null) {
        conocida ??= propia.id;
      } else {
        LoteAdjuntos.comprobarTamano(await archivo.tamano());
        nuevos.add((nombre: archivo.nombre, carpeta: '', leer: archivo.leer));
      }
    }
    if (!mounted) return;
    if (nuevos.isNotEmpty) {
      final plan = await _importar(nuevos);
      if (!mounted || plan == null) return;
      if (plan.nuevas.isNotEmpty) {
        conocida = null;
      } else if (plan.repetidas.isNotEmpty) {
        conocida ??= c.notaPorTitulo(plan.repetidas.first.titulo)?.id;
      }
    }
    _verNotas();
    if (conocida != null) c.seleccionarNota(conocida);
  }

  Future<Nota?> _notaDeArchivo(ArchivoExterno archivo) async {
    for (final nota in c.notas) {
      if (nota.eliminada) continue;
      final ruta = rutaArchivoNota(c.repositorio, nota);
      // Comparar en el disco cada nota sería lento: antes, el nombre.
      if (ruta != null &&
          ruta.split(RegExp(r'[/\\]')).last == archivo.nombre &&
          await archivo.esEl(ruta)) {
        return nota;
      }
    }
    return null;
  }

  /// Guarda texto y archivos donde se elija. Se lee todo antes: si algo no
  /// cabe, no se cambia nada.
  Future<void> _guardarDeFuera({
    String titulo = '',
    String texto = '',
    List<ArchivoExterno> archivos = const [],
    required List<DestinoEntrada> destinos,
  }) async {
    final abierta = _notaParaAnadir;
    final destino = await elegirDestinoEntrada(
      context,
      titulo: titulo,
      texto: texto,
      archivos: [for (final archivo in archivos) archivo.nombre],
      destinos: destinos,
      notaAbierta: abierta?.titulo ?? '',
    );
    if (destino == null || !mounted) return;
    final lote = LoteAdjuntos(c.adjuntos);
    for (final archivo in archivos) {
      LoteAdjuntos.comprobarTamano(await archivo.tamano());
      lote.anadir(archivo.nombre, await archivo.leer(), reutilizarIgual: true);
    }
    if (!mounted) return;
    if (lote.nuevos.isNotEmpty) c.registrarAdjuntos(lote.nuevos);
    final contenido = [
      if (texto.isNotEmpty) texto,
      for (final adjunto in lote.nuevos) adjunto.markdown,
    ].join('\n\n');
    _verNotas();
    switch (destino) {
      case DestinoEntrada.nueva:
        c.crearNota(
          titulo: _tituloDeEntrada(titulo, texto, archivos),
          contenido: contenido.isEmpty ? '' : '$contenido\n',
        );
      case DestinoEntrada.hoy:
        final nota = c.abrirNotaDiaria();
        c.anadirAlFinal(nota.id, contenido);
      case DestinoEntrada.abierta:
        c.seleccionarNota(abierta!.id);
        c.anadirAlFinal(abierta.id, contenido);
    }
    _mensaje(
      t('Guardado en «{titulo}».', {'titulo': c.notaSeleccionada!.titulo}),
    );
  }

  /// Sin título, el del único archivo o la primera línea si es corta.
  String? _tituloDeEntrada(
    String titulo,
    String texto,
    List<ArchivoExterno> archivos,
  ) {
    if (titulo.isNotEmpty) return titulo;
    final linea = texto.split('\n').first.trim();
    if (linea.isNotEmpty) {
      return linea.length <= 80 && !linea.contains('://') ? linea : null;
    }
    if (archivos.length != 1) return null;
    final nombre = archivos.single.nombre;
    final punto = nombre.lastIndexOf('.');
    return punto > 0 ? nombre.substring(0, punto) : nombre;
  }
}
