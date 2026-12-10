#!/usr/bin/env python3
"""Preparación de la compilación de Hooded Helper (lo usa tools/compilar.sh; no hace falta llamarlo a mano).

Hace lo mismo que el preprocesador de Ahk2Exe, para poder compilar en Linux/Wine sin Ahk2Exe.exe:
  1. Une el script principal y todos sus #Include en un solo texto (UTF-8 sin BOM, CRLF), con la
     semántica de AHK v2: #Include = una sola vez por archivo, #IncludeAgain = siempre, *i = opcional,
     %A_ScriptDir% / %A_LineFile% / %A_AhkPath%, `#Include <Lib>`, `#Include Carpeta` (cambia la carpeta base).
     Quita los bloques ;@Ahk2Exe-IgnoreBegin ... ;@Ahk2Exe-IgnoreEnd y activa las líneas ;@Ahk2Exe-Keep.
  2. Lee las directivas ;@Ahk2Exe-Set* del script (o, si no tiene ninguna, de tools/ahk2exe_directivas.txt)
     y genera el recurso VS_VERSIONINFO (nombre, descripción, versión, empresa, copyright...).
  3. Escribe un "plan" para tools/compilar.ahk (que mete los recursos en el .exe con la API de Windows:
     BeginUpdateResource/UpdateResource/EndUpdateResource; funciona igual en Windows y en Wine).

Uso: compilar.py <script_principal.ahk> <carpeta_temporal> [--directivas archivo] [--icono archivo.ico]
         [--winpath]   (rutas del plan como Z:\\... para Wine)
Salida (stdout): líneas clave=valor (version=..., icono=..., plan=...).
"""
import argparse
import os
import re
import struct
import sys

DIRECTIVE_RE = re.compile(r"^\s*;@Ahk2Exe-(\w+)[ \t]*(.*?)\s*$", re.I)
INCLUDE_RE = re.compile(r"^\s*#Include(Again)?(?:[ \t]+|[ \t]*,[ \t]*)(.+?)\s*$", re.I)


class Preprocessor:
    def __init__(self, main_path, lib_dirs):
        self.main = os.path.abspath(main_path)
        self.script_dir = os.path.dirname(self.main)
        self.lib_dirs = lib_dirs
        self.included = set()
        self.directives = []      # (nombre, valor, archivo, línea)
        self.files = []

    def deref(self, s, cur_file):
        def rep(m):
            v = m.group(1).lower()
            if v == "a_scriptdir":
                return self.script_dir
            if v == "a_linefile":
                return cur_file
            if v == "a_ahkpath":
                return os.environ.get("AHK_EXE", "/home/claude/ahk/ahkbin/AutoHotkey64.exe")
            if v == "a_appdata" or v == "a_mydocuments":
                return m.group(0)
            raise SystemExit(f"compilar: variable no soportada en #Include: {m.group(0)} ({cur_file})")
        return re.sub(r"%(\w+)%", rep, s)

    @staticmethod
    def norm(p):
        p = p.replace("\\", "/")
        # "archivo.ahk/.." (A_LineFile\..) -> carpeta del archivo
        parts = []
        for seg in p.split("/"):
            if seg == "..":
                if parts:
                    parts.pop()
            elif seg in (".", ""):
                if not parts:
                    parts.append("")
            else:
                parts.append(seg)
        return "/".join(parts) or "/"

    def resolve(self, arg, cur_file, inc_dir):
        arg = arg.strip()
        optional = False
        if arg.lower().startswith("*i"):
            optional = True
            arg = arg[2:].strip()
        if len(arg) >= 2 and arg[0] == arg[-1] and arg[0] in "'\"":
            arg = arg[1:-1]
        # comentario al final de la línea
        arg = re.split(r"\s+;", arg, maxsplit=1)[0].strip()
        if arg.startswith("<") and arg.endswith(">"):
            name = arg[1:-1]
            if not name.lower().endswith(".ahk"):
                name += ".ahk"
            for d in self.lib_dirs:
                cand = os.path.join(d, name)
                if os.path.isfile(cand):
                    return cand, optional, False
            if optional:
                return None, optional, False
            raise SystemExit(f"compilar: no encuentro la librería {arg} ({cur_file})")
        path = self.deref(arg, cur_file)
        if not os.path.isabs(path.replace("\\", "/")):
            path = os.path.join(inc_dir, path)
        path = self.norm(path)
        if os.path.isdir(path):
            return path, optional, True
        if not os.path.isfile(path):
            if optional:
                return None, optional, False
            raise SystemExit(f"compilar: no existe el #Include {arg} -> {path} ({cur_file})")
        return path, optional, False

    def read(self, path):
        with open(path, "rb") as f:
            data = f.read()
        if data.startswith(b"\xef\xbb\xbf"):
            data = data[3:]
        return data.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n").split("\n")

    def process(self, path=None, inc_dir=None, again=False):
        path = os.path.abspath(path or self.main)
        key = os.path.normcase(os.path.realpath(path))
        if key in self.included and not again:
            return []
        self.included.add(key)
        self.files.append(path)
        inc_dir = inc_dir or self.script_dir
        out = []
        in_comment = False
        ignoring = False
        for n, line in enumerate(self.read(path), 1):
            s = line.strip()
            if in_comment:
                out.append(line)
                if s.endswith("*/") or s.startswith("*/"):
                    in_comment = False
                continue
            if s.startswith("/*"):
                in_comment = not (s.endswith("*/") and len(s) > 3)
                out.append(line)
                continue
            m = DIRECTIVE_RE.match(line)
            if m:
                name = m.group(1)
                low = name.lower()
                if low == "ignorebegin":
                    ignoring = True
                    continue
                if low == "ignoreend":
                    ignoring = False
                    continue
                if low == "keep" and not ignoring:
                    out.append(m.group(2))
                    continue
                if not ignoring:
                    self.directives.append((name, m.group(2), path, n))
                out.append(line)
                continue
            if ignoring:
                continue
            m = INCLUDE_RE.match(line)
            if m:
                target, optional, is_dir = self.resolve(m.group(2), path, inc_dir)
                if is_dir:
                    inc_dir = target
                    out.append("; [compilar] #Include carpeta " + target)
                    continue
                if target is None:
                    out.append("; [compilar] #Include *i no encontrado: " + m.group(2))
                    continue
                out.append("; [compilar] >>> " + os.path.relpath(target, self.script_dir))
                out.extend(self.process(target, inc_dir, again=bool(m.group(1))))
                continue
            out.append(line)
        return out


