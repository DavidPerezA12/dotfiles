# cmux: una terminal por máquina

[cmux](https://cmux.com) es una terminal para macOS basada en Ghostty, con
pestañas verticales (workspaces) y avisos de los agentes de código. La uso junto
a iTerm2 para tener **un workspace por máquina**: el MacBook, el Mac mini y el
PC con Windows. Cada uno se abre desde el menú **+** («Diseños») y trae dos
pestañas: `btop` y `fans` (ventiladores y temperaturas). Al salir de ellas queda
la terminal de esa máquina.

Se instala con `brew install --cask cmux` (está en [Brewfile.apps](../Brewfile.apps));
`btop` y `macmon` vienen del [Brewfile](../Brewfile).

## Qué hay en este repo

| Archivo | Qué hace |
| --- | --- |
| [config/cmux/appearance.ghostty](../config/cmux/appearance.ghostty) | Apariencia compartida: los paneles no se atenúan al perder el foco |
| [bin/fans](../bin/fans) | Ventiladores, temperatura de CPU y GPU y consumo de un Mac con Apple Silicon, con `macmon` y sin `sudo`. `fans -Watch [segundos]` lo repite |
| [zshrc](../zshrc), bloque `cmux` | La función `conectar`, los alias `mini` y `legion`, y la conexión automática de los workspaces de otras máquinas |
| [Makefile](../Makefile), `make cmux` | Incluye `appearance.ghostty` en la config de cmux y enlaza `fans` en `~/.local/bin` (con copia de lo que hubiera) |

Después de `make cmux`, recarga la config de cmux con ⌘⇧, (o
`cmux reload-config`) y abre una terminal nueva para que cargue el `zshrc`.

## Conectar a otra máquina

`conectar` usa los hosts SSH `macmini` y `legion` de
[config/ssh/config](../config/ssh/config); sus nombres reales van en
`~/.ssh/config.local`.

- `mini` o `legion` entran en esa máquina **en la misma terminal**, sin crear
  otro workspace.
- `mini btop` o `legion fans` ejecutan la orden allí y luego dejan la terminal
  abierta (zsh en el mini, PowerShell en el PC). En el PC, `btop` y `fans` son
  funciones de su perfil de PowerShell.
- Dentro de cmux, una terminal cuyo workspace se llame «Mac mini…» o
  «PC Legion…» se conecta sola al abrirse, también cuando cmux restaura los
  workspaces al reabrirse.
- Si la conexión se corta (`ssh` sale con 255, por ejemplo por un microcorte de
  Wi-Fi), reintenta cada 5 s hasta 12 veces seguidas. Ctrl-C lo para; salir con
  `exit` no reintenta.
- En el propio Mac mini no se conecta a nada: allí los diseños usan sus propios
  scripts y la autoconexión está desactivada (se detecta con `sysctl hw.model`).

## Los diseños

Los diseños son entradas `"actions"` de tipo `"workspace"` en
`~/.config/cmux/cmux.json` (JSON con comentarios). Ese archivo no está en el
repo porque cambia en cada Mac, pero este es el patrón del diseño de una máquina
remota:

```jsonc
"actions": {
  "legion": {
    "title": "PC Legion",
    "type": "workspace",
    "workspace": {
      "name": "PC Legion",
      "color": "#E67E22",
      "cwd": "~",
      "layout": {
        "pane": { "surfaces": [
          { "type": "terminal", "name": "btop", "focus": true, "env": { "CONECTAR": "legion btop" } },
          { "type": "terminal", "name": "fans", "env": { "CONECTAR": "legion fans" } }
        ] }
      }
    }
  }
}
```

- `"pane": { "surfaces": [...] }` crea **pestañas** en un mismo panel. Con
  `direction`, `split` o `children` serían paneles divididos.
- La variable `CONECTAR` de cada pestaña le dice al `zshrc` qué ejecutar en la
  otra máquina. Para el Mac local basta `"command": "btop"`, que cmux teclea en
  la zsh nada más abrirla.
- `ui.newWorkspace.action` elige qué diseño abre ⌘N.
- Colores que uso: MacBook `#C0392B`, Mac mini `#196F3D`, PC `#E67E22`.

## Sin confirmaciones al cerrar

- En `cmux.json`, dentro de `"app"`: `"warnBeforeClosingWorkspace": false` y
  `"warnBeforeClosingTab": false`.
- El aviso «¿Cerrar pestaña?» cuando hay algo en marcha (como `btop`) es de
  Ghostty: se quita con `confirm-close-surface = false` en
  `~/.config/ghostty/config`.

## Llevar los ajustes a otro Mac

Lo que se cambia en la ventana de Ajustes de cmux (barra lateral, avisos,
copiar al seleccionar…) no va en `cmux.json`: está en las preferencias
`com.cmuxterm.app`. Para copiarlo, con cmux **cerrado** en los dos Mac, exporta
el dominio con `defaults export`, quita las claves de la cuenta de cmux,
telemetría y posiciones de ventana, y mézclalo en el otro Mac antes de
`defaults import` (que sustituye el dominio entero). Los temas importados de
iTerm2 están en `~/Library/Application Support/com.cmuxterm.app/`
(`config.ghostty` y `themes/`).

## Para agentes

El socket de cmux solo acepta procesos lanzados dentro de cmux
(`automation.socketControlMode` = `cmuxOnly`), así que la CLI `cmux` no responde
desde fuera. Un script abierto con `open -a cmux script.command` corre dentro
de cmux y desde ahí sí. Para que cierre su propio workspace al terminar:
`( sleep 1; cmux close-workspace --workspace "$CMUX_WORKSPACE_ID" --force ) &!`.
No cambies `socketControlMode` sin preguntar.

La app cmux solo existe para macOS. En Windows y Linux hay **cmux TUI**, otro
programa que corre dentro de una terminal y no tiene estos diseños.
