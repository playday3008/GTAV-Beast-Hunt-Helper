//! Win32 declarations used by the helper: re-exports from `std.os.windows` and the kernel32 and user32 functions std does not provide, grouped by the DLL that exports them.

const std = @import("std");
const w = std.os.windows;

pub const BOOL = w.BOOL;
pub const BYTE = w.BYTE;
pub const WORD = w.WORD;
pub const UINT = w.UINT;
pub const DWORD = w.DWORD;

pub const LPVOID = w.LPVOID;
pub const LPCVOID = w.LPCVOID;
pub const HANDLE = w.HANDLE;
pub const HMODULE = w.HMODULE;
pub const HINSTANCE = w.HINSTANCE;
pub const HWND = w.HWND;

pub const WCHAR = w.WCHAR;
pub const LPSTR = w.LPSTR;
pub const LPWSTR = w.LPWSTR;
pub const LPCSTR = w.LPCSTR;
pub const LPCWSTR = w.LPCWSTR;

pub const SRWLOCK = w.SRWLOCK;

pub const OVERLAPPED = extern struct {
    Internal: w.ULONG_PTR,
    InternalHigh: w.ULONG_PTR,
    u: extern union {
        s: extern struct {
            Offset: w.DWORD,
            OffsetHigh: w.DWORD,
        },
        Pointer: ?w.PVOID,
    },
    hEvent: ?w.HANDLE,
};
pub const LPOVERLAPPED = *OVERLAPPED;

pub const FILE = struct {
    /// `dwCreationDisposition` of `CreateFileW`.
    /// Not `std.os.windows.FILE.CREATE_DISPOSITION`, which holds the `NtCreateFile` values: the same numbers mean different dispositions there.
    pub const CREATION_DISPOSITION = enum(DWORD) {
        CREATE_NEW = 1,
        CREATE_ALWAYS = 2,
        OPEN_EXISTING = 3,
        OPEN_ALWAYS = 4,
        TRUNCATE_EXISTING = 5,
    };
};

pub const INVALID_HANDLE_VALUE = w.INVALID_HANDLE_VALUE;
pub const PATH_MAX_WIDE = w.PATH_MAX_WIDE;

pub const CloseHandle = w.CloseHandle;
pub const GetCurrentThreadId = w.GetCurrentThreadId;

pub const kernel32 = struct {
    pub extern "kernel32" fn GetModuleHandleW(
        lpModuleName: ?LPCWSTR,
    ) callconv(.winapi) ?HMODULE;

    pub extern "kernel32" fn GetModuleFileNameW(
        hModule: ?HMODULE,
        lpFilename: LPWSTR,
        nSize: DWORD,
    ) callconv(.winapi) DWORD;

    pub extern "kernel32" fn CreateFileW(
        lpFileName: LPCWSTR,
        dwDesiredAccess: w.ACCESS_MASK,
        dwShareMode: w.FILE.SHARE,
        lpSecurityAttributes: ?*w.SECURITY_ATTRIBUTES,
        dwCreationDisposition: FILE.CREATION_DISPOSITION,
        dwFlagsAndAttributes: w.FILE.ATTRIBUTE,
        hTemplateFile: ?HANDLE,
    ) callconv(.winapi) HANDLE;

    pub extern "kernel32" fn AcquireSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) void;

    pub extern "kernel32" fn TryAcquireSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) w.BOOLEAN;

    pub extern "kernel32" fn ReleaseSRWLockExclusive(
        SRWLock: *SRWLOCK,
    ) callconv(.winapi) void;

    pub extern "kernel32" fn WriteFile(
        hFile: HANDLE,
        lpBuffer: LPCVOID,
        nNumberOfBytesToWrite: DWORD,
        lpNumberOfBytesWritten: ?*DWORD,
        lpOverlapped: ?LPOVERLAPPED,
    ) callconv(.winapi) BOOL;

    pub extern "kernel32" fn GetCurrentProcessId() callconv(.winapi) DWORD;
};

