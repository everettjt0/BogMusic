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
                throw new FileNotFoundException("Extract all files from the ZIP and keep MusicApp.ps1 next to the BogMusic launcher.");
            }

            RegisterStartMenuShortcut(folder);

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

    private static void RegisterStartMenuShortcut(string folder)
    {
        try
        {
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            if (string.IsNullOrEmpty(programs)) return;

            string executable = Application.ExecutablePath;
            string shortcutPath = Path.Combine(programs, "BogMusic.lnk");
            dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic shortcut = shell.CreateShortcut(shortcutPath);
            if (File.Exists(shortcutPath) &&
                string.Equals((string)shortcut.TargetPath, executable, StringComparison.OrdinalIgnoreCase)) return;

            shortcut.TargetPath = executable;
            shortcut.WorkingDirectory = folder;
            shortcut.Arguments = "";
            shortcut.IconLocation = executable + ",0";
            shortcut.Description = "Launch BogMusic";
            shortcut.Save();
        }
        catch (Exception error)
        {
            // Start menu registration is optional when Windows restricts the folder.
            Trace.TraceWarning("Could not register BogMusic in Start: {0}", error.Message);
        }
    }

    private static void ShowError(string message)
    {
        MessageBox.Show(message, "BogMusic", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
