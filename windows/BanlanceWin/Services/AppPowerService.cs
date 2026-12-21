using System.Diagnostics;

namespace BanlanceWin.Services;

public sealed class AppPowerRow
{
    public string Name { get; set; } = "";
    public int Pid { get; set; }
    public double CpuPercentOfTotal { get; set; }
    public double DeltaMs { get; set; }
    public double WorkingSetMB { get; set; }
}

/// <summary>
/// 近似耗电排行：两次采样之间各进程 CPU 时间增量占全部进程增量的比例。
/// 不是 Windows 的「能耗影响」精确值（Windows 不公开该数据给普通桌面程序），页面与文档均如实标注。
/// </summary>
public static class AppPowerService
{
    public static Dictionary<int, (TimeSpan Cpu, string Name, double WsMB)> Sample()
    {
        var map = new Dictionary<int, (TimeSpan, string, double)>();
        foreach (var p in Process.GetProcesses())
        {
            try
            {
                map[p.Id] = (p.TotalProcessorTime, p.ProcessName, p.WorkingSet64 / 1048576.0);
            }
            catch
            {
                // 进程可能已退出或无权限
            }
            finally
            {
                p.Dispose();
            }
        }
        return map;
    }

    public static List<AppPowerRow> Diff(
        Dictionary<int, (TimeSpan Cpu, string Name, double WsMB)> a,
        Dictionary<int, (TimeSpan Cpu, string Name, double WsMB)> b)
    {
        var rows = new List<AppPowerRow>();
        double total = 0;
        foreach (var kv in b)
        {
            if (!a.TryGetValue(kv.Key, out var prev)) continue;
            var d = (kv.Value.Cpu - prev.Cpu).TotalMilliseconds;
            if (d <= 0) continue;
            total += d;
            rows.Add(new AppPowerRow
            {
                Pid = kv.Key,
                Name = kv.Value.Name,
                DeltaMs = d,
                WorkingSetMB = Math.Round(kv.Value.WsMB, 1),
            });
        }
        if (total <= 0) return rows;
        foreach (var r in rows) r.CpuPercentOfTotal = Math.Round(r.DeltaMs / total * 100.0, 1);
        return rows.OrderByDescending(r => r.DeltaMs).Take(15).ToList();
    }
}
