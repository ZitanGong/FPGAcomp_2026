"""Check the running fixed-catalog adapter against official MIDI hashes."""
from pathlib import Path
import argparse,urllib.request,urllib.error,json,hashlib,concurrent.futures
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('--port',type=int,default=8137);args=p.parse_args()
 base=f'http://127.0.0.1:{args.port}'
 catalog=json.loads((ROOT/'web/online-scores.json').read_text(encoding='utf-8'))['scores']
 tracked=[ROOT/'tools/serve_practice.py',Path(__file__),ROOT/'web/online-scores.json']+list((ROOT/'web/scores').glob('*.mid'))
 inputs={x.relative_to(ROOT).as_posix():sha(x) for x in tracked}
 def one(e):
  with urllib.request.urlopen(base+'/api/scores/'+e['id'],timeout=40) as response:
   source=response.headers.get('X-Score-Source');assert source in ('network','bundled')
   data=response.read();assert response.headers.get('Cache-Control')=='no-store'
  assert data[:4]==b'MThd' and hashlib.sha256(data).hexdigest()==e['sha256']
  return {'id':e['id'],'bytes':len(data),'source':source,'sha256':e['sha256']}
 with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:results=list(pool.map(one,catalog))
 for path,headers,code in [('/api/scores/not-in-catalog',{},404),('/api/scores/https://example.com/',{},404),('/',{'Host':'unexpected.example'},403)]:
  try:urllib.request.urlopen(urllib.request.Request(base+path,headers=headers));raise AssertionError('Unexpected success')
  except urllib.error.HTTPError as e:assert e.code==code
 for name in ['practice-ui.js','practice-codec.js','practice-transfer.js','natural35.html']:
  path=ROOT/'web'/name;inputs[path.relative_to(ROOT).as_posix()]=sha(path)
  with urllib.request.urlopen(base+'/'+name) as response:assert response.read()==path.read_bytes()
 assert all(sha(ROOT/name)==digest for name,digest in inputs.items())
 # Force a network outage without changing the user's network configuration.
 from unittest.mock import patch
 import serve_practice
 with patch('serve_practice.urllib.request.build_opener') as opener:
  opener.return_value.open.side_effect=OSError('offline fixture')
  for entry in catalog:
   data,source=serve_practice.score_data(entry)
   assert source=='bundled' and hashlib.sha256(data).hexdigest()==entry['sha256']
  try:serve_practice.score_data(dict(catalog[0],sha256='0'*64));raise AssertionError('corrupt bundle accepted')
  except ValueError:pass
 record={'bundled_outage_checks':4,'corrupt_bundle_rejected':True,'passed':True,'inputs':inputs,'scores':results,'fixed_catalog_rejections':[404,404,403],'served_files_match':True}
 out=ROOT/'sim_out/practice-clients';out.mkdir(parents=True,exist_ok=True)
 (out/'download-api.json').write_text(json.dumps(record,indent=2))
 print('PASS online adapter: four official MIDI hashes, fixed-catalog bounds, Host guard and exact web assets')
if __name__=='__main__':main()
