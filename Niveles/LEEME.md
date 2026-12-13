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

## Niveles generados desde texto
`nivel_01` a `nivel_04` salen de los mapas de `tools/levels/*.txt`. Para cambiarlos,
edita el mapa (la leyenda está al principio de `tools/build_levels.gd`) y regenera:

    godot --headless --path . --script tools/build_levels.gd

Regenerar sobrescribe esas escenas, así que no las retoques a mano en el editor.
