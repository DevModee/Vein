# Vein

Terminal nativa y personal, escrita en [Blood](https://blood-lang.org). Venas agrupadas por proyecto, paneles que se dividen, sesiones que vuelven al abrir y una vista del uso de Claude Code y Codex leída de este equipo.

![Vein](brand/vein-icon.svg)

## Instalar

Hace falta Blood 0.0.25.

Windows:

    blood build vein.main -o build/vein.exe
    Instalar.cmd

`Instalar.cmd` también anda con doble clic. Vein queda en el menú Inicio, como `vein` en Win+R y como "Abrir en Vein" en el clic derecho de las carpetas. `Instalar.cmd -SinExplorador` no toca el clic derecho e `Instalar.cmd -Desinstalar` saca todo.

macOS y Linux: `scripts/install.sh`. El código compila para los dos, pero todavía no se probó en una máquina real.

## Atajos

| Acción | Windows y Linux | macOS |
|---|---|---|
| Nueva vena | Ctrl+Shift+T | ⌘T |
| Nueva vena en una carpeta | Ctrl+Shift+O | ⌘O |
| Reabrir una vena cerrada | Ctrl+Shift+H | ⇧⌘H |
| Cerrar panel | Ctrl+Shift+W | ⌘W |
| Vena siguiente, anterior | Ctrl+Tab, Ctrl+Shift+Tab | ⌃⇥, ⌃⇧⇥ |
| Ir a la vena 1 a 9 | Ctrl+1 a Ctrl+9 | ⌘1 a ⌘9 |
| Dividir a la derecha, abajo | Alt+Shift++, Alt+Shift+- | ⌘D, ⇧⌘D |
| Cambiar de panel | Alt+flechas | ⌥⌘+flechas |
| Paleta de comandos | Ctrl+Shift+P | ⇧⌘P |
| Buscar | Ctrl+Shift+F | ⌘F |
| Uso de agentes | Ctrl+Shift+U | ⌘U |
| Mostrar u ocultar las venas | Ctrl+Shift+B | ⌘B |
| Limpiar | Ctrl+Shift+K | ⌘K |
| Copiar, pegar | Ctrl+C con selección, Ctrl+V | ⌘C, ⌘V |

## Datos

La sesión guarda carpetas, nombres y divisiones, nunca la salida ni los comandos. Vive en `%LOCALAPPDATA%\Vein`, `~/Library/Application Support/Vein` o `~/.local/share/vein`. Vein no tiene telemetría.

## Letras y logos

La terminal usa [Maple Mono](https://github.com/subframe7536/maple-font), redondeada y con ligaduras. La interfaz usa Vein Sans, una versión de [Google Sans Flex](https://github.com/googlefonts/googlesans-flex) con las puntas redondeadas que arma `scripts/fonts.py`. Las dos son OFL 1.1 y vienen en `assets/fonts` con sus licencias.

Los logos de Claude, OpenAI, Gemini y opencode son los originales, tomados de [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT). Cada marca es de su dueño.

## Desarrollo

    blood check
    blood lint
    blood test
    blood build vein.main --dev -o build/vein-dev.exe
