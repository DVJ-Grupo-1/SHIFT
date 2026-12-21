# Niveles

## Cómo se juega un nivel
- Al cargar, todo está quieto hasta la primera acción del jugador.
- Se gana eliminando a **todos** los enemigos y poseyendo la terminal de salida. Si solo
  queda uno y sales de él, muere.
- Al ganar o morir sale una pantalla con *Reiniciar nivel* y *Volver al lobby*.
- Ganar un nivel desbloquea el siguiente. El progreso se guarda en `user://progreso.cfg`
  (borrarlo lo reinicia).

Todo esto lo lleva `scripts/level/level_flow.gd`, que se crea solo: no hay que añadir nada al nivel.

## Orden de los niveles y lobby
El orden está en `secuencia_niveles.tres`. Ábrelo en el inspector y edita la lista
`levels`: añade, quita o arrastra escenas.

El lobby (`lobby.tscn`, generado desde `tools/levels/lobby.txt`) tiene una terminal por nivel:
la primera `N` del mapa lleva al primer nivel de la lista, la segunda al segundo, etc. Si añades
niveles a la lista, añade también una `N` al mapa del lobby y regenera.
Las terminales de los niveles obligatorios están a la vista, en el camino; las de los opcionales están
escondidas (cámaras a las que se entra por una plataforma atravesable del suelo o del techo) o detrás de
púas y prensas. Al añadir o mover una, recuerda que se numeran de izquierda a derecha; la del desván
(Que No Caiga) es la excepción y por eso la receta escribe el orden entero en la cabecera `terminals`.

## Añadir un nivel hecho a mano
1. Crea la escena con un `Prota` y los enemigos que quieras (sin enemigos, la terminal está
   abierta desde el principio).
2. Instancia `scenes/level/exit_terminal.tscn` apoyada en el suelo.
3. Añade un nodo con `scripts/vfx/level_lighting.gd` (oscuridad y sombras) y, si el nivel
   no cabe en pantalla, una `Camera2D` con `scripts/level/level_camera.gd`.
4. Añade la escena a `secuencia_niveles.tres` y una `N` al lobby.

No hace falta nada más: trampas, alarma, HUD y pantallas de resultado funcionan solas.

Para no olvidarse del fondo, de las motas de ambiente ni del `FlyingGraph` (sin él los drones no
rodean los muros), pásale la herramienta de pulido, con la escena cerrada en el editor:

	godot --headless --path . --script tools/polish_levels.gd -- MiNivel

Solo añade lo que falte y no mueve nada, así que se puede repetir. Con `MiNivel=NombreBonito`
cambia además el nombre de la raíz, que es el título que se ve en el lobby. Después abre la
escena en el editor y guárdala una vez.

