# Cómo publicar actualizaciones de Hooded Helper

Repositorio oficial: **https://github.com/DavidFernandezCano/Hooded-Helper** (público).
La raíz del repositorio es la carpeta del programa, y `manifest.txt` va en la raíz.

## Qué se actualiza solo y qué no
- El actualizador **solo** descarga archivos de `consejos/`, `data/`, `builds/` y `assets/` que estén en `manifest.txt`.
- **No toca nunca** `config.ini`, `mis_notas.txt`, `estado/`, `lib/`, los `.ahk` ni el `.exe`. Si cambias código,
  hay que publicar un zip nuevo (tools/compilar.sh).
- Tampoco borra archivos locales que ya no estén en el manifest.
- Antes de sustituir nada comprueba el tamaño y el SHA-256 de cada archivo. Si uno no coincide, cancela sin
  cambiar nada. Lo que sustituye lo copia antes en `backup\AAAAMMDD_HHMMSS\` (guarda las 5 últimas copias).

## Estructura del repositorio
```
Hooded-Helper/            (raíz del repositorio = carpeta del programa)
  manifest.txt            <- lo genera tools/generar_manifest.py
  consejos/  data/  builds/  assets/
  HoodedHelper.ahk  lib/  LEEME.md ...   (pueden estar en el repo, pero el actualizador no los descarga)
```
Pon en `.gitignore` lo personal: `config.ini`, `mis_notas.txt`, `estado/`, `backup/`, `errores.txt`,
`zonas_desconocidas.txt`, `frases_desconocidas.txt`. Si quieres un `config.ini` de ejemplo en el repo,
que sea el de por defecto, sin tu ruta de Client.txt.

## Publicar una actualización
1. Edita los archivos de `consejos/`, `data/`, `builds/` o `assets/`.
2. Genera el manifest (desde la carpeta de desarrollo, que contiene `tools/`):
   ```
   python3 tools/generar_manifest.py <carpeta_del_repo> --version 2026.12.11-1 --notas "Actos 5 y 6 de la 1.0"
   ```
   - Sin `--version` usa la fecha de hoy (`AAAA.MM.DD-1`, `-2` si ya publicaste hoy, etc.).
   - Con `--version` también escribe `data/version.txt` en esa carpeta (así el próximo zip sale con esa versión).
   - La versión **tiene que ser mayor** que la anterior; si no, los usuarios no verán la actualización.
   - Lee los `AVISO:` que imprime: son archivos que deja fuera (extensión no permitida, ocultos, ...).
3. Sube los cambios **y el manifest en el mismo commit**:
   ```
   git add -A
   git commit -m "Consejos 2026.12.11-1: actos 5 y 6"
   git push origin main
   ```
4. Comprueba que se ve el manifest nuevo:
   https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main/manifest.txt
   (GitHub puede tardar hasta unos 5 minutos en servir la versión nueva).

## Ajuste en config.ini
```
[actualizacion]
url=https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main
auto=1
```
`url` vacía desactiva las actualizaciones. `auto=1` comprueba al arrancar. La URL termina en la rama (`main`)
y sin barra final. Si alguien pega la URL de `manifest.txt` entera, también funciona.

## Si algo sale mal
- Un archivo que no coincide con el manifest (por ejemplo, porque subiste el archivo pero no el manifest
  regenerado) cancela la actualización entera y los usuarios se quedan como estaban. Regenera el manifest y haz push.
- Para volver atrás en un PC, copia el contenido de `backup\<fecha>\` encima de la carpeta del programa.
