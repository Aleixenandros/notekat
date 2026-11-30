"""Genera la portada y la política de privacidad públicas en la carpeta indicada."""
from pathlib import Path
import html
import re
import shutil
import sys

RAIZ = Path(__file__).resolve().parent.parent


def en_linea(texto):
    texto = html.escape(texto, quote=False)
    texto = re.sub(r'`([^`]+)`', r'<code>\1</code>', texto)
    texto = re.sub(r'\*\*([^*]+)\*\*', r'<strong>\1</strong>', texto)
    texto = re.sub(r'\[([^\]]+)\]\((https://[^)\s]+)\)', r'<a href="\2">\1</a>', texto)
    return re.sub(r'\b([\w.]+@[\w.]+\.\w+)\b', r'<a href="mailto:\1">\1</a>', texto)


def markdown(fuente):
    """Lo que usa PRIVACIDAD.md: títulos, párrafos y listas de una línea."""
    salida, lista = [], False
    for linea in fuente.splitlines():
        elemento = linea.startswith('- ')
        if lista != elemento:
            salida.append('<ul>' if elemento else '</ul>')
            lista = elemento
        titulo = re.match(r'(#{1,3}) (.+)', linea)
        if elemento:
            salida.append(f'<li>{en_linea(linea[2:])}</li>')
        elif titulo:
            nivel = len(titulo[1])
            salida.append(f'<h{nivel}>{en_linea(titulo[2])}</h{nivel}>')
        elif linea.strip():
            salida.append(f'<p>{en_linea(linea)}</p>')
    if lista:
        salida.append('</ul>')
    return '\n'.join(salida)


def pagina(**valores):
    plantilla = (RAIZ / 'sitio/plantilla.html').read_text(encoding='utf-8')
    return re.sub(r'\{\{(\w+)\}\}', lambda m: valores[m[1]], plantilla)


def generar(destino):
    (destino / 'privacidad').mkdir(parents=True, exist_ok=True)
    (destino / 'capturas').mkdir(exist_ok=True)
    (destino / 'index.html').write_text(pagina(
        titulo='Notekat: notas Markdown en tu dispositivo',
        descripcion='Notas Markdown con carpetas, enlaces, tareas y sincronización opcional con Google Drive, WebDAV o tu NAS.',
        raiz='./', clase='portada',
        contenido=(RAIZ / 'sitio/portada.html').read_text(encoding='utf-8'),
    ), encoding='utf-8')
    (destino / 'privacidad/index.html').write_text(pagina(
        titulo='Política de privacidad de Notekat',
        descripcion='Qué datos maneja Notekat y adónde se envían.',
        raiz='../', clase='texto',
        contenido=markdown((RAIZ / 'PRIVACIDAD.md').read_text(encoding='utf-8')),
    ), encoding='utf-8')
    for origen, nombre in (
        ('sitio/estilo.css', 'estilo.css'),
        ('recursos/fuentes/Inter.ttf', 'Inter.ttf'),
        ('web/apple-touch-icon.png', 'icono.png'),
        ('web/favicon.ico', 'favicon.ico'),
        ('documentacion/capturas/escritorio-lectura.png', 'capturas/escritorio-lectura.png'),
        ('documentacion/capturas/escritorio-dividir.png', 'capturas/escritorio-dividir.png'),
    ):
        shutil.copy2(RAIZ / origen, destino / nombre)


if __name__ == '__main__':
    generar(Path(sys.argv[1]))