## Ajustes de juego
| Qué | Dónde |
|---|---|
| Segundos que aguanta cada enemigo poseído | `possession_time` en el `PossessedState` de su escena |
| Morir de un golpe (todos, por defecto) | `one_hit` del `HealthComponent`; desactívalo en quien deba aguantar varios |
| Enfriamiento del salto de posesión, y fracción que cuesta si acierta | `dash_cooldown`, `hit_cooldown_ratio` en el `PosessionComponent` de `scenes/characters/player.tscn` |
| Alcance del salto (velocidad x duración), inercia que conserva al acabar, invencibilidad y control en el aire | `dash_speed`, `dash_duration`, `momentum_kept`, `invincible_time`, `air_control` en `PossessDashState` de `scenes/characters/player.tscn` |
| Ataque cargado de un huésped (robot de ruedas, dron eléctrico) | grupo *Charged* de su componente de ataque: `charge_time`, `charge_move_scale`; alcance del láser `charge_min_range` / `charge_max_range`; radio de la descarga `charge_max_radius` |
| Cadencia, giro de los disparos teledirigidos y retroceso (dron grande, robocop) | `fire_interval`, `homing_turn_speed` y grupo *Possessed* de su `ProjectileAttackComponent` |
| Púas electrificadas (los pinchos `^`: el cortafuegos) | dañan a todos, enemigos incluidos, y la IA a pie no las pisa ni patrullando ni persiguiendo. Para hacer inmune a un enemigo, grupo `spike_immune` en su raíz (lo lleva el robot de ruedas: el nivel «Dolor de ruedas» se apoya en ello) |
| Impulso al ser expulsado de un huésped | `launch` en `EjectedState` de `scenes/characters/player.tscn` |
| Velocidad de persecución de cada enemigo | `max_speed` de su `VelocityComponent` |
| Distancia que mantiene el robocop | `keep_distance_min` / `keep_distance_max` de su `FollowState` |
| Embestida del dron eléctrico (aviso, longitud, velocidad, espera) | grupo *Swoop* de su `FollowState`: `swoop_windup`, `swoop_distance`, `swoop_speed`, `swoop_cooldown` |
| Habilidad secundaria con clic derecho (embestida del dron) | nodo `DashAbility` de `scenes/characters/small_drone.tscn`; copia la embestida de su `FollowState` |
| Volver al puesto tras ser desplazado (cinta, empujón, persecución) | `return_home` del `IdleState` de cada enemigo (activo por defecto). Desactivado, patrulla donde te vio por última vez, salvo que sea una plataforma de menos de `min_zone_width` px: entonces se queda donde está. Para un solo enemigo de un nivel, sin tocar su escena: mételo en el grupo `stay_in_zone` (pestaña Nodo > Grupos); es lo indicado para los que llegan montados en una cinta Para un nivel entero: añade un nodo `LevelSettings` a la escena del nivel y desmarca `enemies_return_home`. |
| Caja de metal pesada | Instancia `scenes/level/metal_crate.tscn` en el nivel. Las cintas la llevan, empuja a quien encuentra, se puede subir encima y, si cae desde `crush_height` píxeles o más (48 por defecto), aplasta y mata lo que tenga debajo. `rides_conveyors` desactivado = las cintas no la mueven. |
| Rastreo al perderte (hacia donde huías) | `pursue_distance`, `pursue_speed` y `search_time` del `FollowState` de cada enemigo |
| Altura de plataforma a la que suben los de a pie para seguirte | `climb_height` del `FollowState` (0 = no suben) |
| Ráfagas de la torreta | `burst_size`, `burst_interval`, `fire_cooldown`, `bullet_speed` de su `TurretAttackState` |
| Torreta en el techo o en una pared, y hacia dónde vigila | `mount` (Suelo, Techo, Pared izquierda, Pared derecha) y `faces_left` en la raíz de la torreta (`scripts/characters/turret.gd`); no hace falta girarla a mano |

## Enchufes (escondite y viaje entre dos puntos)
Los antiguos portales son ahora enchufes de pared que el virus **posee** con el salto de posesión,
igual que a un enemigo; tocarlos no hace nada. Dentro está escondido y el enchufe suelta bits azules.
- Solo aguanta `stay_time` segundos (4): después lo expulsa, y no vuelve a admitirlo hasta pasados
  `reentry_cooldown` (5). Se sale antes con el salto de posesión, como de cualquier huésped.
- Habilidad secundaria (clic derecho): pasar por el cable al enchufe de `destination`. El tiempo que
  queda **no se renueva** al cambiar y el enchufe de origen entra en espera, así que no se puede
  ir y volver para quedarse escondido.
- Al apuntar el salto llevan reborde azul si admiten al virus y rojo si están en espera.
- Instancia dos `scenes/level/power_socket.tscn` y arrastra cada uno al `destination` del otro (en los mapas de
  texto, `1` y `2`). El script es `scripts/level/power_socket.gd` y los sprites están en `art/props/power_socket/`.

## Dar una habilidad especial a un enemigo
Añade a su escena un nodo hijo con un script que herede de `HostAbility`
(`scripts/components/host_ability.gd`) y sobrescriba `_activate(direction)`; sirve de
ejemplo `dash_ability.gd`. Al poseer a ese enemigo, el HUD muestra su icono junto al del salto
y se usa con clic derecho hacia el cursor. Los enemigos sin ese nodo no muestran nada.

## Trampas
Pinchos y láseres dañan a todos, enemigos incluidos (`hurts_enemies` en `scripts/level/tile_hazards.gd`).
Los enemigos las esquivan al patrullar, al buscar y al moverse de lado, pero no cuando te
persiguen: se les puede llevar hasta ellas.

## Niveles abiertos, pistones, puertas y cintas
En los mapas de `tools/levels/` (leyenda completa en `tools/build_levels.gd`):
- `# theme: exterior` hace el nivel al aire libre: cielo, siluetas de edificios y bloques del tileset industrial.
- `# zones: 25:base, 51:fabrica, 99:tech` mezcla tilesets por columnas (así está hecho el lobby). El estilo `rp2` (marcos verdes y paneles azul marino del tileset RP2) es el del núcleo del lobby.
- `v` pistón aplastador (2x4, cuelga del techo), `d` puerta automática (2x4), `>` `<` cintas.
- `# sign columna,fila: TEXTO` pone un cartel; `# piston_damage: 0` deja los pistones inofensivos.
- Para regenerar solo algunos mapas: `godot --headless --path . --script tools/build_levels.gd -- lobby 07_el_nucleo`.
  Así no se pisa un nivel generado que hayas retocado a mano en el editor.