def read_directives_file(path):
    res = []
    if not path or not os.path.isfile(path):
        return res
    with open(path, encoding="utf-8-sig") as f:
        for n, line in enumerate(f, 1):
            m = DIRECTIVE_RE.match(line)
            if m:
                res.append((m.group(1), m.group(2), path, n))
    return res


def ver_tuple(v):
    nums = [int(x) for x in re.findall(r"\d+", v)[:4]]
    while len(nums) < 4:
        nums.append(0)
    return [n & 0xFFFF for n in nums]


def vs_node(key, value=b"", wtype=1, value_len=None, children=b""):
    k = (key + "\0").encode("utf-16-le")
    hdr_len = 6 + len(k)
    pad1 = (4 - hdr_len % 4) % 4
    body = k + b"\0" * pad1 + value
    pad2 = (4 - (6 + len(body)) % 4) % 4 if children else 0
    body += b"\0" * pad2 + children
    if value_len is None:
        value_len = len(value)
    total = 6 + len(body)
    node = struct.pack("<HHH", total, value_len, wtype) + body
    # alinear a 4 para el siguiente hermano
    node += b"\0" * ((4 - len(node) % 4) % 4)
    return node


def build_versioninfo(info):
    fv = ver_tuple(info.get("FileVersion", "1.0.0.0"))
    pv = ver_tuple(info.get("ProductVersion", info.get("FileVersion", "1.0.0.0")))
    ffi = struct.pack("<13I", 0xFEEF04BD, 0x00010000,
                      (fv[0] << 16) | fv[1], (fv[2] << 16) | fv[3],
                      (pv[0] << 16) | pv[1], (pv[2] << 16) | pv[3],
                      0x3F, 0, 0x00040004, 1, 0, 0, 0)
    strings = b""
    for k in ("CompanyName", "FileDescription", "FileVersion", "InternalName", "LegalCopyright",
              "OriginalFilename", "ProductName", "ProductVersion", "Comments"):
        if info.get(k):
            val = (info[k] + "\0").encode("utf-16-le")
            strings += vs_node(k, val, wtype=1, value_len=len(info[k]) + 1)
    table = vs_node("040904B0", children=strings)
    sfi = vs_node("StringFileInfo", children=table)
    var = vs_node("Translation", struct.pack("<HH", 0x0409, 0x04B0), wtype=0)
    vfi = vs_node("VarFileInfo", children=var)
    root = vs_node("VS_VERSION_INFO", ffi, wtype=0, children=sfi + vfi)
    return root


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("script")
    ap.add_argument("tmpdir")
    ap.add_argument("--directivas", default=None)
    ap.add_argument("--icono", default=None)
    ap.add_argument("--exe-name", default="HoodedHelper.exe")
    ap.add_argument("--winpath", action="store_true")
    a = ap.parse_args()

    script = os.path.abspath(a.script)
    sdir = os.path.dirname(script)
    lib_dirs = [os.path.join(sdir, "Lib"), os.path.join(sdir, "lib"),
                os.path.join(os.path.dirname(os.environ.get("AHK_EXE", "/home/claude/ahk/ahkbin/x")), "Lib")]
    pp = Preprocessor(script, lib_dirs)
    lines = pp.process()

    directives = pp.directives
    src_dir = "script"
    if not any(d[0].lower().startswith("set") for d in directives):
        directives = read_directives_file(a.directivas)
        src_dir = a.directivas or "(ninguna)"

    info = {}
    icon = a.icono
    ignored = []
    for name, val, f, n in directives:
        low = name.lower()
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] == '"':
            val = val[1:-1]
        if low == "setname":
            info["ProductName"] = val
            info["InternalName"] = val
        elif low == "setdescription":
            info["FileDescription"] = val
        elif low == "setversion":
            info["FileVersion"] = info["ProductVersion"] = val
        elif low == "setfileversion":
            info["FileVersion"] = val
        elif low == "setproductversion":
            info["ProductVersion"] = val
        elif low == "setcompanyname":
            info["CompanyName"] = val
        elif low == "setcopyright":
            info["LegalCopyright"] = val
        elif low == "setorigfilename":
            info["OriginalFilename"] = val
        elif low == "setproductname":
            info["ProductName"] = val
        elif low == "setinternalname":
            info["InternalName"] = val
        elif low in ("setmainicon",):
            if not icon and val:
                p = val.replace("\\", "/")
                icon = p if os.path.isabs(p) else os.path.join(sdir, p)
        elif low in ("base", "exename", "obey", "postexec", "addresource", "updatemanifest",
                     "consoleapp", "useresourcelang", "let", "cont", "nop", "debug"):
            ignored.append(f"{name} ({os.path.basename(f)}:{n})")
        else:
            ignored.append(f"{name} ({os.path.basename(f)}:{n})")
    info.setdefault("OriginalFilename", a.exe_name)
    info.setdefault("FileVersion", "1.0.0")
    info.setdefault("ProductVersion", info["FileVersion"])

    os.makedirs(a.tmpdir, exist_ok=True)
    merged = os.path.join(a.tmpdir, "script_unido.ahk")
    text = "\r\n".join(lines) + "\r\n"
    with open(merged, "wb") as f:
        f.write(text.encode("utf-8"))
    vblob = os.path.join(a.tmpdir, "versioninfo.bin")
    with open(vblob, "wb") as f:
        f.write(build_versioninfo(info))

    def wp(p):
        p = os.path.abspath(p)
        return ("Z:" + p.replace("/", "\\")) if a.winpath else p

    plan = os.path.join(a.tmpdir, "plan.txt")
    with open(plan, "w", encoding="utf-8", newline="\r\n") as f:
        f.write(f"script|{wp(merged)}\n")
        f.write(f"version|{wp(vblob)}\n")
        if icon:
            if not os.path.isfile(icon):
                raise SystemExit(f"compilar: no existe el icono {icon}")
            f.write(f"icon|{wp(icon)}\n")

    print(f"archivos={len(pp.files)}")
    print(f"lineas={len(lines)}")
    print(f"directivas={src_dir}")
    for k in sorted(info):
        print(f"info.{k}={info[k]}")
    print(f"icono={icon or ''}")
    if ignored:
        print("ignoradas=" + ", ".join(ignored))
    print(f"plan={plan}")


if __name__ == "__main__":
    main()
