// Browser preview with synthetic rows, or the installed disposable CI WebView.
const assert = require('node:assert/strict');

module.exports = async function checkPhraseFilters(page, capture = async () => {}) {
  const phrases = page.locator('.quick-phrases');
  const filters = phrases.locator('.phrase-filters');
  const click = name => filters.getByRole('button', {name, exact: true}).click();
  const labels = () => filters.locator('button').allTextContents();
  const search = phrases.getByLabel('搜索短语');
  const python = phrases.locator('.phrase-hit code[title="python"]');
  await click('全部');
  await python.first().waitFor();
  const folded = await labels();
  assert.ok(folded.includes('更多'));
  await capture('all');
  await click('我的短语');
  assert.deepEqual(await labels(), folded);
  assert.equal(await python.count(), 0);
  await capture('mine');
  await click('更多分类');
  const expanded = await labels();
  assert.ok(expanded.length > folded.length && expanded.includes('代码短语'));
  await click('全部');
  assert.deepEqual(await labels(), expanded);
  await click('我的短语');
  assert.deepEqual(await labels(), expanded);
  await click('编程术语');
  await search.fill('python');
  assert.equal(await phrases.locator('.phrase-row').count(), 0);
  assert.equal(await phrases.locator('.empty').innerText(), '没有匹配结果');
  await click('全部');
  assert.equal(await search.inputValue(), 'python');
  await python.first().waitFor();
  await phrases.getByLabel('清空搜索').click();
  await click('收起分类');
  assert.deepEqual(await labels(), folded);
  console.log('PASS: personal scope retains category order, disclosure and search', folded.length, expanded.length);
};
