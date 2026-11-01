"""Loopback web server with a fixed-catalog MIDI download adapter (no open proxy)."""
from pathlib import Path
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
import argparse,json,urllib.request,urllib.parse,hashlib,socket
ROOT=Path(__file__).resolve().parents[1];WEB=ROOT/'web'
CATALOG={e['id']:e for e in json.loads((WEB/'online-scores.json').read_text(encoding='utf-8'))['scores']}
class Redirect(urllib.request.HTTPRedirectHandler):
 def redirect_request(self,req,fp,code,msg,headers,newurl):
  u=urllib.parse.urlparse(newurl)
  if u.scheme!='https' or u.hostname not in ('www.mutopiaproject.org','mutopiaproject.org'):raise ValueError('Unexpected source redirect')
  return super().redirect_request(req,fp,code,msg,headers,newurl)
class Handler(SimpleHTTPRequestHandler):
 def __init__(self,*a,**kw):super().__init__(*a,directory=str(WEB),**kw)
 def end_headers(self):
  self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');super().end_headers()
 def do_GET(self):
  host=self.headers.get('Host','').split(':')[0]
  if host not in ('localhost','127.0.0.1'):self.send_error(403);return
  path=urllib.parse.urlsplit(self.path).path
  if path.startswith('/api/scores/'):
   entry=CATALOG.get(path.removeprefix('/api/scores/'))
   if not entry:self.send_error(404);return
   try:
    req=urllib.request.Request(entry['url'],headers={'User-Agent':'TouchStudio/42 (MIDI practice download)'})
    with urllib.request.build_opener(Redirect()).open(req,timeout=25) as res:data=res.read(2097153)
    if len(data)>2097152 or data[:4]!=b'MThd' or hashlib.sha256(data).hexdigest()!=entry['sha256']:raise ValueError('Source changed; catalog update required')
    self.send_response(200);self.send_header('Content-Type','audio/midi');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
   except Exception as e:
    data=json.dumps({'error':str(e)},ensure_ascii=False).encode();self.send_response(502);self.send_header('Content-Type','application/json');self.end_headers();self.wfile.write(data)
   return
  if path=='/':self.path='/natural35.html'
  return super().do_GET()
class Server(ThreadingHTTPServer):
 allow_reuse_address=False
 def server_bind(self):
  if hasattr(socket,'SO_EXCLUSIVEADDRUSE'):self.socket.setsockopt(socket.SOL_SOCKET,socket.SO_EXCLUSIVEADDRUSE,1)
  super().server_bind()
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--port',type=int,default=8142);p.add_argument('--open',action='store_true');args=p.parse_args()
 server=Server(('127.0.0.1',args.port),Handler)
 print(f'Touch Studio: http://127.0.0.1:{args.port}/natural35.html',flush=True)
 if args.open:
  import webbrowser
  webbrowser.open(f'http://127.0.0.1:{args.port}/natural35.html')
 server.serve_forever()
