#!/usr/bin/env python3
"""Cambia el estilo (tileset) de niveles ya hechos sin tocar por dónde se pisa.

    python3 tools/restyle_levels.py 07_el_nucleo=fabrica 14_cintas_gemelas=rp2 09_prensa_hidraulica=fabrica:bloques

Estilos: base | fabrica | tech | rp1 | rp2 (los del generador). Con ":bloques"
el fondo se deja como está. Llama a tools/build_levels.gd en modo --restyle,
que repinta el nivel en una copia provisional, y traslada al nivel de verdad
solo lo que cambia: los tiles de las capas repintadas, su tileset y el paño de
fondo. El resto de la escena (enemigos, uid, ajustes a mano) no se toca.

Variable de entorno GODOT: ruta del ejecutable de Godot (por defecto "godot").
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TILESET = "res://levels/tileset_niveles.tres"
NODE = re.compile(r'^\[node name="([^"]+)"[^\n]*\]\n(?:(?!\[)[^\n]*\n)*', re.M)


def nodes(text):
    """nombre (o ruta bajo la raíz) -> coincidencia del bloque del nodo."""
    found = {}
    for match in NODE.finditer(text):
        parent = re.search(r' parent="([^"]+)"', match.group(0).split("\n", 1)[0])
        name = match.group(1)
        if parent and parent.group(1) != ".":
            name = parent.group(1) + "/" + name
        found[name] = match
    return found


def prop(block, key):
    line = re.search(r"^%s = [^\n]*\n" % re.escape(key), block, re.M)
    return line.group(0) if line else None


def set_prop(block, key, line):
    if line is None:
        return block
    if prop(block, key) is not None:
        return re.sub(r"^%s = [^\n]*\n" % re.escape(key), lambda _m: line, block, count=1, flags=re.M)
    header, rest = block.split("\n", 1)
    return header + "\n" + line + rest


def restyle(level, changed, wall):
    path = os.path.join(ROOT, "levels", level + ".tscn")
    text = open(path, encoding="utf-8").read()
    new = open(os.path.join(ROOT, ".restyle_tmp", level + ".tscn"), encoding="utf-8").read()
    tileset = re.search(r'\[ext_resource type="TileSet"[^\n]*path="%s" id="([^"]+)"\]' % re.escape(TILESET), text)
    if not tileset:
        sys.exit("%s: la escena no usa %s" % (level, TILESET))
    tileset_line = 'tile_set = ExtResource("%s")\n' % tileset.group(1)
    new_nodes = nodes(new)
    for name in changed:
        old = nodes(text).get(name)
        if old is None or name not in new_nodes:
            sys.exit("%s: no encuentro la capa %s" % (level, name))
        block = old.group(0)
        data = prop(new_nodes[name].group(0), "tile_map_data")
        if data is None:
            block = re.sub(r"^tile_map_data = [^\n]*\n", "", block, flags=re.M)
        else:
            block = set_prop(block, "tile_map_data", data)
        block = set_prop(block, "tile_set", tileset_line)
        if name == "Fondo":
            # Decorado: los tiles de fábrica y RP2 traen colisión y aquí no debe haberla
            block = set_prop(block, "collision_enabled", "collision_enabled = false\n")
        text = text[:old.start()] + block + text[old.end():]
    # Paño liso de fondo: se quita el que hubiera y se pone el del estilo nuevo
    for name in ("ParedTech", "ParedRP1"):
        old = nodes(text).get(name)
        if old is not None:
            text = text[:old.start()] + text[old.end():]
    if wall != "-":
        name, color, x0, y0, x1, y1 = wall.split("|")
        block = ('[node name="%s" type="Polygon2D" parent="."]\nz_index = -4\ncolor = %s\n'
                 'polygon = PackedVector2Array(%s, %s, %s, %s, %s, %s, %s, %s)\n\n'
                 % (name, color, x0, y0, x1, y0, x1, y1, x0, y1))
        first = NODE.search(text)
        after_root = first.end()
        text = text[:after_root] + block + text[after_root:]
    open(path, "w", encoding="utf-8").write(text)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    godot = os.environ.get("GODOT", "godot")
    out = subprocess.run([godot, "--headless", "--path", ROOT, "--script", "tools/build_levels.gd", "--", "--restyle"] + sys.argv[1:],
                         capture_output=True, text=True).stdout
    done = 0
    for line in out.splitlines():
        if not line.startswith("RESTYLE\t"):
            continue
        _tag, level, style, changed, wall, status = line.split("\t")
        if status != "OK":
            sys.exit("%s: %s" % (level, status))
        restyle(level, changed.split(","), wall)
        print("%s -> %s (%s)" % (level, style, changed))
        done += 1
    if done != len(sys.argv) - 1:
        print(out[-2000:])
        sys.exit("solo se han repintado %d de %d niveles" % (done, len(sys.argv) - 1))


if __name__ == "__main__":
    main()
