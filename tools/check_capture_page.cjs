// Headless QA uses a separate temporary browser profile; no user serial/BLE access.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.env.PLAYWRIGHT_PATH || 'C:/Users/new/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'sim_out/touch_capture_v13');
(async()=>{
  const browser=await chromium.launch({channel:'msedge',headless:true});
  try{
    const page=await browser.newPage({viewport:{width:1250,height:1000}}),errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.goto('http://127.0.0.1:8123/touch-capture.html');
    await page.getByRole('button',{name:'载入模拟演示'}).click();
    assert.equal(await page.locator('#board polygon').count(),104);
    assert.match(await page.locator('#source').textContent(),/模拟/);
    await page.locator('#seek').fill('50');await page.locator('#seek').dispatchEvent('input');
    assert.match(await page.locator('#frame').textContent(),/51\/96/);
    await page.getByRole('button',{name:'播放',exact:true}).click();
    await page.waitForFunction(()=>Number(document.querySelector('#seek').value)>50);
    await page.getByRole('button',{name:'暂停',exact:true}).click();
    const download=page.waitForEvent('download');await page.getByRole('button',{name:'保存原始JSON'}).click();
    const d=await download;await d.saveAs(path.join(dir,'page-demo.json'));
    assert.equal(JSON.parse(fs.readFileSync(path.join(dir,'page-demo.json'),'utf8')).source,'synthetic');
    await page.locator('#file').setInputFiles(path.join(dir,'simulation-example.json'));
    await page.waitForFunction(()=>document.querySelector('#source').textContent==='RTL仿真记录');
    assert.match(await page.locator('#summary').textContent(),/4帧/);
    await page.locator('#board polygon').nth(5).click({force:true});
    assert.match(await page.locator('#details').textContent(),/baseline/);
    await page.screenshot({path:path.join(dir,'capture-page.png'),fullPage:true});
    // Invalid file must not replace the last valid record.
    await page.locator('#file').setInputFiles({name:'broken.json',mimeType:'application/json',buffer:Buffer.from('{}')});
    await page.waitForFunction(()=>document.querySelector('#log').textContent.includes('有效的触摸记录'));
    assert.match(await page.locator('#summary').textContent(),/4帧/);
    await page.setViewportSize({width:390,height:844});
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth));
    await page.screenshot({path:path.join(dir,'capture-page-mobile.png'),fullPage:true});
    // A simulated Web Serial port exercises the complete browser workflow.
    // This is API integration testing, not evidence of a physical board capture.
    const bodies=fs.readFileSync(path.join(dir,'expected.hex'),'utf8').trim().split(/\s+/).map(s=>[...Buffer.from(s,'hex').reverse()]);
    const serialPage=await browser.newPage();
    await serialPage.addInitScript(({bodies})=>{
      let controller,count=0,capturing=false,session=0,corrupted=false;
      const status=()=>{const a=new Uint8Array(20);a.set([1,4,count,5,+capturing,0,session,0,100,0,67,1]);return a;};
      const send=(kind,body,corrupt=false)=>{const a=TouchCapture.packet(kind,body);if(corrupt)a[40]^=1;setTimeout(()=>{controller.enqueue(a.slice(0,17));controller.enqueue(a.slice(17));},5);};
      Object.defineProperty(navigator,'serial',{value:{requestPort:async()=>({
        readable:new ReadableStream({start(c){controller=c;}}),
        writable:new WritableStream({write(a){
          const cmd=a[3];
          if(cmd===1)send(128,status());
          if(cmd===2)send(129,bodies[0]);
          if(cmd===3){count=0;capturing=true;session=1;send(128,status());setTimeout(()=>{count=4;capturing=false;},40);}
          if(cmd===6){const fail=a[6]===1&&!corrupted;corrupted ||= fail;send(130,bodies[1+a[6]],fail);}
        }}),open:async()=>{},close:async()=>{}
      })}});
    },{bodies});
    await serialPage.goto('http://127.0.0.1:8123/touch-capture.html');
    await serialPage.getByRole('button',{name:'连接诊断固件',exact:true}).click();
    await serialPage.waitForFunction(()=>document.querySelector('#connection').textContent.includes('已连接'));
    await serialPage.locator('#period').selectOption('5');
    await serialPage.locator('#note').fill('自动接口测试：模拟串口，非实板');
    await serialPage.getByRole('button',{name:'倒数3秒后记录并取回',exact:true}).click();
    await serialPage.waitForFunction(()=>document.querySelector('#progress').textContent.includes('完整取回4帧'),{timeout:20000});
    assert.match(await serialPage.locator('#log').textContent(),/第2帧重读/);
    await serialPage.getByRole('button',{name:'取回板上已有记录',exact:true}).click();
    await serialPage.waitForFunction(()=>!document.querySelector('#recover').disabled);
    assert.match(await serialPage.locator('#summary').textContent(),/4帧/);
    await serialPage.getByRole('button',{name:'断开',exact:true}).click();
    await serialPage.waitForFunction(()=>!document.querySelector('#connect').disabled);
    assert.deepEqual(errors,[]);
    const result={passed:true,hardwareTested:false,checks:['104 real polygons','synthetic provenance','seek/play/pause','JSON download','simulation import','invalid file preserves record','electrode details','mobile width','no browser exceptions','mock serial handshake/capture/export/disconnect','corrupt frame timeout/retry','recover existing recording']};
    fs.writeFileSync(path.join(dir,'page-result.json'),JSON.stringify(result,null,2)+'\n');console.log('PASS capture page: '+JSON.stringify(result));
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
