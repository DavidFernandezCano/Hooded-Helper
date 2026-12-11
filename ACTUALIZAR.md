# Cómo publicar actualizaciones de Hooded Helper

Repositorio oficial: **https://github.com/DavidFernandezCano/Hooded-Helper** (público).
La raíz del repositorio es la carpeta del programa, y `manifest.txt` va en la raíz.

## Qué se actualiza solo y qué no
- El actualizador **solo** descarga archivos de `consejos/`, `data/`, `builds/` y `assets/` que estén en `manifest.txt`.
- **No toca nunca** `config.ini`, `mis_notas.txt`, `estado/`, `lib/`, los `.ahk` ni el `.exe`. Si cambias código,
  hay que publicar una release nueva con el zip y `SHA256SUMS.txt` (ver abajo): el programa se actualiza solo.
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

## Publicar una versión nueva del PROGRAMA (release con el exe)
Desde la v1.2 el programa se actualiza solo (`lib/AutoUpdate.ahk`, ajuste `[actualizacion] programa=auto`):
al arrancar, con el juego cerrado y solo con el `.exe` (nunca con el `.ahk`), mira la última release de GitHub,
descarga `HoodedHelper_v<versión>.zip`, comprueba la **firma** de `SHA256SUMS.txt` (`SHA256SUMS.txt.sig`, con la
clave pública que lleva dentro el programa, `lib/FirmaRelease.ahk`) y el SHA-256 del zip con `SHA256SUMS.txt` y, si
todo cuadra, se cierra, sustituye sus archivos (copia en `backup\programa_<versión vieja>_<fecha>\`, guarda 3) y se
vuelve a abrir. Nunca toca `config.ini`, `mis_notas*.txt`, `estado/`, `backup/` ni borra archivos (las builds del
usuario se quedan). Si algo falla, restaura la copia y vuelve a abrir la versión vieja; como mucho 3 intentos por
versión, y después solo avisa.

0. **Solo la primera vez: la clave de firma** (ver «Clave de firma de las releases» más abajo).
1. Sube la versión en `;@Ahk2Exe-SetVersion` de `HoodedHelper.ahk` (p. ej. `1.3.0`).
2. Compila en Windows: `set ZIPVER=1.3` y `tools\compilar.bat`. Genera `dist\HoodedHelper_v1.3.zip`,
   `dist\SHA256SUMS.txt` (`<sha256>  HoodedHelper_v1.3.zip`) **y `dist\SHA256SUMS.txt.sig`** (la firma: el .bat
   llama solo a `tools\firmar_release.ps1` si encuentra la clave privada; si no, avisa de que la release no se podrá
   autoinstalar). `tools/compilar.sh` no firma: después firma en Windows con
   `powershell -ExecutionPolicy Bypass -File tools\firmar_release.ps1`.
3. Crea la release en GitHub con el tag `1.3` (o `v1.3`; no borrador ni pre-release) y sube **los tres archivos**:
   ```
   gh release create 1.3 dist/HoodedHelper_v1.3.zip dist/SHA256SUMS.txt dist/SHA256SUMS.txt.sig --title "Hooded Helper 1.3" --notes "..."
   ```
   - El zip **tiene que llamarse** `HoodedHelper_v<tag>.zip` y el exe de dentro tener **esa misma versión**.
   - **Sin `SHA256SUMS.txt` o sin `SHA256SUMS.txt.sig`** (o con un hash o una firma que no cuadran) nadie se
     actualiza: solo queda anotado en `errores.txt`.
   - Si cambias el zip después de publicar, vuelve a generar, **firmar** y subir `SHA256SUMS.txt` y `SHA256SUMS.txt.sig`.
     No edites `SHA256SUMS.txt` a mano después de firmar: se firman sus bytes exactos (un CRLF o un espacio la rompen).
4. Los usuarios con `programa=avisar` (o ejecutando el `.ahk`) solo ven el aviso «hay versión nueva».

### Clave de firma de las releases
El SHA-256 solo prueba que el zip es el que dice `SHA256SUMS.txt`; la firma prueba que `SHA256SUMS.txt` lo has
publicado tú. Sin ella, quien robase la cuenta de GitHub podría subir un exe malicioso y todos los programas lo
instalarían solos. Esquema: RSA-3072, PKCS#1 v1.5, SHA-256 de los bytes de `SHA256SUMS.txt`.

- **Generarla (una sola vez, en tu PC):**
  ```
  powershell -ExecutionPolicy Bypass -File tools\generar_clave_firma.ps1 -EscribirEnRepo
  ```
  Guarda la clave **privada** en `%USERPROFILE%\.hooded-helper\clave_firma_privada.xml` (fuera del repo, carpeta solo
  para tu usuario; no la sobrescribe si ya existe salvo con `-Forzar`) y escribe la **pública** en
  `static CLAVE := "..."` de `lib/FirmaRelease.ahk` (sin `-EscribirEnRepo` imprime la línea para pegarla).
  Haz commit de `lib/FirmaRelease.ahk`. La primera release con la clave dentro se instala a mano o con la
  actualización sin firma de la versión anterior; a partir de ahí todas tienen que ir firmadas.
- **Copia de seguridad YA** de `clave_firma_privada.xml` (USB, gestor de contraseñas...). Nunca al repo ni a la
  release (`.gitignore` ya ignora `clave_firma_privada*.xml`).
- **Si se pierde:** los programas instalados solo aceptan firmas de esa clave. Genera otra con `-Forzar`
  (la vieja se renombra a `.old`), publica la release firmada con la nueva y avisa: los usuarios tendrán que
  **actualizar a mano una vez** (bajar el zip); desde ahí vuelven a actualizarse solos.
- **Si te la roban:** igual que si se pierde (clave nueva con `-Forzar`), y avisa de que no instalen releases
  sueltas hasta la nueva.
- `tools\firmar_release.ps1` comprueba que la clave privada corresponde a la `CLAVE` de `lib/FirmaRelease.ahk`
  (si no, falla) y avisa si allí sigue `PENDIENTE`.

## Ajuste en config.ini
```
[actualizacion]
url=https://raw.githubusercontent.com/DavidFernandezCano/Hooded-Helper/main
auto=1
programa=auto
```
`url` vacía desactiva las actualizaciones (también las del programa). `auto=1` comprueba al arrancar.
`programa=auto` instala sola la versión nueva del programa; `avisar` solo avisa; `no`, nada (Ajustes → Más → Programa). La URL termina en la rama (`main`)
y sin barra final. Si alguien pega la URL de `manifest.txt` entera, también funciona.

## Si algo sale mal
- Un archivo que no coincide con el manifest (por ejemplo, porque subiste el archivo pero no el manifest
  regenerado) cancela la actualización entera y los usuarios se quedan como estaban. Regenera el manifest y haz push.
- Para volver atrás en un PC, copia el contenido de `backup\<fecha>\` encima de la carpeta del programa.
