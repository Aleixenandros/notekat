"""Ejecuta una orden y la repite si falla por un corte de red al descargar
dependencias. Un error de compilación no se reintenta."""
import subprocess
import sys
import time

# Lo que escriben Flutter y Gradle cuando el fallo es del servidor de
# descargas: Maven Central responde a veces con un 429 a los ejecutores.
CORTES = (
    'error while downloading artifacts from the network',
    'Received status code 429',
    'Received status code 502',
    'Received status code 503',
    'Received status code 504',
)


def ejecutar(orden, intentos=3, espera=45, dormir=time.sleep, salida=None):
    """Código de salida del último intento."""
    salida = salida or sys.stdout
    for intento in range(1, intentos + 1):
        corte = False
        with subprocess.Popen(
            orden,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding='utf-8',
            errors='replace',
        ) as proceso:
            for linea in proceso.stdout:
                salida.write(linea)
                salida.flush()
                corte = corte or any(senal in linea for senal in CORTES)
        codigo = proceso.returncode
        if codigo == 0 or not corte or intento == intentos:
            return codigo
        pausa = espera * intento
        salida.write(
            f'::warning::Corte de red en el intento {intento} de {intentos}. '
            f'Se repite en {pausa} s.\n'
        )
        salida.flush()
        dormir(pausa)
    return 1


if __name__ == '__main__':
    if len(sys.argv) < 2:
        sys.exit('Uso: reintentar_red.py orden [argumentos…]')
    sys.exit(ejecutar(sys.argv[1:]))
