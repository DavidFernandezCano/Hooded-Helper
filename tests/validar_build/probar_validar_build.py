import json, copy, subprocess, sys, os
# Rutas relativas a este archivo: funciona igual en Windows y en Linux.
AQUI = os.path.dirname(os.path.abspath(__file__))
V = os.path.join(AQUI, '..', '..', 'tools', 'validar_build.py')
CASOS = os.path.join(AQUI, 'casos')
os.makedirs(CASOS, exist_ok=True)
try:
    sys.stdout.reconfigure(encoding='utf-8')   # en Windows la consola no es UTF-8 por defecto
except AttributeError:
    pass
ENTORNO = dict(os.environ, PYTHONIOENCODING='utf-8', PYTHONUTF8='1')
base = json.load(open(os.path.join(AQUI, 'ejemplo_guia_es.json'), encoding='utf-8'))
def m(f):
    d = copy.deepcopy(base); f(d); return d
casos = {
 # nombre: (doc o texto, código esperado, subcadenas esperadas en la salida)
 'valido': (base, 0, ['OK']),
 'formato': (m(lambda d: d.update(formato='otro')), 1, ['ERROR  formato']),
 'version_texto': (m(lambda d: d.update(version='1')), 1, ['ERROR  version']),
 'sin_build': (m(lambda d: d.pop('build')), 1, ['ERROR  build: falta']),
 'clase_asc': (m(lambda d: d['build'].update(clase='Invoker')), 1, ['build.clase', 'es una ascendencia']),
 'asc_otra_clase': (m(lambda d: d['build'].update(ascendencia='Lich')), 1, ['build.ascendencia', 'es de Witch']),
 'solape': (m(lambda d: d['tramos'][1].update(desde=12)), 1, ['ERROR  tramos[1].desde', 'solapa']),
 'hueco': (m(lambda d: d['tramos'][2].update(desde=28)), 1, ['ERROR  tramos[2].desde', 'hueco', '26-27']),
 'no_empieza_1': (m(lambda d: d['tramos'][0].update(desde=2)), 1, ['primer tramo debe empezar en 1']),
 'no_llega_100': (m(lambda d: d['tramos'][-1].update(hasta=90)), 1, ['tramos[5].hasta', 'terminar en 100']),
 'desde_mayor': (m(lambda d: d['tramos'][0].update(desde=13)), 1, ['tramos[0].hasta', 'menor que']),
 'desorden': (m(lambda d: d['tramos'].reverse()), 1, ['desordenados']),
 'falta_habilidad': (m(lambda d: d['tramos'][2]['gemas'][0].pop('habilidad')), 1, ['tramos[2].gemas[0].habilidad: falta']),
 'principal_texto': (m(lambda d: d['tramos'][0]['gemas'][0].update(principal='true')), 1, ['tramos[0].gemas[0].principal']),
 'desde_nivel_fuera': (m(lambda d: d['tramos'][0]['gemas'][1].update(desde_nivel=40)), 1, ['tramos[0].gemas[1].desde_nivel']),
 'nivel_101': (m(lambda d: d['tramos'][0]['bases'][0].update(nivel_objeto=101)), 1, ['tramos[0].bases[0].nivel_objeto', 'fuera de rango']),
 'nivel_comillas': (m(lambda d: d['tramos'][0]['bases'][0].update(nivel_personaje='10')), 1, ['tramos[0].bases[0].nivel_personaje', 'entero']),
 'hueco_malo': (m(lambda d: d['tramos'][0]['bases'][0].update(hueco='helmet')), 1, ["tramos[0].bases[0].hueco: 'helmet'"]),
 'tipo_malo': (m(lambda d: d['tramos'][0]['consejos'][0].update(tipo='haz')), 1, ['tramos[0].consejos[0].tipo']),
 'texto_largo': (m(lambda d: d['tramos'][0]['consejos'][0].update(texto='x'*111)), 1, ['111 caracteres']),
 'soporte_repetido': (m(lambda d: d['tramos'][0]['gemas'][0].update(soportes=['Rapid Attacks I','Rapid Attacks I'])), 1, ['soportes[1]', 'repetido']),
 'seis_soportes': (m(lambda d: d['tramos'][5]['gemas'][0]['soportes'].append('Cold Mastery')), 1, ['6 soportes']),
 'tramos_vacio': (m(lambda d: d.update(tramos=[])), 1, ['tramos: está vacía']),
 'tramos_objeto': (m(lambda d: d.update(tramos={})), 1, ['tramos: debe ser una lista']),
 'raiz_lista': ([base], 1, ['debe ser un objeto']),
 # avisos (no bloquean)
 'alias_desconocido': (m(lambda d: d['tramos'][0]['bases'][0]['stats'].append('dano_raro')), 0, ["aviso  tramos[0].bases[0].stats[2]: alias desconocido 'dano_raro'"]),
 'campo_extra': (m(lambda d: d['tramos'][0].update(zona='G1_1')), 0, ['aviso  tramos[0].zona: campo desconocido']),
 'zona_en_texto': (m(lambda d: d['tramos'][0]['consejos'][0].update(texto='Ve a G2_13 y coge el nodo')), 0, ['ID de zona']),
 'online': (m(lambda d: d['tramos'][0]['consejos'][0].update(texto='Compra en trade online')), 0, ['Instant Buyout']),
 'muchos_soportes_pronto': (m(lambda d: d['tramos'][0]['gemas'][0]['soportes'].extend(['Ice Bite I','Deep Freeze'])), 0, ['poco realista']),
 'soporte_en_dos': (m(lambda d: d['tramos'][0]['gemas'][1].update(soportes=['Concentrated Area'])), 0, ["también está en 'Falling Thunder'"]),
 'sin_principal': (m(lambda d: d['tramos'][0]['gemas'][0].pop('principal')), 0, ['ninguna habilidad tiene']),
 'base_fuera_tramo': (m(lambda d: d['tramos'][0]['bases'][0].update(nivel_personaje=30)), 0, ['30 fuera del tramo 1-12']),
}
textos = {
 'json_roto': ('{"formato": "hooded-helper-build", "version": 1,\n "build": {"nombre": "x",}\n}', 1, ['(json)', 'línea 2']),
 'con_prosa': ('Aquí tienes:\n```json\n' + json.dumps(base, ensure_ascii=False) + '\n```\nSuerte.', 0, ['fuera del JSON']),
 'clave_repetida': (json.dumps(base, ensure_ascii=False).replace('"version": 1,', '"version": 1, "version": 1,'), 0, ['clave repetida']),
 'nan': (json.dumps(base, ensure_ascii=False).replace('"nivel_objeto": 10', '"nivel_objeto": NaN'), 1, ['(json)']),
}
fallos = 0
for nombre, (doc, rc_esp, subs) in list(casos.items()) + list(textos.items()):
    ruta = os.path.join(CASOS, f'{nombre}.json')
    with open(ruta, 'w', encoding='utf-8') as f:
        f.write(doc if isinstance(doc, str) else json.dumps(doc, ensure_ascii=False, indent=1))
    r = subprocess.run([sys.executable, V, ruta], capture_output=True, text=True,
                       encoding='utf-8', errors='replace', env=ENTORNO)
    ok = r.returncode == rc_esp and all(s in r.stdout for s in subs)
    if not ok:
        fallos += 1
        print(f'FALLO {nombre}: rc={r.returncode} (esperado {rc_esp})\n{r.stdout}')
    else:
        print(f'ok    {nombre}')
print('fallos:', fallos)
sys.exit(1 if fallos else 0)
