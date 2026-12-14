# Niveles

## Cómo se juega un nivel
- Al cargar, todo está quieto hasta la primera acción del jugador.
- Se gana eliminando a **todos** los enemigos y poseyendo la terminal de salida. Si solo
  queda uno y sales de él, muere.
- Al ganar o morir sale una pantalla con *Reiniciar nivel* y *Volver al lobby*.
- Ganar un nivel desbloquea el siguiente. El progreso se guarda en `user://progreso.cfg`
  (borrarlo lo reinicia).

Todo esto lo lleva `Scripts/level/level_flow.gd`, que se crea solo: no hay que añadir nada al nivel.

## Orden de los niveles y lobby
El orden está en `secuencia_niveles.tres`. Ábrelo en el inspector y edita la lista
`levels`: añade, quita o arrastra escenas.

El lobby (`lobby.tscn`, generado desde `tools/levels/lobby.txt`) tiene una terminal por nivel:
la primera `N` del mapa lleva al primer nivel de la lista, la segunda al segundo, etc. Si añades
niveles a la lista, añade también una `N` al mapa del lobby y regenera.

## Añadir un nivel hecho a mano
1. Crea la escena con un `Prota` y los enemigos que quieras (sin enemigos, la terminal está
   abierta desde el principio).
2. Instancia `Scenes/exit_terminal.tscn` apoyada en el suelo.
3. Añade un nodo con `Scripts/VFX/level_lighting.gd` (oscuridad y sombras) y, si el nivel
   no cabe en pantalla, una `Camera2D` con `Scripts/level_camera.gd`.
4. Añade la escena a `secuencia_niveles.tres` y una `N` al lobby.

No hace falta nada más: trampas, alarma, HUD y pantallas de resultado funcionan solas.

## Ajustes de juego
| Qué | Dónde |
|---|---|
| Segundos que aguanta cada enemigo poseído (3 a 10) | `possession_time` en el `PossessedState` de su escena |
| Vida al poseer a un enemigo por primera vez (y extra por encadenar) | `heal_on_possess`, `chain_bonus` en el `PosessionComponent` de `Scenes/Prota.tscn` |
| Enfriamiento del salto de posesión | `dash_cooldown` en el `PosessionComponent` de `Scenes/Prota.tscn` |
| Invencibilidad, duración y control en el aire del salto | `invincible_time`, `dash_duration`, `air_control` en `PossessDashState` de `Scenes/Prota.tscn` |
| Impulso al ser expulsado de un huésped | `launch` en `EjectedState` de `Scenes/Prota.tscn` |
| Velocidad de persecución de cada enemigo | `max_speed` de su `VelocityComponent` |
| Distancia que mantiene el robocop | `keep_distance_min` / `keep_distance_max` de su `FollowState` |
| Picado del dron eléctrico | grupo *Swoop* de su `FollowState` |
| Habilidad especial con Q (embestida del dron) | nodo `DashAbility` de `Scenes/drongoofy.tscn`: `speed`, `duration`, `cooldown` |
| Rastreo al perderte (hacia donde huías) | `pursue_distance`, `pursue_speed` y `search_time` del `FollowState` de cada enemigo |
| Altura de plataforma a la que suben los de a pie para seguirte | `climb_height` del `FollowState` (0 = no suben) |
| Ráfagas de la torreta | `burst_size`, `burst_interval`, `fire_cooldown`, `bullet_speed` de su `TurretAttackState` |

## Dar una habilidad especial a un enemigo
Añade a su escena un nodo hijo con un script que herede de `HostAbility`
(`Scripts/ScriptsComponents/host_ability.gd`) y sobrescriba `_activate(direction)`; sirve de
ejemplo `dash_ability.gd`. Al poseer a ese enemigo, el HUD muestra su icono junto al del salto
y se usa con Q hacia el cursor. Los enemigos sin ese nodo no muestran nada.

## Trampas
Pinchos y láseres dañan a todos, enemigos incluidos (`hurts_enemies` en `Scripts/tile_hazards.gd`).
Los enemigos las esquivan al patrullar, al buscar y al moverse de lado, pero no cuando te
persiguen: se les puede llevar hasta ellas.

