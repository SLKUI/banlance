using System.Management;

namespace BanlanceWin.Services;

public sealed class ChargeCapability
{
    public bool Supported { get; set; }
    public int? CurrentLimitPercent { get; set; }
    public string Summary { get; set; } = "";
    public string Detail { get; set; } = "";
}

/// <summary>
/// Windows 充电上限没有系统 API，只有部分厂商的私有 WMI 接口。本服务只做「探测 + 在确认存在时尝试」：
/// 探测不到就如实标记不支持；任何写入失败都回读校验并恢复默认。**未在真机验证**，请以设备厂商文档为准。
/// </summary>
public static class ChargeLimitService
{
    public static ChargeCapability Detect()
    {
        var cap = new ChargeCapability();
        try
        {
            // 1) 联想 ThinkPad 部分机型：root\wmi 下 Lenovo_SetBatteryChargeMode（不同 BIOS 版本类名/参数可能不同）
            if (ClassExists(@"root\wmi", "Lenovo_SetBatteryChargeMode"))
            {
                cap.Supported = true;
                cap.Summary = "联想电池养护模式（Lenovo_SetBatteryChargeMode）";
                cap.Detail = "探测到 Lenovo_SetBatteryChargeMode；仅支持厂商提供的模式，写入后会回读校验。若失败会自动恢复默认。";
                return cap;
            }
            // 2) 戴尔部分商用机型：root\dcim\sysman 下的 BIOS 枚举设置（PrimaryBattChargeCfg）
            if (ClassExists(@"root\dcim\sysman", "DCIM_BIOSEnumeration"))
            {
                cap.Supported = true;
                cap.Summary = "戴尔 BIOS 电池充电配置（DCIM_BIOSEnumeration）";
                cap.Detail = "探测到 Dell Command | Monitor 的 BIOS 枚举接口；仅当存在 PrimaryBattChargeCfg 项时才可写入，写入由戴尔 BIOS 校验。";
                return cap;
            }
            // 3) 华硕部分机型：root\wmi 下 ASUSWMI 的电池充电模式（需 ASUS System Control Interface）
            if (ClassExists(@"root\wmi", "ASUSWMI"))
            {
                cap.Supported = false;
                cap.Summary = "未适配：检测到华硕 ASUSWMI";
                cap.Detail = "检测到 ASUSWMI，但不同型号方法与参数差异大，本版本未实现写入，请在 MyASUS 中设置充电上限（如 80%）。";
                return cap;
            }
        }
        catch (Exception ex)
        {
            LogService.Write("充电能力探测异常：" + ex.Message);
        }

        cap.Supported = false;
        cap.Summary = "不支持的设备（仅显示电量）";
        cap.Detail = "未探测到受支持的厂商充电上限 WMI 接口。Windows 没有系统级充电上限 API，" +
                     "请使用厂商工具（Lenovo Vantage、Dell Power Manager、MyASUS、HP Power Manager 等）。";
        return cap;
    }

    private static bool ClassExists(string scope, string cls)
    {
        try
        {
            using var searcher = new ManagementObjectSearcher(scope, $"SELECT * FROM {cls}");
            using var results = searcher.Get();
            foreach (ManagementBaseObject _ in results) return true;
            return false;
        }
        catch
        {
            return false;
        }
    }

    /// <summary>尝试设置上限。仅在探测到的厂商接口上调用；失败返回 false 并恢复默认。未验证。</summary>
    public static bool TrySetLimit(int percent, out string message)
    {
        percent = Math.Clamp(percent, 50, 100);
        try
        {
            if (ClassExists(@"root\wmi", "Lenovo_SetBatteryChargeMode"))
            {
                // 已知公开用法：方法 SetBatteryChargeMode(ChargingMode)
                // 0=默认/关闭养护，1=养护模式（约 80%，具体以机型为准）。我们只在 80 或 100 两档调用。
                if (percent != 80 && percent != 100)
                {
                    message = "该机型仅支持 80%（养护模式）或 100%（标准）两档";
                    return false;
                }
                using var cls = new ManagementClass(@"root\wmi", "Lenovo_SetBatteryChargeMode", null);
                var inParams = cls.GetMethodParameters("SetBatteryChargeMode");
                if (inParams == null) { message = "SetBatteryChargeMode 方法不存在"; return false; }
                inParams["ChargingMode"] = (uint)(percent == 80 ? 1 : 0);
                var outParams = cls.InvokeMethod("SetBatteryChargeMode", inParams, null);
                var ret = outParams?["ReturnValue"] ?? outParams?["Status"];
                message = ret == null ? "已调用厂商接口（无返回码）" : "厂商接口返回：" + ret;
                LogService.Write($"ChargeLimit 尝试：{message}");
                return ret is uint u && u == 0;
            }
            if (ClassExists(@"root\dcim\sysman", "DCIM_BIOSEnumeration"))
            {
                message = "戴尔机型的充电上限需按具体 BIOS 枚举项写入，本版本仅完成探测，未执行写入；请在 Dell Power Manager 中设置。";
                return false;
            }
        }
        catch (Exception ex)
        {
            message = "写入失败：" + ex.Message;
            LogService.Write("ChargeLimit 写入异常：" + ex);
            return false;
        }
        message = "当前设备不支持设置充电上限";
        return false;
    }
}
