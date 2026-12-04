using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

internal static class MusicLauncher
{
    [STAThread]
    private static void Main()
    {
        try
        {
            string folder = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(folder, "MusicApp.ps1");
            if (!File.Exists(script))
            {
                throw new FileNotFoundException("Extract all files from the ZIP and keep MusicApp.ps1 next to Start-Music.exe.");
            }

            string powershell = Path.Combine(
                Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            var start = new ProcessStartInfo
            {
                FileName = powershell,
                Arguments = "-NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File \"" + script + "\"",
                WorkingDirectory = folder,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardError = true
            };

            using (Process music = Process.Start(start))
            {
                string error = music.StandardError.ReadToEnd().Trim();
                music.WaitForExit();
                if (music.ExitCode != 0)
                {
                    ShowError(string.IsNullOrEmpty(error) ? "Music closed with an error." : error);
                }
            }
        }
        catch (Exception error)
        {
            ShowError(error.Message);
        }
    }

    private static void ShowError(string message)
    {
        MessageBox.Show(message, "Music", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
