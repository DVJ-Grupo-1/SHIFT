# SHIFTBOUND

**Tagline:** *Hackea, posee y sobrevive a cada SHIFT del sistema.*

## Descripción
SHIFTBOUND es un action-stealth top-down para Windows PC en el que controlas una entidad digital atrapada en una instalación automatizada. La mecánica central consiste en hacer **SHIFT de cuerpo**: alternar entre forma digital y robots poseídos para superar seguridad, resolver rutas y llegar al núcleo de escape.

## Mecánicas principales
- **SHIFT de estado**: forma digital (rápida y frágil) ↔ cuerpo robótico (resistente y con habilidades específicas).
- **Posesión táctica**: cada tipo de robot abre opciones distintas (combate, acceso, movilidad).
- **Riesgo/recompensa**: abandonar un cuerpo en mal momento puede bloquear rutas o exponerte.
- **IA reactiva**: guardias y drones cambian patrulla, búsqueda y bloqueo según tus patrones de juego.

## Tecnología y plataforma
- **Motor:** Godot (preferente)
- **Plataforma objetivo:** Windows PC

## Estado del desarrollo
- **Fase actual:** preproducción cerrada y planificación de vertical slice.
- **Próximo hito:** prototipo funcional con 1 nivel demostrable.

## Equipo
- DE SANTIAGO SOTO JAVIER
- SANCHEZ DEL CAMPO HUGO
- SEBASTIANI DAMAS SANTIAGO DANIEL
- ALVARO TAMAKI

## Plan de trabajo
- **6 nov.**: GDD definitivo y planificación técnica.
- **4 dic.**: prototipo funcional (vertical slice jugable).
- **18 dic.**: teaser + presentación pública + demo en directo.

## Estructura del proyecto

| Carpeta | Qué hay |
|---|---|
| `art/` | Gráficos: `characters/` (jugador y enemigos), `tilesets/`, `backgrounds/`, `props/`, `ui/`, `vfx/` |
| `audio/` | `music/`, `sfx/` (efectos), `voice/` (voces del prota) y `misc/` (pistas sueltas sin usar y la alarma) |
| `levels/` | Escenas de los niveles, la secuencia (`secuencia_niveles.tres`), el tileset y su `LEEME.md` |
| `scenes/` | Escenas reutilizables: `characters/`, `projectiles/`, `level/` (enchufe, terminal, láser…), `components/`, `ui/` y `legacy/` (pruebas antiguas que ya no se usan) |
| `scripts/` | Código: `player/`, `characters/`, `states/` (máquina de estados), `components/`, `combat/`, `projectiles/`, `movement/`, `navigation/`, `level/`, `ui/`, `vfx/`, `audio/` |
| `tools/` | Generador de niveles (`build_levels.gd`, `make_level_maps.py`, `levels/*.txt`) y scripts de sonido |
| `docs/` | Documentos de diseño |

Los nombres de archivo de los niveles no se cambian: el progreso guardado los usa como clave.
