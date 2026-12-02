"""Los cortes de red se reintentan; los errores de compilación, no."""
from pathlib import Path
import io
import sys
import tempfile
import unittest

from reintentar_red import ejecutar

# Falla con el mensaje dado hasta el intento indicado y después termina bien.
GUION = '''
import sys
from pathlib import Path
cuenta = Path(sys.argv[1])
intento = int(cuenta.read_text() or 0) + 1 if cuenta.exists() else 1
cuenta.write_text(str(intento))
print(f'intento {intento}')
if intento <= int(sys.argv[2]):
    print(sys.argv[3])
    sys.exit(7)
print('compilado')
'''


class ReintentarRedTest(unittest.TestCase):
    def lanzar(self, fallos, mensaje, **opciones):
        with tempfile.TemporaryDirectory() as temporal:
            cuenta = Path(temporal) / 'cuenta'
            salida = io.StringIO()
            pausas = []
            codigo = ejecutar(
                [sys.executable, '-c', GUION, str(cuenta), str(fallos), mensaje],
                dormir=pausas.append,
                salida=salida,
                **opciones,
            )
            return codigo, int(cuenta.read_text()), pausas, salida.getvalue()

    def test_una_orden_correcta_se_ejecuta_una_vez(self):
        codigo, intentos, pausas, salida = self.lanzar(0, '')
        self.assertEqual((codigo, intentos, pausas), (0, 1, []))
        self.assertIn('compilado', salida)

    def test_un_corte_de_red_se_reintenta_con_esperas_crecientes(self):
        corte = ("> Could not GET 'https://repo.maven.apache.org/…'. "
                 'Received status code 429 from server: Too Many Requests')
        codigo, intentos, pausas, salida = self.lanzar(2, corte)
        self.assertEqual((codigo, intentos, pausas), (0, 3, [45, 90]))
        self.assertIn('::warning::Corte de red en el intento 1 de 3', salida)

    def test_el_aviso_de_flutter_tambien_cuenta_como_corte(self):
        corte = '[!] Gradle threw an error while downloading artifacts from the network.'
        codigo, intentos, _, _ = self.lanzar(1, corte)
        self.assertEqual((codigo, intentos), (0, 2))

    def test_un_error_de_compilacion_no_se_reintenta(self):
        codigo, intentos, pausas, salida = self.lanzar(
            5, "lib/main.dart:3:1: Error: Expected ';' after this.")
        self.assertEqual((codigo, intentos, pausas), (7, 1, []))
        self.assertNotIn('::warning::', salida)

    def test_si_el_corte_persiste_devuelve_el_fallo(self):
        codigo, intentos, pausas, _ = self.lanzar(
            9, 'Received status code 503 from server', intentos=2, espera=1)
        self.assertEqual((codigo, intentos, pausas), (7, 2, [1]))


if __name__ == '__main__':
    unittest.main()
