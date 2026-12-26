"""Regresiones del contrato de publicación y de las actualizaciones MSI."""
from pathlib import Path
import io
import tarfile
import tempfile
import unittest
import uuid
import xml.etree.ElementTree as ET
import zipfile

from empaquetar import generar_msi
from verificar_paquetes import verificar


class DistribucionTest(unittest.TestCase):
    def test_un_portable_no_sustituye_a_los_instaladores(self):
        with tempfile.TemporaryDirectory() as temporal:
            carpeta = Path(temporal)
            with tarfile.open(carpeta / 'notekat-linux.tar.gz', 'w:gz') as archivo:
                datos = bytes(range(256)) * 40
                entrada = tarfile.TarInfo('notekat/notekat')
                entrada.size = len(datos)
                archivo.addfile(entrada, io.BytesIO(datos))
            # Evitar que el tamaño comprimido sea el motivo de rechazo.
            with (carpeta / 'notekat-linux.tar.gz').open('ab') as archivo:
                archivo.write(b'\0' * 1024)
            with self.assertRaisesRegex(ValueError, r'notekat_0.2.1_amd64.deb'):
                verificar(carpeta, 'linux', '0.2.1')

    def test_para_publicar_solo_puede_faltar_ios(self):
        with tempfile.TemporaryDirectory() as temporal:
            with self.assertRaisesRegex(ValueError, 'notekat-linux.tar.gz'):
                verificar(Path(temporal), 'todos', '0.2.1')
            with self.assertRaisesRegex(ValueError, 'notekat-ios-sin-firmar.zip'):
                verificar(Path(temporal), 'ios', '0.2.1')

    def test_rechaza_un_zip_renombrado_como_ejecutable_o_msi(self):
        with tempfile.TemporaryDirectory() as temporal:
            carpeta = Path(temporal)
            portable = carpeta / 'notekat-0.2.1-windows-x64_portable.exe'
            for nombre in [portable.name, 'notekat-0.2.1-windows-x64.msi']:
                with zipfile.ZipFile(carpeta / nombre, 'w') as archivo:
                    archivo.writestr('notekat.exe', b'MZ' + b'\0' * 2048)
            with self.assertRaisesRegex(ValueError, 'Formato incorrecto: .*_portable.exe'):
                verificar(carpeta, 'windows', '0.2.1')
            portable.write_bytes(b'MZ' + b'\0' * 2048)
            with self.assertRaisesRegex(ValueError, 'Formato incorrecto: .*msi'):
                verificar(carpeta, 'windows', '0.2.1')

    def test_msi_actualiza_el_producto_conservando_identidad_de_componentes(self):
        with tempfile.TemporaryDirectory() as temporal:
            carpeta = Path(temporal)
            origen = carpeta / 'binarios'
            (origen / 'data/acción & notas').mkdir(parents=True)
            (origen / 'notekat.exe').write_bytes(b'MZ')
            (origen / 'data/acción & notas/fuente.ttf').write_bytes(b'fuente')
            versiones = []
            for numero in ['0.2.1', '0.2.2']:
                destino = carpeta / f'{numero}.wxs'
                generar_msi(origen, numero, destino)
                versiones.append(ET.parse(destino))
            espacio = {'w': 'http://wixtoolset.org/schemas/v4/wxs'}
            anterior, nueva = [v.find('w:Package', espacio) for v in versiones]
            self.assertEqual(anterior.get('UpgradeCode'), nueva.get('UpgradeCode'))
            self.assertNotEqual(anterior.get('ProductCode'), nueva.get('ProductCode'))
            registro = {(v.get('Key'), v.get('Name')): v.get('Value')
                        for v in nueva.findall('.//w:RegistryValue', espacio)}
            self.assertIn((r'Software\Classes\.md\OpenWithProgids', 'Notekat.markdown'), registro)
            self.assertEqual(registro[(r'Software\Classes\notekat\shell\open\command', None)],
                             '"[INSTALLFOLDER]notekat.exe" "%1"')
            # Se ofrece para abrirlos; no se queda con los .md de otro programa.
            self.assertNotIn((r'Software\Classes\.md', None), registro)
            componentes = [{c.get('Id'): c.get('Guid') for c in v.findall('.//w:Component', espacio)}
                           for v in versiones]
            self.assertEqual(componentes[0], componentes[1])
            # El nuevo destino Program Files/Notekat necesita componentes propios,
            # aunque conserve UpgradeCode para sustituir la aplicación anterior.
            self.assertNotIn(
                str(uuid.uuid5(uuid.UUID(anterior.get('UpgradeCode')), 'archivo:data/acción & notas/fuente.ttf')),
                componentes[0].values(),
            )
            self.assertEqual(len(componentes[0]), 2)
            referencias = {c.get('Id') for c in nueva.findall('.//w:ComponentRef', espacio)}
            self.assertEqual(referencias, set(componentes[1]))
            self.assertEqual(nueva.find('.//w:Shortcut', espacio).get('Advertise'), 'yes')
            self.assertIsNotNone(nueva.find('w:MajorUpgrade', espacio))


if __name__ == '__main__':
    unittest.main()
