// Un servidor COM de un solo uso por consola. No lanza ni vuelve a interpretar el comando.
// ABI de Microsoft, src/host/proxy/ITerminalHandoff.idl (MIT, conpty-LICENSE.txt).
#define COBJMACROS
#include <windows.h>
#include <objbase.h>
#include <stdint.h>
#include <string.h>

BOOL vein_beside(wchar_t *, DWORD, const wchar_t *);
static const GUID vein_class = {0x3480fb5c,0xe92a,0x40b9,{0x9b,0x3b,0x40,0x20,0x37,0xe3,0x8c,0x3c}};
static const GUID handoff3 = {0x6f23da90,0x15c5,0x4203,{0x9d,0xb0,0x64,0xe7,0x3f,0x1b,0x1b,0x00}};
static const GUID unknown = {0,0,0,{0xc0,0,0,0,0,0,0,0x46}};
static const GUID factory_id = {1,0,0,{0xc0,0,0,0,0,0,0,0x46}};

static HRESULT (WINAPI *pack)(HANDLE,HANDLE,HANDLE,HPCON *);
static HRESULT (WINAPI *resize_pc)(HPCON,COORD);
static HRESULT (WINAPI *release_pc)(HPCON);
static HRESULT (WINAPI *reparent)(HPCON,HWND);
static HRESULT (WINAPI *show_pc)(HPCON,BOOL);
static void (WINAPI *close_pc)(HPCON);

static HANDLE ready, finished, input, output, writer, wake;
static HPCON pc;
static LONG claimed;
static int shell = 1;

// El hilo de dibujo no se bloquea si el programa deja de leer durante un pegado.
#define TX_CAP (4u * 1024 * 1024)
static BYTE *queue;
static DWORD head, count;
static SRWLOCK lock = SRWLOCK_INIT;
static BOOL stopping;

static DWORD WINAPI write_input(void *unused) {
    (void)unused;
    for (;;) {
        WaitForSingleObject(wake, INFINITE);
        for (;;) {
            AcquireSRWLockExclusive(&lock);
            DWORD n = min(count, TX_CAP - head);
            BOOL done = stopping;
            ReleaseSRWLockExclusive(&lock);
            if (done) return 0;
            if (!n) break;
            DWORD sent;
            if (!WriteFile(input, queue + head, n, &sent, NULL) || !sent) return 0;
            AcquireSRWLockExclusive(&lock);
            head = (head + sent) % TX_CAP;
            count -= sent;
            ReleaseSRWLockExclusive(&lock);
        }
    }
}

int32_t vein_handoff_send(const BYTE *data, DWORD n) {
    if (!pc || !n) return 0;
    AcquireSRWLockExclusive(&lock);
    n = min(n, TX_CAP - count);
    DWORD tail = (head + count) % TX_CAP;
    DWORD first = min(n, TX_CAP - tail);
    memcpy(queue + tail, data, first);
    memcpy(queue, data + first, n - first);
    count += n;
    ReleaseSRWLockExclusive(&lock);
    SetEvent(wake);
    return (int32_t)n;
}

int32_t vein_handoff_read(BYTE *dst, DWORD capacity) {
    DWORD n = 0;
    if (!pc || !PeekNamedPipe(output, NULL, 0, NULL, &n, NULL)) return -1;
    if (!n) return 0;
    if (!ReadFile(output, dst, min(n, capacity), &n, NULL)) return -1;
    return (int32_t)n;
}

int32_t vein_handoff_size(DWORD cols, DWORD rows, HWND window) {
    if (!pc) return 0;
    COORD size = {(SHORT)min(cols,32767u), (SHORT)min(rows,32767u)};
    HRESULT hr = resize_pc(pc, size);
    if (window) {
        reparent(pc, window);
        show_pc(pc, TRUE);
        release_pc(pc);
    }
    return SUCCEEDED(hr);
}

static void drop(HANDLE h) { if (h) CloseHandle(h); }

int32_t vein_handoff_close(void) {
    if (!pc) return 0;
    AcquireSRWLockExclusive(&lock);
    stopping = TRUE;
    ReleaseSRWLockExclusive(&lock);
    SetEvent(wake);
    while (WaitForSingleObject(writer, 20) == WAIT_TIMEOUT) CancelSynchronousIo(writer);
    drop(writer);
    drop(wake);
    HeapFree(GetProcessHeap(), 0, queue);
    drop(input);
    drop(output);
    close_pc(pc);
    pc = NULL;
    SetEvent(finished);
    return 1;
}

static BOOL copy_handle(HANDLE from, HANDLE *to) {
    return DuplicateHandle(GetCurrentProcess(), from, GetCurrentProcess(), to, 0, FALSE, DUPLICATE_SAME_ACCESS);
}