El virus empieza siempre escondido en una terminal de pared (`scripts/level/spawn_terminal.gd`) y sale con la primera acción.

En el lobby, las terminales de nivel (`scripts/level/level_terminal.gd`) no arrancan el nivel al poseerlas: el virus se queda
dentro (remolino azul) hasta confirmar con clic izquierdo, y moverse lo saca (`leave_hold` es lo que hay que mantener el
movimiento, `settle_time` el margen tras entrar). Al volver de un nivel se aparece dentro de la terminal de ese nivel, sin
terminal de pared. Mientras está dentro, sobre la terminal flota un aviso con un ratón y «ENTRAR», y en el HUD, junto al
icono de SHIFT, sale otro de habilidad con «CLIC IZQ · ENTRAR / MOVERSE · SALIR».

## Piezas para zonas interconectadas
Scripts en `scripts/level/`. Se añaden como nodos sueltos con su script; no necesitan escena propia.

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
Los niveles se llaman `NN_nombre.tscn`, con `NN` su puesto en el lobby (`01_primer_contacto`,
`02_paciente_cero`…). Los que tienen mapa en `tools/levels/*.txt` (mismo nombre) salen de él, igual
que el `lobby`. `nivel_08` (Cadena de montaje) es el único que no está en el lobby.
`10_que_no_caiga`, `11_dientes_de_sierra`, `13_pared_de_cristal`, `15_dolor_de_ruedas`, `nivel_08`
y el `lobby` se dibujan además con código (rectángulos en vez de teclear el
mapa): la receta de cada uno está en `tools/make_level_maps.py`, que escribe sus `.txt`. Para
retocarlos, cambia la receta y ejecuta `python3 tools/make_level_maps.py` antes de regenerar.

Piezas añadidas con esos niveles: `G` guardia (robocop que no salta ni se sale de su plataforma;
poseído se mueve libre), `t` torreta que mira a la izquierda, `!` y `~` barreras láser intermitentes
de pie y tumbadas (cada tramo se enciende a destiempo del anterior), `x` terminal de adorno del lobby
(apagada o rota: guarda el sitio de niveles que aún no existen; para estrenar uno, cambia esa `x` por
`N` y añade el nivel a `secuencia_niveles.tres`). Cabeceras nuevas: `zoom`, `darkness` y
`terminal_order: columns` (el lobby numera sus terminales de izquierda a derecha).

### Niveles opcionales
`secuencia_niveles.tres` tiene, además del orden (`levels`), la lista `optional`: los niveles que se
pueden saltar. Ganar un nivel abre todos los que van detrás hasta el primer obligatorio, incluido; en
el lobby los opcionales llevan el número en azul. El progreso guarda qué niveles se han ganado (un
guardado antiguo, que solo traía un contador, se sigue leyendo bien).

### El estilo de cada nivel sigue a su zona del lobby
Cada nivel usa el tileset de la zona del lobby donde está su terminal: base (verde) al principio,
RP1 (naranja y azul) el del desván, fábrica (paneles y franjas de aviso) los de la fábrica y RP2
(marcos verdes y tuberías azules) los del núcleo. Para cambiar el estilo de un nivel ya hecho, sea
generado o dibujado a mano, sin tocar por dónde se pisa:

	GODOT=/ruta/a/godot python3 tools/restyle_levels.py 14_cintas_gemelas=rp2 07_el_nucleo=fabrica 09_prensa_hidraulica=fabrica:bloques

Estilos: `base`, `fabrica`, `tech`, `rp1`, `rp2`. Con `:bloques` solo se repintan bloques y
plataformas y el fondo se queda como está. La forma del nivel se lee de las colisiones, así que
pinchos, láseres, focos, cintas y enemigos no se tocan; solo cambian las capas de suelo y `Fondo`.

### Enchufes averiados y pinchos sin corriente
- Cabecera `# broken_sockets: 2,3`: esos enchufes nacen averiados. Tocarlos con el salto los arregla
  para siempre (se guarda en el progreso) y entran en el recorrido del clic derecho. En el lobby son
  el premio de cada zona de parkour o trampas; solo el del arranque funciona de inicio.
