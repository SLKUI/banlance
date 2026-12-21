using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using BanlanceWin.Services;
using Microsoft.Win32;

namespace BanlanceWin;

public partial class MainWindow : Window
{
    private readonly DispatcherTimer _timer = new();
    private Dictionary<int, (TimeSpan Cpu, string Name, double WsMB)>? _prevSample;
    private ChargeCapability _chargeCap = new();
    private bool _busy;
    private DateTime _lastHistory = DateTime.MinValue;

    public MainWindow()
    {
        InitializeComponent();
        SettingsService.Load();
        LoadSettingsToUi();

        _chargeCap = ChargeLimitService.Detect();

        _timer.Interval = TimeSpan.FromSeconds(SettingsService.RefreshSeconds);
        _timer.Tick += async (_, _) => await RefreshAsync();
        Loaded += async (_, _) =>
        {
            BindCapability();
            await RefreshAsync();
            _timer.Start();
        };
    }

    private void LoadSettingsToUi()
    {
        sliderLimit.Value = Math.Clamp(SettingsService.ChargeLimitPercent, 50, 100);
        txtLimitValue.Text = $"{(int)sliderLimit.Value}%";
        sliderRefresh.Value = Math.Clamp(SettingsService.RefreshSeconds, 1, 10);
        txtRefresh.Text = $"{(int)sliderRefresh.Value} 秒";
        checkHistory.IsChecked = SettingsService.HistoryEnabled;
        txtAuthorName.Text = SettingsService.AuthorName;
        txtAuthorContact.Text = SettingsService.AuthorContact;
        txtThanks.Text = SettingsService.ThanksNote;
    }

    private void BindCapability()
    {
        txtChargeCap.Text = _chargeCap.Summary + "\n" + _chargeCap.Detail;
        txtChargeNote.Text = _chargeCap.Supported
            ? "该设备探测到可尝试的厂商接口。写入需要管理员权限；失败会自动提示，不会伪造成功。"
            : "当前设备不支持在本应用内设置充电上限，电量显示与读数不受影响。";
    }

    // MARK: - 导航

    private void Nav_Checked(object sender, RoutedEventArgs e)
    {
        if (overviewPanel == null) return;
        overviewPanel.Visibility = navOverview.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        batteryPanel.Visibility = navBattery.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        coolingPanel.Visibility = navCooling.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        appsPanel.Visibility = navApps.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        settingsPanel.Visibility = navSettings.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
        aboutPanel.Visibility = navAbout.IsChecked == true ? Visibility.Visible : Visibility.Collapsed;
    }

    // MARK: - 采样

    private async Task RefreshAsync()
    {
        if (_busy) return;
        _busy = true;
        try
        {
            var data = await Task.Run(() =>
            {
                var sys = PowerService.ReadSystemPower();
                var batt = PowerService.ReadBattery();
                var temps = FanService.ReadTemperatures(out var tempNote);
                var sample = AppPowerService.Sample();
                var rows = _prevSample == null
                    ? new List<AppPowerRow>()
                    : AppPowerService.Diff(_prevSample, sample);
                _prevSample = sample;
                var fanCap = FanService.DetectFanControl();
                return (sys, batt, temps, tempNote, rows, fanCap);
            });

            Apply(data.sys, data.batt, data.temps, data.tempNote, data.rows, data.fanCap);
            MaybeRecordHistory(data.batt, data.temps);
        }
        catch (Exception ex)
        {
            LogService.Write("采样失败：" + ex.Message);
        }
        finally
        {
            _busy = false;
        }
    }

