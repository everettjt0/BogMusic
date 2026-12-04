from pathlib import Path

root = Path(__file__).resolve().parent
source = (root.parent / 'HostedMusic/dist/index.html').read_text(encoding='utf-8')
source = source.replace('<title>Music</title>', '''<title>Bog Music</title>
<link rel="manifest" href="/manifest.webmanifest">
<link rel="apple-touch-icon" href="/bog-music-icon-v2.png">''', 1)

def replace_section(start, end, replacement):
    global source
    first = source.index(start)
    last = source.index(end, first)
    source = source[:first] + replacement + source[last:]

source = source.replace('<dl id="listening-stats">', '<p id="profile-status" role="status"></p>\n    <dl id="listening-stats">', 1)
replace_section('    <div id="auth-welcome">', '    <p id="auth-status"', '''    <div id="auth-welcome">
      <button type="button" id="welcome-login">Continue with Google</button>
    </div>
    <p id="profile-http" hidden>Open the HTTPS version of Music to sign in.</p>
''')
source = source.replace('<script>\n  const cloudUrl', '<script src="/pocketbase.umd.js"></script>\n<script src="/music-backend.js"></script>\n<script>\n  const cloudUrl', 1)
replace_section('  const cloudUrl', '  const searchWords', '''  const localPreview = false;
  const deviceFramePreview = false;
  let previewUnlocked = false;
  let account = null;
''')
source = '\n'.join(line for line in source.split('\n') if not any(marker in line for marker in (
    "byId('profile-login').hidden", "byId('preview-sign-in').hidden", "byId('auth-welcome').hidden", 'authFormOpen = false', 'rememberSession(null)')))
replace_section('  async function cloudRequest(', '  const mediaLinks', '''  function cloudRequest(path, method = 'GET', data) {
    return musicBackend.request(path, method, data);
  }

''')
replace_section('    const object = path.split', '    return url;', '''    const url = await musicBackend.mediaUrl(path);
    if (account?.user.id !== owner || !url) return '';
    mediaLinks.set(path, {url, expires: Date.now() + 60000});
''')
replace_section('  function openAuth(', '  const avatar =', '''  function openAuth() { byId('welcome-login').focus(); }
  byId('welcome-login').onclick = async event => {
    const button = event.currentTarget;
    button.disabled = true;
    authStatus.textContent = 'Waiting for Google sign-in.';
    try {
      account = await musicBackend.signIn();
      authStatus.textContent = '';
      await loadAccount();
    } catch {
      authStatus.textContent = 'Google sign-in could not finish. Try again.';
    } finally { button.disabled = false; }
  };

''')
replace_section('  async function restoreAccount()', '  function showNameEditor', '''  async function restoreAccount() {
    const button = byId('welcome-login');
    button.disabled = true;
    try {
      if (!musicBackend.ready) {
        authStatus.textContent = 'Google sign-in requires HTTPS.';
        return;
      }
      account = await musicBackend.restore();
      if (account) await loadAccount();
    } catch {
      authStatus.textContent = 'Could not restore sign-in. Try again.';
    } finally { button.disabled = !musicBackend.ready; }
  }

''')
source = source.replace("'&revision=eq.' + record.revision", "'&revision=eq.' + encodeURIComponent(record.revision)")
source = source.replace('    const libraryRefresh = refresh();', '''    musicBackend.watchLibrary(record => {
      if (record.kind === 'playback') syncListeningStats();
      else requestLibraryRefresh();
    })
      .then(requestLibraryRefresh).catch(() => {});
    const libraryRefresh = refresh();''', 1)
source = source.replace("location.protocol === 'https:';", "location.protocol === 'https:' || location.hostname === '127.0.0.1';")
(root / 'pb_public/index.html').write_text(source, encoding='utf-8')

# The deploy folder contains only the public app. Admin and migration tools stay local.
import json
import os
import shutil

deploy = root.parent / 'HostedMusic' / 'PocketBase-Netlify'
deploy.mkdir(exist_ok=True)
for name in ('pocketbase.umd.js', 'music-backend.js', 'manifest.webmanifest', 'bog-music-icon-v2.png'):
    shutil.copyfile(root / 'pb_public' / name, deploy / name)
origin = os.environ.get('BOG_MUSIC_BACKEND_URL', 'https://bogs-pc.tailc5f641.ts.net')
(deploy / 'backend-config.js').write_text(
    'window.BOG_MUSIC_BACKEND_URL = ' + json.dumps(origin) + ';\n', encoding='utf-8')
(deploy / 'index.html').write_text(
    source.replace('<script src="/music-backend.js">', '<script src="/backend-config.js"></script>\n<script src="/music-backend.js">', 1),
    encoding='utf-8')
