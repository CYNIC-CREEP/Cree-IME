// Only run on the disposable CI account, after installing and checking the official model.
const assert = require('node:assert/strict');
const { chromium } = require('playwright-core');
const { setTimeout: delay } = require('node:timers/promises');
const fs = require('node:fs/promises');
async function test() {
  assert.equal(process.env.RUNNER_ENVIRONMENT, 'github-hosted');
  assert.equal(process.env.CREE_DISPOSABLE_TSF_TEST, '1');
  const reload = process.argv[2] === 'reopen';
  const endpoint = 'http://127.0.0.1:' + process.env.PORT_CREE_WEBVIEW;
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
  const mode=process.argv[2];
  if(mode==='draft'){
    await main.locator('.hero').waitFor();
    await open(nav,'规则');
    await open(main,'新增规则');
    await open(main.locator('.new-rule'),'手动');
    await main.getByLabel('进程名',{exact:true}).fill('autodraft442.exe');
    await delay(800);
    const state=await page.evaluate(()=>[location.protocol,window.isSecureContext,Boolean(navigator.locks),Boolean(indexedDB)]);
    console.log('Draft support',state);
    assert.ok(state[2]&&state[3]);
    await frame('draft');
    console.log('PASS: unsaved app rule typed, no save or deploy command');
    await browser.close();
    return;
  }
  if(mode==='recovery'){
    await main.locator('.new-rule').waitFor();
    const field=main.getByLabel('进程名',{exact:true});
    assert.equal(await field.inputValue(),'autodraft442.exe');
    assert.equal(await main.getByRole('button',{name:'编辑 autodraft442.exe',exact:true}).count(),0);
    await frame('recovered');
    await open(main.locator('.new-rule'),'取消');
    await page.locator('.window-bar button.close-window').click({noWaitAfter:true}).catch(e=>{if(!/closed/i.test(e.message))throw e;});
    console.log('PASS: the upgrade draft was restored without applying the rule');
    await browser.close();
    return;
  }
  if(mode==='consumed'){
    await main.locator('.hero').waitFor();
    await delay(2200);
    await main.locator('.tiles').waitFor();
    assert.equal(await main.locator('.new-rule').count(),0);
    await page.locator('.window-bar button.close-window').click({noWaitAfter:true}).catch(e=>{if(!/closed/i.test(e.message))throw e;});
    console.log('PASS: restored draft is not replayed twice');
    await browser.close();
    return;
  }
  const themes=main.locator('.segment').filter({hasText:'系统'});
  const theme=async name=>open(themes,name);
  await main.locator('.hero').waitFor();
  const atStart=await frame(reload?'reopened':'initial');
  if(reload)assert.deepEqual(atStart,{content:'dark',native:'dark'});
  else assert.equal(atStart.content,atStart.native);

  assert.match(await main.locator('.hero').innerText(),/V0\.44\.1 Beta 2 万象拼音/);
  if(!reload){
    // The initial frame includes the title and the full home page.
    await open(main,'词库');
    await main.locator('.page-tabs button.selected').filter({hasText:'概览'}).waitFor();
    await main.getByText('已下载',{exact:true}).waitFor();
    await delay(350);
    const a=await main.getByRole('button',{name:'生成',exact:true}).boundingBox();
    const b=await main.getByRole('button',{name:'重置',exact:true}).boundingBox();
    assert.equal(a.width,b.width);assert.equal(a.x,b.x);
    await frame('library');
    await scroll(main.getByText('已下载',{exact:true}),260);
    await frame('lts');
    await open(nav,'关于');
    await main.getByText('万象 Base 18.2.1 · librime 1.18.0',{exact:true}).waitFor();
    assert.equal(await main.locator('.hero h2').innerText(),'Cree IME V0.44.1 Beta 2');
    await frame('about');
    console.log('PASS installed Home, report controls, verified LTS, and About');
  }
  const bar=page.locator('.window-bar');
  assert.equal(await bar.locator('button').count(),3);
  assert.equal((await bar.innerText()).trim(),'');
  const clickWindow=async name=>open(bar,name);
  const pointer=async name=>{
    await delay(400);
    require('node:child_process').execFileSync('pwsh.exe',
      ['-NoProfile','-NonInteractive','-File','tests/capture_title.ps1','-WindowProcess',process.env.SETTINGS_PID,'-Stage',name],
      {timeout:20000,stdio:'inherit',windowsHide:true});
  };
  const checkRule=async (selector,kind)=>{
    const editor=main.locator(selector);
    const actions=editor.locator('.editor-actions');
    await actions.waitFor();
    await delay(500);
    await editor.evaluate(e=>{
      const main=document.querySelector('main');
      main.scrollTop+=e.getBoundingClientRect().bottom-innerHeight+58;
    });
    await delay(400);
    const metrics=await editor.evaluate(e=>{
      const actions=e.querySelector('.editor-actions').getBoundingClientRect();
      const last=e.querySelector('.fields .setting:last-child .select-trigger').getBoundingClientRect();
      return [actions.top-last.bottom,e.getBoundingClientRect().bottom-actions.bottom-parseFloat(getComputedStyle(e).borderBottomWidth),
              actions.top>72,actions.bottom<=innerHeight];
    });
    console.log('Packaged rule measurements',kind,metrics);
    assert.deepEqual(metrics,[16,16,true,true]);
    await page.mouse.move(2,2);
    await frame(kind);
  };
  if(!reload) {
    await open(nav,'规则');
    await open(main,'新增规则');
    await open(main.locator('.new-rule'),'手动');
    await main.getByLabel('进程名',{exact:true}).fill('sample441.exe');
    await checkRule('.new-rule','new');
    await open(main.locator('.new-rule'),'保存');
    const pencil=main.getByRole('button',{name:'编辑 sample441.exe',exact:true});
    await pencil.waitFor();
    await delay(2300);
    await pencil.click();
    await checkRule('.rule-editor','edit');
    await page.keyboard.press('Escape');
    await main.locator('.rule-editor').waitFor({state:'detached'});
    console.log('PASS new and existing rules');
    await open(nav,'首页');
    await main.locator('.tiles').waitFor();
    await clickWindow('最大化');
    await bar.getByRole('button',{name:'还原',exact:true}).waitFor();
    await frame('max');
    await clickWindow('还原');
    await bar.getByRole('button',{name:'最大化',exact:true}).waitFor();
    await bar.getByRole('button',{name:'最小化',exact:true}).waitFor();
    await delay(650);
    await pointer('restore-window');
    console.log('PASS top controls, maximize, restore, minimize');
    await delay(450);
    await pointer('drag');
    await pointer('double');
    await bar.getByRole('button',{name:'还原',exact:true}).waitFor();
    await clickWindow('还原');
    await bar.getByRole('button',{name:'最大化',exact:true}).waitFor();
    console.log('PASS double click title bar and restore');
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
  await scroll(colors.first(),228);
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
  await page.mouse.move(4,4);
  await frame(reload?'restored':'colors');
  if(!reload){
    const apply=page.locator('.global-apply button');
    await apply.click();
    await delay(650);
    await page.waitForFunction(()=>document.querySelector('.global-apply button')?.disabled===false,null,{timeout:90000});
  }
  console.log('PASS packaged settings color alignment, live labels, contrast and '+(reload?'persisted palette':'apply'),expected);
  await page.locator('.window-bar button.close-window').click({noWaitAfter:true}).catch(e=>{if(!/closed/i.test(e.message))throw e;});
  await browser.close();
}
test().catch(e=>{console.error(e);process.exitCode=1;setTimeout(()=>process.exit(1),100).unref()});