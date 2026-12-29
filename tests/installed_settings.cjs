// Only run on the disposable CI account, after installing and checking the official model.
const assert = require('node:assert/strict');
const { chromium } = require('playwright-core');
const { setTimeout: delay } = require('node:timers/promises');
const fs = require('node:fs/promises');
async function test() {
  assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
  assert.equal(process.env.CREE_DISPOSABLE_TSF_TEST, '1');
  const reload = process.argv[2] === 'reopen';
  const endpoint = 'http://127.0.0.1:' + (reload ? '19642' : '19641');
  await fs.mkdir('settings-proof', {recursive:true});
  let browser;
  for (let i=0; i<50 && !browser; i++) {
    try { browser=await chromium.connectOverCDP(endpoint,{timeout:2000}); }
    catch { await delay(400); }
  }
  assert.ok(browser, 'The test copy of WebView2 did not start');
  let page;
  for (let i=0; i<50 && !page; i++){
    const tabs=browser.contexts().flatMap(c=>c.pages());
    page=tabs.find(p=>/^https?:\/\/tauri\.localhost[/:]/.test(p.url()));
    if(!page)await delay(250);
  }
  assert.ok(page, 'Missing installed Tauri window');
  page.setDefaultTimeout(10000);
  const main=page.locator('main');
  const nav=page.locator('aside');
  const open=async (root,name)=>root.getByRole('button',{name,exact:true}).click();
  const image=async (file)=>{
    await page.mouse.move(1,1);
    await delay(240);
    await page.evaluate(()=>document.fonts.ready);
    await page.screenshot({timeout:10000,path:'settings-proof/'+file+'.png',animations:'disabled'});
  };
  const scroll=async(element,top)=>{
    await element.evaluate((e,y)=>{
      document.querySelector('main').scrollTop+=e.getBoundingClientRect().top-y;
    }, top);
    await delay(250);
  };
  const colors=main.locator('.theme-color');
  // Record the actual non-client area as well as WebView2. Capture is
  // restricted to the fresh CI settings PID and the current disposable account.
  const frame=async (name)=>{
    await delay(500);
    const native=await page.evaluate(()=>window.__TAURI_INTERNALS__.invoke('plugin:window|theme',{label:'main'}));
    const content=await page.evaluate(()=>document.documentElement.dataset.theme);
    console.log('theme',name,'content',content,'native',native);
    require('node:child_process').execFileSync('pwsh.exe',
      ['-NoProfile','-NonInteractive','-File','tests/capture_title.ps1','-WindowProcess',process.env.SETTINGS_PID,'-Stage',name],
      {timeout:20000,stdio:'inherit',windowsHide:true});
    return {content,native};
  };
  const themes=main.locator('.segment').filter({hasText:'系统'});
  const theme=async name=>open(themes,name);
  await main.locator('.hero').waitFor();
  const old=process.argv[2]==='control';
  const atStart=await frame(old?'initial':reload?'reopened':'initial');
  if(old){
    await open(nav,'外观');
    await theme('深色');
    const dark=await frame('beta');
    assert.equal(dark.content,'dark');
    assert.equal(dark.native,atStart.native);
    console.log('Beta baseline CSS and native diverge:',dark.content!==dark.native);
    await browser.close();
    return;
  }
  if(reload)assert.deepEqual(atStart,{content:'dark',native:'dark'});
  else assert.equal(atStart.content,atStart.native);

  assert.match(await main.locator('.hero').innerText(),/V0\.44\.0 万象拼音/);
  if(!reload){
    await image('home');
    await open(main,'词库');
    await main.locator('.page-tabs button.selected').filter({hasText:'概览'}).waitFor();
    await main.getByText('已下载',{exact:true}).waitFor();
    const a=await main.getByRole('button',{name:'生成',exact:true}).boundingBox();
    const b=await main.getByRole('button',{name:'重置',exact:true}).boundingBox();
    assert.equal(a.width,b.width);assert.equal(a.x,b.x);
    await image('library');
    await scroll(main.getByText('已下载',{exact:true}),260);
    await image('lts');
    await open(nav,'关于');
    await main.getByText('万象 Base 18.2.1 · librime 1.18.0',{exact:true}).waitFor();
    assert.equal(await main.locator('.hero h2').innerText(),'Cree IME V0.44.0');
    await image('about');
    console.log('PASS installed Home, report controls, verified LTS, and About');
  }
  await open(nav,'外观');
  if(!reload){
    await theme('浅色');
    assert.deepEqual(await frame('light'),{content:'light',native:'light'});
    await theme('深色');
    assert.deepEqual(await frame('dark'),{content:'dark',native:'dark'});
    await theme('系统');
    assert.deepEqual(await frame('system'),atStart);
    await theme('深色');
    await delay(400);
  }
  console.log('PASS title bar sync, mode',reload?'restored':'light, dark, system');
  const selector=main.locator('.select-trigger[aria-label="候选主题"]');
  await selector.waitFor();
  await page.waitForFunction(() => document.querySelector('[aria-label="候选主题"].select-trigger')?.disabled===false);
  if(!reload){
    await selector.click();
    await main.getByRole('option',{name:'自定义',exact:true}).click();
  }
  await colors.last().waitFor();
  assert.equal(await colors.count(),4);
  const swatches=['#c1be5c','#222222','#cfc98c','#f5f5f5'];
  await scroll(colors.first(),226);
  const box=async item=>item.evaluate(el=>[el.offsetWidth,el.offsetHeight,getComputedStyle(el).borderRadius,el.getBoundingClientRect().right]);
  const expected=await box(selector);
  for (const [i,hex] of swatches.entries()){
    const el=colors.nth(i);
    const input=el.locator('input[type=color]');
    assert.deepEqual(await box(el),expected);
    if(!reload)await input.fill(hex);
    await el.getByText(hex.toUpperCase(),{exact:true}).waitFor();
    assert.equal((await input.inputValue()).toLowerCase(),hex);
    const [ink,shadow]=await el.locator('span').evaluate(e=>[getComputedStyle(e).color,getComputedStyle(e).textShadow]);
    assert.equal(ink,i===1?'rgb(255, 255, 255)':'rgb(0, 0, 0)');
    assert.notEqual(shadow,'none');
  }
  await scroll(colors.first(),226);
  await image(reload?'restored':'colors');
  if(!reload){
    const apply=page.locator('.global-apply button');
    await apply.click();
    await delay(650);
    await page.waitForFunction(()=>document.querySelector('.global-apply button')?.disabled===false,null,{timeout:90000});
  }
  console.log('PASS packaged settings color alignment, live labels, contrast and '+(reload?'persisted palette':'apply'),expected);
  await browser.close();
}
test().catch(e=>{console.error(e);process.exitCode=1;setTimeout(()=>process.exit(1),100).unref()});