pub const user32 = struct {
    pub extern "user32" fn MessageBoxW(
        hWnd: ?HWND,
        lpText: ?LPCWSTR,
        lpCaption: ?LPCWSTR,
        uType: MESSAGEBOX_STYLE,
    ) callconv(.winapi) MESSAGEBOX_RESULT;

    pub extern "user32" fn FindWindowExW(
        hWndParent: ?HWND,
        hWndChildAfter: ?HWND,
        lpszClass: ?LPCWSTR,
        lpszWindow: ?LPCWSTR,
    ) callconv(.winapi) ?HWND;

    pub extern "user32" fn GetWindowThreadProcessId(
        hWnd: HWND,
        lpdwProcessId: ?*DWORD,
    ) callconv(.winapi) DWORD;

    /// `uType` flags of `MessageBoxW`, the `MB_*` constants without the `MB_` prefix.
    pub const MESSAGEBOX_STYLE = packed struct(UINT) {
        /// Bits 0-3, `MB_TYPEMASK` (0xF): the buttons.
        TYPE: enum(u4) {
            /// `MB_OK` (0x0)
            OK = 0,
            /// `MB_OKCANCEL` (0x1)
            OKCANCEL = 1,
            /// `MB_ABORTRETRYIGNORE` (0x2)
            ABORTRETRYIGNORE = 2,
            /// `MB_YESNOCANCEL` (0x3)
            YESNOCANCEL = 3,
            /// `MB_YESNO` (0x4)
            YESNO = 4,
            /// `MB_RETRYCANCEL` (0x5)
            RETRYCANCEL = 5,
            /// `MB_CANCELTRYCONTINUE` (0x6)
            CANCELTRYCONTINUE = 6,
            _,
        } = .OK,

        /// Bits 4-7, `MB_ICONMASK` (0xF0): the icon.
        ICON: enum(u4) {
            /// No icon (0x0).
            NONE = 0,
            /// `MB_ICONHAND` (0x10)
            HAND = 1,
            /// `MB_ICONQUESTION` (0x20)
            QUESTION = 2,
            /// `MB_ICONEXCLAMATION` (0x30)
            EXCLAMATION = 3,
            /// `MB_ICONASTERISK` (0x40)
            ASTERISK = 4,
            /// `MB_USERICON` (0x80)
            USERICON = 8,
            _,

            /// `MB_ICONERROR` (0x10), the same icon as `HAND`.
            pub const ERROR: @This() = .HAND;
            /// `MB_ICONSTOP` (0x10), the same icon as `HAND`.
            pub const STOP: @This() = .HAND;
            /// `MB_ICONWARNING` (0x30), the same icon as `EXCLAMATION`.
            pub const WARNING: @This() = .EXCLAMATION;
            /// `MB_ICONINFORMATION` (0x40), the same icon as `ASTERISK`.
            pub const INFORMATION: @This() = .ASTERISK;
        } = .NONE,

        /// Bits 8-11, `MB_DEFMASK` (0xF00): the default button.
        DEFBUTTON: enum(u4) {
            /// `MB_DEFBUTTON1` (0x0)
            BUTTON1 = 0,
            /// `MB_DEFBUTTON2` (0x100)
            BUTTON2 = 1,
            /// `MB_DEFBUTTON3` (0x200)
            BUTTON3 = 2,
            /// `MB_DEFBUTTON4` (0x300)
            BUTTON4 = 3,
            _,
        } = .BUTTON1,

        /// Bits 12-13, `MB_MODEMASK` (0x3000): the modality.
        MODE: enum(u2) {
            /// `MB_APPLMODAL` (0x0)
            APPLMODAL = 0,
            /// `MB_SYSTEMMODAL` (0x1000)
            SYSTEMMODAL = 1,
            /// `MB_TASKMODAL` (0x2000)
            TASKMODAL = 2,
            _,
        } = .APPLMODAL,

        /// Bit 14, `MB_HELP` (0x4000).
        HELP: bool = false,
        /// Bit 15, `MB_NOFOCUS` (0x8000).
        NOFOCUS: bool = false,
        /// Bit 16, `MB_SETFOREGROUND` (0x10000).
        SETFOREGROUND: bool = false,
        /// Bit 17, `MB_DEFAULT_DESKTOP_ONLY` (0x20000).
        DEFAULT_DESKTOP_ONLY: bool = false,
        /// Bit 18, `MB_TOPMOST` (0x40000).
        TOPMOST: bool = false,
        /// Bit 19, `MB_RIGHT` (0x80000).
        RIGHT: bool = false,
        /// Bit 20, `MB_RTLREADING` (0x100000).
        RTLREADING: bool = false,
        /// Bit 21, `MB_SERVICE_NOTIFICATION` (0x200000).
        SERVICE_NOTIFICATION: bool = false,
        _: u10 = 0,
    };

    test MESSAGEBOX_STYLE {
        const bits = struct {
            fn of(style: MESSAGEBOX_STYLE) UINT {
                return @bitCast(style);
            }
        }.of;
        try std.testing.expectEqual(0x4, bits(.{ .TYPE = .YESNO }));
        try std.testing.expectEqual(0x6, bits(.{ .TYPE = .CANCELTRYCONTINUE }));
        try std.testing.expectEqual(0x10, bits(.{ .ICON = .HAND }));
        try std.testing.expectEqual(0x30, bits(.{ .ICON = .EXCLAMATION }));
        try std.testing.expectEqual(0x80, bits(.{ .ICON = .USERICON }));
        try std.testing.expectEqual(0x100, bits(.{ .DEFBUTTON = .BUTTON2 }));
        try std.testing.expectEqual(0x2000, bits(.{ .MODE = .TASKMODAL }));
        try std.testing.expectEqual(0x4000, bits(.{ .HELP = true }));
        try std.testing.expectEqual(0x8000, bits(.{ .NOFOCUS = true }));
        try std.testing.expectEqual(0x10000, bits(.{ .SETFOREGROUND = true }));
        try std.testing.expectEqual(0x20000, bits(.{ .DEFAULT_DESKTOP_ONLY = true }));
        try std.testing.expectEqual(0x40000, bits(.{ .TOPMOST = true }));
        try std.testing.expectEqual(0x80000, bits(.{ .RIGHT = true }));
        try std.testing.expectEqual(0x100000, bits(.{ .RTLREADING = true }));
        try std.testing.expectEqual(0x200000, bits(.{ .SERVICE_NOTIFICATION = true }));
    }

    /// Return value of `MessageBoxW`, the `ID*` constants without the `ID` prefix: the button the player picked; 0, outside the named values, if the call failed.
    pub const MESSAGEBOX_RESULT = enum(c_int) {
        OK = 1,
        CANCEL = 2,
        ABORT = 3,
        RETRY = 4,
        IGNORE = 5,
        YES = 6,
        NO = 7,
        CLOSE = 8,
        HELP = 9,
        TRYAGAIN = 10,
        CONTINUE = 11,
        TIMEOUT = 32000,
        _,
    };

    /// Virtual-key code of the F11 key.
    pub const VK_F11: DWORD = 0x7A;
};
