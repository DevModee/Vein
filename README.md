# Vein

Terminal nativa y personal, escrita en [Blood](https://blood-lang.org). Pestañas y paneles que se dividen, sesiones que vuelven al abrir y una vista del uso de Claude Code y Codex leída de este equipo.

![Vein](brand/vein-icon.svg)

## Instalar

Hace falta Blood 0.0.25.

Windows:

    blood build vein.main -o build/vein.exe
    powershell -ExecutionPolicy Bypass -File scripts/install.ps1

Queda en el menú Inicio y como `vein` en Win+R. Con `-Explorador` suma "Abrir en Vein" al clic derecho en carpetas y con `-Desinstalar` se va.

macOS y Linux: `scripts/install.sh`. El código compila para los dos, pero todavía no se probó en una máquina real.

## Atajos

| Acción | Windows y Linux | macOS |
|---|---|---|
| Nueva vena | Ctrl+Shift+T | ⌘T |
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

## Desarrollo

    blood check
    blood lint
    blood test
    blood build vein.main --dev -o build/vein-dev.exe
