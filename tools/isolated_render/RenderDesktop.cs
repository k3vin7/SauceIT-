using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace SauceIt
{
    // Used by a disposable launcher. Its private window station has no display
    // or input devices. No switch of the user's active desktop is involved.
    public static class RenderDesktop
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct StartupInfo
        {
            public int size;
            public string reserved, desktop, title;
            public int x, y, width, height, cols, rows, fill, flags;
            public short show, reservedBytes;
            public IntPtr data, stdin, stdout, stderr;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct ProcessInfo
        {
            public IntPtr process, thread;
            public uint pid, tid;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct Rect { public int left, top, right, bottom; }

        [StructLayout(LayoutKind.Sequential)]
        struct ObjectFlags { public int inherit, reserved, flags; }

        [StructLayout(LayoutKind.Sequential)]
        struct SecurityAttributes { public int size; public IntPtr descriptor; public int inherit; }

        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateWindowStation(string name, int flags, int access, ref SecurityAttributes attributes);
        [DllImport("user32.dll")] static extern bool CloseWindowStation(IntPtr station);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr GetProcessWindowStation();
        [DllImport("user32.dll", SetLastError = true)] static extern bool SetProcessWindowStation(IntPtr station);
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool GetUserObjectInformation(IntPtr handle, int index, out ObjectFlags flags, int size, out int needed);
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool GetUserObjectInformation(IntPtr handle, int index, StringBuilder name, int size, out int needed);
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode,
            int flags, int access, IntPtr security);
        [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
        [DllImport("user32.dll", SetLastError = true)] static extern bool GetClipCursor(out Rect rect);
        delegate bool EnumWindow(IntPtr window, IntPtr data);
        [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desktop, EnumWindow callback, IntPtr data);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool CreateProcess(string exe, StringBuilder command, IntPtr processAttributes,
            IntPtr threadAttributes, bool inherit, int flags, IntPtr environment, string directory,
            ref StartupInfo startup, out ProcessInfo process);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr handle, int ms);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetExitCodeProcess(IntPtr handle, out int code);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr handle, int code);

        // Win32 command-line quoting, including a final backslash in a directory.
        static string Quote(string text)
        {
            var result = new StringBuilder("\"");
            int slashes = 0;
            foreach (var c in text)
            {
                if (c == '\\') { slashes++; continue; }
                result.Append('\\', c == '"' ? 2 * slashes + 1 : slashes).Append(c);
                slashes = 0;
            }
            return result.Append('\\', 2 * slashes).Append('"').ToString();
        }

        static IntPtr NewDesktop(IntPtr station, string name)
        {
            const int ObjectFlagsIndex = 1, Visible = 1;
            if (!GetUserObjectInformation(station, ObjectFlagsIndex, out var flags,
                Marshal.SizeOf<ObjectFlags>(), out _)) throw new Win32Exception(Marshal.GetLastWin32Error(), "Station flags unavailable");
            if ((flags.flags & Visible) != 0)
                throw new InvalidOperationException("Interactive station rejected. No render started.");
            var original = GetProcessWindowStation();
            if (original == IntPtr.Zero || !SetProcessWindowStation(station)) throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not assign private station");
            IntPtr desktop = IntPtr.Zero;
            int error = 0;
            // The creator exits so the temporary desktop can be closed later.
            var create = new Thread(() => {
                const int ReadObjects = 1, CreateWindow = 2, Enumerate = 0x40;
                desktop = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0,
                    ReadObjects | CreateWindow | Enumerate, IntPtr.Zero);
                if (desktop == IntPtr.Zero) error = Marshal.GetLastWin32Error();
            });
            try { create.Start(); create.Join(); }
            finally { if (!SetProcessWindowStation(original)) throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not restore worker station"); }
            if (desktop == IntPtr.Zero) throw new Win32Exception(error, "Private desktop unavailable");
            return desktop;
        }

        public static int Run(string exe, string directory, string[] args, int seconds)
        {
            if (!GetClipCursor(out var clip)) throw new Win32Exception();
            var initial = GetForegroundWindow();
            // Let Windows choose the per-logon station. Only accept a
            // noninteractive station and create a distinct desktop for each run.
            const int CreateDesktopRight = 8, ReadAttributes = 2, EnumDesktops = 1;
            var security = new SecurityAttributes { size = Marshal.SizeOf<SecurityAttributes>() };
            var station = CreateWindowStation(null, 0,
                CreateDesktopRight | ReadAttributes | EnumDesktops, ref security);
            if (station == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "Private station unavailable");
            IntPtr desktop = IntPtr.Zero;
            var child = new ProcessInfo();
            try
            {
                const int ObjectName = 2;
                var name = new StringBuilder(256);
                if (!GetUserObjectInformation(station, ObjectName, name, 512, out _) || name.Length == 0)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "No private station name");
                if (name.ToString().Equals("WinSta0", StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("The session has no noninteractive station.");
                var desktopName = "Capture_" + Guid.NewGuid().ToString("N");
                desktop = NewDesktop(station, desktopName);
                var command = new StringBuilder(Quote(exe));
                foreach (var arg in args) command.Append(' ').Append(Quote(arg));
                const int UseShowWindow = 1, ForceOffFeedback = 0x80, NoConsole = 0x08000000;
                const short ShowNoActivate = 4;
                var startup = new StartupInfo {
                    size = Marshal.SizeOf<StartupInfo>(), desktop = name + "\\" + desktopName,
                    flags = UseShowWindow | ForceOffFeedback, show = ShowNoActivate
                };
                // Never inherit a desktop handle. It could override lpDesktop.
                if (!CreateProcess(exe, command, IntPtr.Zero, IntPtr.Zero, false, NoConsole,
                    IntPtr.Zero, directory, ref startup, out child)) throw new Win32Exception(Marshal.GetLastWin32Error(), "Godot launch failed");

                bool seen = false, foregroundChanged = false, clipChanged = false;
                var clock = Stopwatch.StartNew();
                while (true)
                {
                    var status = WaitForSingleObject(child.process, 20);
                    if (status != 0 && status != 258) throw new Win32Exception();
                    var current = GetForegroundWindow();
                    foregroundChanged |= current != initial;
                    GetWindowThreadProcessId(current, out uint owner);
                    if (owner == child.pid) throw new InvalidOperationException("Render unexpectedly activated.");
                    clipChanged |= !GetClipCursor(out var now) || !clip.Equals(now);
                    if (status == 0) break;
                    if (clock.Elapsed.TotalSeconds > seconds) throw new TimeoutException("Godot render timed out.");
                    if (!seen) EnumDesktopWindows(desktop, (hwnd, data) => {
                        GetWindowThreadProcessId(hwnd, out uint pid);
                        seen = pid == child.pid;
                        return !seen;
                    }, IntPtr.Zero);
                }
                Console.WriteLine($"Noninteractive station, isolated window={seen}  foreground changed={foregroundChanged}  cursor bounds changed={clipChanged}");
                if (!GetExitCodeProcess(child.process, out var code)) throw new Win32Exception();
                if (code == 0 && !seen) throw new InvalidOperationException("Could not verify isolated window.");
                return code;
            }
            finally
            {
                if (child.process != IntPtr.Zero)
                {
                    // On timeout or a failed check, stop only the engine we own.
                    if (WaitForSingleObject(child.process, 0) == 258 && TerminateProcess(child.process, 1))
                        WaitForSingleObject(child.process, 5000);
                    CloseHandle(child.thread);
                    CloseHandle(child.process);
                }
                if (desktop != IntPtr.Zero) CloseDesktop(desktop);
                CloseWindowStation(station);
            }
        }
    }
}
