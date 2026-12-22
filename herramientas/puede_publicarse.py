"""Decide si se puede publicar con lo que ha terminado: iOS puede faltar si no hubo máquina."""
import json
import sys

PLATAFORMAS = ('linux', 'windows', 'macos', 'android', 'ios', 'web')
PRUEBAS = 'Formato, análisis y pruebas'


def impedimentos(trabajos):
    """GitHub da por cancelado, no por fallido, lo que se queda sin máquina.

    Una compilación de iOS que falla de verdad sí impide publicar.
    """
    finales = {trabajo['name'].split(' / ')[-1]: trabajo['conclusion'] for trabajo in trabajos}
    motivos = []
    for nombre in (PRUEBAS, *(f'Compilar · {plataforma}' for plataforma in PLATAFORMAS)):
        final = finales.get(nombre)
        admitidos = ('success', 'cancelled') if nombre.endswith(' ios') else ('success',)
        if final not in admitidos:
            motivos.append(f'{nombre}: {final or "no consta"}')
    return motivos


if __name__ == '__main__':
    motivos = impedimentos(json.load(sys.stdin)['jobs'])
    if motivos:
        sys.exit('No se publica. ' + '; '.join(motivos))
    print('Se puede publicar.')