    private void Apply(SystemPowerInfo sys, BatteryInfo b, List<TempReading> temps, string tempNote,
                       List<AppPowerRow> rows, FanCapability fanCap)
    {
        // 总览
        txtPercent.Text = b.Present ? $"{b.Percent}%" : "—";
        txtPercent.Foreground = (System.Windows.Media.Brush)FindResource(b.Percent <= 20 ? "Red" : "Orange");
        txtChargeState.Text = !b.Present ? "未检测到电池（台式机或虚拟机）"
            : b.IsCharging ? "充电中" : (b.IsPluggedIn ? "已接电源 · 未充电" : "电池供电");
        txtHealth.Text = b.HealthPercent.HasValue ? $"{b.HealthPercent:F1}%" : "不可用";
        txtCycles.Text = b.CycleCount.HasValue ? b.CycleCount.Value.ToString() : "不可用";
        txtBatteryTemp.Text = b.BatteryTempC.HasValue ? $"{b.BatteryTempC:F1}°C" : "不可用";
        var mainTemp = FanService.MainTemp(temps);
        txtTempMain.Text = mainTemp.HasValue ? $"{mainTemp:F1}°C" : "不可用";
        txtTempMain.Foreground = (System.Windows.Media.Brush)FindResource(
            mainTemp >= 95 ? "Red" : mainTemp >= 85 ? "Orange" : "Blue");
        txtLimit.Text = $"{SettingsService.ChargeLimitPercent}%（本机{(b.IsCharging ? "充电中" : "未充电")}）";
        txtPower.Text = b.IsPluggedIn ? "交流电源" : "电池";
        txtFans.Text = "风扇：Windows 无通用风扇转速/调速接口，本应用不显示猜测值；" + fanCap.Reason;
        txtCapsSummary.Text =
            $"充电上限：{_chargeCap.Summary}\n" +
            $"风扇控制：{(fanCap.Supported ? fanCap.Title : "不支持（只读温度）")}\n" +
            $"温度区域：{temps.Count} 个" + (string.IsNullOrEmpty(tempNote) ? "" : "（" + tempNote + "）");

        var safety = new StringBuilder();
        safety.Append("· 主传感器温度 ≥ 95°C：应用标题栏与温度文字变红并提示立即降负载/检查散热（Windows 版无法强制风扇）。\n");
        safety.Append("· 主传感器温度 ≥ 85°C：温度以橙色警告显示。\n");
        safety.Append("· 关闭应用不会留下任何硬件写入（Windows 版不常驻、不写 SMC）。");
        txtWatch.Text = safety.ToString();

        // 电池页
        var detail = new StringBuilder();
        detail.AppendLine($"存在电池：{(b.Present ? "是" : "否")}    电量：{b.Percent}%    状态：{txtChargeState.Text}");
        detail.AppendLine($"健康度：{(b.HealthPercent.HasValue ? b.HealthPercent.Value.ToString("F1") + "%" : "不可用")}    循环：{(b.CycleCount.HasValue ? b.CycleCount.Value.ToString() : "不可用")}");
        detail.AppendLine($"满充容量：{(b.FullChargeCapacity.HasValue ? b.FullChargeCapacity.Value.ToString("F0") + " mWh" : "不可用")}    设计容量：{(b.DesignCapacity.HasValue ? b.DesignCapacity.Value.ToString("F0") + " mWh" : "不可用")}");
        detail.AppendLine($"电池温度：{(b.BatteryTempC.HasValue ? b.BatteryTempC.Value.ToString("F1") + "°C" : "不可用")}    电压：{(b.Voltage.HasValue ? b.Voltage.Value.ToString("F2") + " V" : "不可用")}    电流：{(b.CurrentMA.HasValue ? b.CurrentMA.Value.ToString("F0") + " mA" : "不可用")}");
        detail.AppendLine($"剩余时间：{(b.RemainingMinutes.HasValue ? b.RemainingMinutes.Value + " 分钟" : "不可用")}");
        detail.AppendLine($"厂商：{b.Manufacturer ?? "未知"}    型号：{b.DeviceName ?? "未知"}    化学：{b.Chemistry ?? "未知"}");
        if (!string.IsNullOrEmpty(b.Note)) detail.AppendLine("备注：" + b.Note);
        txtBattDetail.Text = detail.ToString();

        // 散热页
        txtCpuTemp.Text = mainTemp.HasValue ? $"{mainTemp:F1}°C" : "—";
        txtCpuTemp.Foreground = (System.Windows.Media.Brush)FindResource(
            mainTemp >= 95 ? "Red" : mainTemp >= 85 ? "Orange" : "Blue");
        txtTempNote.Text = string.IsNullOrEmpty(tempNote)
            ? $"读取自 MSAcpi_ThermalZoneTemperature（0.1 K 换算）；共 {temps.Count} 个热区。"
            : tempNote;
        txtFanCap.Text = fanCap.Reason +
            (fanCap.Probed.Count > 0 ? "\n探测记录：" + string.Join("；", fanCap.Probed) : "");
        txtFanSafety.Text = "安全阈值：≥85°C 橙色警告；≥95°C 红色紧急警告。";
        if (mainTemp >= 95)
        {
            txtThreshold.Text = $"⚠ 当前主温度 {mainTemp:F1}°C ≥ 95°C：请立即降低负载并检查散热！";
            Title = "衡 Banlance — 高温警告";
        }
        else if (mainTemp >= 85)
        {
            txtThreshold.Text = $"当前主温度 {mainTemp:F1}°C ≥ 85°C：温度偏高。";
            Title = "衡 Banlance";
        }
        else
        {
            txtThreshold.Text = "";
            Title = "衡 Banlance";
        }
        listTemps.Items.Clear();
        foreach (var t in temps.OrderByDescending(t => t.Celsius))
            listTemps.Items.Add(t.ToString());

        // 耗电 App
        listApps.Items.Clear();
        if (rows.Count == 0)
        {
            txtAppsNote.Text = _prevSample == null ? "正在采样…" : "首次采样完成，下一次刷新后显示排行。";
        }
        else
        {
            txtAppsNote.Text = "CPU 时间占比为相对值（采样间隔内增量 / 全部进程增量），用于发现异常进程。";
            foreach (var r in rows)
                listApps.Items.Add($"{r.CpuPercentOfTotal,5:F1}%   {r.Name} (PID {r.Pid})   工作集 {r.WorkingSetMB:F0} MB");
        }
    }

