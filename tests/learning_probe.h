// Run only against the private deployment produced by rime_unicode_probe.
// Each case sends both key transitions and reads an actual candidate page.
#pragma once
#include <rime_levers_api.h>
#include <algorithm>
#include <chrono>
#include <fstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace patch_test {
using std::string;
using Page = std::vector<string>;

inline void check(bool value, const char* label) {
  if (!value) throw std::runtime_error(label);
}

inline void exercise(RimeApi* api) {
  api->initialize(nullptr);
  const auto id = api->create_session();
  check(id && api->select_schema(id, "wanxiang"), "create test session");
  api->set_property(id, "client_type", "tsf");
  api->set_property(id, "client_app", "synthetic.exe");
  api->set_option(id, "ascii_mode", False);
  auto key = [&](int ch) {
    bool taken = api->process_key(id, ch, 0) != 0;
    api->process_key(id, ch, 1 << 30);
    return taken;
  };
  auto query = [&](const string& spelling) {
    api->clear_composition(id);
    for (unsigned char ch : spelling) key(ch);
    RIME_STRUCT(RimeContext, ctx);
    check(api->get_context(id, &ctx) != 0, "read test menu");
    Page menu;
    for (int i = 0; i < ctx.menu.num_candidates; ++i)
      menu.emplace_back(ctx.menu.candidates[i].text);
    api->free_context(&ctx);
    return menu;
  };
  auto confirm = [&](const string& code, const string& text, bool space) {
    auto menu = query(code);
    auto pos = std::find(menu.begin(), menu.end(), text);
    check(pos != menu.end() && (!space || pos == menu.begin()), "missing test candidate");
    check(key(space ? ' ' : '1' + static_cast<int>(pos - menu.begin())), "confirm");
    RIME_STRUCT(RimeCommit, commit);
    check(api->get_commit(id, &commit) != 0, "read commit");
    bool correct = commit.text && text == commit.text;
    api->free_commit(&commit);
    check(correct, "incorrect commit");
  };
  const struct { const char* code; const char* expected; } terms[] = {
      {"daochubaogao", u8"导出报告"}, {"huanchengluxian", u8"换乘路线"},
      {"chongzhipeizhi", u8"重置配置"}, {"cikudaochu", u8"词库导出"},
      {"pinyinjianxie", u8"拼音简写"}, {"zhongyingwenhunshu", u8"中英文混输"},
      {"yichangrizhi", u8"异常日志"}, {"wentifuxian", u8"问题复现"},
      {"fuxianbuzhou", u8"复现步骤"}, {"ziyuanxielou", u8"资源泄漏"},
      {"dengdaichaoshi", u8"等待超时"}, {"huifucaogao", u8"恢复草稿"},
      {"caogaohuifu", u8"草稿恢复"}, {"anjianxiangying", u8"按键响应"},
      {"yuanjiaobanjing", u8"圆角半径"}, {"wenjianmingming", u8"文件命名"},
      {"dongjieshouhang", u8"冻结首行"}, {"tiaoshi", u8"调试"},
      {"diaoshi", u8"调式"}, {"golang", "Go"}, {"vite", "Vite"},
      {"nihao", u8"你好"}, {"tijaiao", u8"提交"}};
  for (const auto& term : terms) {
    auto menu = query(term.code);
    check(!menu.empty() && menu.front() == term.expected, term.code);
  }
  for (const auto& term : std::vector<std::pair<string,string>>{
      {"wentifuxian",u8"问题浮现"}, {"ziyuanxielou",u8"资源泄露"}, {"edge","Edge"}}) {
    auto menu = query(term.first);
    check(std::find(menu.begin(), menu.end(), term.second) != menu.end(), "missing alternate");
  }
  // Recreate an existing, learned split without importing user data.
  // An explicit delimiter must still request the alternate segmentation.
  check(query("duoshao").at(0)==u8"多少", "whole ao reading");
  const auto sentence = query("wozhidaoduoshao").at(0);
  confirm("duosha",u8"多杀",false);
  confirm("o",u8"哦",false);
  confirm("duosha'o",u8"多杀哦",false);
  auto joined=query("duoshao");
  check(!joined.empty() && joined.front()==u8"多少" &&
        std::find(joined.begin()+1,joined.end(),u8"多杀哦")!=joined.end(),
        "learned split precedes whole ao reading or disappeared");
  check(query("duosha'o").at(0)==u8"多杀哦", "explicit ao split");
  check(query("duoshaoqian").at(0)==u8"多少钱","longer spelling");
  const auto learned = query("wozhidaoduoshao").at(0);
  std::cout << "Synthetic sentence: intact before=" << (sentence==u8"我知道多少")
            << " intact after=" << (learned==u8"我知道多少")
            << " split after=" << (learned==u8"我知道多杀哦") << '\n';
  std::cout << "PASS: common ao reading, learned alternative and explicit split\n";
  // An explicit reverse lookup previously left a second writer subscribed.
  query("nihao" "\x60" "w");
  api->clear_composition(id);
  for (int i=0; i<3; ++i) {
    confirm("tijiao", u8"体教", false);
    check(!key(0xff08) && !key(0xff08), "must not eat editor BackSpace");
    confirm("nihao", u8"你好", true);
  }
  check(query("tijiao").at(0)==u8"提交", "accidental recency promotion");
  // One valid choice, then the same word immediately undone. Its previous
  // count must survive while the later selection adds no weight.
  confirm("tijiao", u8"体教", false);
  confirm("nihao", u8"你好", true);
  confirm("tijiao", u8"体教", true);
  check(!key(0xff08), "space commit undo");
  confirm("nihao", u8"你好", true);
  // A later deletion after a focus change belongs to another editor.
  confirm("tijiao", u8"体教", true);
  api->set_property(id, "cree_recent_focus", "changed");
  check(!key(0xff08), "backspace after focus change");
  confirm("nihao", u8"你好", true);
  // A delayed edit must not undo the preceding learning transaction.
  confirm("tiaoshi", u8"调试", true);
  std::this_thread::sleep_for(std::chrono::seconds(4));
  check(!key(0xff08), "backspace after timeout");
  check(api->destroy_session(id) != 0, "destroy test session");
  api->finalize();
  std::cout << "PASS: vocabulary, spelling, and BackSpace passthrough\n";
}

