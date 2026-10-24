"""Read the actual compiled APK manifest; no install or device access."""
from pathlib import Path
import argparse,hashlib,json,re,subprocess,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 parser=argparse.ArgumentParser();parser.add_argument('--sdk-root',type=Path,default=ROOT.parents[1]/'tmp/android-tools/sdk');args=parser.parse_args()
 apk=ROOT/'android/dist/matrix32-v20-debug.apk';manifest=ROOT/'android/AndroidManifest.xml'
 aapt=args.sdk_root/'build-tools/35.0.0/aapt.exe'
 assert aapt.is_file()
 def dump(*args):return subprocess.run([str(aapt),'dump',*args,str(apk)] if args==('badging',) else [str(aapt),'dump','xmltree',str(apk),'AndroidManifest.xml'],capture_output=True,check=True).stdout.decode('utf-8')
 badging=dump('badging');tree=dump('xmltree')
 ns='{http://schemas.android.com/apk/res/android}';source=ET.parse(manifest).getroot();sdk=source.find('uses-sdk')
 minimum=int(re.search(r"(?m)^sdkVersion:'(\d+)'",badging)[1]);target=int(re.search(r"(?m)^targetSdkVersion:'(\d+)'",badging)[1])
 assert (minimum,target)==(int(sdk.attrib[ns+'minSdkVersion']),int(sdk.attrib[ns+'targetSdkVersion']))==(26,35)
 package=re.search(r"(?m)^package: name='([^']+)'",badging)[1]
 assert package==source.attrib['package']=='com.zitan.fpga.matrix'
 assert "launchable-activity: name='com.zitan.fpga.matrix.MainActivity'" in badging
 permissions={m[1]:int(m[2]) if m[2] else None for m in re.finditer(r"(?m)^uses-permission: name='([^']+)'(?: maxSdkVersion='(\d+)')?",badging)}
 expected={p.attrib[ns+'name']:int(p.attrib[ns+'maxSdkVersion']) if ns+'maxSdkVersion' in p.attrib else None for p in source.findall('uses-permission')}
 assert permissions==expected
 assert set(permissions)=={'android.permission.'+p for p in ['BLUETOOTH','BLUETOOTH_ADMIN','ACCESS_FINE_LOCATION','BLUETOOTH_SCAN','BLUETOOTH_CONNECT']}
 assert permissions['android.permission.ACCESS_FINE_LOCATION']==30
 label=source.find('application').attrib[ns+'label']
 assert label=='矩阵演奏台' and f'(Raw: "{label}")' in tree
 inputs={p.relative_to(ROOT).as_posix():sha(p) for p in [apk,manifest,Path(__file__)]}
 out=ROOT/'sim_out/matrix32-v20/apk-package-check.json'
 out.parent.mkdir(parents=True,exist_ok=True)
 out.write_text(json.dumps(dict(passed=True,android_phone_tested=False,inputs=inputs,
  package=package,min_sdk=minimum,target_sdk=target,permissions=permissions,label=label,
  aapt_sha256=sha(aapt),badging=badging,compiled_manifest=tree),indent=2),encoding='utf-8')
 print('PASS actual APK: package/launcher, min26/target35, Chinese label, five exact BLE permissions with legacy location max30; no install or phone test.')
if __name__=='__main__':main()
