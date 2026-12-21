using System.Windows;
using System.Windows.Threading;

namespace BanlanceWin;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        DispatcherUnhandledException += OnUnhandled;
        AppDomain.CurrentDomain.UnhandledException += (_, args) =>
            LogService.Write("FATAL " + args.ExceptionObject);
        LogService.Write($"App 启动 v1.0.0 ({Environment.OSVersion.VersionString})");
    }

    private void OnUnhandled(object sender, DispatcherUnhandledExceptionEventArgs e)
    {
        LogService.Write("UNHANDLED " + e.Exception);
        MessageBox.Show("发生未处理错误：" + e.Exception.Message + "\n已写入日志：" + LogService.LogPath,
            "衡 Banlance", MessageBoxButton.OK, MessageBoxImage.Warning);
        e.Handled = true;
    }
}
