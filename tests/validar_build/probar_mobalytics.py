"""Prueba de tools/mobalytics_a_json.py con la guía recortada tests/fixtures/mobalytics_shadow.html.

Convierte el fixture (es y en), pasa el validador estricto y comprueba lo que se saca de la guía.
"""
import json, os, subprocess, sys
AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.normpath(os.path.join(AQUI, '..', '..'))
CONV = os.path.join(RAIZ, 'tools', 'mobalytics_a_json.py')
VAL = os.path.join(RAIZ, 'tools', 'validar_build.py')
FIX = os.path.join(RAIZ, 'tests', 'fixtures', 'mobalytics_shadow.html')
CASOS = os.path.join(AQUI, 'casos')
os.makedirs(CASOS, exist_ok=True)
try:
    sys.stdout.reconfigure(encoding='utf-8')
except AttributeError:
    pass
ENTORNO = dict(os.environ, PYTHONIOENCODING='utf-8', PYTHONUTF8='1')
fallos = 0


def comprueba(nombre, cond, detalle=''):
    global fallos
    if cond:
        print(f'ok    {nombre}')
    else:
        fallos += 1
        print(f'FALLO {nombre} {detalle}')


def ejecuta(args):
    return subprocess.run([sys.executable] + args, capture_output=True, text=True, encoding='utf-8',
                          errors='replace', env=ENTORNO)


docs = {}
for idioma in ('es', 'en'):
    salida = os.path.join(CASOS, f'mobalytics_{idioma}.json')
    r = ejecuta([CONV, FIX, '--salida', salida, '--idioma', idioma])
    comprueba(f'convierte_{idioma}', r.returncode == 0 and os.path.isfile(salida), r.stdout + r.stderr)
    v = ejecuta([VAL, '--estricto', salida])
    comprueba(f'validador_estricto_{idioma}', v.returncode == 0 and ' 0 avisos' in v.stdout, v.stdout)
    docs[idioma] = json.load(open(salida, encoding='utf-8'))

d = docs['es']
b = d['build']
comprueba('metadatos', (b['clase'], b['ascendencia'], b['version_juego'], b['idioma']) ==
          ('Shadow', 'Assassin', '1.0', 'es'), b)
comprueba('fuente_canonica', b['fuente'] == 'https://mobalytics.gg/poe-2/builds/shadow-daggers-league-starter', b['fuente'])
comprueba('autor', b['autor'] == 'GuyThatDies (mobalytics.gg)', b['autor'])
rangos = [(t['desde'], t['hasta']) for t in d['tramos']]
comprueba('tramos_1_100', rangos == [(1, 5), (6, 13), (14, 19), (20, 51), (52, 100)], rangos)
todas = [(t, g) for t in d['tramos'] for g in t['gemas']]
comprueba('principal_viper_strike', all([g['habilidad'] for g in t['gemas'] if g.get('principal')] == ['Viper Strike']
                                        for t in d['tramos']))
comprueba('max_6_habilidades', all(len(t['gemas']) <= 6 for t in d['tramos']))
hot = [t['desde'] for t, g in todas if g['habilidad'] == 'Herald of Thunder']
comprueba('espiritu_solo_donde_aparece', hot == [6], hot)
hot_g = next(g for t, g in todas if g['habilidad'] == 'Herald of Thunder')
comprueba('herald_desde_10', hot_g['desde_nivel'] == 10 and 'Concentrated Area' not in hot_g['soportes'], hot_g)
niv = {g['habilidad']: g['desde_nivel'] for t, g in todas}
comprueba('desde_nivel_por_nivel_de_gema', (niv['Blade of Night'], niv['Pestilent Volley'],
                                            niv['Whispers of the Damned'], niv['Shroud']) == (6, 6, 14, 1), niv)
comprueba('nombres_soportes', any('Brutality I' in g['soportes'] for t, g in todas) and
          any('Escalating Poison' in g['soportes'] for t, g in todas))
