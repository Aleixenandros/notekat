"""iOS no frena la publicación por falta de máquina; lo demás, sí."""
import unittest

from puede_publicarse import PLATAFORMAS, PRUEBAS, impedimentos


def trabajos(**finales):
    lista = [{'name': f'validar-y-compilar / {PRUEBAS}', 'conclusion': finales.pop('pruebas', 'success')}]
    for plataforma in PLATAFORMAS:
        final = finales.get(plataforma, 'success')
        if final != 'no consta':
            lista.append({'name': f'validar-y-compilar / Compilar · {plataforma}', 'conclusion': final})
    # El propio trabajo de publicar aparece en la lista, todavía sin acabar.
    return [*lista, {'name': 'Publicar la versión', 'conclusion': None}]


class PuedePublicarseTest(unittest.TestCase):
    def test_con_todo_o_sin_maquina_para_ios_se_publica(self):
        self.assertEqual(impedimentos(trabajos()), [])
        self.assertEqual(impedimentos(trabajos(ios='cancelled')), [])

    def test_si_ios_no_compila_no_se_publica(self):
        self.assertEqual(impedimentos(trabajos(ios='failure')), ['Compilar · ios: failure'])

    def test_lo_demas_es_obligatorio(self):
        self.assertEqual(impedimentos(trabajos(macos='cancelled')), ['Compilar · macos: cancelled'])
        self.assertEqual(impedimentos(trabajos(web='no consta')), ['Compilar · web: no consta'])
        self.assertEqual(impedimentos(trabajos(pruebas='failure')), [f'{PRUEBAS}: failure'])


if __name__ == '__main__':
    unittest.main()
