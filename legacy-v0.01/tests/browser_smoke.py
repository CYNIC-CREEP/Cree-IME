"""Actual Vue runtime smoke test. Run with playwright and Chromium installed.
The sandbox blocks file/http navigation, so the self-contained HTML is loaded using set_content.
This does not test Windows WebView2 or persistent origin storage.
"""
from pathlib import Path
import os
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[1]
html=(root/'preview'/'Cree IME Preview.html').read_text(encoding='utf-8')
shots=os.environ.get('CREE_SCREENSHOTS')
def shot(page,name):
    if shots:
        Path(shots).mkdir(parents=True,exist_ok=True)
        page.wait_for_timeout(300);page.screenshot(path=str(Path(shots)/name))
with sync_playwright() as p:
    b=p.chromium.launch(executable_path=os.environ.get('CHROMIUM_PATH','/usr/bin/chromium'),args=['--no-sandbox'])
    page=b.new_page(viewport={'width':1180,'height':850});errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
    page.set_content(html);page.wait_for_timeout(300)
    assert page.locator('h1').text_content()=='首页';shot(page,'home.png')
    nav=page.get_by_role('navigation',name='主导航')
    def go(name):
        nav.get_by_role('button',name=name,exact=True).click();assert page.locator('h1').text_content()==name
    for name in ['功能查询','外观主题','输入设置','快捷键','词库管理','快捷短语','数学公式','应用规则','输入统计','备份恢复','更新中心','高级设置','首页']:go(name)
    print('PASS: 13 navigation pages')
    go('快捷短语');assert page.locator('.result-row').count()==107
    page.get_by_role('button',name='编程术语',exact=True).click();assert page.locator('.result-row').count()==30
    page.get_by_role('button',name='全部',exact=True).click();q=page.get_by_role('textbox',name='搜索词条')
    for text,codes in [('PYTHON',['python']),('积分',['zzint','zziint','zziiint','ltint']),('·',['zzdot','jiangehao']),('ltblockb',['ltblockb']),('x-nonexistent',[])]:
        q.fill(text);assert page.locator('.result-row code').all_text_contents()==codes,(text,page.locator('.result-row code').all_text_contents())
    page.get_by_role('button',name='清空筛选').click();assert page.locator('.result-row').count()==107
    q.fill('ltblockb');page.get_by_role('button',name='详情 ltblockb').click();assert page.locator('.raw-output').text_content()=='\\[\n\n\\]'
    page.get_by_role('button',name='复制输出',exact=True).click();assert page.locator('.inline-feedback').text_content()=='已复制到剪贴板';shot(page,'detail.png')
    page.get_by_role('button',name='关闭详情').click();assert not page.locator('dialog').is_visible()
    # Verify actual clipboard text through a multiline editable field (not input, which strips newlines).
    page.evaluate("() => { const a=document.createElement('textarea'); a.id='paste-test'; a.style='position:fixed;top:0;left:0;z-index:9999'; document.body.append(a); a.focus(); }")
    page.keyboard.press('Control+v');assert page.locator('#paste-test').input_value()=='\\[\n\n\\]',repr(page.locator('#paste-test').input_value());page.evaluate("document.getElementById('paste-test').remove()")
    print('PASS: records, group, English/Chinese/symbol/code, empty state, modal, exact multiline clipboard')
    go('数学公式');assert page.locator('.result-row').count()==71
    go('应用规则');assert page.locator('.mode-pill').count()==17
    go('外观主题');page.get_by_role('button',name='Cree Dark',exact=True).click();assert page.locator('.candidate-stage').get_attribute('class')=='candidate-stage dark'
    go('高级设置');page.get_by_role('button',name='default.custom.yaml',exact=True).click();assert 'Shift_L' in page.locator('.yaml-preview').text_content()
    page.get_by_role('button',name='深色',exact=True).click();assert page.locator('html').get_attribute('data-theme')=='dark'
    page.get_by_role('button',name='折叠侧栏').click();assert 'collapsed' in page.locator('.sidebar').get_attribute('class')
    page.keyboard.press('Control+k');assert page.locator('#global-search').evaluate('(e)=>document.activeElement===e')
    page.get_by_role('textbox',name='全局搜索').fill('日期');page.get_by_role('button',name='万象工具',exact=False).click();assert page.locator('.result-row').count()==11;shot(page,'search-dark.png')
    page.emulate_media(color_scheme='dark');page.get_by_role('button',name='跟随系统',exact=True).click();assert page.locator('html').get_attribute('data-theme')=='dark';page.emulate_media(color_scheme='light');page.wait_for_timeout(100);assert page.locator('html').get_attribute('data-theme')=='light'
    page.get_by_role('button',name='展开侧栏').click();go('功能查询');shot(page,'search.png')
    page.set_viewport_size({'width':560,'height':700});page.wait_for_timeout(300);assert page.locator('.main-scroll').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1');shot(page,'narrow.png')
    assert not errors,errors
    print('PASS: math/rules/theme/YAML/global search, Ctrl+K, collapse, system theme, narrow layout; zero page errors')
    b.close()
