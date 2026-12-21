using System.Management;

namespace BanlanceWin.Services;

public sealed class TempReading
{
    public string Name { get; set; } = "";
    public double Celsius { get; set; }
    public override string ToString() => $"{Name}: {Celsius:F1}°C";
}

public sealed class FanCapability
{
    public bool Supported { get; set; }
    public string Title { get; set; } = "";
    public string Reason { get; set; } = "";
    public List<string> Probed { get; set; } = new();
}

/// <summary>
/// Windows 没有统一的 ACPI 风扇调速接口：温度走公开的 MSAcpi_ThermalZoneTemperature；
/// 风扇控制仅探测常见厂商 WMI 类是否存在，未适配的厂商/机型如实标记为「不支持」，不做危险写入。
/// 本文件未在 Windows 真机编译或验证。
/// </summary>
public static class FanService
{
    public static List<TempReading> ReadTemperatures(out string note)
    {
        var list = new List<TempReading>();
        note = "";
        try
        {
            using var searcher = new ManagementObjectSearcher("root\\WMI", "SELECT * FROM MSAcpi_ThermalZoneTemperature");
            using var results = searcher.Get();
            foreach (ManagementObject mo in results)
            {
                using (mo)
                {
                    var raw = mo["CurrentTemperature"];
                    if (raw == null) continue;
                    double tenthsKelvin = Convert.ToDouble(raw);
                    double c = tenthsKelvin / 10.0 - 273.15;
                    if (c < -20 || c > 150) continue;
                    list.Add(new TempReading
                    {
                        Name = mo["InstanceName"]?.ToString() ?? "ThermalZone",
                        Celsius = Math.Round(c, 1),
                    });
                }
            }
            if (list.Count == 0) note = "ACPI 热区未返回温度（部分虚拟机/受限固件不暴露）。";
        }
        catch (Exception ex)
        {
            note = "MSAcpi_ThermalZoneTemperature 读取失败：" + ex.Message;
        }
        return list;
    }

    public static double? MainTemp(List<TempReading> temps)
    {
        if (temps.Count == 0) return null;
        var cpu = temps.FirstOrDefault(t =>
            t.Name.Contains("CPU", StringComparison.OrdinalIgnoreCase) ||
            t.Name.Contains("Thermal Zone", StringComparison.OrdinalIgnoreCase));
        return cpu?.Celsius ?? temps.Max(t => t.Celsius);
    }

    public static FanCapability DetectFanControl()
    {
        var cap = new FanCapability();
        var candidates = new (string Vendor, string Scope, string Class)[]
        {
            ("Dell", @"root\dcim\sysman", "DCIM_Fan"),
            ("Lenovo", @"root\wmi", "Lenovo_Fan"),
            ("HP", @"root\wmi", "HPBIOS_BIOSSetting"),
            ("ASUS", @"root\wmi", "ASUSWMI"),
            ("MSI", @"root\wmi", "MSI_Fan"),
        };
        foreach (var (vendor, scope, cls) in candidates)
        {
            try
            {
                using var searcher = new ManagementObjectSearcher(scope, $"SELECT * FROM {cls}");
                using var results = searcher.Get();
                int n = 0;
                foreach (ManagementBaseObject _ in results) { n++; break; }
                if (n > 0)
                {
                    cap.Probed.Add($"{vendor} {scope}:{cls} 存在");
                    cap.Title = vendor;
                }
            }
            catch
            {
                // 类不存在属正常情况
            }
        }
        cap.Supported = false;
        cap.Title = cap.Title == "" ? "系统默认（只读）" : cap.Title;
        cap.Reason = "Windows 没有通用风扇调速接口。即便检测到厂商 WMI 类，本版本也不做未经验证的写入，" +
                     "请使用厂商控制中心（如 Lenovo Vantage / Dell Power Manager / MyASUS）调整风扇；" +
                     "本应用仅提供温度读取与安全阈值提示（≥95°C 时醒目警告）。";
        return cap;
    }
}