- `w`: pinchos sin corriente (más grises y sin chispas). Al virus suelto no le hacen nada; al cuerpo
  que posee y a los enemigos, sí. En una escena hecha a mano: píntalos en una capa cuyo nombre
  empiece por `PinchosSecos`. Para cambiarlos,
edita el mapa (la leyenda está al principio de `tools/build_levels.gd`) y regenera:

	godot --headless --path . --script tools/build_levels.gd

Regenerar sobrescribe esas escenas, así que no las retoques a mano en el editor.

## El virus: una bola de bits

El cuerpo del virus ya no es un sprite: lo dibuja `scripts/vfx/virus_swarm.gd`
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

El `AnimatedSprite2D2` con las animaciones originales sigue en `scenes/characters/player.tscn`,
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

En otros tamaños el juego sigue nítido, pero con píxeles de ancho desigual. La rueda del ratón salta entre escalas enteras (`max_zoom_in` en `scripts/level/level_camera.gd` fija el tope).

Al añadir sprites nuevos, déjalos a escala 1 (o entera): a 0,75, como el robot láser, sus píxeles no casan con los del resto.

## Sonido
Todo el sonido sale de `scripts/audio/sfx.gd` (clase `Sfx`, autoload `SfxHub`); los ficheros están en `audio/sfx/`.
- **Qué fichero (y qué trozo) suena en cada cosa**, su volumen y cuánto baila el tono: la tabla de `_catalog()`.
  Varios ficheros son grabaciones largas y solo se usa un trozo (`inicio`, `duración` en segundos).
- **Añadir un sonido**: una entrada nueva en `enum Id` y en `_catalog()`, y `Sfx.play(self, Sfx.Id.LO_QUE_SEA, global_position)`
  donde ocurra (sin posición suena igual en todas partes). Para un bucle, `Sfx.loop(...)` y `Sfx.stop(...)`.
- Cada efecto sale con el tono y el volumen algo distintos cada vez, y a cámara lenta todo baja de tono.
- La música va por escena: `menu.ogg`, `lobby.ogg`, y un tema por nivel (`nivel_a/b/c.ogg`, repartidos por su puesto en la
  secuencia). Con la alarma no cambia de canción: la que suena sube de volumen y se abre, y por debajo entra una
  sirena muy baja (`Id.ALARM_LOOP`). El pitido de alarma y la sirena salen del mismo archivo (`ALARM_FILE` en `sfx.gd`). `combate.ogg` queda reservado para un jefe (`MUSIC_BOSS`) y no suena.
  En un nivel en calma suena algo apagada (`MUSIC_CALM_HZ`). Volúmenes: `MUSIC_CALM_DB` y `MUSIC_COMBAT_DB`.
  Los bucles están en `audio/music/`: son recortes de las canciones de `audio/misc/`, sin introducción ni final,
  con fundido en el punto de bucle y todos al mismo volumen (−16 dB RMS). Para cambiar un tema basta con sustituir su `.ogg`.
  Los botones suenan sin tocar los menús.
- Los volúmenes del catálogo están medidos: ningún efecto pasa de −9 dB de pico y los frecuentes van más bajos que los
  puntuales. No pongas ganancias positivas. El bus `SFX` lleva un limitador (`SFX_CEILING_DB`) y cada efecto tiene
  como mucho `MAX_VOICES` copias a la vez.
- **Voz del virus**: pulsar la rueda del ratón (`Prota._unhandled_input`) llama a `Sfx.voice(...)`, que elige al azar una
  frase de `audio/voice/` y la remezcla distinta cada vez (entera a otro tono, tartamudeada, troceada y barajada
  o en barrido), sin repetir frase ni remix seguidos. Frases, trozos y volumen de cada una: `_voice_bank()`. Son las
  únicas con ganancia positiva, porque vienen grabadas muy bajas; medidas quedan como el resto (pico < −9 dB).
- Ganar un nivel suena con `Sfx.jingle(...)`: tres notas cortas del blip de 8 bits.
- Pasos de un enemigo a pie: `footstep_distance` en su `AnimationComponent` (lo lleva el robocop).
- Volúmenes generales: buses `SFX` y `Music` (se crean al arrancar).

