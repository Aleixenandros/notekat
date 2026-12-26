part of '../pantalla_espacio.dart';

/// Importar notas Markdown, archivos soltados y carpetas.
extension _ImportacionPantalla on _EstadoPantallaEspacio {
  Future<void> _importarMarkdown() async {
    if (_operacionArchivo) return;
    _actualizar(() => _operacionArchivo = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['md', 'markdown', 'txt'],
        dialogTitle: t('Importar notas Markdown'),
      );
      await _importar([
        for (final file in files)
          (nombre: file.name, carpeta: '', leer: file.readAsBytes),
      ]);
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) _actualizar(() => _operacionArchivo = false);
    }
  }

  Future<void> _importarSoltados(
    List<ArchivoSoltado> archivos, {
    required List<ArchivoSoltado> adjuntos,
    required int descartados,
  }) async {
    if (_operacionArchivo) return;
    _actualizar(() => _operacionArchivo = true);
    try {
      if (archivos.isNotEmpty) await _importar(archivos);
      if (adjuntos.isNotEmpty) await _notaConAdjuntos(adjuntos);
      if (archivos.isEmpty && adjuntos.isEmpty && descartados > 0) {
        _mensaje(t('Solo se importan archivos .md, .markdown y .txt.'));
      }
    } on FormatException catch (error) {
      _mensaje(error.message);
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) _actualizar(() => _operacionArchivo = false);
    }
  }

  /// Lee todo antes de tocar la bóveda y lo importa de una vez: un archivo
  /// que falla se omite y se avisa, sin perder el resto.
  Future<PlanImportacion?> _importar(List<ArchivoSoltado> archivos) async {
    final lote = await leerLote([
      for (final archivo in archivos)
        (
          ruta: RutaCarpeta.unir(archivo.carpeta, archivo.nombre),
          tamano: null,
          leer: archivo.leer,
        ),
    ]);
    if (!mounted) return null;
    final plan = c.importarNotasEnLote(lote);
    _avisarImportacion(plan);
    return plan;
  }

  /// Los archivos que no son notas entran en una nota nueva que los adjunta,
  /// en la carpeta abierta. Se lee todo antes: si uno no cabe, no se crea nada.
  Future<void> _notaConAdjuntos(List<ArchivoSoltado> archivos) async {
    final lote = LoteAdjuntos(c.adjuntos);
    for (final archivo in archivos) {
      lote.anadir(archivo.nombre, await archivo.leer());
    }
    if (!mounted) return;
    c.registrarAdjuntos(lote.nuevos);
    final unico = archivos.length == 1 ? archivos.single.nombre : null;
    final punto = unico?.lastIndexOf('.') ?? -1;
    final nota = c.crearNota(
      titulo: unico == null || punto <= 0 ? unico : unico.substring(0, punto),
      contenido: '${lote.nuevos.map((a) => a.markdown).join('\n\n')}\n',
    );
    _mensaje(
      t('Nota «{titulo}» creada con {cantidad} adjuntos.', {
        'titulo': nota.titulo,
        'cantidad': lote.nuevos.length,
      }),
    );
  }

  // --- Importar una carpeta ---

  /// Una carpeta en escritorio y móvil; en la web, que no deja elegirlas, un
  /// ZIP con ella. Antes de importar se enseña lo que va a entrar.
  Future<void> _importarCarpeta() async {
    if (_operacionArchivo) return;
    _actualizar(() => _operacionArchivo = true);
    LoteImportacion? lote;
    try {
      final List<ArchivoOrigen> archivos;
      if (puedeImportarCarpeta) {
        final ruta = await seleccionarCarpeta(titulo: t('Importar carpeta'));
        if (ruta == null) return;
        archivos = await archivosDeCarpeta(ruta);
      } else {
        final elegidos = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['zip'],
          dialogTitle: t('Importar carpeta (ZIP)'),
        );
        final zip = elegidos.firstOrNull;
        if (zip == null) return;
        archivos = archivosDeZip(await zip.readAsBytes(), zip.name);
      }
      lote = await leerLote(archivos);
    } on CarpetaDemasiadoGrande {
      _mensaje(t('La carpeta tiene demasiados archivos.'));
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) _actualizar(() => _operacionArchivo = false);
    }
    if (lote == null || !mounted) return;
    if (lote.textos.isEmpty) {
      _mensaje(t('No hay notas Markdown en la carpeta.'));
      return;
    }
    final plan = c.planificarImportacion(lote);
    final confirmada = await mostrarVistaPreviaImportacion(context, plan);
    if (confirmada != true || !mounted) return;
    try {
      // El destino es el que se ha enseñado, aunque cambie el filtro.
      _avisarImportacion(c.importarNotasEnLote(lote, dentroDe: plan.destino));
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    }
  }

  /// Cuántas han entrado y qué se ha quedado fuera o se ha convertido.
  void _avisarImportacion(PlanImportacion plan) {
    if (!mounted) return;
    final partes = [
      if (plan.nuevas.isNotEmpty)
        t('{cantidad} notas importadas.', {'cantidad': plan.nuevas.length}),
      if (plan.repetidas.isNotEmpty)
        t('{cantidad} ya estaban importadas.', {
          'cantidad': plan.repetidas.length,
        }),
      if (plan.convertidos.isNotEmpty)
        t('{cantidad} convertidas a UTF-8.', {
          'cantidad': plan.convertidos.length,
        }),
      if (plan.omitidos.isNotEmpty)
        t('{cantidad} archivos omitidos.', {'cantidad': plan.omitidos.length}),
    ];
    if (partes.isEmpty) return;
    final detalles =
        plan.omitidos.isNotEmpty ||
        plan.convertidos.isNotEmpty ||
        plan.renombradas.isNotEmpty;
    mostrarAviso(
      context,
      partes.join(' '),
      accion: detalles
          ? SnackBarAction(
              label: t('Ver'),
              onPressed: () =>
                  mostrarVistaPreviaImportacion(context, plan, informe: true),
            )
          : null,
    );
  }
}
