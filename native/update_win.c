// Actualizaciones del Vein instalado: pregunta a GitHub desde otro hilo si salió una versión, deja
// que update.ps1 la instale sin ventana y vuelve a abrir el programa.
#include <windows.h>
#include <winhttp.h>
#include <stdint.h>

#pragma comment(lib, "winhttp.lib")

BOOL vein_beside(wchar_t *out, DWORD cap, const wchar_t *name);

enum { CHECK_IDLE, CHECK_RUNNING, CHECK_NEWER, CHECK_CURRENT, CHECK_FAILED };

static volatile LONG g_check;
static volatile LONG g_latest;
static HANDLE g_process;

// Versiones como un número, para compararlas: 0.1.6 es 1006.
static LONG packed(DWORD major, DWORD minor, DWORD patch) { return (LONG)(major * 1000000 + minor * 1000 + patch); }

// La versión del programa que está corriendo. Se lee de su recurso, no del archivo, que puede
// haber sido reemplazado por una actualización.
static LONG own_version(void) {
    HRSRC found = FindResourceW(NULL, MAKEINTRESOURCEW(1), MAKEINTRESOURCEW(16));
    if (!found) return 0;
    DWORD size = SizeofResource(NULL, found);
    const DWORD *data = (const DWORD *)LockResource(LoadResource(NULL, found));
    for (DWORD i = 0; data && i + 4 <= size / sizeof(DWORD); i++) {
        // Marca de VS_FIXEDFILEINFO; después vienen la estructura y los dos números de versión.
        if (data[i] == 0xFEEF04BD) return packed(HIWORD(data[i + 2]), LOWORD(data[i + 2]), HIWORD(data[i + 3]));
    }
    return 0;
}

// Saca la versión de ".../releases/tag/v1.2.3". 0 si es otra cosa.
static LONG tag_version(const wchar_t *url) {
    static const wchar_t mark[] = L"/releases/tag/v";
    const wchar_t *at = wcsstr(url, mark);
    if (!at) return 0;
    at += sizeof(mark) / sizeof(mark[0]) - 1;
    DWORD part[3] = {0, 0, 0};
    for (int i = 0; i < 3; i++) {
        if (*at < L'0' || *at > L'9') return 0;
        while (*at >= L'0' && *at <= L'9') {
            part[i] = part[i] * 10 + (DWORD)(*at++ - L'0');
            if (part[i] > 999) return 0;
        }
        if (i < 2 && *at++ != L'.') return 0;
    }
    return *at ? 0 : packed(part[0], part[1], part[2]);
}

// La página de la última versión estable redirige a su etiqueta. No hace falta leer nada más
// ni gastar el cupo de la API.
static LONG latest_version(void) {
    LONG version = 0;
    HINTERNET session = WinHttpOpen(L"Vein", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    HINTERNET host = NULL, request = NULL;
    if (session) {
        (void)WinHttpSetTimeouts(session, 10000, 10000, 10000, 10000);
        host = WinHttpConnect(session, L"github.com", INTERNET_DEFAULT_HTTPS_PORT, 0);
    }
    if (host) request = WinHttpOpenRequest(host, L"HEAD", L"/DevModee/Vein/releases/latest", NULL, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE);
    DWORD off = WINHTTP_DISABLE_REDIRECTS;
    if (request && WinHttpSetOption(request, WINHTTP_OPTION_DISABLE_FEATURE, &off, sizeof(off)) &&
        WinHttpSendRequest(request, WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0) &&
        WinHttpReceiveResponse(request, NULL)) {
        wchar_t location[512];
        DWORD size = sizeof(location);
        if (WinHttpQueryHeaders(request, WINHTTP_QUERY_LOCATION, WINHTTP_HEADER_NAME_BY_INDEX, location, &size, WINHTTP_NO_HEADER_INDEX))
            version = tag_version(location);
    }
    if (request) WinHttpCloseHandle(request);
    if (host) WinHttpCloseHandle(host);
    if (session) WinHttpCloseHandle(session);
    return version;
}

static DWORD WINAPI check(void *arg) {
    (void)arg;
    LONG have = own_version();
    LONG latest = latest_version();
    InterlockedExchange(&g_latest, latest);
    InterlockedExchange(&g_check, !have || !latest ? CHECK_FAILED : latest > have ? CHECK_NEWER : CHECK_CURRENT);
    return 0;
}

// 1 si arrancó la consulta.
int32_t vein_check_start(void) {
    if (InterlockedCompareExchange(&g_check, CHECK_RUNNING, CHECK_IDLE) != CHECK_IDLE) return 0;
    HANDLE thread = CreateThread(NULL, 0, check, NULL, 0, NULL);
    if (!thread) {
        InterlockedExchange(&g_check, CHECK_IDLE);
        return 0;
    }
    CloseHandle(thread);
    return 1;
}

// 0 nada, 1 consultando, 2 hay una más nueva, 3 ya es la última, 4 no se pudo. El resultado se lee una vez.
int32_t vein_check_state(void) {
    LONG state = InterlockedCompareExchange(&g_check, CHECK_IDLE, CHECK_IDLE);
    if (state > CHECK_RUNNING) InterlockedExchange(&g_check, CHECK_IDLE);
    return (int32_t)state;
}

// La versión que encontró la última consulta.
uint32_t vein_check_version(void) { return (uint32_t)InterlockedCompareExchange(&g_latest, 0, 0); }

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

// 0 nada en curso, 1 trabajando, 2 la versión nueva quedó en disco, 3 falló, 4 otra ventana está instalando.
int32_t vein_update_state(void) {
    if (!g_process) return 0;
    DWORD code = 1;
    if (WaitForSingleObject(g_process, 0) == WAIT_TIMEOUT) return 1;
    (void)GetExitCodeProcess(g_process, &code);
    CloseHandle(g_process);
    g_process = NULL;
    return code == 0 || code == 10 ? 2 : code == 11 ? 4 : 3;
}

// Abre el vein.exe que está al lado, que después de actualizar es el nuevo.
int32_t vein_update_relaunch(void) {
    wchar_t exe[1024], line[1032];
    if (!vein_beside(exe, 1024, L"vein.exe")) return 0;
    lstrcpyW(line, L"\"");
    lstrcatW(line, exe);
    lstrcatW(line, L"\"");
    STARTUPINFOW si = {.cb = sizeof(si)};
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(exe, line, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi)) return 0;
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return 1;
}
