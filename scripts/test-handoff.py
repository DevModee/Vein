"""Run on Windows 11 after Install.cmd -DefaultTerminal. Never changes the default."""
import ctypes as c
from ctypes import wintypes as w
from pathlib import Path
import subprocess
import tempfile
import time
import winreg

user = c.WinDLL("user32")
kernel = c.WinDLL("kernel32")
kernel.OpenProcess.restype = w.HANDLE
kernel.QueryFullProcessImageNameW.argtypes = (w.HANDLE, w.DWORD, w.LPWSTR, c.POINTER(w.DWORD))
kernel.CloseHandle.argtypes = (w.HANDLE,)
user.IsWindowVisible.argtypes = (w.HWND,)
user.GetWindowThreadProcessId.argtypes = (w.HWND, c.POINTER(w.DWORD))
with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\App Paths\vein.exe") as key:
    vein = Path(winreg.QueryValueEx(key, "")[0])


def windows():
    found = set()

    @c.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
    def visit(hwnd, _):
        if user.IsWindowVisible(hwnd):
            pid = w.DWORD()
            user.GetWindowThreadProcessId(hwnd, c.byref(pid))
            handle = kernel.OpenProcess(0x1000, False, pid)
            if handle:
                name = c.create_unicode_buffer(32768)
                length = w.DWORD(len(name))
                if kernel.QueryFullProcessImageNameW(handle, 0, name, c.byref(length)) and Path(name.value) == vein:
                    found.add(pid.value)
                kernel.CloseHandle(handle)
        return True

    user.EnumWindows(visit, 0)
    return found


def wait_until(condition):
    deadline = time.monotonic() + 12
    while not condition():
        if time.monotonic() > deadline:
            raise TimeoutError("Expected a Vein window for each new console and the original client to exit")
        time.sleep(0.1)


def test():
    before = windows()
    clients = []
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        try:
            for name, code in (("cmd", 37), ("powershell", 42)):
                if name == "cmd":
                    # Wait for a file instead of sending input to a desktop window.
                    (root / "wait.cmd").write_text(
                        "@echo off\necho ready>cmd.ready\n:poll\nif exist cmd.done exit /b 37\n"
                        "timeout /t 1 /nobreak >nul\ngoto poll\n", encoding="ascii")
                    args = ["cmd.exe", "/d", "/c", r".\wait.cmd"]
                else:
                    args = ["powershell.exe", "-NoProfile", "-Command",
                            "$PID | Set-Content powershell.ready -Encoding ASCII; "
                            "while (!(Test-Path powershell.done)) { Start-Sleep -Milliseconds 100 }; exit 42"]
                process = subprocess.Popen(args, cwd=root, creationflags=subprocess.CREATE_NEW_CONSOLE)
                clients.append((name, process, code))
                wait_until(lambda: (root / (name + ".ready")).exists() and len(windows() - before) == len(clients))
                if name == "powershell":
                    assert int((root / "powershell.ready").read_text()) == process.pid
            for index, (name, process, code) in enumerate(clients):
                (root / (name + ".done")).touch()
                assert process.wait(timeout=10) == code
                wait_until(lambda: len(windows() - before) == len(clients) - index - 1)
            print("Two independent windows, working directories, PowerShell PID and exit codes verified.")
        finally:
            for name, process, _ in clients:
                (root / (name + ".done")).touch()
                try:
                    process.wait(timeout=4)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()


if __name__ == "__main__":
    test()
