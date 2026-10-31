"""Package the exact released 41.2 web files with a checked Windows launcher."""
from pathlib import Path
import hashlib
import json
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts/touch-studio-web-41.2'
PREFIX = 'TouchStudio-Web-41.2/'
payload = {}
with zipfile.ZipFile(ROOT / 'artifacts/touch-studio-41.2-20261031/TouchStudio-FPGA-41.2.zip') as release:
    for path in sorted((ROOT / 'web').rglob('*')):
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT).as_posix()
        data = path.read_bytes()
        if data != release.read('TouchStudio-FPGA/' + rel):
            raise ValueError('Web source differs from released 41.2: ' + rel)
        payload[rel] = data
for name in ('Start-Touch-Studio.cmd', 'Start-Touch-Studio.ps1'):
    data = (ROOT / 'tools/web_portable' / name).read_bytes()
    payload[name] = data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
readme = '''# Touch Studio 41.2 独立网页包

本包网页文件与已发布的 41.2 完整工程包逐字节一致。无需 Python 或安装软件。

1. 把整个 ZIP 解压到新文件夹。
2. 双击 `Start-Touch-Studio.cmd`。启动器校验文件，出现绿色 `Verified Touch Studio 41.2 files.` 后，浏览器会打开新地址。
3. 保持启动窗口开启；在浏览器「设备 → 链路记录」导出一次。即使不连接板卡也能导出，文件应包含 `"version": "touch-studio-41.2"`。
4. 确认版本后再连接蓝牙测试。结束时关闭网页并在启动窗口按 Ctrl+C。

启动器使用 Windows PowerShell 和 .NET HttpListener，校验包内所有文件，并使用新端口和新路径，响应禁止缓存。只向本机提供清单内的网页文件。若校验或启动失败，会显示错误并停止；请保留错误文字。

这解决网页目录和版本确认问题。电脑约 43 秒蓝牙断线仍未解决；本包不更换驱动、不修改板卡或模块配置。
'''
payload['README.md'] = readme.encode('utf-8')
manifest = {'version': 'touch-studio-41.2', 'web_source_commit': '0b102b2cc5cfd6e51a7b39eef5932b6f506a667d',
            'files': {k: hashlib.sha256(v).hexdigest() for k, v in sorted(payload.items())}}
payload['manifest.json'] = (json.dumps(manifest, indent=2, ensure_ascii=False) + '\n').encode('utf-8')
OUT.mkdir(parents=True, exist_ok=True)
archive = OUT / 'TouchStudio-Web-41.2.zip'
with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as z:
    for name, data in sorted(payload.items()):
        info = zipfile.ZipInfo(PREFIX + name, date_time=(2026, 10, 31, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(info, data)
(OUT / 'README.md').write_text(readme, encoding='utf-8')
result = {'archive': archive.name, 'sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
          'files': len(payload), 'web_files': sum(k.startswith('web/') for k in payload),
          'web_matches_released_41_2': True, 'size': archive.stat().st_size}
(OUT / 'package.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
print(json.dumps(result, indent=2))