    private void MaybeRecordHistory(BatteryInfo b, List<TempReading> temps)
    {
        if (checkHistory.IsChecked != true || !b.Present) return;
        if ((DateTime.Now - _lastHistory).TotalMinutes < 5) return;
        _lastHistory = DateTime.Now;
        try
        {
            var path = Path.Combine(LogService.Dir, "history.csv");
            if (!File.Exists(path))
                File.WriteAllText(path, "time,percent,health,cycles,batteryTempC,mainTempC\n", Encoding.UTF8);
            var t = FanService.MainTemp(temps);
            File.AppendAllText(path,
                $"{DateTime.Now:yyyy-MM-dd HH:mm:ss},{b.Percent},{b.HealthPercent?.ToString("F1") ?? ""},{b.CycleCount?.ToString() ?? ""},{b.BatteryTempC?.ToString("F1") ?? ""},{t?.ToString("F1") ?? ""}\n",
                Encoding.UTF8);
        }
        catch (Exception ex) { LogService.Write("历史写入失败：" + ex.Message); }
    }

    // MARK: - 交互

    private void SliderLimit_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (txtLimitValue != null) txtLimitValue.Text = $"{(int)sliderLimit.Value}%";
    }

    private void SliderRefresh_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (txtRefresh == null) return;
        SettingsService.RefreshSeconds = (int)sliderRefresh.Value;
        txtRefresh.Text = $"{SettingsService.RefreshSeconds} 秒";
        _timer.Interval = TimeSpan.FromSeconds(SettingsService.RefreshSeconds);
        SettingsService.Save();
    }

    private void CheckTopmost_Changed(object sender, RoutedEventArgs e)
    {
        Topmost = checkTopmost.IsChecked == true;
    }

    private void BtnApplyLimit_Click(object sender, RoutedEventArgs e)
    {
        var pct = (int)sliderLimit.Value;
        SettingsService.ChargeLimitPercent = pct;
        SettingsService.Save();
        if (!_chargeCap.Supported)
        {
            txtLimitMsg.Text = $"已保存 {pct}%，但当前设备不支持在本应用内写入充电上限：" + _chargeCap.Summary;
            return;
        }
        var ok = ChargeLimitService.TrySetLimit(pct, out var msg);
        txtLimitMsg.Text = (ok ? "已写入并请求回读：" : "未生效：") + msg;
        LogService.Write($"setLimit {pct}% → {(ok ? "ok" : "fail")}：{msg}");
        _chargeCap = ChargeLimitService.Detect();
        BindCapability();
    }

    private void BtnRedetect_Click(object sender, RoutedEventArgs e)
    {
        _chargeCap = ChargeLimitService.Detect();
        BindCapability();
        txtLimitMsg.Text = "已重新探测：" + _chargeCap.Summary;
    }

    private void BtnOpenData_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            Directory.CreateDirectory(LogService.Dir);
            Process.Start(new ProcessStartInfo("explorer.exe", LogService.Dir) { UseShellExecute = true });
        }
        catch (Exception ex) { txtSettingsMsg.Text = "打开失败：" + ex.Message; }
    }

    private void BtnExportDiag_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new SaveFileDialog
        {
            Title = "导出诊断包",
            Filter = "ZIP 压缩包|*.zip",
            FileName = $"Banlance-诊断-{DateTime.Now:yyyyMMdd-HHmmss}.zip",
        };
        if (dlg.ShowDialog() != true) return;
        try
        {
            var work = Path.Combine(Path.GetTempPath(), "BanlanceDiag-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(work);
            var b = PowerService.ReadBattery();
            var sys = PowerService.ReadSystemPower();
            var temps = FanService.ReadTemperatures(out var note);
            var cap = ChargeLimitService.Detect();
            var fan = FanService.DetectFanControl();
            var sb = new StringBuilder();
            sb.AppendLine("衡 Banlance Windows 诊断包（本地生成，未上传，不含作者联系方式）");
            sb.AppendLine("时间：" + DateTimeOffset.Now);
            sb.AppendLine("系统：" + Environment.OSVersion + "  64位进程：" + Environment.Is64BitProcess);
            sb.AppendLine($"电源：AC={sys.OnAC} 电量={b.Percent}% 充电中={b.IsCharging} 电池存在={b.Present}");
            sb.AppendLine($"健康：{b.HealthPercent?.ToString("F1") ?? "不可用"} 循环：{b.CycleCount?.ToString() ?? "不可用"} 满充/设计：{b.FullChargeCapacity?.ToString("F0") ?? "-"}/{b.DesignCapacity?.ToString("F0") ?? "-"} mWh");
            sb.AppendLine($"电池温度：{b.BatteryTempC?.ToString("F1") ?? "不可用"}°C 电压：{b.Voltage?.ToString("F2") ?? "-"}V 电流：{b.CurrentMA?.ToString("F0") ?? "-"}mA");
            sb.AppendLine("电池备注：" + b.Note);
            sb.AppendLine("充电能力：" + cap.Summary + " — " + cap.Detail);
            sb.AppendLine("风扇能力：" + fan.Reason + " 探测：" + string.Join("；", fan.Probed));
            sb.AppendLine("温度：" + (note == "" ? "正常" : note));
            foreach (var t in temps) sb.AppendLine("  " + t);
            File.WriteAllText(Path.Combine(work, "diagnostics.txt"), sb.ToString(), Encoding.UTF8);
            if (File.Exists(LogService.LogPath)) File.Copy(LogService.LogPath, Path.Combine(work, "app.log"));
            var hist = Path.Combine(LogService.Dir, "history.csv");
            if (File.Exists(hist)) File.Copy(hist, Path.Combine(work, "history.csv"));
            if (File.Exists(dlg.FileName)) File.Delete(dlg.FileName);
            ZipFile.CreateFromDirectory(work, dlg.FileName);
            Directory.Delete(work, true);
            txtSettingsMsg.Text = "诊断包已生成：" + dlg.FileName;
        }
        catch (Exception ex)
        {
            txtSettingsMsg.Text = "导出失败：" + ex.Message;
            LogService.Write("导出诊断失败：" + ex);
        }
    }

    private void BtnSaveAuthor_Click(object sender, RoutedEventArgs e)
    {
        SettingsService.AuthorName = txtAuthorName.Text.Trim();
        SettingsService.AuthorContact = txtAuthorContact.Text.Trim();
        SettingsService.ThanksNote = txtThanks.Text.Trim();
        SettingsService.Save();
        txtAuthorSaved.Text = "已保存到本机 settings.txt（" + DateTime.Now.ToString("HH:mm:ss") + "）";
    }

    private async void BtnCheckUpdate_Click(object sender, RoutedEventArgs e)
    {
        btnCheckUpdate.IsEnabled = false;
        txtUpdateMsg.Text = "正在检查…";
        try
        {
            var (status, message, info) = await UpdateService.CheckAsync(UpdateService.CurrentVersion);
            txtUpdateMsg.Text = message;
            if (status == UpdateStatus.Available && info != null)
            {
                var r = MessageBox.Show($"{message}\n\n{info.Notes}\n\n是否下载并校验更新包？", "发现更新",
                    MessageBoxButton.YesNo, MessageBoxImage.Question);
                if (r == MessageBoxResult.Yes)
                {
                    txtUpdateMsg.Text = "正在下载并校验…";
                    var (ok, msg, path) = await UpdateService.DownloadAndVerifyAsync(info);
                    txtUpdateMsg.Text = ok ? $"校验通过：{path}（请确认后手动运行新版本）" : msg;
                }
            }
        }
        finally
        {
            btnCheckUpdate.IsEnabled = true;
        }
    }
}
