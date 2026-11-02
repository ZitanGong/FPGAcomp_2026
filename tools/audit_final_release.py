"""Verify the final source tree against the frozen FPGA archive and tested APK.

Read-only; needs only Python's standard library. Does not synthesize or program.
"""
from pathlib import Path
import hashlib
import json
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts/final-46-20261102'
ARCHIVE_SHA = '58fb8cb348fc5960c18c6a03571de29ab2dbd9da24526d95b627088e4a292b20'
BITSTREAM_SHA = '02af03cc3f5f4f50fc18196195fd7163e8a865bce75be15ca08a27bee36e30e8'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def verify():
    archive = OUT / 'FPGA-46-qualified-original.zip'
    assert sha(archive) == ARCHIVE_SHA, 'Original qualified archive changed'
    assert sha(OUT / 'TouchStudio-46.fs') == BITSTREAM_SHA, 'Bitstream changed'
    checked = {}
    with zipfile.ZipFile(archive) as z:
        prefix = 'TouchStudio-HDMI-Fix-46/'
        manifest = json.loads(z.read(prefix + 'MANIFEST.sha256.json'))
        for name, expected in manifest.items():
            assert hashlib.sha256(z.read(prefix + name)).hexdigest() == expected, name
            assert not name.lower().endswith(('.keystore', '.jks', '.p12')), name
            # Keep production RTL/constraints/ROM/GUI and the unchanged web client exact.
            if name.startswith(('src/', 'constraints/', 'rom/', 'web/')) or name in (
                'fpga_v40.gprj', 'build_natural35.tcl', 'impl/fpga_v40_process_config.json'
            ):
                assert sha(ROOT / name) == expected, 'Qualified input differs: ' + name
                checked[name] = expected
    build = read(ROOT / 'android/dist/xianyu-native-build.json')
    test = read(ROOT / 'android/dist/xianyu-native-verification.json')
    assert build['passed'] and test['passed'] and test['emulator_tested']
    apk = ROOT / 'android/dist' / build['apk']
    assert apk.name == 'xianyu-native-v1.12.apk'
    assert sha(apk) == build['apk_sha256'] == test['apk_sha256'], 'APK evidence mismatch'
    for name, expected in build['source_sha256'].items():
        assert sha(ROOT / 'android' / name) == expected, 'APK input differs: ' + name
    for name, expected in test['inputs'].items():
        assert sha(ROOT / 'android' / name) == expected, 'Test input differs: ' + name
    upgrade = read(OUT / 'verification/apk-upgrade.json')
    assert upgrade['passed'] and upgrade['same_signer']
    assert (upgrade['baseline_version_code'], upgrade['version_code']) == (52, 53)
    for name, expected in upgrade['inputs'].items():
        assert sha(ROOT / name) == expected, 'Upgrade input differs: ' + name
    summary = read(OUT / 'fpga-summary.json')
    assert summary['qualified'] and summary['bitstream_sha256'] == BITSTREAM_SHA
    assert summary['timing']['setup_violated_endpoints'] == 0
    assert summary['timing']['hold_violated_endpoints'] == 0
    return {
        'passed': True, 'hardware_tested': False,
        'original_archive_files_checked': len(manifest),
        'unchanged_fpga_and_web_inputs': len(checked),
        'bitstream_sha256': BITSTREAM_SHA, 'apk_sha256': sha(apk),
        'android_api': test['android_api'],
        'apk_build_inputs_checked': len(build['source_sha256']),
        'apk_test_inputs_checked': len(test['inputs']),
        'same_signer_upgrade': '52 -> 53',
        'timing': summary['timing'], 'source_sha256': checked,
    }


if __name__ == '__main__':
    result = verify()
    print(json.dumps({k: v for k, v in result.items() if k != 'source_sha256'}, indent=2))