// Inspect only the synthetic fixture in a new process, after the engine has
// released its database. Never export a live installed dictionary.
inline void inspect(RimeApi* api, const std::filesystem::path& root) {
  api->deployer_initialize(nullptr);
  const auto mod = api->find_module("levers");
  check(mod && mod->get_api, "levers unavailable");
  auto levers = reinterpret_cast<RimeLeversApi*>(mod->get_api());
  const auto file = root / "synthetic-word-counts.txt";
  check(!std::filesystem::exists(file), "unexpected pre-existing export");
  check(levers && levers->export_user_dict("wanxiang", file.u8string().c_str()) > 0,
        "cannot inspect synthetic learning");
  std::ifstream input(file);
  auto count = [](const string& row, const string& word) {
    return row.rfind(word + "\t", 0)==0 ? std::stoi(row.substr(row.rfind('\t')+1)) : 0;
  };
  int kept=0, repeated=0, delayed=0;
  string line;
  while (std::getline(input, line)) {
    kept += count(line, u8"体教");
    repeated += count(line, u8"你好");
    delayed += count(line, u8"调试");
  }
  check(kept==2 && repeated==6, "learning rollback or previous-frequency preservation");
  check(delayed==1, "timed-out edit changed previous frequency");
  std::cout << "PASS: delayed BackSpace passed through, retained one normal selection\n";
  std::cout << "PASS: four accidental selections undone, prior and focus-separated selections and six normal commits retained\n";
}
} // namespace patch_test
