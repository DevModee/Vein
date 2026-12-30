// Lanza update.ps1 sin ventana y avisa cómo terminó. Solo existe junto a un Vein instalado.
#include <windows.h>
#include <stdint.h>

BOOL vein_beside(wchar_t *out, DWORD cap, const wchar_t *name);

static HANDLE g_process;

// 1 si arrancó. Sin update.ps1 al lado (una copia compilada a mano) no hace nada.
int32_t vein_update_start(void) {
    if (g_process) return 0;
    wchar_t script[1024], system[MAX_PATH], line[2048];
    if (!vein_beside(script, 1024, L"update.ps1") || !GetSystemDirectoryW(system, MAX_PATH)) return 0;
    lstrcpyW(line, L"\"");
    lstrcatW(line, system);
    lstrcatW(line, L"\\WindowsPowerShell\\v1.0\\powershell.exe\" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"");
    lstrcatW(line, script);
    lstrcatW(line, L"\"");
    STARTUPINFOW si = {.cb = sizeof(si)};
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(NULL, line, NULL, NULL, FALSE, CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS, NULL, system, &si, &pi)) return 0;
    CloseHandle(pi.hThread);
    g_process = pi.hProcess;
    return 1;
}

// 0 nada en curso, 1 trabajando, 2 recién actualizado, 3 terminó sin cambios.
int32_t vein_update_state(void) {
    if (!g_process) return 0;
    DWORD code = 0;
    if (WaitForSingleObject(g_process, 0) == WAIT_TIMEOUT) return 1;
    (void)GetExitCodeProcess(g_process, &code);
    CloseHandle(g_process);
    g_process = NULL;
    return code == 10 ? 2 : 3;
}
