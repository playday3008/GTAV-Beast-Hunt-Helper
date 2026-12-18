//! Win32 declarations used by the helper: re-exports from `std.os.windows` and the kernel32 and user32 functions std does not provide, grouped by the DLL that exports them.

const std = @import("std");
const w = std.os.windows;

pub const BOOL = w.BOOL;
pub const UINT = w.UINT;
pub const DWORD = w.DWORD;

pub const LPVOID = w.LPVOID;
pub const LPCVOID = w.LPCVOID;
pub const HANDLE = w.HANDLE;
pub const HINSTANCE = w.HINSTANCE;
pub const HMODULE = w.HMODULE;
pub const HWND = w.HWND;

pub const LPCSTR = w.LPCSTR;
pub const LPCWSTR = w.LPCWSTR;

pub const COORD = w.COORD;
pub const SRWLOCK = w.SRWLOCK;

pub const INVALID_HANDLE_VALUE = w.INVALID_HANDLE_VALUE;
pub const Win32Error = w.Win32Error;

pub const GetCurrentProcessId = w.GetCurrentProcessId;
pub const GetCurrentThreadId = w.GetCurrentThreadId;
pub const GetLastError = w.GetLastError;

pub const kernel32 = struct {
    pub extern "kernel32" fn AttachConsole(
        dwProcessId: DWORD,
    ) callconv(.winapi) BOOL;

    pub extern "kernel32" fn AllocConsole() callconv(.winapi) BOOL;

    pub extern "kernel32" fn GetStdHandle(
        nStdHandle: DWORD,
    ) callconv(.winapi) ?HANDLE;

    pub extern "kernel32" fn SetConsoleScreenBufferSize(
        hConsoleOutput: HANDLE,
        dwSize: COORD,
    ) callconv(.winapi) BOOL;

    pub extern "kernel32" fn FreeConsole() callconv(.winapi) BOOL;

    pub extern "kernel32" fn GetModuleHandleW(
        lpModuleName: ?LPCWSTR,
    ) callconv(.winapi) ?HMODULE;

    pub extern "kernel32" fn AcquireSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) void;

    pub extern "kernel32" fn TryAcquireSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) w.BOOLEAN;

    pub extern "kernel32" fn ReleaseSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) void;

    pub extern "kernel32" fn GetConsoleMode(
        hConsoleHandle: HANDLE,
        lpMode: *DWORD,
    ) callconv(.winapi) BOOL;

    pub extern "kernel32" fn SetConsoleMode(
        hConsoleHandle: HANDLE,
        dwMode: DWORD,
    ) callconv(.winapi) BOOL;

    pub extern "kernel32" fn WriteFile(
        hFile: HANDLE,
        lpBuffer: LPCVOID,
        nNumberOfBytesToWrite: DWORD,
        lpNumberOfBytesWritten: ?*DWORD,
        lpOverlapped: ?LPVOID,
    ) callconv(.winapi) BOOL;

    /// `GetStdHandle` argument for the standard output device, `(DWORD)-11`.
    pub const STD_OUTPUT_HANDLE: DWORD = @bitCast(@as(i32, -11));

    /// `SetConsoleMode` flag that makes a console output buffer interpret virtual terminal sequences such as colours.
    pub const ENABLE_VIRTUAL_TERMINAL_PROCESSING: DWORD = 0x0004;
};

pub const user32 = struct {
    pub extern "user32" fn MessageBoxA(
        hWnd: ?HWND,
        lpText: ?LPCSTR,
        lpCaption: ?LPCSTR,
        uType: MESSAGEBOX_STYLE,
    ) callconv(.winapi) c_int;

    /// `uType` flags of `MessageBoxA`, the `MB_*` constants as fields.
    pub const MESSAGEBOX_STYLE = packed struct(UINT) {
        /// Bits 0-3: Button type
        button_type: enum(u4) {
            /// MB_OK
            ok = 0x0,
            /// MB_OKCANCEL
            ok_cancel = 0x1,
            /// MB_ABORTRETRYIGNORE
            abort_retry_ignore = 0x2,
            /// MB_YESNOCANCEL
            yes_no_cancel = 0x3,
            /// MB_YESNO
            yes_no = 0x4,
            /// MB_RETRYCANCEL
            retry_cancel = 0x5,
            /// MB_CANCELTRYCONTINUE
            cancel_try_continue = 0x6,
            _,
        } = .ok,

        /// Bits 4-7: Icon type
        icon_type: enum(u4) {
            none = 0x0,
            /// MB_ICONSTOP / MB_ICONERROR / MB_ICONHAND (0x10)
            stop = 0x1,
            /// MB_ICONQUESTION (0x20)
            question = 0x2,
            /// MB_ICONEXCLAMATION / MB_ICONWARNING (0x30)
            exclamation = 0x3,
            /// MB_ICONINFORMATION / MB_ICONASTERISK (0x40)
            information = 0x4,
            _,
        } = .none,

        /// Bits 8-11: Default button
        default_button: enum(u4) {
            /// MB_DEFBUTTON1
            button1 = 0x0,
            /// MB_DEFBUTTON2
            button2 = 0x1,
            /// MB_DEFBUTTON3
            button3 = 0x2,
            /// MB_DEFBUTTON4
            button4 = 0x3,
            _,
        } = .button1,

        /// Bits 12-13: Modality
        modality: enum(u2) {
            /// MB_APPLMODAL
            application = 0x0,
            /// MB_SYSTEMMODAL
            system = 0x1,
            /// MB_TASKMODAL
            task = 0x2,
            _,
        } = .application,

        /// Bit 14: MB_HELP (0x4000)
        help: bool = false,

        /// Bit 15: Reserved
        _reserved1: u1 = 0,

        /// Bit 16: MB_SETFOREGROUND (0x10000)
        set_foreground: bool = false,

        /// Bit 17: MB_DEFAULT_DESKTOP_ONLY (0x20000)
        default_desktop_only: bool = false,

        /// Bit 18: MB_TOPMOST (0x40000)
        topmost: bool = false,

        /// Bit 19: MB_RIGHT (0x80000)
        right: bool = false,

        /// Bit 20: MB_RTLREADING (0x100000)
        rtl_reading: bool = false,

        /// Bit 21: MB_SERVICE_NOTIFICATION (0x200000)
        service_notification: bool = false,

        /// Bits 22-31: Reserved
        _reserved2: u10 = 0,

        /// Convert to raw UINT value for Windows API
        pub fn toUint(self: @This()) UINT {
            return @bitCast(self);
        }

        /// Create from raw UINT value
        pub fn fromUint(value: UINT) @This() {
            return @bitCast(value);
        }
    };
};