## Ajustes y accesibilidad
El menú de ajustes (`scripts/ui/settings_menu.gd`) se abre desde el menú principal y desde la pausa.
Los valores viven en `scripts/ui/game_settings.gd` y se guardan en `user://ajustes.cfg`.
Para añadir un ajuste: una clave en `DEFAULTS`, una fila en `SettingsMenu._build()` y leerlo donde
haga falta con `GameSettings.value("clave")`.

## Menú principal

El menú (`scripts/ui/menu_screen.gd`) se juega como un nivel más. Manteniendo la tecla de infectar se hackea el rótulo y aparece
el prota de verdad (`Prota.tscn` con `standalone = true`: sin HUD, flujo de nivel ni terminal de inicio). No hay mecánicas
propias del menú: `scripts/ui/menu_intruder.gd` solo pone el escenario (rótulos y botones como plataformas atravesables,
bordes de pantalla como paredes) y va metiendo drones reales (`drongoofy.tscn`) por los lados. Los botones son solo plataformas: se pulsan
con el ratón, no con el salto de infección. Al morir, el menú vuelve a su estado inicial.

Los efectos sueltos (partículas, destellos, línea de puntería) cuelgan de `ParticleFX.world_host(contexto)`: la escena,
o el lienzo propio si el contexto vive en un `SubViewport`, como en el menú.

## Crono y mejores marcas

- Cada nivel tiene crono: arranca con la primera acción y para al ganar. Cuenta tiempo real (apuntar a cámara
  lenta no regala segundos) y no corre en pausa ni en el lobby. Lo lleva `LevelFlow` (`elapsed`, `format_time`).
- Reiniciar el nivel, entrar desde el lobby o volver a él lo pone a cero.
- La victoria muestra el tiempo y lo compara con la mejor marca, que se guarda en `progreso.cfg` (sección
  `tiempos`, ver `GameProgress.best_time` / `record_time`). En el lobby, el rótulo de cada terminal enseña su récord.
- Mientras se juega solo se ve si se activa «Mostrar crono» en ajustes (apagado por defecto).
- Reiniciar nivel (pausa o pantalla de resultado) hace una transición corta: `LevelTransition.restart`.

## El último enemigo de una sala

Cuando queda un solo enemigo vivo se marca con un contorno ámbar que late. Al poseerlo, el HUD avisa
«SOBRECARGA LISTA · SAL PARA DETONAR»: salir de él (o que se agote el enlace) lo destruye con un remate
(cámara lenta breve y explosión grande). Lo llevan `PossessionComponent.finisher_ready` / `_finisher` y
`PossessionOutline.mark_last`. En el menú principal la regla no se aplica (`last_enemy_rule`).


## Controles reasignables

Ajustes → «Controles» abre `ControlsMenu` (`scripts/ui/controls_menu.gd`): una fila por acción; se pulsa, y la
siguiente tecla o botón del ratón queda asignada (Esc cancela; si ya la usaba otra acción, se intercambian).
`KeyBindings` (`scripts/ui/key_bindings.gd`) lo aplica al InputMap, lo guarda en `ajustes.cfg` (sección
`controles`) y lo recarga al arrancar. Los textos que nombran teclas (tutorial del menú, HUD, aviso «ENTRAR» de
las terminales) usan `KeyBindings.label(accion)`. La pausa (Esc) y el sonido de la rueda no se reasignan.

## Cursor del ratón

`scripts/ui/game_cursor.gd` (lo crea `SfxHub` al arrancar) cambia el cursor del sistema por los de
`Art/Controllers and Keyboard/.../cursors.png`, ampliados x3 y animados: diana cian mientras se juega (con punto
central al apuntar el salto o pulsar), mano sobre botones y controles de ajustes, y puntero cian (pintado por código, a juego con la diana) en el resto de menús.
Las celdas de la hoja, los puntos activos y los tiempos son constantes al principio del script.

## Efecto de pantalla (monitor CRT)

`scripts/vfx/screen_fx.gd` (`ScreenFX`) es un posprocesado a pantalla completa, en la capa 8: afecta al mundo y al
menú principal, no al HUD ni a los menús superpuestos. Base sutil (barrido, viñeta, curvatura, separación de colores)
y picos: tirón al infectar o salir de un cuerpo, barrido marcado y tinte rojo en alarma, bandas rotas y pérdida de
señal al morir, fogonazo en el remate. Para añadir un pico desde otro sitio: `ScreenFX.kick(self, ScreenFX.Kick.X)`.
Se gradúa en Ajustes → Juego → «Efecto de pantalla» (Apagado / Suave / Completo; por defecto Suave) y «Reducir
destellos» quita los picos.
