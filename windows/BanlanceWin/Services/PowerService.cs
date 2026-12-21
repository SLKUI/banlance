using System.Management;
using System.Runtime.InteropServices;

namespace BanlanceWin.Services;

public sealed class BatteryInfo
{
    public bool Present { get; set; }
    public int Percent { get; set; }
    public bool IsCharging { get; set; }
    public bool IsPluggedIn { get; set; }
    public double? HealthPercent { get; set; }
    public int? CycleCount { get; set; }
    public double? FullChargeCapacity { get; set; }
    public double? DesignCapacity { get; set; }
    public double? BatteryTempC { get; set; }
    public double? Voltage { get; set; }
    public double? CurrentMA { get; set; }
    public int? RemainingMinutes { get; set; }
    public string? Manufacturer { get; set; }
    public string? DeviceName { get; set; }
    public string? Chemistry { get; set; }
    public string Note { get; set; } = "";
}

public sealed class SystemPowerInfo
{
    public bool OnAC { get; set; }
    public int Percent { get; set; }
    public bool Charging { get; set; }
    public int? BatteryLifeMinutes { get; set; }
    public bool BatteryPresent { get; set; }
}

/// <summary>
/// Windows 没有统一可用的 SMC/充电上限接口：本服务只用公开的 GetSystemPowerStatus 与 WMI 电池类，
/// 拿不到的字段保持 null 并在 Note 说明，绝不编造数据。
/// </summary>
public static class PowerService
{
    [StructLayout(LayoutKind.Sequential)]
    private struct SYSTEM_POWER_STATUS
    {
        public byte ACLineStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public int BatteryLifeTime;
        public int BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS status);

    public static SystemPowerInfo ReadSystemPower()
    {
        var info = new SystemPowerInfo();
        try
        {
            if (GetSystemPowerStatus(out var s))
            {
                info.OnAC = s.ACLineStatus == 1;
                info.BatteryPresent = (s.BatteryFlag & 128) == 0 && s.BatteryFlag != 255;
                info.Charging = (s.BatteryFlag & 8) != 0;
                info.Percent = s.BatteryLifePercent == 255 ? -1 : s.BatteryLifePercent;
                if (s.BatteryLifeTime >= 0 && s.BatteryLifeTime != -1)
                    info.BatteryLifeMinutes = s.BatteryLifeTime / 60;
            }
        }
        catch (Exception ex) { LogService.Write("GetSystemPowerStatus 失败：" + ex.Message); }
        return info;
    }

    public static BatteryInfo ReadBattery()
    {
        var sys = ReadSystemPower();
        var b = new BatteryInfo
        {
            Present = sys.BatteryPresent,
            Percent = Math.Max(0, sys.Percent),
            IsCharging = sys.Charging,
            IsPluggedIn = sys.OnAC,
            RemainingMinutes = sys.BatteryLifeMinutes,
        };

        try
        {
            using var status = new ManagementObjectSearcher("root\\WMI", "SELECT * FROM BatteryStatus").Get();
            foreach (ManagementObject mo in status)
            {
                using (mo)
                {
                    var online = mo["PowerOnline"];
                    if (online is bool onl) b.IsPluggedIn = onl || b.IsPluggedIn;
                    var charging = mo["Charging"];
                    if (charging is bool ch) b.IsCharging = ch;
                    var remaining = mo["RemainingCapacity"];
                    if (remaining != null) b.FullChargeCapacity ??= Convert.ToDouble(remaining);
                    var voltage = mo["Voltage"];
                    if (voltage != null) b.Voltage = Convert.ToDouble(voltage) / 1000.0;
                    var rate = mo["ChargeRate"];
                    if (rate != null)
                    {
                        var r = Convert.ToDouble(rate);
                        if (r > 0) b.CurrentMA = r;
                    }
                    var discharge = mo["DischargeRate"];
                    if (discharge != null)
                    {
                        var d = Convert.ToDouble(discharge);
                        if (d > 0 && b.CurrentMA == null) b.CurrentMA = -d;
                    }
                    var temp = mo["Temperature"];
                    if (temp != null)
                    {
                        var t = Convert.ToDouble(temp);
                        // WMI 电池温度单位为 0.1 K
                        if (t > 2000 && t < 4500) b.BatteryTempC = t / 10.0 - 273.15;
                    }
                }
                break; // 多电池设备只取第一块，避免重复累计
            }
        }
        catch (Exception ex) { b.Note = "WMI BatteryStatus 不可用：" + ex.Message; }

        try
        {
            using var full = new ManagementObjectSearcher("root\\WMI", "SELECT FullChargedCapacity FROM BatteryFullChargedCapacity").Get();
            foreach (ManagementObject mo in full)
            {
                using (mo)
                {
                    var v = mo["FullChargedCapacity"];
                    if (v != null) { b.FullChargeCapacity = Convert.ToDouble(v); break; }
                }
            }
        }
        catch (Exception ex) { b.Note += " BatteryFullChargedCapacity：" + ex.Message; }

        try
        {
            using var stat = new ManagementObjectSearcher("root\\WMI", "SELECT * FROM BatteryStaticData").Get();
            foreach (ManagementObject mo in stat)
            {
                using (mo)
                {
                    var d = mo["DesignedCapacity"];
                    if (d != null) b.DesignCapacity = Convert.ToDouble(d);
                    b.Manufacturer = mo["ManufactureName"]?.ToString();
                    b.DeviceName = mo["DeviceName"]?.ToString();
                    b.Chemistry = mo["Chemistry"]?.ToString();
                    break;
                }
            }
        }
        catch (Exception ex) { b.Note += " BatteryStaticData：" + ex.Message; }

        try
        {
            using var cyc = new ManagementObjectSearcher("root\\WMI", "SELECT CycleCount FROM BatteryCycleCount").Get();
            foreach (ManagementObject mo in cyc)
            {
                using (mo)
                {
                    var c = mo["CycleCount"];
                    if (c != null) { b.CycleCount = Convert.ToInt32(c); break; }
                }
            }
        }
        catch (Exception ex) { b.Note += " BatteryCycleCount：" + ex.Message; }

        if (b.DesignCapacity is > 0 && b.FullChargeCapacity is > 0)
            b.HealthPercent = Math.Round(b.FullChargeCapacity.Value / b.DesignCapacity.Value * 100.0, 1);

        if (b.DesignCapacity is null or <= 0 || b.FullChargeCapacity is null or <= 0)
            b.Note += " 该机型未通过标准 WMI 暴露设计容量/满充容量，健康度无法计算（显示为空而不是猜测）。";

        b.Note = b.Note.Trim();
        return b;
    }
}
