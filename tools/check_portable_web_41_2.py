"""Exercise the packaged Windows launcher and actual browser export handler."""
from pathlib import Path
import hashlib
import json
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'sim_out/portable-web-check'
OUT.mkdir(parents=True, exist_ok=True)
work = Path(tempfile.mkdtemp(dir=OUT)).resolve()
archive = ROOT / 'artifacts/touch-studio-web-41.2/TouchStudio-Web-41.2.zip'
with zipfile.ZipFile(archive) as z:
    for name in z.namelist():
        assert (work / name).resolve().is_relative_to(work)
    z.extractall(work)
package = work / 'TouchStudio-Web-41.2'
manifest = json.loads((package / 'manifest.json').read_text(encoding='utf-8'))
for name, expected in manifest['files'].items():
    assert hashlib.sha256((package / name).read_bytes()).hexdigest() == expected, name
ready = work / 'ready.json'
command = ['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
           str(package / 'Start-Touch-Studio.ps1'), '-NoBrowser', '-ReadyFile', str(ready)]
log = (work / 'server.log').open('wb')
proc = subprocess.Popen(command, cwd=work, stdout=log, stderr=subprocess.STDOUT,
                        creationflags=subprocess.CREATE_NO_WINDOW)
# Do not use a system HTTP proxy for localhost validation.
http = urllib.request.build_opener(urllib.request.ProxyHandler({}))
result = {}
try:
    for _ in range(200):
        if ready.exists():
            break
        if proc.poll() is not None:
            raise RuntimeError((work / 'server.log').read_text(errors='replace'))
        time.sleep(0.1)
    info = json.loads(ready.read_text(encoding='utf-8-sig'))
    base = info['url'].rsplit('/', 1)[0] + '/'
    assert info['url'].startswith('http://localhost:') and '/touch-studio-41.2-' in info['url']
    assert info['pid'] == proc.pid
    ready2 = work / 'ready2.json'
    command2 = command[:-1] + [str(ready2)]
    with (work / 'server2.log').open('wb') as log2:
        proc2 = subprocess.Popen(command2, cwd=work, stdout=log2, stderr=subprocess.STDOUT,
                                 creationflags=subprocess.CREATE_NO_WINDOW)
        try:
            for _ in range(200):
                if ready2.exists():
                    break
                if proc2.poll() is not None:
                    raise RuntimeError('Second launcher failed.')
                time.sleep(0.1)
            info2 = json.loads(ready2.read_text(encoding='utf-8-sig'))
            assert info2['url'].split('/')[2] != info['url'].split('/')[2]
            with http.open(info2['url'], timeout=5) as response:
                assert response.read() == (package / 'web/natural35.html').read_bytes()
        finally:
            proc2.terminate()
            proc2.wait(timeout=10)
    web_files = [p for p in manifest['files'] if p.startswith('web/')]
    for name in web_files:
        with http.open(base + name[4:], timeout=5) as response:
            assert response.read() == (package / name).read_bytes(), name
            assert response.headers['X-Touch-Studio-Version'] == 'touch-studio-41.2'
            assert 'no-store' in response.headers['Cache-Control']
    for path, method, status in [('../manifest.json','GET',404), ('natural35.html','POST',405), ('missing.js','GET',404)]:
        try:
            http.open(urllib.request.Request(base + path, method=method), timeout=5)
            raise AssertionError('Unexpected successful request: ' + path)
        except urllib.error.HTTPError as e:
            assert e.code == status, (path, e.code)
    with http.open(urllib.request.Request(info['url'], method='HEAD'), timeout=5) as response:
        assert response.read() == b''
        assert int(response.headers['Content-Length']) == (package / 'web/natural35.html').stat().st_size
    result.update(http_files_verified=len(web_files), no_store=True, new_port_and_path=True,
                  unlisted_files_blocked=True, head_and_method_checks=True)
finally:
    proc.terminate()
    proc.wait(timeout=10)
    log.close()

# Reuse the existing DOM/GATT harness, adding an actual export-button click.
# The packaged JavaScript runs unchanged; no source-label substitution is used.
extra = r'''
test('portable package exports real 41.2 schema even before connecting',()=>{
 const h=harness(), downloads=[];
 h.context.Blob=class {constructor(parts){this.text=parts.join('');}};
 h.context.URL={createObjectURL(blob){downloads.push(blob.text);return 'blob:test';},revokeObjectURL(){}};
 const create=h.context.document.createElement;
 h.context.document.createElement=tag=>{const e=create(tag);e.click=()=>{};return e;};
 const button=h.element('log').beforeElements.find(e=>e.id==='exportBleDiagnostics');
 button.onclick();const data=JSON.parse(downloads[0]);
 assert.equal(data.version,'touch-studio-41.2');
 assert.equal(data.linked,false);
 for(const key of ['browser','transport','sessionMs','lastRxAgeMs','rxBytes','txBytes','playback','frameStats','history'])assert(Object.hasOwn(data,key),key);
});
'''
harness = package / 'web/playback-state.test.cjs'
generated = package / 'web/portable-export.test.cjs'
generated.write_text(harness.read_text(encoding='utf-8') + extra, encoding='utf-8')
node = subprocess.run(['node', '--test', str(generated)], capture_output=True, text=True, encoding='utf-8')
(work / 'export-test.log').write_text(node.stdout + node.stderr, encoding='utf-8')
assert node.returncode == 0, node.stdout + node.stderr
result['actual_export_button_verified'] = True

script = package / 'web/natural35.js'
script.write_bytes(script.read_bytes().replace(b'touch-studio-41.2', b'v31-blefix1'))
wrong = subprocess.run(command, capture_output=True, timeout=15, creationflags=subprocess.CREATE_NO_WINDOW)
assert wrong.returncode != 0
assert b'File mismatch' in wrong.stdout + wrong.stderr
result.update(old_script_rejected=True, passed=True,
              archive_sha256=hashlib.sha256(archive.read_bytes()).hexdigest())
(ROOT / 'artifacts/touch-studio-web-41.2/verification.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
print(json.dumps(result, indent=2))
