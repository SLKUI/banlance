using System.IO;
using System.Net.Http;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json;

namespace BanlanceWin.Services;

public sealed class UpdateInfo
{
    public string Version { get; set; } = "";
    public string Notes { get; set; } = "";
    public string Url { get; set; } = "";
    public string Sha256 { get; set; } = "";
    public string? MinOS { get; set; }
}

public enum UpdateStatus { NotConfigured, UpToDate, Available, Failed }

/// <summary>更新检查：默认未配置更新源；配置后要求 HTTPS + SHA-256 + 签名校验。未在真机验证。</summary>
public static class UpdateService
{
    public const string CurrentVersion = "1.0.0";
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(10) };

    /// <summary>更新源地址来自环境变量 BANLANCE_UPDATE_FEED 或同目录 update-feed.txt。</summary>
    public static string? FeedUrl()
    {
        var env = Environment.GetEnvironmentVariable("BANLANCE_UPDATE_FEED");
        if (!string.IsNullOrWhiteSpace(env)) return env.Trim();
        try
        {
            var f = Path.Combine(AppContext.BaseDirectory, "update-feed.txt");
            if (File.Exists(f))
            {
                var s = File.ReadAllText(f).Trim();
                if (s.Length > 0) return s;
            }
        }
        catch { }
        return null;
    }

    public static int Compare(string a, string b)
    {
        var pa = a.Split('.').Select(s => int.TryParse(s, out var n) ? n : 0).ToArray();
        var pb = b.Split('.').Select(s => int.TryParse(s, out var n) ? n : 0).ToArray();
        for (int i = 0; i < Math.Max(pa.Length, pb.Length); i++)
        {
            int x = i < pa.Length ? pa[i] : 0;
            int y = i < pb.Length ? pb[i] : 0;
            if (x != y) return x < y ? -1 : 1;
        }
        return 0;
    }

    public static async Task<(UpdateStatus Status, string Message, UpdateInfo? Info)> CheckAsync(string currentVersion)
    {
        var url = FeedUrl();
        if (url == null) return (UpdateStatus.NotConfigured, "未配置更新源（设置 BANLANCE_UPDATE_FEED 或同目录 update-feed.txt）", null);
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps)
            return (UpdateStatus.Failed, "更新源必须是 HTTPS 地址", null);
        try
        {
            var json = await Http.GetStringAsync(uri);
            var info = JsonSerializer.Deserialize<UpdateInfo>(json, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
            if (info == null || string.IsNullOrEmpty(info.Version))
                return (UpdateStatus.Failed, "更新源格式错误", null);
            return Compare(info.Version, currentVersion) > 0
                ? (UpdateStatus.Available, $"发现新版本 {info.Version}", info)
                : (UpdateStatus.UpToDate, $"已是最新版本（{info.Version}）", null);
        }
        catch (Exception ex)
        {
            return (UpdateStatus.Failed, "检查失败：" + ex.Message, null);
        }
    }

    /// <summary>下载更新包并校验 SHA-256 与 Authenticode 签名；任一步失败即删除文件并拒绝。</summary>
    public static async Task<(bool Ok, string Message, string? Path)> DownloadAndVerifyAsync(UpdateInfo info)
    {
        try
        {
            if (!Uri.TryCreate(info.Url, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps)
                return (false, "下载地址必须是 HTTPS", null);
            if (info.Sha256.Length != 64)
                return (false, "更新源缺少有效的 SHA-256", null);
            var dir = Path.Combine(Path.GetTempPath(), "BanlanceUpdate-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(dir);
            var dest = Path.Combine(dir, "BanlanceWin-" + info.Version + ".exe");
            var bytes = await Http.GetByteArrayAsync(uri);
            await File.WriteAllBytesAsync(dest, bytes);

            var actual = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
            if (!string.Equals(actual, info.Sha256, StringComparison.OrdinalIgnoreCase))
            {
                File.Delete(dest);
                return (false, "SHA-256 校验失败，已拒绝该更新包", null);
            }

            // Authenticode 签名与证书链校验（未签名或不受信任 → 拒绝）
            try
            {
                var cert = X509Certificate.CreateFromSignedFile(dest);
                using var cert2 = new X509Certificate2(cert);
                using var chain = new X509Chain();
                chain.ChainPolicy.RevocationMode = X509RevocationMode.Online;
                if (!chain.Build(cert2))
                {
                    File.Delete(dest);
                    return (false, "代码签名不受信任，已拒绝该更新包", null);
                }
            }
            catch (Exception ex)
            {
                File.Delete(dest);
                return (false, "更新包未通过 Authenticode 签名校验，已拒绝：" + ex.Message, null);
            }
            return (true, "校验通过", dest);
        }
        catch (Exception ex)
        {
            return (false, "下载失败：" + ex.Message, null);
        }
    }
}