unico = all(len({s for g in t['gemas'] for s in g['soportes']}) == sum(len(g['soportes']) for g in t['gemas'])
            for t in d['tramos'])
comprueba('soporte_en_una_habilidad', unico)
vs1 = d['tramos'][0]['gemas'][0]
comprueba('nota_origen', vs1['nota'].startswith('La da: Renly') and 'Escalating Poison: The Mud Burrow' in vs1['nota'],
          vs1['nota'])
wotd = next(g for g in d['tramos'][3]['gemas'] if g['habilidad'] == 'Whispers of the Damned')
comprueba('nota_soporte_repetido', 'Magnified Area I va en Blade of Night' in wotd['nota'], wotd)
pas = [p['nombre'] for t in d['tramos'] for p in t['pasivas']]
comprueba('notables', pas == ['Flow Like Water', 'Essence of the Storm', 'Concussive Attack', 'Mystic Stance'], pas)
ms = next(p for t in d['tramos'] for p in t['pasivas'] if p['nombre'] == 'Mystic Stance')
comprueba('notable_set_armas', 'set de armas 1' in ms['nota'], ms)
con = {(t['desde'], c['texto']) for t in d['tramos'] for c in t['consejos']}
comprueba('orden_mejora', (1, 'Mejora gemas en este orden: Viper Strike > Blade of Night > Ethereal Knives.') in con)
comprueba('regex_tienda', any('Regex de tienda' in c and 'dagger|mov' in c for _, c in con))
comprueba('ascendencia', any(t == 20 and "1ª ascendencia (Assassin): Prospero's Blade" in c for t, c in con), con)
comprueba('rotacion_jefes', any(c.startswith('Jefes: Blade of Night > Shroud > Ethereal Knives x2-3') for _, c in con))
comprueba('importantes_1_2', all(1 <= sum(c['importante'] for c in t['consejos']) <= 2 for t in d['tramos']))
bases = [(t['desde'], x['hueco'], x['base']) for t in d['tramos'] for x in t['bases']]
comprueba('dagas', [x[2] for x in bases if x[1] == 'arma'] ==
          ['Glass Shank', 'Crone Knife', 'Simple Dagger', 'Skinning Knife', 'Obsidian Dagger', 'Kris Knife'], bases)
comprueba('max_4_bases', all(len(t['bases']) <= 4 for t in d['tramos']))
fin = {x['hueco']: x['base'] for x in d['equipo_final']}
comprueba('equipo_final', fin.get('arma') == 'Kris Knife' and fin.get('botas') == 'Steelpoint Shoes', fin)
comprueba('ingles_sin_espanol', not any('Mejora' in c['texto'] or 'Jefes' in c['texto']
                                        for t in docs['en']['tramos'] for c in t['consejos']))

# Utilidades
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(RAIZ, 'tools'))
import mobalytics_a_json as m
comprueba('slug_a_nombre', (m.nombre_de_slug('brutality-i', {}), m.nombre_de_slug('escalating-poison', {}),
                            m.nombre_de_slug('herald-of-thunder', {})) ==
          ('Brutality I', 'Escalating Poison', 'Herald of Thunder'))
comprueba('rango_variante', [m.rango_variante(x) for x in ('Level 1-13 (Act 1)', 'Level 52+ (Act 5/6)', 'Endgame')] ==
          [(1, 13), (52, 100), (None, None)])
comprueba('nombre_archivo', m.nombre_archivo(d) == 'Shadow_Daggers_League_Starter')

# Entrada sin datos: mensaje claro y código distinto de 0
malo = os.path.join(CASOS, 'mobalytics_sin_estado.html')
with open(malo, 'w', encoding='utf-8') as f:
    f.write('<html><head><title>Just a moment...</title></head><body></body></html>')
r = ejecuta([CONV, malo, '--salida', '-'])
comprueba('sin_estado', r.returncode != 0 and '__PRELOADED_STATE__' in (r.stdout + r.stderr), r.stdout + r.stderr)

print('fallos:', fallos)
sys.exit(1 if fallos else 0)
