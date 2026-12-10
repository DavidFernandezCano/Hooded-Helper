#!/usr/bin/env python3
"""Genera tests/fixtures/Client_ejemplo.txt: un Client.txt sintético de PoE2 para las pruebas.

Sustituye al log real (FullCampaign.txt) que se usaba bajo Wine y que no está en el repo.
Simula un Monk (Invoker) desde el nivel 1 hasta el 30, actos 1 y 2, con el formato real del log:
niveles, áreas, escenas, muertes, bonus, puntos de pasiva, pasivas asignadas, AFK y algo de chat.

Las líneas «==== trozoN ====» marcan dónde se corta el log en la prueba de integración
(tests/integracion.ps1): lo anterior al primer marcador ya está en Client.txt al arrancar y cada
trozo se va añadiendo mientras el programa corre. El analizador ignora esas líneas (no llevan prefijo).

Uso: python tests/fixtures/generar_log_ejemplo.py   (reescribe Client_ejemplo.txt a su lado)
"""
import os
import random
from datetime import datetime, timedelta

PJ = "DavidMonk"
random.seed(2026)
t = datetime(2026, 12, 11, 20, 0, 0)
tick = 1000000
lineas = []


def prefijo(nivel="INFO"):
    global t, tick
    t += timedelta(seconds=random.randint(3, 40))
    tick += random.randint(3000, 40000)
    return f"{t:%Y/%m/%d %H:%M:%S} {tick} {random.randint(0x1000000, 0xfffffff):x} [{nivel} Client 4242]"


def msg(texto, nivel="INFO"):
    lineas.append(f"{prefijo(nivel)} {texto}")


def area(area_id, nivel, escena, seed=None):
    msg(f'Generating level {nivel} area "{area_id}" with seed {seed if seed is not None else random.randint(2, 4_000_000_000)}', "DEBUG")
    msg(f"[SCENE] Set Source [{escena}]")


def ciudad(area_id, nivel, escena):
    area(area_id, nivel, escena, seed=1)


def sube(nivel, clase="Monk"):
    msg(f": {PJ} ({clase}) is now level {nivel}")


def pasiva(n, nombre, quitar=False, id_=None):
    # formato real: "Successfully allocated passive skill id: melee17, name: Melee Damage" (cliente en inglés)
    accion = "unallocated" if quitar else "allocated"
    msg(f"Successfully {accion} passive skill id: {id_ or f'nodo_{n}'}, name: {nombre}", "DEBUG")


def marca(n):
    lineas.append(f"==== trozo{n} ====")


# ------------------------------------------------------------------ arranque y acto 1
lineas.append(f"{t:%Y/%m/%d %H:%M:%S} ***** LOG FILE OPENING *****")
msg("[ENGINE] Init", "DEBUG")
area("G1_1", 1, "The Riverbank")
msg("[SCENE] Set Source [(null)]")
sube(2)
sube(3)
ciudad("G1_town", 15, "Clearfell Encampment")
area("G1_2", 2, "Clearfell")
msg(f": {PJ} has received +10% to [Resistances|Cold Resistance].")
sube(4)
area("G1_3", 3, "Mud Burrow")
sube(5)
pasiva(101, "Unbroken")
area("G1_4", 4, "The Grelwood")
sube(6)
msg(f": {PJ} has been slain.")
ciudad("G1_town", 15, "Clearfell Encampment")
area("G1_4", 4, "The Grelwood")
area("G1_5", 5, "The Red Vale")
sube(7)
area("G1_6", 6, "The Grim Tangle")
sube(8)
area("G1_7", 7, "Cemetery of the Eternals")
sube(9)
area("G1_8", 8, "Mausoleum of the Praetor")
area("G1_9", 9, "Tomb of the Consort")
sube(10)
area("G1_11", 10, "Hunting Grounds")
msg(": You have received 2 Passive Skill Points.")
msg(": You have received 2 Weapon Set Passive Skill Points.")
sube(11)
area("G1_12", 11, "Freythorn")
msg(f": {PJ} has received +30 to [Spirit|Spirit].")
sube(12)
area("G1_13_1", 12, "Ogham Farmlands")
msg(": You have received 2 Passive Skill Points.")
sube(13)
msg("#Global: Exile_Chat: Foo has been slain.")    # chat: no debe contar como muerte
area("G1_13_2", 13, "Ogham Village")
area("G1_14", 14, "The Manor Ramparts")
sube(14)
area("G1_15", 15, "Ogham Manor")
sube(15)
msg(f": {PJ} has received +20 to maximum Life.")
msg(": AFK mode is now ON. Autoreply \"This player is AFK.\"")
msg(": AFK mode is now OFF.")
# ------------------------------------------------------------------ acto 2
ciudad("G2_town", 32, "The Ardura Caravan")
area("G2_1", 16, "Vastiri Outskirts")
sube(16)
area("G2_10_1", 17, "Mawdun Quarry")
sube(17)
area("G2_10_2", 18, "Mawdun Mine")
sube(18)
area("G2_2", 19, "Traitor's Passage")
sube(19)
pasiva(102, "Ice Breaker")
pasiva(104, "Thin Ice", id_="cold_notable4")          # pasiva clave de la build de ejemplo (tramo 13-25)
pasiva(105, "Melee Damage", id_="melee17")
pasiva(105, "Melee Damage", quitar=True, id_="melee17")  # respec: deja de estar asignada
area("G2_3", 20, "The Halani Gates")
sube(20)
area("G2_4_1", 21, "Keth")
msg(": You have received 2 Passive Skill Points.")
sube(21)
area("G2_4_2", 22, "The Lost City")
area("G2_4_3", 23, "Buried Shrines")
sube(22)
area("G2_6", 24, "Valley of the Titans")
sube(23)
area("G2_7", 25, "The Titan Grotto")
sube(24)
msg(f": {PJ} has been slain.")
ciudad("G2_town", 32, "The Ardura Caravan")
area("G2_5_1", 26, "Mastodon Badlands")
sube(25, "Invoker")
area("G2_5_2", 27, "The Bone Pits")
sube(26, "Invoker")
area("G2_X_Desconocida", 27, "Zona Nueva De Prueba")     # zona que no está en zonas.txt
sube(27, "Invoker")
ciudad("G2_town", 32, "The Ardura Caravan")
marca(1)
# ------------------------------------------------------------------ trozo 1: llega a Deshar
area("G2_8", 28, "Deshar")
msg(": You have received 2 Passive Skill Points.")
pasiva(103, "Flow Like Water")
pasiva(106, "Glaciation", id_="cold_notable9")       # pasiva clave del tramo 26-40: aviso en directo
marca(2)
# ------------------------------------------------------------------ trozo 2: Path of Mourning y Spires
area("G2_9_1", 29, "Path of Mourning")
sube(28, "Invoker")
msg(f": {PJ} has been slain.")
area("G2_9_1", 29, "Path of Mourning")
area("G2_9_2", 30, "The Spires of Deshar")
marca(3)
# ------------------------------------------------------------------ trozo 3: resistencia al rayo, nivel 30 y ciudad
msg(f": {PJ} has received +10% to [Resistances|Lightning Resistance].")
sube(29, "Invoker")
area("G2_12_1", 31, "The Dreadnought")
sube(30, "Invoker")
ciudad("G2_town", 32, "The Ardura Caravan")

salida = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Client_ejemplo.txt")
with open(salida, "w", encoding="utf-8", newline="\r\n") as f:
    f.write("\n".join(lineas) + "\n")
print(f"{salida}: {len(lineas)} líneas")
