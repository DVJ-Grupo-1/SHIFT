#!/usr/bin/env python3
"""Dibuja los mapas de texto de los niveles nuevos y del lobby (tools/levels/*.txt).

Los mapas grandes se escriben mejor con rectángulos que a mano: aquí está la
«receta» de cada uno. Tras ejecutarlo hay que regenerar las escenas:

    python3 tools/make_level_maps.py
    godot --headless --path . --script tools/build_levels.gd -- lobby nivel_08 nivel_09 nivel_10 nivel_11 nivel_12

La leyenda de los caracteres está al principio de tools/build_levels.gd.
"""
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "levels")


class Map:
    def __init__(self, width, height, fill="."):
        self.w, self.h = width, height
        self.oy = 0  # filas que se suman a todas las coordenadas (deja sitio arriba)
        self.g = [[fill] * width for _ in range(height)]

    def put(self, x, y, text):
        y += self.oy
        for i, ch in enumerate(text):
            if 0 <= x + i < self.w and 0 <= y < self.h:
                self.g[y][x + i] = ch

    def rect(self, x0, y0, x1, y1, ch="#"):
        y0 += self.oy
        y1 += self.oy
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 <= x < self.w and 0 <= y < self.h:
                    self.g[y][x] = ch

    def widen(self, x, count):
        """Alarga el mapa: mete `count` columnas nuevas en la x, copia de la que
        hay ahí (solo bloques, plataformas y púas; lo demás queda en aire). Todo
        lo que estaba de esa columna hacia la derecha se corre."""
        keep = "#.=^w"
        for row in self.g:
            ch = row[x] if row[x] in keep else "."
            row[x:x] = [ch] * count
        self.w += count

    def find(self, ch):
        return [(x, y) for y, row in enumerate(self.g) for x, c in enumerate(row) if c == ch]

    def border(self):
        self.rect(0, 0, self.w - 1, 0)
        self.rect(0, self.h - 1, self.w - 1, self.h - 1)
        self.rect(0, 0, 0, self.h - 1)
        self.rect(self.w - 1, 0, self.w - 1, self.h - 1)

    def mirror(self):
        """Copia la mitad izquierda sobre la derecha (r/R y </> se voltean)."""
        swap = {"R": "r", "r": "R", ">": "<", "<": ">"}
        for row in self.g:
            for x in range(self.w // 2):
                ch = row[x]
                row[self.w - 1 - x] = swap.get(ch, ch)

    def save(self, name, headers):
        lines = ["# %s: %s" % (k, v) for k, v in headers]
        lines += ["".join(row) for row in self.g]
        with open(os.path.join(OUT, name + ".txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        print(name, "%dx%d" % (self.w, self.h))


def dolor_de_ruedas():
    """Réplica del nivel de FredMund0: casi todo el suelo son púas y solo el
    robot de ruedas las pisa. Simétrico; se sube por el hueco central."""
    m = Map(62, 33)
    # Suelo en escalones: repisas altas a los lados, tramo medio y foso central
    m.rect(1, 24, 10, 32)
    m.rect(11, 28, 23, 32)
    m.rect(24, 31, 30, 32)
    # Mole central: bloque alto y un ala escalonada
    m.rect(22, 8, 29, 22)
    m.rect(8, 13, 21, 17)
    m.rect(15, 18, 21, 22)
    # Púas en todo lo que se pisa
    m.put(22, 7, "^" * 7)
    m.put(8, 12, "^" * 14)
    m.put(1, 23, "^" * 10)
    m.put(11, 27, "^" * 13)
    m.put(24, 30, "^^")
    # Plataformas: las de los guardias y las repisas de la pared
    m.put(12, 8, "===")
    m.put(5, 16, "===")
    m.put(1, 21, "===")
    # Enemigos
    m.put(4, 3, "B")
    m.put(13, 7, "G")
    m.put(6, 15, "G")
    m.put(14, 12, "R")
    m.put(8, 23, "R")
    m.put(20, 27, "R")
    m.mirror()
    # Hueco central: un tobogán de lo alto de la mole al foso de la salida.
    # Sin peldaños: sin un robot de ruedas no se sube.
    m.put(30, 8, "==")
    m.put(33, 7, "r")
    m.put(27, 30, "P")
    m.put(34, 30, "X")
    m.border()
    m.save("nivel_12", [("name", "Dolor de ruedas"), ("zones", "999:rp2"), ("zoom", "2.1")])


def que_no_caiga():
    """Réplica del nivel de FredMund0: un foso de púas que se cruza de dron en
    dron, con dos pilares colgantes, uno que sube del suelo y dos láseres a destiempo."""
    m = Map(58, 32)
    m.rect(0, 11, 10, 31)       # repisa de salida
    m.rect(47, 11, 57, 31)      # repisa de llegada
    m.rect(11, 30, 46, 31)      # fondo del foso
    m.put(11, 29, "^" * 36)
    m.rect(19, 1, 20, 20)       # pilares colgantes
    m.rect(36, 1, 37, 20)
    m.rect(28, 11, 29, 29)      # pilar central, con púas arriba
    m.put(28, 10, "^^")
    m.put(30, 14, "~" * 6)      # láseres entre el pilar central y el colgante
    m.put(30, 19, "~" * 6)
    m.put(26, 20, "==")         # ménsula de la torreta, pegada al pilar
    m.put(27, 19, "t")
    m.put(15, 14, "D")
    m.put(24, 8, "D")
    m.put(42, 17, "D")
    m.put(44, 7, "D")
    m.put(16, 26, "B")
    m.put(33, 26, "B")
    m.put(50, 10, "G")
    m.put(54, 10, "X")
    m.put(3, 10, "P")
    m.put(6, 1, "L")
    m.put(51, 1, "L")
    m.border()
    m.save("nivel_09", [("name", "Que no caiga"), ("regions", "0,0,57,31:rp1"), ("zoom", "2.1"), ("sign 5,6", "NO MIRES ABAJO")])


def cadena_de_montaje():
    """Fábrica en zigurat: dos pisos de cintas con prensas y la salida arriba."""
    m = Map(64, 24)
    m.rect(0, 0, 63, 1)
    m.rect(0, 21, 63, 23)
    # Primer piso: cinta en el suelo y, encima, la viga de la que cuelgan las prensas
    m.put(12, 21, ">" * 28)
    m.rect(14, 15, 37, 16)
    for x in (16, 22, 28, 34):
        m.put(x, 17, "v")
    # Segundo piso: cinta sobre la viga y otra viga más corta con sus prensas
    m.put(20, 15, "<" * 12)
    m.rect(21, 9, 30, 10)
    m.put(22, 11, "v")
    m.put(28, 11, "v")
    # Peldaños para subir de un piso a otro
    m.put(10, 18, "==")
    m.put(39, 18, "==")
    m.put(17, 12, "==")
    m.put(33, 12, "==")
    # Almacén: cajas apiladas a la derecha
    m.rect(46, 17, 49, 20)
    m.rect(50, 19, 53, 20)
    m.rect(57, 14, 60, 20)
    m.put(52, 11, "====")
    # Enemigos y salida
    m.put(3, 20, "P")
    m.put(15, 14, "C")
    m.put(36, 14, "r")
    m.put(23, 8, "T")
    m.put(29, 8, "X")
    m.put(47, 16, "G")
    m.put(58, 13, "r")
    m.put(43, 20, "R")
    m.put(8, 7, "D")
    m.put(42, 6, "D")
    m.put(54, 6, "B")
    for x in (5, 40, 61):
        m.put(x, 2, "L")
    m.border()
    m.save("nivel_08", [("name", "Cadena de montaje"), ("zones", "999:fabrica"),
                        ("sign 26,5", "CADENA DE MONTAJE\\nno apoyarse en la cinta")])


def cortocircuito():
    """Dos cámaras separadas por un muro: solo los enchufes las comunican."""
    m = Map(60, 26)
    m.rect(0, 24, 59, 25)
    m.rect(29, 1, 30, 23)       # el cortafuegos
    # Cámara izquierda: se sube hasta el enchufe
    m.rect(6, 18, 14, 19)
    m.rect(15, 12, 24, 13)
    m.put(3, 7, "=" * 8)
    m.put(21, 6, "=" * 7)
    m.put(14, 15, "==")
    m.put(12, 10, "==")
    m.put(27, 5, "1")
    m.put(19, 9, "!!!")         # vertical: se escribe en columna más abajo
    m.put(3, 23, "P")
    m.put(10, 17, "R")
    m.put(22, 11, "C")
    m.put(5, 6, "T")
    m.put(13, 3, "D")
    m.put(24, 20, "D")
    # Cámara derecha: se baja hasta la salida
    m.put(32, 6, "=" * 7)
    m.rect(40, 11, 50, 12)
    m.rect(33, 17, 42, 18)
    m.put(51, 15, "==")
    m.put(44, 20, "==")
    m.put(32, 5, "2")
    m.put(43, 15, "~~~")
    m.put(48, 10, "r")
    m.put(36, 16, "G")
    m.put(53, 4, "B")
    m.put(55, 19, "D")
    m.put(47, 23, "T")
    m.put(56, 23, "X")
    # Barreras verticales (3 celdas en columna)
    m.put(19, 9, "...")
    for y in (9, 10, 11):
        m.put(19, y, "!")
    for y in (21, 22, 23):
        m.put(17, y, "!")
        m.put(52, y, "!")
    m.border()
    m.save("nivel_10", [("name", "Cortocircuito"), ("zones", "999:rp2"),
                        ("sign 29,3", "CORTAFUEGOS")])


def dientes_de_sierra():
    """Pilares que bajan del techo y suben del suelo, alternos: se avanza en zigzag."""
    m = Map(62, 24)
    m.rect(0, 22, 61, 23)
    downs = {6: 13, 22: 15, 38: 12, 54: 14}      # columna -> fila donde acaba
    ups = {14: 9, 30: 7, 46: 10}                 # columna -> fila donde empieza
    for x, bottom in downs.items():
        m.rect(x, 1, x + 1, bottom)
    for x, top in ups.items():
        m.rect(x, top, x + 1, 21)
        m.put(x, top - 1, "^^")
        # Repisas a los dos lados para trepar
        for y in range(18, top, -4):
            m.put(x - 2, y, "==")
        for y in range(16, top, -4):
            m.put(x + 2, y, "==")
    # Barreras bajo el segundo pilar colgante
    for y in range(16, 22):
        m.put(22, y, "!")
    m.put(24, 21, "^^^^")
    m.put(40, 21, "^^^^")
    m.put(2, 21, "P")
    m.put(12, 17, "G")
    m.put(33, 15, "G")
    m.put(27, 21, "r")
    m.put(51, 21, "R")
    m.put(10, 6, "D")
    m.put(19, 4, "D")
    m.put(35, 4, "D")
    m.put(42, 15, "D")
    m.put(51, 5, "B")
    m.put(57, 21, "T")
    m.put(59, 21, "X")
    for x in (2, 10, 26, 42, 58):
        m.put(x, 1, "L")
    m.border()
    m.save("nivel_11", [("name", "Dientes de sierra"), ("zones", "999:fabrica"), ("sign 30,3", "CUIDADO CON LA CABEZA")])


def lobby():
    """Cuatro salas en fila (arranque, puente al aire libre, fábrica y núcleo) y,
    encima y en los rincones, zonas de parkour y trampas: al fondo de cada una
    hay un enchufe averiado que, una vez tocado, queda como atajo para siempre.

    Las terminales de los niveles obligatorios están a la vista, en el camino.
    Las de los opcionales hay que buscarlas: están en cámaras escondidas (se
    entra por una plataforma atravesable del suelo o del techo) o al otro lado
    de púas y prensas. Ojo al moverlas: se numeran de izquierda a derecha.

    Dos reglas de dibujo:
    - Una terminal va siempre en suelo firme, con dos baldosas libres a cada
      lado. La trampa se pone en el camino, nunca debajo ni pegada.
    - Los bloques de la fábrica son piezas de 2x2: sus muros y suelos empiezan
      en columna y fila pares y miden un número par de baldosas, para que el
      generador no tenga que cortar ninguna pieza."""
    m = Map(120, 42)
    m.oy = 12                                    # 12 filas de altura extra por arriba
    m.rect(0, 26, 119, 29)                       # suelo de todo el lobby
    # --- Arranque: terrazas que suben hacia la derecha, con el techo a juego ---
    m.rect(0, 0, 13, 10)
    m.rect(14, 0, 21, 7)
    m.rect(22, 0, 35, 4)
    m.rect(14, 23, 21, 25)
    m.rect(22, 20, 33, 25)
    m.put(10, 22, "==")
    m.put(2, 20, "====")
    m.put(27, 14, "====")
    m.put(1, 25, "1")
    m.put(4, 25, "P")
    m.put(6, 25, "N")                            # 1 Primer Contacto
    m.put(10, 25, "N")                           # 2 Paciente Cero
    m.put(31, 19, "N")                           # 6 El Pozo
    # Las terminales van separadas 5 baldosas o más y con 4 libres a su derecha:
    # ahí se escribe el récord del nivel y tiene que leerse entero.
    # Cámara escondida bajo la terraza alta: se baja por la plataforma del suelo.
    # Dentro, dos opcionales (4 Fuego Cruzado, 5 Visita Guiada)
    m.rect(24, 22, 33, 25, ".")
    m.put(32, 20, "==")
    m.put(32, 21, "..")
    m.put(32, 23, "==")
    for x in (25, 29):
        m.put(x, 25, "N")
    # Celda escondida en el techo, sobre la terraza media: se sube por una
    # escalera de plataformas y se entra por la del suelo (3 Galería de Tiro)
    m.rect(15, 4, 20, 6, ".")
    for x, y in ((19, 19), (15, 16), (19, 13), (15, 10), (19, 7)):
        m.put(x, y, "==")
    m.put(16, 6, "N")
    for x, y in ((4, 11), (10, 11), (24, 5), (30, 5)):
        m.put(x, y, "L")
    # --- Desván (reto): sobre el techo del arranque, un pasillo de púas que se
    #     cruza de plataforma en plataforma. Se entra desde lo alto del mirador.
    m.rect(0, -12, 35, -9)
    m.put(8, -1, "^" * 23)
    # Al fondo del pasillo, junto al enchufe: 10 Que No Caiga. Va marcada con Q
    # porque no sigue el orden de izquierda a derecha (ver el final)
    m.put(5, -1, "Q")
    for x in (27, 22, 17, 12, 7):
        m.put(x, -3, "==")
    m.put(2, -1, "3")
    m.put(2, -8, "L")
    m.put(20, -8, "L")
    # --- Muro con puerta hacia el puente ---
    m.rect(34, 5, 35, 25)
    m.rect(34, 16, 35, 19, ".")
    m.put(34, 16, "d")
    # --- Puente al aire libre: sin techo, con una cinta y un mirador ---
    m.rect(36, 20, 51, 21)
    m.put(41, 20, "_" * 6)                       # cinta averiada: parada y con chispas
    m.put(36, 20, "==")
    m.put(36, 21, "..")
    m.put(50, 20, "==")
    m.put(50, 21, "..")
    m.put(36, 23, "==")
    m.put(50, 23, "==")
    # Mirador (reto): escalada por plataformas sueltas hasta lo más alto
    m.put(39, 15, "===")
    m.put(46, 11, "===")
    m.put(40, 7, "===")
    m.put(47, 3, "==")
    m.put(41, -1, "==")
    m.put(48, -5, "===")
    m.put(49, -6, "2")
    # --- Muro con puerta hacia la fábrica ---
    m.rect(52, -12, 53, 25)
    m.rect(52, 16, 53, 19, ".")
    m.put(52, 16, "d")
    # --- Fábrica: pasarela arriba, sótano abajo y la cinta de las prensas en medio ---
    m.rect(54, -12, 87, 3)
    m.rect(54, 20, 59, 21)
    m.rect(62, 20, 75, 21)
    m.put(62, 20, ">" * 6)
    m.rect(78, 20, 85, 21)
    m.put(60, 23, "==")
    m.put(76, 23, "==")
    m.put(57, 19, "N")                           # 7 El Núcleo, en la pasarela
    # Prensas (reto): la cinta arrastra por debajo de las dos hasta un rincón
    # cerrado, donde esperan el enchufe y 9 Prensa Hidráulica
    m.rect(62, 12, 67, 15)
    for x in (62, 65):
        m.put(x, 16, "v")
    m.rect(74, 16, 75, 19)
    m.put(70, 19, "N")
    m.put(72, 19, "4")
    # Sótano: tres rellanos separados por púas. A los dos primeros se llega
    # dejándose caer desde las bajadas (8 Calentamiento; el segundo queda libre) y al
    # último saltando desde la segunda (11 Dientes de Sierra)
    m.put(58, 25, "N")
    m.put(62, 25, "^" * 5)
    m.put(75, 25, "^" * 4)
    m.put(81, 25, "N")
    # 12 Bloque de Celdas: una celda dentro del techo, al final de una escalada
    m.rect(78, -2, 85, 1, ".")
    m.put(80, 2, "==")
    m.put(80, 3, "..")
    for x, y in ((82, 17), (78, 14), (82, 11), (78, 8), (82, 5)):
        m.put(x, y, "==")
    m.put(84, 1, "N")
    m.put(56, 15, "====")
    for x in (56, 70, 84):
        m.put(x, 4, "L")
    # --- Muro con puerta hacia el núcleo ---
    m.rect(86, 4, 87, 25)
    m.rect(86, 16, 87, 19, ".")
    m.put(86, 16, "d")
    # --- Núcleo: islas huecas que suben hasta el último nivel ---
    m.rect(88, -12, 119, -11)
    m.rect(88, 20, 94, 21)
    m.put(97, 17, "=" * 6)
    m.put(104, 14, "=" * 6)
    m.rect(111, 10, 118, 11)
    m.rect(116, 8, 118, 9)
    # Sitio guardado para «Arena» (sin acabar): cuando exista, cambia esta
    # x por N y añade el nivel a secuencia_niveles.tres detrás de NivelH1
    m.put(89, 25, "x")
    m.put(92, 19, "N")                           # 13 Pared de Cristal
    m.put(106, 13, "N")                          # 15 Dolor de Ruedas
    m.put(118, 7, "N")                           # 17 El Avispero, en lo más alto
    # 14 Cintas Gemelas: un rellano en el suelo, con púas a los dos lados
    m.put(95, 25, "^^^")
    m.put(100, 25, "N")
    m.put(104, 25, "^^^")
    m.put(95, 22, "===")
    m.put(108, 21, "===")
    # Cumbre (reto): desde el último nivel, hacia arriba entre barreras láser
    m.put(111, 4, "==")
    m.put(106, 1, "==")
    m.put(100, -2, "==")
    m.put(94, -5, "==")
    for y in (-4, -3, -2):
        m.put(103, y, "!")
    for y in (-7, -6, -5):
        m.put(97, y, "!")
    m.put(88, -7, "====")
    m.put(89, -8, "5")
    # Foso (reto): púas delante del enchufe del fondo
    m.put(109, 25, "^" * 4)
    m.put(115, 25, "N")                          # 16 Nido de Torretas: al otro lado del foso
    m.put(118, 25, "6")
    # Sótano de pinchos sin corriente bajo el puente: el virus los pisa sin más
    m.put(41, 25, "w" * 5)
    # --- Terminales apagadas o rotas, de adorno, fuera del camino ---
    for x, y in ((33, -1), (38, 25), (48, 25)):
        m.put(x, y, "x")
    m.rect(0, -12, 0, 29)
    m.rect(119, -12, 119, 29)
    # El arranque se alarga para que las terminales no queden apiñadas: 4 columnas
    # en la terraza alta y su cámara, y 3 entre las dos primeras terminales. Todo
    # lo de arriba está escrito con las coordenadas de antes de alargar
    m.widen(27, 4)
    m.widen(8, 3)
    # Orden de las terminales: de izquierda a derecha (abajo primero en la misma
    # columna), salvo la del desván, que es la décima
    order = sorted(m.find("N"), key=lambda c: (c[0], -c[1]))
    (attic,) = m.find("Q")
    m.g[attic[1]][attic[0]] = "N"
    order.insert(9, attic)
    m.save("lobby", [
        ("name", "Lobby"), ("lobby", "true"), ("terminal_order", "columns"),
        ("terminals", " ".join("%d,%d" % c for c in order)),
        ("zones", "42:base, 58:exterior, 94:fabrica, 999:rp2"),
        # El desván, sobre el arranque, va con el tileset RP1 (marcos naranjas)
        ("regions", "0,0,42,13:rp1"),
        ("broken_sockets", "2,3,4,5,6"),
    ])


def torre():
    """Nivel vertical: se sube de abajo arriba por cuatro tramos (repisas con
    guardias, pozo de drones, cinta con prensas y barreras láser)."""
    m = Map(30, 70)
    m.rect(0, 68, 29, 69)
    # Tramo 1: repisas alternas con guardias y peldaños en el centro
    m.rect(1, 62, 11, 63)
    m.rect(18, 57, 28, 58)
    m.rect(1, 52, 11, 53)
    for y in (65, 60, 55):
        m.put(13, y, "====")
    m.put(3, 67, "P")
    m.put(22, 67, "r")
    m.put(6, 61, "G")
    m.put(23, 56, "G")
    m.put(6, 51, "G")
    # Tramo 2: pozo de púas que se cruza por arriba, de dron en dron
    m.rect(1, 48, 28, 49)
    m.put(13, 48, "====")
    m.put(13, 49, "....")
    m.put(1, 47, "w" * 10)
    m.put(19, 47, "w" * 10)
    m.put(21, 44, "==")
    m.put(8, 41, "==")
    m.put(20, 38, "==")
    m.put(6, 43, "D")
    m.put(23, 40, "D")
    m.put(13, 37, "D")
    m.put(24, 45, "B")
    # Tramo 3: cinta bajo dos prensas
    m.rect(1, 34, 28, 35)
    m.put(2, 34, "====")
    m.put(2, 35, "....")
    m.put(3, 31, "==")
    m.rect(8, 28, 24, 29)
    m.put(8, 28, ">" * 17)
    m.rect(10, 21, 22, 23)
    m.put(12, 24, "v")
    m.put(19, 24, "v")
    m.put(26, 25, "==")
    m.put(26, 22, "==")
    m.put(22, 33, "C")
    m.put(5, 24, "D")
    # Tramo 4: repisas en zigzag cerradas por barreras a destiempo
    m.rect(1, 18, 28, 19)
    m.put(24, 18, "====")
    m.put(24, 19, "....")
    m.put(13, 14, "=" * 9)
    m.put(3, 10, "=" * 8)
    m.put(14, 6, "=" * 10)
    for y in (11, 12, 13):
        m.put(16, y, "!")
    for y in (7, 8, 9):
        m.put(8, y, "!")
    m.put(5, 9, "G")
    m.put(22, 5, "t")
    m.put(25, 10, "D")
    m.put(1, 4, "=" * 8)
    m.put(3, 3, "X")
    for x, y in ((14, 50), (2, 36), (26, 36), (14, 20), (26, 1), (12, 1)):
        m.put(x, y, "L")
    m.border()
    m.save("nivel_13", [("name", "Torre"), ("zones", "999:fabrica")])


if __name__ == "__main__":
    torre()
    cadena_de_montaje()
    que_no_caiga()
    cortocircuito()
    dientes_de_sierra()
    dolor_de_ruedas()
    lobby()
