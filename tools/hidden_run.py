"""在独立的隐藏桌面上运行程序：窗口照常渲染，但不会出现在用户的屏幕上，也抢不到焦点。
用法：python hidden_run.py 程序 参数...      加 --windows 会报告隐藏桌面上的窗口位置（排查用）
"""
import ctypes as C, ctypes.wintypes as W, subprocess, sys, time, msvcrt, os
k, u = C.WinDLL("kernel32", use_last_error=True), C.WinDLL("user32", use_last_error=True)


class SI(C.Structure):
    _fields_ = [("cb", W.DWORD), ("r1", W.LPWSTR), ("desktop", W.LPWSTR), ("title", W.LPWSTR)] + [(n, W.DWORD) for n in ("x", "y", "xs", "ys", "xc", "yc", "fill", "flags")] + \
               [("show", W.WORD), ("r2", W.WORD), ("r3", C.c_void_p), ("i", W.HANDLE), ("o", W.HANDLE), ("e", W.HANDLE)]


class PI(C.Structure):
    _fields_ = [("p", W.HANDLE), ("t", W.HANDLE), ("pid", W.DWORD), ("tid", W.DWORD)]


class LIM(C.Structure):   # JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    _fields_ = [("a", C.c_int64), ("b", C.c_int64), ("flags", W.DWORD), ("c", C.c_size_t), ("d", C.c_size_t), ("e", W.DWORD), ("f", C.c_size_t), ("g", W.DWORD), ("h", W.DWORD),
                ("io", C.c_uint64 * 6), ("m", C.c_size_t * 4)]


u.CreateDesktopW.restype = W.HANDLE
u.CreateDesktopW.argtypes = [W.LPCWSTR, C.c_void_p, C.c_void_p, W.DWORD, W.DWORD, C.c_void_p]
k.CreateJobObjectW.restype = W.HANDLE
k.CreateJobObjectW.argtypes = [C.c_void_p, W.LPCWSTR]
k.SetInformationJobObject.argtypes = [W.HANDLE, C.c_int, C.c_void_p, W.DWORD]
k.AssignProcessToJobObject.argtypes = [W.HANDLE, W.HANDLE]
k.WaitForSingleObject.argtypes = [W.HANDLE, W.DWORD]
k.GetExitCodeProcess.argtypes = [W.HANDLE, C.POINTER(W.DWORD)]
k.ResumeThread.argtypes = [W.HANDLE]
CB = C.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
u.EnumDesktopWindows.argtypes = [W.HANDLE, CB, W.LPARAM]


def windows(desk):
    out = []

    def f(h, _):
        if u.IsWindowVisible(h):
            t = C.create_unicode_buffer(200); u.GetWindowTextW(h, t, 200)
            r = W.RECT(); u.GetWindowRect(h, C.byref(r)); out.append((t.value, r.left, r.top, r.right, r.bottom))
        return True
    u.EnumDesktopWindows(desk, CB(f), 0)
    return out


def main(argv):
    report = argv and argv[0] == "--windows"
    argv = argv[1:] if report else argv
    name = f"agent_office_test_{os.getpid()}"
    desk = u.CreateDesktopW(name, None, None, 0, 0x10000000, None)
    if not desk:
        raise C.WinError(C.get_last_error())
    # 本进程一结束（含超时被杀），子进程跟着结束，不留残余
    job = k.CreateJobObjectW(None, None)
    lim = LIM(); lim.flags = 0x2000
    if not k.SetInformationJobObject(job, 9, C.byref(lim), C.sizeof(lim)):
        raise C.WinError(C.get_last_error())
    si, pi = SI(), PI()
    si.cb, si.desktop, si.flags = C.sizeof(SI), "winsta0\\" + name, 0x100
    hs = [msvcrt.get_osfhandle(x.fileno()) for x in (sys.stdin, sys.stdout, sys.stderr)]
    for h in hs:
        os.set_handle_inheritable(h, True)
    si.i, si.o, si.e = hs
    cmd = C.create_unicode_buffer(subprocess.list2cmdline(argv))
    if not k.CreateProcessW(None, cmd, None, None, True, 0x4 | 0x08000000, None, None, C.byref(si), C.byref(pi)):
        raise C.WinError(C.get_last_error())
    k.AssignProcessToJobObject(job, pi.p)
    k.ResumeThread(pi.t)
    seen = set()
    while k.WaitForSingleObject(pi.p, 200) == 0x102:
        if report:
            for w in windows(desk):
                if w not in seen:
                    seen.add(w); print("HIDDEN-WINDOW", w, flush=True)
    c = W.DWORD(); k.GetExitCodeProcess(pi.p, C.byref(c))
    return c.value


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
