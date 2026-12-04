# BogMusic
MP3 player like app that allows you to upload your own music that syncs across devices.

## Use BogMusic

- **iPhone:** Open [BogMusic](https://bogs-pc.tailc5f641.ts.net/) in Safari. Tap **Share → Add to Home Screen**, open the new icon, and choose **Continue with Google**.
- **Windows:** [Download the Windows ZIP](https://bogs-pc.tailc5f641.ts.net/BogMusic-Windows.zip), extract it, and run `Start-Music.exe`.

Use the same Google account on both devices to access your library.

## Source

The Windows app uses PowerShell and WPF, with a C# launcher. The iPhone app is a web app served by PocketBase. Run `python PocketBase-Test/build_app.py` from the repository root to generate the mobile page.
