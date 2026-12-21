using System.IO;
using System.Text;

namespace BanlanceWin;

/// <summary>本地日志：%LOCALAPPDATA%\Banlance\app.log（不联网、不上传）。</summary>
public static class LogService
{
    public static string Dir { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Banlance");
    public static string LogPath => Path.Combine(Dir, "app.log");

    private static readonly object Gate = new();

    public static void Write(string message)
    {
        try
        {
            lock (Gate)
            {
                Directory.CreateDirectory(Dir);
                var line = $"[{DateTimeOffset.Now:yyyy-MM-ddTHH:mm:sszzz}] {message}{Environment.NewLine}";
                File.AppendAllText(LogPath, line, Encoding.UTF8);
            }
        }
        catch
        {
            // 日志失败不影响主流程
        }
    }
}

public static class SettingsService
{
    public static string Dir { get; } = LogService.Dir;
    private static string FilePath => Path.Combine(Dir, "settings.txt");

    public static int ChargeLimitPercent { get; set; } = 80;
    public static int RefreshSeconds { get; set; } = 3;
    public static string AuthorName { get; set; } = "";
    public static string AuthorContact { get; set; } = "";
    public static string ThanksNote { get; set; } = "";
    public static bool HistoryEnabled { get; set; } = true;

    public static void Load()
    {
        try
        {
            if (!File.Exists(FilePath)) return;
            foreach (var line in File.ReadAllLines(FilePath))
            {
                var i = line.IndexOf('=');
                if (i <= 0) continue;
                var k = line[..i].Trim();
                var v = line[(i + 1)..].Trim();
                switch (k)
                {
                    case "ChargeLimitPercent": if (int.TryParse(v, out var p)) ChargeLimitPercent = Math.Clamp(p, 50, 100); break;
                    case "RefreshSeconds": if (int.TryParse(v, out var r)) RefreshSeconds = Math.Clamp(r, 1, 10); break;
                    case "AuthorName": AuthorName = v; break;
                    case "AuthorContact": AuthorContact = v; break;
                    case "ThanksNote": ThanksNote = v; break;
                    case "HistoryEnabled": HistoryEnabled = v == "1"; break;
                }
            }
        }
        catch (Exception ex) { LogService.Write("设置读取失败：" + ex.Message); }
    }

    public static void Save()
    {
        try
        {
            Directory.CreateDirectory(Dir);
            var lines = new[]
            {
                "ChargeLimitPercent=" + ChargeLimitPercent,
                "RefreshSeconds=" + RefreshSeconds,
                "AuthorName=" + AuthorName.Replace("\n", " "),
                "AuthorContact=" + AuthorContact.Replace("\n", " "),
                "ThanksNote=" + ThanksNote.Replace("\n", " "),
                "HistoryEnabled=" + (HistoryEnabled ? "1" : "0"),
            };
            File.WriteAllLines(FilePath, lines, Encoding.UTF8);
        }
        catch (Exception ex) { LogService.Write("设置保存失败：" + ex.Message); }
    }
}
