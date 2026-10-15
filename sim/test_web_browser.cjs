/* Local headless UI integration test. Requires Playwright via NODE_PATH. */
const {chromium}=require('playwright');
const http=require('node:http'),fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve('web');
(async()=>{
  const server=http.createServer((req,res)=>{
    const p=path.resolve(root,'.'+decodeURIComponent(req.url==='/'?'/index.html':req.url));
    if(!p.startsWith(root+path.sep)){res.writeHead(403).end();return;}
    try{res.setHeader('Content-Type',p.endsWith('.css')?'text/css':p.endsWith('.js')?'text/javascript':p.endsWith('.html')?'text/html':'application/octet-stream');res.end(fs.readFileSync(p));}
    catch{res.writeHead(404).end();}
  });
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe'});
    const page=await browser.newPage({viewport:{width:1440,height:1000}});
    const errors=[];page.on('pageerror',e=>errors.push(e.message));
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    await page.waitForFunction(()=>document.getElementById('statusText').textContent==='模拟设备');
    assert.equal(await page.locator('#heat polygon').count(),104,'preserve full-board touch layout');
    await page.evaluate(()=>handleTextLine('T,1,108,'+Array(108).fill(80).join(',')));
    assert.equal(await page.locator('#heatLive').textContent(),'104 / 104');
    await page.click('#practiceStart');
    await page.waitForTimeout(3000);await page.keyboard.press('d');
    await page.waitForFunction(()=>Number(document.getElementById('gameScore').dataset.score)>0,{},{timeout:1000});
    assert(Number(await page.locator('#gameScore').getAttribute('data-score'))>0);
    fs.mkdirSync('sim_out',{recursive:true});
    await page.locator('#practicePanel').screenshot({path:'sim_out/web-practice-active.png'});
    await page.click('#practiceFocus');assert(await page.locator('body').evaluate(e=>e.classList.contains('gameFocus')));
    await page.keyboard.press('Escape');assert(!(await page.locator('body').evaluate(e=>e.classList.contains('gameFocus'))));
    await page.click('#practiceStop');
    await page.locator('[data-t="ble"]').click();
    assert.equal(await page.locator('#statusText').textContent(),'未连接');
    // Feed real-protocol frames without hardware; game must await SOLO first.
    await page.evaluate(()=>{
      S.transport='serial';S.connected=true;
      window.testSeq=0;
      transport={write:async bytes=>{if(bytes[1]===0x43)setTimeout(()=>{
        const ms=Math.floor(performance.now()),b=[ms&255,ms>>>8&255,ms>>>16&255,ms>>>24];
        feed(frame(0xc3,[...bytes.slice(3,7),...b,...b,0,0,0,window.testSeq,0,0,0]));
      },10);}};setStatus(true,'test UART');
    });
    await page.click('#practiceStart');
    assert.match(await page.locator('#gameFeedback').textContent(),/等待 SOLO/);
    await page.evaluate(()=>feed(frame(0x81,[3,5,0,7,0,0,0,0])));
    await page.waitForFunction(()=>/秒准备/.test(document.getElementById('gameFeedback').textContent));
    assert.match(await page.locator('#gameFeedback').textContent(),/秒准备/);
    await page.evaluate(()=>feed(frame(0x81,[3,5,0,7,0,1,0,0])));
    assert.match(await page.locator('#gameFeedback').textContent(),/自动演奏/);
    await page.evaluate(()=>{window.testStatusTimer=setInterval(()=>feed(frame(0x81,[3,5,0,7,0,0,0,0])),500);});
    await page.click('#practiceStart');
    await page.waitForFunction(()=>/秒准备/.test(document.getElementById('gameFeedback').textContent));
    // First chart note is E4. Deliver its timestamp 250 ms after it happened:
    // too late for an arrival-time hit, but still a PERFECT event-time hit.
    await page.waitForTimeout(3250);
    await page.evaluate(()=>{
      const ms=Math.floor(performance.now()-250),b=[ms&255,ms>>>8&255,ms>>>16&255,ms>>>24];
      window.testSeq=1;feed(frame(0x86,[1,0,...b,0,32,0,0,0]));
    });
    await page.waitForFunction(()=>Number(document.getElementById('gameScore').dataset.score)>0,{},{timeout:1000});
    assert.equal(Number(await page.locator('#gameScore').getAttribute('data-score')),100);
    await page.evaluate(()=>{
      const ms=Math.floor(performance.now()),b=[ms&255,ms>>>8&255,ms>>>16&255,ms>>>24];
      window.testSeq=3;feed(frame(0x86,[3,0,...b,0,0,0,0,0]));
      clearInterval(window.testStatusTimer);
    });
    assert.match(await page.locator('#gameFeedback').textContent(),/事件丢失/);
    await page.click('#practiceStart');
    await page.evaluate(()=>feed(frame(0x81,[3,5,0,7,0,0,0,0])));
    await page.evaluate(()=>setStatus(false));
    assert.match(await page.locator('#gameFeedback').textContent(),/链路断开/);
    assert.deepEqual(errors,[]);
    fs.mkdirSync('sim_out',{recursive:true});
    await page.screenshot({path:'sim_out/web-practice.png',fullPage:true});
    await page.setViewportSize({width:390,height:844});
    assert(await page.locator('#practicePanel').evaluate(e=>e.getBoundingClientRect().right<=innerWidth));
    await page.screenshot({path:'sim_out/web-practice-mobile.png',fullPage:true});
    console.log('PASS: browser startup, mock hit, synchronized timestamp hit after 250ms delay, sequence-gap abort, SOLO handshake, autoplay rejection, disconnect abort, no JS errors');
  }finally{if(browser)await browser.close();await new Promise(r=>server.close(r));}
})().catch(e=>{console.error(e);process.exitCode=1;});