static HRESULT STDMETHODCALLTYPE adopt(IUnknown *self, HANDLE *in, HANDLE *out, HANDLE signal,
                                       HANDLE reference, HANDLE server, HANDLE client, const void *startup) {
    (void)self;
    if (!in || !out || !startup) return E_POINTER;
    *in = *out = NULL;
    if (InterlockedCompareExchange(&claimed, 1, 0)) return E_UNEXPECTED;
    HANDLE s = NULL, ref = NULL, sig = NULL, reader = NULL, sink = NULL;
    HRESULT hr = E_FAIL;
    wchar_t path[1024];
    DWORD len = ARRAYSIZE(path);
    if (QueryFullProcessImageNameW(client, 0, path, &len)) {
        while (len && path[len-1] != L'\\') len--;
        if (!lstrcmpiW(path+len,L"cmd.exe")) shell = 2;
        if (!lstrcmpiW(path+len,L"powershell.exe")) shell = 3;
        if (!lstrcmpiW(path+len,L"pwsh.exe")) shell = 4;
    }
    queue = HeapAlloc(GetProcessHeap(), 0, TX_CAP);
    wake = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!queue || !wake || !CreatePipe(&reader,&input,NULL,131072) || !CreatePipe(&output,&sink,NULL,131072) ||
        !copy_handle(server,&s) || !copy_handle(reference,&ref) || !copy_handle(signal,&sig)) goto fail;
    writer = CreateThread(NULL,0,write_input,NULL,0,NULL);
    if (!writer) goto fail;
    hr = pack(s,ref,sig,&pc);
    if (FAILED(hr)) goto fail;
    // El stub RPC entrega los extremos [out] a OpenConsole. ConPTY posee los tres duplicados.
    *in = reader;
    *out = sink;
    SetEvent(ready);
    return S_OK;
fail:
    if (writer) {
        AcquireSRWLockExclusive(&lock);
        stopping = TRUE;
        ReleaseSRWLockExclusive(&lock);
        SetEvent(wake);
        WaitForSingleObject(writer, INFINITE);
        drop(writer);
    }
    if (queue) HeapFree(GetProcessHeap(),0,queue);
    drop(wake); drop(reader); drop(sink); drop(input); drop(output); drop(s); drop(ref); drop(sig);
    return hr;
}

// Ambos objetos tienen vida de proceso. La fábrica atiende una sola activación.
static ULONG STDMETHODCALLTYPE retain(IUnknown *p) { (void)p; return 2; }
static ULONG STDMETHODCALLTYPE release(IUnknown *p) { (void)p; return 1; }
static HRESULT STDMETHODCALLTYPE query(IUnknown *p, REFIID id, void **out) {
    if (!out) return E_POINTER;
    *out = NULL;
    if (!IsEqualGUID(id,&unknown) && !IsEqualGUID(id,&handoff3)) return E_NOINTERFACE;
    *out = p;
    return S_OK;
}
static struct {
    IUnknownVtbl base;
    HRESULT (STDMETHODCALLTYPE *accept)(IUnknown *,HANDLE *,HANDLE *,HANDLE,HANDLE,HANDLE,HANDLE,const void *);
} methods = {{query,retain,release},adopt};
static IUnknown terminal = {&methods.base};
static HRESULT STDMETHODCALLTYPE factory_query(IClassFactory *p, REFIID id, void **out) {
    if (!out) return E_POINTER;
    *out = NULL;
    if (!IsEqualGUID(id,&unknown) && !IsEqualGUID(id,&factory_id)) return E_NOINTERFACE;
    *out = p;
    return S_OK;
}
static ULONG STDMETHODCALLTYPE factory_add(IClassFactory *p) { (void)p; return 2; }
static ULONG STDMETHODCALLTYPE factory_release(IClassFactory *p) { (void)p; return 1; }
static HRESULT STDMETHODCALLTYPE make(IClassFactory *p, IUnknown *outer, REFIID id, void **out) {
    (void)p;
    if (outer) return CLASS_E_NOAGGREGATION;
    return query(&terminal,id,out);
}
static HRESULT STDMETHODCALLTYPE hold(IClassFactory *p, BOOL on) { (void)p; (void)on; return S_OK; }
static IClassFactoryVtbl factory_methods = {factory_query,factory_add,factory_release,make,hold};
static IClassFactory factory = {&factory_methods};

// El hilo principal queda libre para inicializar el apartamento STA de la interfaz.
static DWORD WINAPI serve(void *arg) {
    (void)arg;
    DWORD cookie;
    if (FAILED(CoInitializeEx(NULL,COINIT_MULTITHREADED))) return 0;
    if (FAILED(CoRegisterClassObject(&vein_class,(IUnknown *)&factory,CLSCTX_LOCAL_SERVER,REGCLS_SINGLEUSE,&cookie))) {
        CoUninitialize();
        return 0;
    }
    DWORD result = WaitForSingleObject(ready,30000);
    CoRevokeClassObject(cookie);
    // El apartamento debe seguir vivo hasta que RPC haya devuelto los handles.
    if (result == WAIT_OBJECT_0) WaitForSingleObject(finished,INFINITE);
    CoUninitialize();
    return 0;
}

int32_t vein_handoff_wait(void) {
    wchar_t path[1024];
    if (!vein_beside(path,ARRAYSIZE(path),L"conpty.dll")) return 0;
    HMODULE m = LoadLibraryExW(path,NULL,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!m) return 0;
#define LOAD(fn,name) if (!(fn = (void *)GetProcAddress(m, "Conpty" name "PseudoConsole"))) return 0
    LOAD(pack,"Pack");
    LOAD(resize_pc,"Resize");
    LOAD(release_pc,"Release");
    LOAD(reparent,"Reparent");
    LOAD(show_pc,"ShowHide");
    LOAD(close_pc,"Close");
#undef LOAD
    ready = CreateEventW(NULL, TRUE, FALSE, NULL);
    finished = CreateEventW(NULL, TRUE, FALSE, NULL);
    if (!ready || !finished) return 0;
    HANDLE thread = CreateThread(NULL,0,serve,NULL,0,NULL);
    if (!thread) return 0;
    HANDLE waits[] = {ready,thread};
    DWORD result = WaitForMultipleObjects(2,waits,FALSE,32000);
    drop(thread);
    return result == WAIT_OBJECT_0 ? shell : 0;
}
