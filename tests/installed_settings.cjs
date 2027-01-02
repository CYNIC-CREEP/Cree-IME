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
    await main.getByLabel('进程名',{exact:true}).fill('autodraft444.exe');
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
    assert.equal(await field.inputValue(),'autodraft444.exe');
    assert.equal(await main.getByRole('button',{name:'编辑 autodraft444.exe',exact:true}).count(),0);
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

  assert.match(await main.locator('.hero').innerText(),/V0\.44\.4 万象拼音/);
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
    assert.equal(await main.locator('.hero h2').innerText(),'Cree IME V0.44.4');
    await frame('about');
    console.log('PASS installed Home, report controls, verified LTS, and About');
  }
  const report=main.locator('.report[open]').or(page.locator('.report[open]')).first();
  const verifyPair=async box=>{
    const pair=await box.locator('.dialog-actions > button').evaluateAll(btn=>btn.map(b=>{
      const s=getComputedStyle(b);
      return [b.offsetHeight,s.borderRadius,s.borderTopWidth,s.borderTopStyle,s.borderColor];
    }));
    assert.equal(pair.length,2);
    assert.equal(pair[0][0],pair[1][0]);
    assert.equal(pair[0][1],pair[1][1]);
    assert.deepEqual(pair[0].slice(2,4),['1px','solid']);
    assert.ok(!pair[0][4].includes(', 0)'));
    console.log('PASS secondary action size and border',pair[0]);
  };
  const serviceId=()=>{
    const q=require('node:child_process').execFileSync('pwsh.exe',
      ['-NoProfile','-NonInteractive','-File','tests/check_service.ps1'],
      {timeout:75000,stdio:['ignore','pipe','inherit'],windowsHide:true}).toString().trim();
    const signature=q.match(/verified=(\d+)/);
    assert.ok(signature,'No service identity');
    return signature[1];
  };
  const applyOnce=async (button,reason)=>{
    const before=serviceId();
    await button.click();
    await page.waitForFunction(()=>document.querySelector('.toast')?.innerText.includes('输入服务已重启')||
                               document.querySelector('.toast.danger'),null,{timeout:180000});
    const msg=await page.locator('.toast').innerText();
    assert.ok(msg.includes('配置已应用，输入服务已重启'),msg);
    const after=serviceId();
    assert.notEqual(before,after);
    console.log('PASS real service changed and is ready',reason,before,'->',after);
    return after;
  };
  if(!reload){
    await open(nav,'首页');
    await main.locator('.tiles').waitFor();
    const unchanged=serviceId();
    await page.waitForFunction(()=>document.querySelector('main .component-indicator')?.getAttribute('aria-busy')!=='true');
    await main.locator('.component-indicator').click();
    await delay(750);
    assert.equal(serviceId(),unchanged);
    await open(nav,'首页');
    await open(main,'词库');
    await open(main,'检查');
    const popup=page.locator('.conflict-dialog[open]');
    await popup.waitFor();
    await popup.getByText(/未发现重复词条|重复词条.*组/).first().waitFor();
    assert.ok(!(await popup.innerText()).includes('个人词条及已启用分组'));
    await frame('conflicts');
    await page.keyboard.press('Escape');
    await popup.waitFor({state:'detached'});
    await open(main.locator('.page-tabs'),'短语');
    const filters=main.locator('.phrase-filters');
    await filters.waitFor();
    await delay(900);
    await require('./phrase_filters.cjs')(page, frame);
    // Create one entry via the installed editor. Only the fresh CI profile is used.
    await open(filters,'我的短语');
    await open(filters,'更多分类');
    await open(filters,'编程术语');
    await open(main,'添加快捷短语');
    const editor=main.locator('.quick-phrases .phrase-edit');
    await editor.locator('input[maxlength="80"]').fill('zzcreescope');
    await editor.locator('textarea').fill('合成分类测试');
    await open(editor,'更多选项');
    assert.equal(await editor.locator('input[list="phrase-groups"]').inputValue(),'编程术语');
    assert.ok((await editor.locator('#phrase-groups option').evaluateAll(xs=>xs.map(x=>x.value))).includes('代码短语'));
    await open(editor,'保存');
    const probe=main.locator('.phrase-row').filter({hasText:'zzcreescope'});
    await probe.waitFor();
    await open(filters,'我的短语');
    await open(filters,'编程术语');
    await probe.waitFor();
    assert.equal(await main.locator('.phrase-row').count(),1);
    await open(filters,'代码短语');
    await main.locator('.phrase-list .empty').waitFor();
    await open(filters,'编程术语');
    await probe.locator('[title="删除短语"]').click();
    await open(main.locator('.quick-phrases .confirm-row'),'删除');
    await main.locator('.phrase-list .empty').waitFor();
    await open(filters,'全部');
    await open(main,'清空搜索');
    await open(filters,'收起分类');
    console.log('PASS installed synthetic save, personal group, empty results, removal and return');
    const code=filters.locator('button.category').filter({hasText:'编程术语'});
    if(!await code.count())await open(filters,'更多分类');
    await code.click();
    await main.locator('.phrase-list').getByText('Python',{exact:true}).first().waitFor();
    if(await filters.getByRole('button',{name:'收起分类'}).count())await open(filters,'收起分类');
    assert.equal(await filters.locator('svg').count(),0);
    await frame('phrases');
    await open(filters,'更多分类');
    assert.equal(await filters.locator('svg').count(),0);
    const last=filters.locator('.category').last();
    const lastName=await last.getAttribute('title');
    await last.click();
    await open(filters,'收起分类');
    assert.equal(await filters.locator('.category[aria-pressed=true]').getAttribute('title'),lastName);
    await open(nav,'外观');
    await main.getByText('序号字体',{exact:true}).waitFor();
    assert.equal(await main.getByRole('button',{name:/更多外观设置|^收起$/}).count(),0);
    await scroll(main.getByText('序号字体',{exact:true}),314);
    await frame('appearance');
    await open(nav,'关于');
    await main.locator('#open-manual').click();
    await main.locator('#manual-help').click();
    await main.locator('#topic-diagnosis').click();
    await main.locator('#manual-title').filter({hasText:'打字卡顿或候选窗跳动'}).waitFor();
    const centerDelta=await main.locator('.manual-header').evaluate(h=>{
      const center=e=>{const r=e.getBoundingClientRect();return r.y+r.height/2};
      return Math.abs(center(h.querySelector('.manual-back'))-center(h.querySelector('h1')));
    });
    assert.ok(centerDelta<0.51);
    assert.equal(await main.locator('.manual-crumbs,.manual-where').count(),0);
    assert.ok(!(await main.locator('.manual').innerText()).includes('关于 → 输入法诊断'));
    await frame('manual');
    await main.locator('.manual-back').click();
    await main.locator('#topic-diagnosis').waitFor();
    await main.locator('.manual-back').click();
    await main.locator('#manual-help').waitFor();
    await main.locator('.manual-back').click();
    await main.locator('#open-manual').waitFor();
    console.log('PASS installed conflict dialog, phrase filters, appearance, manual',centerDelta);
    const progress=page.locator('.diagnostic-progress[open]');
    await open(main,'开始诊断');
    await progress.waitFor();
    await verifyPair(progress);
    const time=async()=>Number.parseInt(await progress.getByRole('timer').innerText());
    const start=await time();
    await delay(1400);
    assert.ok((await time())<start);
    await frame('countdown');
    await open(progress,'后台运行');
    await open(main,'查看进度');
    await open(progress,'结束并导出');
    await report.waitFor({timeout:30000});
    assert.equal(await page.locator('dialog[open]').count(),1);
    await verifyPair(report);
    await frame('report');
    const first=await report.locator('.path').innerText();
    await open(report,'关闭');
    const at=Date.now();
    await open(main,'开始诊断');
    await progress.waitFor();
    await page.keyboard.press('Escape');
    await main.getByRole('button',{name:'查看进度'}).waitFor();
    await report.waitFor({timeout:65000});
    const duration=Date.now()-at;
    assert.ok(duration>28500 && duration<70000);
    assert.notEqual(first,await report.locator('.path').innerText());
    assert.equal(await page.locator('dialog[open]').count(),1);
    await open(report,'关闭');
    console.log('PASS real countdown, early finish, background auto-export',duration);
    await open(nav,'首页');
    await main.locator('.tiles').waitFor();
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
    const configured=await applyOnce(apply,'changed palette');
    await open(nav,'首页');
    await main.locator('.tiles').waitFor();
    await delay(2450);
    assert.equal(serviceId(),configured);
    await applyOnce(main.getByRole('button',{name:'应用配置',exact:true}),'home unchanged');
    await delay(2400);
  }
  console.log('PASS packaged settings color alignment, live labels, contrast and '+(reload?'persisted palette':'apply'),expected);
  await page.locator('.window-bar button.close-window').click({noWaitAfter:true}).catch(e=>{if(!/closed/i.test(e.message))throw e;});
  await browser.close();
}
test().catch(e=>{console.error(e);process.exitCode=1;setTimeout(()=>process.exit(1),100).unref()});
