"""Verify an upgrade against the actual prior APK certificate and version."""
from pathlib import Path
import argparse,subprocess,re,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
SDK=ROOT.parent/'tmp/android-tools/sdk/build-tools/35.0.0'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def run(*cmd):return subprocess.check_output(list(map(str,cmd)),text=True,encoding='utf8',errors='replace')
def main():
 p=argparse.ArgumentParser();p.add_argument('--baseline',type=Path,default=ROOT/'android/dist/xianyu-native-v1.11.apk');a=p.parse_args()
 apk=ROOT/'android/dist/xianyu-native-v1.12.apk'
 def signer(path):
  report=run(SDK/'apksigner.bat','verify','--print-certs',path)
  return re.search(r'Signer #1 certificate SHA-256 digest: ([0-9a-f]+)',report).group(1)
 certificate=signer(apk);assert certificate==signer(a.baseline)
 current=run(SDK/'aapt.exe','dump','badging',apk);old=run(SDK/'aapt.exe','dump','badging',a.baseline)
 version=lambda text:int(re.search("versionCode='(\\d+)'",text).group(1))
 assert version(current)==53 and version(current)>version(old)
 record={'passed':True,'same_signer':True,'version_code':version(current),'baseline_version_code':version(old),'baseline_apk_sha256':sha(a.baseline),'certificate_sha256':certificate,'inputs':{apk.relative_to(ROOT).as_posix():sha(apk),Path(__file__).relative_to(ROOT).as_posix():sha(Path(__file__))}}
 (ROOT/'sim_out/practice-clients').mkdir(parents=True,exist_ok=True)
 (ROOT/'sim_out/practice-clients/apk-upgrade.json').write_text(json.dumps(record,indent=2))
 print('PASS APK upgrade: same signer, version '+str(version(old))+' -> '+str(version(current)))
if __name__=='__main__':main()