## Niveles abiertos, pistones, puertas y cintas
En los mapas de `tools/levels/` (leyenda completa en `tools/build_levels.gd`):
- `# theme: exterior` hace el nivel al aire libre: cielo, siluetas de edificios y bloques del tileset industrial.
- `# zones: 25:base, 51:fabrica, 99:tech` mezcla tilesets por columnas (así está hecho el lobby).
- `v` pistón aplastador (2x4, cuelga del techo), `d` puerta automática (2x4), `>` `<` cintas.
- `# sign columna,fila: TEXTO` pone un cartel; `# piston_damage: 0` deja los pistones inofensivos.
- Para regenerar solo algunos mapas: `godot --headless --path . --script tools/build_levels.gd -- lobby nivel_05`.
  Así no se pisa un nivel generado que hayas retocado a mano en el editor.

El virus empieza siempre escondido en una terminal de pared (`Scripts/level/spawn_terminal.gd`) y sale con la primera acción.

## Piezas para zonas interconectadas
Scripts en `Scripts/level/`. Se añaden como nodos sueltos con su script; no necesitan escena propia.

| Pieza | Nodo + script | Qué hace |
|---|---|---|
| Compuerta | `StaticBody2D` + `level_door.gd` | Corta el paso, la luz y la visión. `size` da su tamaño. Con `opens_with_all_nodes` es el sello de la zona. |
| Interruptor | `Area2D` + `level_switch.gd` | Abre las compuertas de su lista `doors`. `mode`: `ROLE` (placa que pide un `required_role`), `SHOT` (hay que dispararle) o `TOUCH`. |
| Nodo | `Area2D` + `hack_node.gd` | Se activa con el salto de posesión. Al activarlos todos se abre el sello. |
| Punto de guardado | `Area2D` + `checkpoint.gd` | Guarda posición y progreso; al morir se reaparece ahí. |

Ningún nivel las usa ahora mismo (el objetivo es siempre eliminar a todos), pero siguen disponibles.

- **Antivirus:** añade el enemigo al grupo `antivirus` (pestaña Nodo > Grupos). No se le puede
  poseer mientras quede vivo algún enemigo sin antivirus; cuando solo quedan protegidos, el
  escudo cae.

## Niveles generados desde texto
`nivel_01` a `nivel_04`, `zona_01` y `lobby` salen de los mapas de `tools/levels/*.txt`. Para cambiarlos,
edita el mapa (la leyenda está al principio de `tools/build_levels.gd`) y regenera:

    godot --headless --path . --script tools/build_levels.gd

Regenerar sobrescribe esas escenas, así que no las retoques a mano en el editor.

## El virus: una bola de bits

El cuerpo del virus ya no es un sprite: lo dibuja `Scripts/VFX/virus_swarm.gd`
(`VirusSwarm`), que `prota.gd` crea al arrancar. Son cuadraditos sueltos que
persiguen con un muelle su sitio dentro de una bola que rueda; andar, saltar,
caer y aterrizar salen solos de la velocidad del cuerpo.

| Qué | Dónde |
|---|---|
| Tamaño de la bola | `radius` (15 px) |
| Densidad | `bit_count` (170) |
| Colores | `palette` (del borde al núcleo) y `spark_color` |
| Cuánta cola deja al correr | `looseness` (0 = rígida) |
| Cuánto se desparrama quieto en el suelo | `slump` (0 = bola perfecta) |
| Peso de los bits | `bit_gravity` |
| Cuánto se agrisa sin el salto de posesión listo | `drained_gray` (0 = sigue azul) |
| Altura respecto a los pies | `SWARM_OFFSET` en `prota.gd` |

El `AnimatedSprite2D2` con las animaciones originales sigue en `Scenes/Prota.tscn`,
oculto: el HUD saca de él la silueta del icono. Para volver al sprite basta con
no crear el enjambre en `prota.gd`.

## Nitidez y tamaño de los píxeles
Todo el juego se dibuja con filtro nítido (`rendering/textures/canvas_textures/default_texture_filter = Nearest` en los ajustes del proyecto) y con las posiciones ajustadas al píxel de pantalla (`rendering/2d/snap/snap_2d_transforms_to_pixel`).

Para que todos los píxeles del arte midan lo mismo, la escala real (zoom de la cámara × lo que la ventana estira el juego) tiene que ser un número entero. Con el zoom 2,4 de los niveles eso pasa en cualquier ventana múltiplo de 480x270:

| Ventana | Escala |
|---|---|
| 960x540 | x2 |
| 1440x810 (la de arranque) | x3 |
| 1920x1080 | x4 |

En otros tamaños el juego sigue nítido, pero con píxeles de ancho desigual. La rueda del ratón salta entre escalas enteras (`max_zoom_in` en `Scripts/level_camera.gd` fija el tope).

Al añadir sprites nuevos, déjalos a escala 1 (o entera): a 0,75, como el robot láser, sus píxeles no casan con los del resto.
