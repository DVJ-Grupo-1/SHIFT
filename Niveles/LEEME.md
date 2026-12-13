# Niveles

## Orden de los niveles
El orden está en `secuencia_niveles.tres`. Ábrelo en el inspector y edita la lista
`levels`: añade, quita o arrastra escenas. La terminal de salida de cada nivel lleva
al que va detrás en la lista; tras el último se vuelve al primero (`loop`).

## Añadir un nivel hecho a mano
1. Crea la escena con un `Prota` y los enemigos que quieras.
2. Instancia `Scenes/exit_terminal.tscn` apoyada en el suelo y ajusta `enemies_allowed`
   (enemigos que pueden quedar vivos para que se desbloquee).
3. Añade un nodo con `Scripts/VFX/level_lighting.gd` (oscuridad y sombras) y, si el nivel
   no cabe en pantalla, una `Camera2D` con `Scripts/level_camera.gd`.
4. Añade la escena a `secuencia_niveles.tres`.

No hace falta nada más: trampas, alarma y transición entre niveles funcionan solas.

## Piezas para zonas interconectadas
Scripts en `Scripts/level/`. Se añaden como nodos sueltos con su script; no necesitan escena propia.

| Pieza | Nodo + script | Qué hace |
|---|---|---|
| Compuerta | `StaticBody2D` + `level_door.gd` | Corta el paso, la luz y la visión. `size` da su tamaño. Con `opens_with_all_nodes` es el sello de la zona. |
| Interruptor | `Area2D` + `level_switch.gd` | Abre las compuertas de su lista `doors`. `mode`: `ROLE` (placa que pide un `required_role`), `SHOT` (hay que dispararle) o `TOUCH`. |
| Nodo | `Area2D` + `hack_node.gd` | Se activa con el salto de posesión. Al activarlos todos se abre el sello. |
| Punto de guardado | `Area2D` + `checkpoint.gd` | Guarda posición y progreso; al morir se reaparece ahí. |

- Para que la terminal de salida se abra con los nodos, pon su `unlock_mode` en `NODES`.
- **Antivirus:** añade el enemigo al grupo `antivirus` (pestaña Nodo > Grupos). Solo se le puede
  poseer unos segundos, luego rechaza una nueva posesión un rato y no admite sobrecarga. Los
  tiempos están en el `PosessionComponent` de `Scenes/Prota.tscn`.
- **Qué cuerpo abre qué:** el dron eléctrico es el único que cabe por conductos de 1 tile; los
  pozos altos sin plataformas solo se suben volando; el dron grande no cabe en pasillos de 2 tiles.

## Niveles generados desde texto
`nivel_01` a `nivel_04` y `zona_01` salen de los mapas de `tools/levels/*.txt`. Para cambiarlos,
edita el mapa (la leyenda está al principio de `tools/build_levels.gd`) y regenera:

    godot --headless --path . --script tools/build_levels.gd

Regenerar sobrescribe esas escenas, así que no las retoques a mano en el editor.
