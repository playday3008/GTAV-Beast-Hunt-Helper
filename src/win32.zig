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

    /// The `VK_*` constants without the `VK_` prefix.
    /// Digits and letters are their ASCII codes, which `WinUser.h` leaves undefined.
    /// Three codes have more WinAPI names, kept as declarations because an enum cannot repeat a value.
    pub const VIRTUAL_KEY = enum(WORD) {
        LBUTTON = 0x01,
        RBUTTON = 0x02,
        CANCEL = 0x03,
        MBUTTON = 0x04,
        XBUTTON1 = 0x05,
        XBUTTON2 = 0x06,
        BACK = 0x08,
        TAB = 0x09,
        CLEAR = 0x0C,
        RETURN = 0x0D,
        SHIFT = 0x10,
        CONTROL = 0x11,
        MENU = 0x12,
        PAUSE = 0x13,
        CAPITAL = 0x14,
        KANA = 0x15,
        IME_ON = 0x16,
        JUNJA = 0x17,
        FINAL = 0x18,
        HANJA = 0x19,
        IME_OFF = 0x1A,
        ESCAPE = 0x1B,
        CONVERT = 0x1C,
        NONCONVERT = 0x1D,
        ACCEPT = 0x1E,
        MODECHANGE = 0x1F,
        SPACE = 0x20,
        PRIOR = 0x21,
        NEXT = 0x22,
        END = 0x23,
        HOME = 0x24,
        LEFT = 0x25,
        UP = 0x26,
        RIGHT = 0x27,
        DOWN = 0x28,
        SELECT = 0x29,
        PRINT = 0x2A,
        EXECUTE = 0x2B,
        SNAPSHOT = 0x2C,
        INSERT = 0x2D,
        DELETE = 0x2E,
        HELP = 0x2F,
        @"0" = 0x30,
        @"1" = 0x31,
        @"2" = 0x32,
        @"3" = 0x33,
        @"4" = 0x34,
        @"5" = 0x35,
        @"6" = 0x36,
        @"7" = 0x37,
        @"8" = 0x38,
        @"9" = 0x39,
        A = 0x41,
        B = 0x42,
        C = 0x43,
        D = 0x44,
        E = 0x45,
        F = 0x46,
        G = 0x47,
        H = 0x48,
        I = 0x49,
        J = 0x4A,
        K = 0x4B,
        L = 0x4C,
        M = 0x4D,
        N = 0x4E,
        O = 0x4F,
        P = 0x50,
        Q = 0x51,
        R = 0x52,
        S = 0x53,
        T = 0x54,
        U = 0x55,
        V = 0x56,
        W = 0x57,
        X = 0x58,
        Y = 0x59,
        Z = 0x5A,
        LWIN = 0x5B,
        RWIN = 0x5C,
        APPS = 0x5D,
        SLEEP = 0x5F,
        NUMPAD0 = 0x60,
        NUMPAD1 = 0x61,
        NUMPAD2 = 0x62,
        NUMPAD3 = 0x63,
        NUMPAD4 = 0x64,
        NUMPAD5 = 0x65,
        NUMPAD6 = 0x66,
        NUMPAD7 = 0x67,
        NUMPAD8 = 0x68,
        NUMPAD9 = 0x69,
        MULTIPLY = 0x6A,
        ADD = 0x6B,
        SEPARATOR = 0x6C,
        SUBTRACT = 0x6D,
        DECIMAL = 0x6E,
        DIVIDE = 0x6F,
        F1 = 0x70,
        F2 = 0x71,
        F3 = 0x72,
        F4 = 0x73,
        F5 = 0x74,
        F6 = 0x75,
        F7 = 0x76,
        F8 = 0x77,
        F9 = 0x78,
        F10 = 0x79,
        F11 = 0x7A,
        F12 = 0x7B,
        F13 = 0x7C,
        F14 = 0x7D,
        F15 = 0x7E,
        F16 = 0x7F,
        F17 = 0x80,
        F18 = 0x81,
        F19 = 0x82,
        F20 = 0x83,
        F21 = 0x84,
        F22 = 0x85,
        F23 = 0x86,
        F24 = 0x87,
        NAVIGATION_VIEW = 0x88,
        NAVIGATION_MENU = 0x89,
        NAVIGATION_UP = 0x8A,
        NAVIGATION_DOWN = 0x8B,
        NAVIGATION_LEFT = 0x8C,
        NAVIGATION_RIGHT = 0x8D,
        NAVIGATION_ACCEPT = 0x8E,
        NAVIGATION_CANCEL = 0x8F,
        NUMLOCK = 0x90,
        SCROLL = 0x91,
        OEM_NEC_EQUAL = 0x92,
        OEM_FJ_MASSHOU = 0x93,
        OEM_FJ_TOUROKU = 0x94,
        OEM_FJ_LOYA = 0x95,
        OEM_FJ_ROYA = 0x96,
        LSHIFT = 0xA0,
        RSHIFT = 0xA1,
        LCONTROL = 0xA2,
        RCONTROL = 0xA3,
        LMENU = 0xA4,
        RMENU = 0xA5,
        BROWSER_BACK = 0xA6,
        BROWSER_FORWARD = 0xA7,
        BROWSER_REFRESH = 0xA8,
        BROWSER_STOP = 0xA9,
        BROWSER_SEARCH = 0xAA,
        BROWSER_FAVORITES = 0xAB,
        BROWSER_HOME = 0xAC,
        VOLUME_MUTE = 0xAD,
        VOLUME_DOWN = 0xAE,
        VOLUME_UP = 0xAF,
        MEDIA_NEXT_TRACK = 0xB0,
        MEDIA_PREV_TRACK = 0xB1,
        MEDIA_STOP = 0xB2,
        MEDIA_PLAY_PAUSE = 0xB3,
        LAUNCH_MAIL = 0xB4,
        LAUNCH_MEDIA_SELECT = 0xB5,
        LAUNCH_APP1 = 0xB6,
        LAUNCH_APP2 = 0xB7,
        OEM_1 = 0xBA,
        OEM_PLUS = 0xBB,
        OEM_COMMA = 0xBC,
        OEM_MINUS = 0xBD,
        OEM_PERIOD = 0xBE,
        OEM_2 = 0xBF,
        OEM_3 = 0xC0,
        GAMEPAD_A = 0xC3,
        GAMEPAD_B = 0xC4,
        GAMEPAD_X = 0xC5,
        GAMEPAD_Y = 0xC6,
        GAMEPAD_RIGHT_SHOULDER = 0xC7,
        GAMEPAD_LEFT_SHOULDER = 0xC8,
        GAMEPAD_LEFT_TRIGGER = 0xC9,
        GAMEPAD_RIGHT_TRIGGER = 0xCA,
        GAMEPAD_DPAD_UP = 0xCB,
        GAMEPAD_DPAD_DOWN = 0xCC,
        GAMEPAD_DPAD_LEFT = 0xCD,
        GAMEPAD_DPAD_RIGHT = 0xCE,
        GAMEPAD_MENU = 0xCF,
        GAMEPAD_VIEW = 0xD0,
        GAMEPAD_LEFT_THUMBSTICK_BUTTON = 0xD1,
        GAMEPAD_RIGHT_THUMBSTICK_BUTTON = 0xD2,
        GAMEPAD_LEFT_THUMBSTICK_UP = 0xD3,
        GAMEPAD_LEFT_THUMBSTICK_DOWN = 0xD4,
        GAMEPAD_LEFT_THUMBSTICK_RIGHT = 0xD5,
        GAMEPAD_LEFT_THUMBSTICK_LEFT = 0xD6,
        GAMEPAD_RIGHT_THUMBSTICK_UP = 0xD7,
        GAMEPAD_RIGHT_THUMBSTICK_DOWN = 0xD8,
        GAMEPAD_RIGHT_THUMBSTICK_RIGHT = 0xD9,
        GAMEPAD_RIGHT_THUMBSTICK_LEFT = 0xDA,
        OEM_4 = 0xDB,
        OEM_5 = 0xDC,
        OEM_6 = 0xDD,
        OEM_7 = 0xDE,
        OEM_8 = 0xDF,
        OEM_AX = 0xE1,
        OEM_102 = 0xE2,
        ICO_HELP = 0xE3,
        ICO_00 = 0xE4,
        PROCESSKEY = 0xE5,
        ICO_CLEAR = 0xE6,
        PACKET = 0xE7,
        OEM_RESET = 0xE9,
        OEM_JUMP = 0xEA,
        OEM_PA1 = 0xEB,
        OEM_PA2 = 0xEC,
        OEM_PA3 = 0xED,
        OEM_WSCTRL = 0xEE,
        OEM_CUSEL = 0xEF,
        OEM_ATTN = 0xF0,
        OEM_FINISH = 0xF1,
        OEM_COPY = 0xF2,
        OEM_AUTO = 0xF3,
        OEM_ENLW = 0xF4,
        OEM_BACKTAB = 0xF5,
        ATTN = 0xF6,
        CRSEL = 0xF7,
        EXSEL = 0xF8,
        EREOF = 0xF9,
        PLAY = 0xFA,
        ZOOM = 0xFB,
        NONAME = 0xFC,
        PA1 = 0xFD,
        OEM_CLEAR = 0xFE,
        _,

        pub const HANGEUL: VIRTUAL_KEY = .KANA;
        pub const HANGUL: VIRTUAL_KEY = .KANA;
        pub const KANJI: VIRTUAL_KEY = .HANJA;
        pub const OEM_FJ_JISHO: VIRTUAL_KEY = .OEM_NEC_EQUAL;
    };

    test VIRTUAL_KEY {
        try std.testing.expectEqual(0x01, @intFromEnum(VIRTUAL_KEY.LBUTTON));
        try std.testing.expectEqual(0x08, @intFromEnum(VIRTUAL_KEY.BACK));
        try std.testing.expectEqual(0x0D, @intFromEnum(VIRTUAL_KEY.RETURN));
        try std.testing.expectEqual(0x1B, @intFromEnum(VIRTUAL_KEY.ESCAPE));
        try std.testing.expectEqual(0x20, @intFromEnum(VIRTUAL_KEY.SPACE));
        try std.testing.expectEqual(0x30, @intFromEnum(VIRTUAL_KEY.@"0"));
        try std.testing.expectEqual(0x39, @intFromEnum(VIRTUAL_KEY.@"9"));
        try std.testing.expectEqual(0x41, @intFromEnum(VIRTUAL_KEY.A));
        try std.testing.expectEqual(0x5A, @intFromEnum(VIRTUAL_KEY.Z));
        try std.testing.expectEqual(0x60, @intFromEnum(VIRTUAL_KEY.NUMPAD0));
        try std.testing.expectEqual(0x70, @intFromEnum(VIRTUAL_KEY.F1));
        try std.testing.expectEqual(0x7A, @intFromEnum(VIRTUAL_KEY.F11));
        try std.testing.expectEqual(0x87, @intFromEnum(VIRTUAL_KEY.F24));
        try std.testing.expectEqual(0xBA, @intFromEnum(VIRTUAL_KEY.OEM_1));
        try std.testing.expectEqual(0xFE, @intFromEnum(VIRTUAL_KEY.OEM_CLEAR));
        try std.testing.expectEqual(VIRTUAL_KEY.KANA, VIRTUAL_KEY.HANGUL);
        try std.testing.expectEqual(0x15, @intFromEnum(VIRTUAL_KEY.HANGUL));
        try std.testing.expectEqual(VIRTUAL_KEY.HANJA, VIRTUAL_KEY.KANJI);
        try std.testing.expectEqual(0x19, @intFromEnum(VIRTUAL_KEY.KANJI));
        try std.testing.expectEqual(VIRTUAL_KEY.OEM_NEC_EQUAL, VIRTUAL_KEY.OEM_FJ_JISHO);
        try std.testing.expectEqual(0x92, @intFromEnum(VIRTUAL_KEY.OEM_FJ_JISHO));
    }
};
