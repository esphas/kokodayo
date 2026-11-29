// LaunchAntigravity: Lightweight windowless launcher that injects proxy
// environment variables from data\proxy.ini before starting Antigravity.
//
// Usage: LaunchAntigravity.exe <target-exe> [args...]
// Data : <app-dir>\data\proxy.ini, <app-dir>\data\launcher.log
// Env  : ANTIGRAVITY_PROXY_SILENT=1 suppresses GUI error dialogs.

using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

internal static class LaunchAntigravity
{
    private const long MaxLogBytes = 256 * 1024;
    private const uint MbOk = 0x00000000;
    private const uint MbIconError = 0x00000010;
    private const uint MbSetForeground = 0x00010000;

    private static readonly Encoding Utf8NoBom = new UTF8Encoding(false);
    private static string _dataDir;
    private static string _logPath;
    private static string _logBackupPath;

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int MessageBoxW(IntPtr hWnd, string text, string caption, uint type);

    private static bool IsSilent()
    {
        string val = Environment.GetEnvironmentVariable("ANTIGRAVITY_PROXY_SILENT");
        if (string.IsNullOrEmpty(val)) return false;
        val = val.Trim();
        return val == "1" || string.Equals(val, "true", StringComparison.OrdinalIgnoreCase);
    }

    private static void ShowErrorDialog(string message)
    {
        if (IsSilent()) return;
        try
        {
            MessageBoxW(IntPtr.Zero, message, "Antigravity Proxy", MbOk | MbIconError | MbSetForeground);
        }
        catch
        {
            // Ignore dialog errors
        }
    }

    private static void Log(string level, string msg)
    {
        try
        {
            if (!Directory.Exists(_dataDir))
            {
                Directory.CreateDirectory(_dataDir);
            }

            if (File.Exists(_logPath))
            {
                var info = new FileInfo(_logPath);
                if (info.Length >= MaxLogBytes)
                {
                    if (File.Exists(_logBackupPath))
                    {
                        File.Delete(_logBackupPath);
                    }
                    File.Move(_logPath, _logBackupPath);
                }
            }

            string line = "[" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "] " + level + ": " + msg + Environment.NewLine;
            File.AppendAllText(_logPath, line, Utf8NoBom);
        }
        catch
        {
            // Logging failures must not prevent launching
        }
    }

    // Quote a single argument according to Windows CommandLineToArgvW rules.
    private static string QuoteArg(string arg)
    {
        if (string.IsNullOrEmpty(arg))
        {
            return "\"\"";
        }

        bool needsQuotes = false;
        for (int i = 0; i < arg.Length; i++)
        {
            char c = arg[i];
            if (c == ' ' || c == '\t' || c == '\n' || c == '\v' || c == '"')
            {
                needsQuotes = true;
                break;
            }
        }

        if (!needsQuotes)
        {
            return arg;
        }

        var sb = new StringBuilder(arg.Length + 8);
        sb.Append('"');

        int backslashes = 0;
        for (int i = 0; i < arg.Length; i++)
        {
            char c = arg[i];
            if (c == '\\')
            {
                backslashes++;
            }
            else if (c == '"')
            {
                sb.Append('\\', backslashes * 2 + 1);
                sb.Append('"');
                backslashes = 0;
            }
            else
            {
                if (backslashes > 0)
                {
                    sb.Append('\\', backslashes);
                    backslashes = 0;
                }
                sb.Append(c);
            }
        }

        if (backslashes > 0)
        {
            sb.Append('\\', backslashes * 2);
        }

        sb.Append('"');
        return sb.ToString();
    }

    private static string BuildArguments(string[] args)
    {
        if (args.Length <= 1) return string.Empty;

        var sb = new StringBuilder();
        for (int i = 1; i < args.Length; i++)
        {
            if (i > 1) sb.Append(' ');
            sb.Append(QuoteArg(args[i]));
        }
        return sb.ToString();
    }

    private static int LoadEnvFromIni(string iniPath, ProcessStartInfo psi)
    {
        int applied = 0;
        using (var reader = new StreamReader(iniPath, new UTF8Encoding(false), true))
        {
            bool firstLine = true;
            string raw;
            while ((raw = reader.ReadLine()) != null)
            {
                if (firstLine)
                {
                    raw = raw.TrimStart('\uFEFF');
                    firstLine = false;
                }

                string line = raw.Trim();
                if (line.Length == 0 || line[0] == '#' || line[0] == ';')
                {
                    continue;
                }

                int eq = line.IndexOf('=');
                if (eq <= 0)
                {
                    continue;
                }

                string key = line.Substring(0, eq).Trim();
                string val = line.Substring(eq + 1).Trim();
                if (key.Length == 0)
                {
                    continue;
                }

                psi.EnvironmentVariables[key] = val;
                applied++;
            }
        }
        return applied;
    }

    private static int Main(string[] args)
    {
        string baseDir = Path.GetDirectoryName(typeof(LaunchAntigravity).Assembly.Location);
        _dataDir = Path.Combine(baseDir, "data");
        _logPath = Path.Combine(_dataDir, "launcher.log");
        _logBackupPath = Path.Combine(_dataDir, "launcher.log.1");

        if (args.Length < 1 || string.IsNullOrWhiteSpace(args[0]))
        {
            Log("ERROR", "未指定目标程序路径");
            ShowErrorDialog(
                "无法启动 Antigravity：未指定目标程序路径。\n\n" +
                "请运行 \"antigravity-proxy repair\" 或开始菜单中的 \"Antigravity Proxy Repair\" 修复快捷方式。\n" +
                "日志: " + _logPath);
            return 2;
        }

        string target = args[0];
        if (!File.Exists(target))
        {
            Log("ERROR", "目标程序不存在 -> " + target);
            ShowErrorDialog(
                "无法启动 Antigravity：目标程序不存在。\n\n" +
                "路径: " + target + "\n\n" +
                "请运行 \"antigravity-proxy repair\" 或开始菜单中的 \"Antigravity Proxy Repair\" 修复快捷方式。\n" +
                "日志: " + _logPath);
            return 3;
        }

        string iniPath = Path.Combine(_dataDir, "proxy.ini");
        string workDir = Environment.CurrentDirectory;
        if (string.IsNullOrEmpty(workDir) || !Directory.Exists(workDir))
        {
            workDir = Path.GetDirectoryName(target);
        }

        var psi = new ProcessStartInfo
        {
            FileName = target,
            Arguments = BuildArguments(args),
            UseShellExecute = false,
            WorkingDirectory = workDir
        };

        int applied = 0;
        if (File.Exists(iniPath))
        {
            try
            {
                applied = LoadEnvFromIni(iniPath, psi);
            }
            catch (Exception ex)
            {
                Log("WARN", "读取代理配置失败 (" + iniPath + ") -> " + ex.Message);
            }
        }
        else
        {
            Log("WARN", "代理配置文件不存在 -> " + iniPath);
        }

        try
        {
            Process proc = Process.Start(psi);
            int pid = (proc == null) ? -1 : proc.Id;
            Log("OK", "target=" + target + " | args=" + (args.Length - 1) + " | env=" + applied + " | pid=" + pid);
            return 0;
        }
        catch (Exception ex)
        {
            Log("ERROR", "启动失败 (" + target + ") -> " + ex.Message);
            ShowErrorDialog(
                "启动 Antigravity 失败。\n\n" +
                "目标: " + target + "\n" +
                "错误: " + ex.Message + "\n\n" +
                "日志: " + _logPath);
            return 1;
        }
    }
}
