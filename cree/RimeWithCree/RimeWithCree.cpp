#include "stdafx.h"
#include <CreePerfTrace.h>
#include <CreeName.h>
#include "NameDraft.h"
#include <CreeNativeWindowTrace.h>
#include <logging.h>
#include <RimeWithCree.h>
#include <StringAlgorithm.hpp>
#include <CreeConstants.h>
#include <CreeUtility.h>
#include <boost/algorithm/string.hpp>
#include <vector>
#include <atomic>

#include <filesystem>
#include <map>
#include <regex>
#include <rime_api.h>

#define TRANSPARENT_COLOR 0x00000000
#define ARGB2ABGR(value)                                 \
  ((value & 0xff000000) | ((value & 0x000000ff) << 16) | \
   (value & 0x0000ff00) | ((value & 0x00ff0000) >> 16))
#define RGBA2ABGR(value)                                   \
  (((value & 0xff) << 24) | ((value & 0xff000000) >> 24) | \
   ((value & 0x00ff0000) >> 8) | ((value & 0x0000ff00) << 8))
typedef enum { COLOR_ABGR = 0, COLOR_ARGB, COLOR_RGBA } ColorFormat;

#ifdef USE_SHARP_COLOR_CODE
#define HEX_REGEX std::regex("^(0x|#)[0-9a-f]+$", std::regex::icase)
#define TRIMHEAD_REGEX std::regex("0x|#", std::regex::icase)
#else
#define HEX_REGEX std::regex("^0x[0-9a-f]+$", std::regex::icase)
#define TRIMHEAD_REGEX std::regex("0x", std::regex::icase)
#endif
using namespace cree;

static RimeApi* rime_api;
static thread_local bool cree_candidate_query=false;
// English completion follows the normal Shift language state.
static bool cree_english_enabled = false;
static bool CreeIsEnglishSchema(RimeSessionId id) {
  char schema[128] = {};
  return id && rime_api->get_current_schema(id, schema, sizeof(schema)) &&
         std::string(schema) == "wanxiang_english";
}
static bool CreeIdle(RimeSessionId id) {
  const char* input = rime_api->get_input(id);
  return !input || !*input;
}
static bool CreeLogicalAscii(RimeSessionId id) {
  return CreeIsEnglishSchema(id) || rime_api->get_option(id, "ascii_mode");
}
// Schema changes are transactional with respect to the requested language.
// Do not clear the option if the schema switch failed; retry at an idle boundary.
static bool CreeSelectLanguage(SessionStatus& state, bool english) {
  const auto id=state.session_id;
  if (!id || !CreeIdle(id)) return false;
  char schema[128] = {};
  if (!rime_api->get_current_schema(id, schema, sizeof(schema))) return false;
  const std::string current(schema);
  const bool managed = current == "wanxiang" || current == "wanxiang_english";
  const char* target = english && state.english_completion ? "wanxiang_english" : "wanxiang";
  if (managed && current != target) {
    const char* options[] = {"ascii_punct", "full_shape", "inline_preedit", "soft_cursor", "vim_mode"};
    Bool values[5] = {};
    for (int i=0;i<5;++i) values[i]=rime_api->get_option(id,options[i]);
    if (!rime_api->select_schema(id,target)) {
      // Avoid an English fallback candidate when the selected schema failed.
      if (english) rime_api->set_option(id,"ascii_mode",True);
      return false;
    }
    for (int i=0;i<5;++i) rime_api->set_option(id,options[i],values[i]);
  }
  rime_api->set_option(id,"ascii_mode",english && !CreeIsEnglishSchema(id));
  return CreeLogicalAscii(id)==english;
}
static void CreeRequestLanguage(SessionStatus& state, bool english) {
  state.pending_ascii = english ? 1 : 0;
  if (CreeSelectLanguage(state,english)) state.pending_ascii=-1;
}
static void CreeReconcileLanguage(SessionStatus& state) {
  const auto id=state.session_id;
  if (!id || !CreeIdle(id)) return;
  if (state.pending_ascii>=0) {
    CreeRequestLanguage(state,state.pending_ascii!=0);
    return;
  }
  if (CreeIsEnglishSchema(id)) {
    if (rime_api->get_option(id,"ascii_mode")) CreeRequestLanguage(state,false);
    else if (!state.english_completion) CreeRequestLanguage(state,true);
  } else if (state.english_completion && rime_api->get_option(id,"ascii_mode")) {
    CreeRequestLanguage(state,true);
  }
}
// Each accepted pipe runs on one dedicated worker through EOF. OS thread
// IDs can be reused, so give the worker a process-local, non-wire identity.
static std::uint64_t ConnectionOwner() {
  static std::atomic<std::uint64_t> next{0};
  static thread_local const std::uint64_t owner=++next;
  return owner;
}

int expand_ibus_modifier(int m) {
  return (m & 0xff) | ((m & 0xff00) << 16);
}

static void CleanOldLogs() {
  char ymd[12] = {0};
  time_t now = time(NULL);
  strftime(ymd, sizeof(ymd), ".%Y%m%d", localtime(&now));
  std::string today(ymd);
  const std::string app_name = "rime.cree-ime";
  std::string dir = CreeLogPath().string();
  if (!fs::exists(fs::path(dir)))
    return;
  std::vector<fs::path> files;
  try {
    // preparing files
    for (const auto& entry : fs::directory_iterator(dir)) {
      const std::string& file_name(entry.path().filename().string());
      if (entry.is_regular_file() && !entry.is_symlink() &&
          boost::starts_with(file_name, app_name) &&
          boost::ends_with(file_name, ".log") &&
          !boost::contains(file_name, today)) {
        files.push_back(entry.path());
      }
    }
  } catch (const fs::filesystem_error&) {
  }
  // remove files
  for (const auto& file : files) {
    try {
      // ensure write permission
      fs::permissions(file, fs::perms::owner_write);
      fs::remove(file);
    } catch (const fs::filesystem_error&) {
    }
  }
}

RimeWithCreeHandler::RimeWithCreeHandler(UI* ui)
    : m_ui(ui),
      m_active_session(0),
      m_disabled(true),
      m_current_dark_mode(false),
      m_global_ascii_mode(false),
      m_show_notifications_time(1200),
      _UpdateUICallback(NULL) {
  rime_api = rime_get_api();
  assert(rime_api);
  const DWORD pid = GetCurrentProcessId();
  uint16_t msbit = 0;
  for (auto i = 31; i >= 0; i--) {
    if (pid & (1u << i)) {
      msbit = i;
      break;
    }
  }
  m_next_session = (pid << (31 - msbit));
  _Setup();
}

RimeWithCreeHandler::~RimeWithCreeHandler() {
  m_show_notifications.clear();
  m_session_status_map.clear();
  m_app_options.clear();
}

bool add_session = false;
void _UpdateUIStyle(RimeConfig* config, UI* ui, bool initialize);
bool _UpdateUIStyleColor(RimeConfig* config,
                         UIStyle& style,
                         std::string color = "");
void _LoadAppOptions(RimeConfig* config, AppOptionsByAppName& app_options);

void RimeWithCreeHandler::_Setup() {
  RIME_STRUCT(RimeTraits, cree_traits);
  std::string shared_dir = wtou8(CreeSharedDataPath().wstring());
  std::string user_dir = wtou8(CreeUserDataPath().wstring());
  cree_traits.shared_data_dir = shared_dir.c_str();
  cree_traits.user_data_dir = user_dir.c_str();
  cree_traits.prebuilt_data_dir = cree_traits.shared_data_dir;
  std::string distribution_name = wtou8(get_cree_ime_name());
  cree_traits.distribution_name = distribution_name.c_str();
  cree_traits.distribution_code_name = CREE_CODE_NAME;
  cree_traits.distribution_version = CREE_VERSION;
  cree_traits.app_name = "rime.cree-ime";
  std::string log_dir = CreeLogPath().u8string();
  cree_traits.log_dir = log_dir.c_str();
  rime_api->setup(&cree_traits);
  rime_api->set_notification_handler(&RimeWithCreeHandler::OnNotify, this);
}

void RimeWithCreeHandler::Initialize() {
  m_disabled = _IsDeployerRunning();
  if (m_disabled) {
    return;
  }

  LOG(INFO) << "Initializing la rime.";
  rime_api->initialize(NULL);
#if 0
  if (rime_api->start_maintenance(/*full_check = */ False)) {
    m_disabled = true;
  }
#endif
  CleanOldLogs();
  m_rules.load(CreeUserDataPath().wstring());
  ++m_ruleVersion;
  cree_english_enabled = false;
  m_global_ascii_mode = false;
  m_remember_app_language=false;
  m_app_language.clear();
  m_app_options.clear();

  RimeConfig config = {NULL};
  if (rime_api->config_open("cree", &config)) {
    if (m_ui) {
      _UpdateUIStyle(&config, m_ui, true);
      _UpdateShowNotifications(&config, true);
      m_current_dark_mode = IsUserDarkMode();
      if (m_current_dark_mode) {
        const int BUF_SIZE = 255;
        char buffer[BUF_SIZE + 1] = {0};
        if (rime_api->config_get_string(&config, "style/color_scheme_dark",
                                        buffer, BUF_SIZE)) {
          std::string color_name(buffer);
          _UpdateUIStyleColor(&config, m_ui->style(), color_name);
        }
      }
      m_base_style = m_ui->style();
    }
    Bool completion = False;
    if (rime_api->config_get_bool(&config,"cree_english_completion",&completion))
      cree_english_enabled = !!completion;
    Bool global_ascii = false;
    if (rime_api->config_get_bool(&config, "global_ascii", &global_ascii))
      m_global_ascii_mode = !!global_ascii;
    Bool remember=False;
    if (rime_api->config_get_bool(&config,"cree_remember_app_language",&remember))
      m_remember_app_language=!!remember;
    if (!rime_api->config_get_int(&config, "show_notifications_time",
                                  &m_show_notifications_time))
      m_show_notifications_time = 1200;
    _LoadAppOptions(&config, m_app_options);
    rime_api->config_close(&config);
  }
  // Read the deployed default configuration once per service initialization.
  // Legacy V0.18 used Rime noop for right Shift because Cree handled it.
  m_shift_left="commit_code";
  m_shift_right="temporary";
  RimeConfig defaults={NULL};
  if (rime_api->config_open("default",&defaults)) {
    auto read_shift=[&](const char* key, std::string& mode, bool right) {
      char value[64]{};
      const std::string custom=std::string("cree_shift/")+key;
      if (rime_api->config_get_string(&defaults,custom.c_str(),value,sizeof(value))) {
        const std::string v(value);
        if (v=="temporary" || v=="toggle" || v=="commit_code" ||
            v=="commit_text" || v=="clear" || v=="noop") mode=v;
      } else {
        const std::string legacy=std::string("ascii_composer/switch_key/")+key;
        if (rime_api->config_get_string(&defaults,legacy.c_str(),value,sizeof(value))) {
          const std::string v(value);
          if (v=="inline_ascii") mode="temporary";
          else if (v=="commit_code" || v=="commit_text" || v=="clear" || (!right && v=="noop")) mode=v;
        }
      }
    };
    read_shift("Shift_L",m_shift_left,false);
    read_shift("Shift_R",m_shift_right,true);
    rime_api->config_close(&defaults);
  }
  m_last_schema_id.clear();
}

void RimeWithCreeHandler::DropSpare() {
  if (!m_spare) return;
  rime_api->destroy_session(m_spare);
  m_spare=0;
  m_spare_owner=0;
  cree_perf::add(cree_perf::SpareEngines,-1);
}

// V0.35 rebuilt the entire Lua/schema chain on each Shift tap. Only swap
// after _Respond has consumed the commit. No other application can borrow
// the retained engine or inherit its transient language or predictions.
void RimeWithCreeHandler::PrepareSwitch(DWORD ipc,SessionStatus& state) {
  if (!state.english_completion || state.pending_ascii<0 || !ipc ||
      ipc!=m_active_session || !CreeIdle(state.session_id)) return;
  const bool english=state.pending_ascii!=0;
  const auto current=state.session_id;
  char schema[128]{};
  if (!rime_api->get_current_schema(current,schema,sizeof(schema)) ||
      strcmp(schema,english?"wanxiang":"wanxiang_english")!=0) return;
  if (m_spare && (m_spare_owner!=ipc || !rime_api->find_session(m_spare) ||
      !CreeIdle(m_spare) || CreeIsEnglishSchema(m_spare)!=english))
    DropSpare();
  if (!m_spare) {
    // Avoid rebuilding a fresh Chinese engine to enter Chinese mode: the
    // next Chinese -> English transition can initialize the spare instead.
    if (!english) return;
    auto created=rime_api->create_session();
    if (!created) return;
    // English learning checks the app and client type during filter init.
    for (const char* name:{"client_app","client_type"}) {
      char value[1024]{};
      if (rime_api->get_property(current,name,value,sizeof(value)))
        rime_api->set_property(created,name,value);
    }
    if (!rime_api->select_schema(created,"wanxiang_english")) {
      rime_api->destroy_session(created);
      return;
    }
    m_spare=created;
    m_spare_owner=ipc;
    cree_perf::add(cree_perf::SpareEngines);
    auto options=m_app_options.find(state.client_app);
    if (options!=m_app_options.end()) {
      for (const auto& option:options->second)
        if (option.first!="cree_english_completion" && option.first!="ascii_mode")
          rime_api->set_option(created,option.first.c_str(),option.second);
    }
    ApplyCandidateRules(created);
  }
  for (const char* name:{"ascii_punct","full_shape","inline_preedit","soft_cursor","vim_mode"}) {
    const Bool value=rime_api->get_option(current,name);
    if (rime_api->get_option(m_spare,name)!=value) rime_api->set_option(m_spare,name,value);
  }
  if (english) {
    // A fresh logical English run starts even when the engine is reused.
    rime_api->set_property(m_spare,"cree_rules_english_run",std::to_string(++m_englishRun).c_str());
  }
  std::swap(state.session_id,m_spare);
  state.__synced=false;
  cree_perf::add(cree_perf::SpareSwitches);
}

void RimeWithCreeHandler::Finalize() {
  DropSpare();
  m_active_session = 0;
  m_disabled = true;
  for (const auto& entry : m_session_status_map) {
    if (entry.second.session_id) {
      cree_perf::add(cree_perf::Sessions,-1);
      cree_perf::add(cree_perf::Removed);
    }
  }
  m_session_status_map.clear();
  LOG(INFO) << "Finalizing la rime.";
  rime_api->finalize();
}

DWORD RimeWithCreeHandler::FindSession(CreeSessionId ipc_id) {
  if (m_disabled)
    return 0;
  Bool found = rime_api->find_session(to_session_id(ipc_id));
  DLOG(INFO) << "Find session: session_id = " << to_session_id(ipc_id)
             << ", found = " << found;
  return found ? (ipc_id) : 0;
}

DWORD RimeWithCreeHandler::AddSession(LPWSTR buffer, EatLine eat) {
  if (m_disabled) {
    DLOG(INFO) << "Trying to resume service.";
    EndMaintenance();
    if (m_disabled)
      return 0;
  }
  RimeSessionId session_id = (RimeSessionId)rime_api->create_session();
  if (!session_id) return 0;
  struct UnregisteredSession {
    RimeSessionId id;
    ~UnregisteredSession(){ if (id) rime_api->destroy_session(id); }
  } pending{session_id};
  // Explicit English mode must not leak into newly opened applications.
  char current_schema[128] = {};
  if (rime_api->get_current_schema(session_id, current_schema, sizeof(current_schema)) &&
      std::string(current_schema) == "wanxiang_english") {
    rime_api->select_schema(session_id, "wanxiang");
  }
  const auto previous=m_session_status_map.find(m_active_session);
  const bool inherit=m_global_ascii_mode && previous!=m_session_status_map.end() && previous->second.session_id;
  const bool inherited_ascii=inherit && previous->second.stable_ascii;

  // Do not immediately recycle the last ID after END or maintenance.
  do { ++m_next_session; }
  while (!m_next_session || m_session_status_map.count(m_next_session));
  const CreeSessionId ipc_id=m_next_session;
  DLOG(INFO) << "Add session: created session_id = " << session_id
             << ", ipc_id = " << ipc_id;
  SessionStatus& session_status = new_session_status(ipc_id);
  session_status.owner=ConnectionOwner();
  session_status.session_id = session_id;
  pending.id=0;
  cree_perf::enter(cree_perf::Sessions);
  cree_perf::add(cree_perf::Created);
  session_status.style = m_base_style;
  session_status.english_completion=cree_english_enabled;
  _ReadClientInfo(ipc_id, buffer);
  ApplyCandidateRules(session_id);
  // An explicitly enabled global mode follows the active session, not map order.
  const auto remembered=m_app_language.find(session_status.client_app);
  if (inherit) CreeRequestLanguage(session_status,inherited_ascii);
  else if (!m_global_ascii_mode && m_remember_app_language &&
           remembered!=m_app_language.end())
    CreeRequestLanguage(session_status,remembered->second);
  else if (CreeIsEnglishSchema(session_id))
    CreeRequestLanguage(session_status,rime_api->get_option(session_id,"ascii_mode")!=0);
  else CreeReconcileLanguage(session_status);
  session_status.stable_ascii=CreeLogicalAscii(session_id);

  RIME_STRUCT(RimeStatus, status);
  if (rime_api->get_status(session_id, &status)) {
    std::string schema_id = status.schema_id;
    m_last_schema_id = schema_id;
    _LoadSchemaSpecificSettings(ipc_id, schema_id);
    _LoadAppInlinePreeditSet(ipc_id, true);
    _UpdateInlinePreeditStatus(ipc_id);
    session_status.status = status;
    session_status.status.is_ascii_mode = CreeLogicalAscii(session_id);
    session_status.__synced = false;
    rime_api->free_status(&status);
  }
  m_ui->style() = session_status.style;
  // show session's welcome message :-) if any
  if (eat) {
    _Respond(ipc_id, eat);
  }
  add_session = true;
  _UpdateUI(ipc_id);
  add_session = false;
  m_active_session = ipc_id;
  return ipc_id;
}

bool RimeWithCreeHandler::OwnsSession(DWORD ipc_id) const {
  auto it=m_session_status_map.find(ipc_id);
  return it!=m_session_status_map.end() && it->second.session_id &&
         it->second.owner==ConnectionOwner();
}

void RimeWithCreeHandler::ReleaseConnectionSessions() {
  const auto owner=ConnectionOwner();
  for (auto it=m_session_status_map.begin(); it!=m_session_status_map.end();) {
    auto current=it++;
    if (current->second.owner!=owner || !current->second.session_id) continue;
    cree_perf::add(cree_perf::Orphans);
    RemoveSession(current->first);
  }
}

DWORD RimeWithCreeHandler::RemoveSession(CreeSessionId ipc_id) {
  if (!OwnsSession(ipc_id)) return 0;
  if (m_spare_owner==ipc_id) DropSpare();
  if (m_ui && m_active_session == ipc_id)
    m_ui->Hide();
  if (m_disabled)
    return 0;
  DLOG(INFO) << "Remove session: session_id = " << to_session_id(ipc_id);
  // TODO: force committing? otherwise current composition would be lost
  const bool removed=rime_api->destroy_session(to_session_id(ipc_id))!=0;
  cree_perf::add(removed ? cree_perf::EngineDestroyed : cree_perf::EngineMissing);
  cree_perf::add(cree_perf::Sessions,-1);
  cree_perf::add(cree_perf::Removed);
  m_session_status_map.erase(ipc_id);
  if (m_active_session == ipc_id) m_active_session = 0;
  return 0;
}

void RimeWithCreeHandler::UpdateColorTheme(BOOL darkMode) {
  RimeConfig config = {NULL};
  if (rime_api->config_open("cree", &config)) {
    if (m_ui) {
      _UpdateUIStyle(&config, m_ui, true);
      m_current_dark_mode = darkMode;
      if (darkMode) {
        const int BUF_SIZE = 255;
        char buffer[BUF_SIZE + 1] = {0};
        if (rime_api->config_get_string(&config, "style/color_scheme_dark",
                                        buffer, BUF_SIZE)) {
          std::string color_name(buffer);
          _UpdateUIStyleColor(&config, m_ui->style(), color_name);
        }
      }
      m_base_style = m_ui->style();
    }
    rime_api->config_close(&config);
  }

  for (auto& pair : m_session_status_map) {
    RIME_STRUCT(RimeStatus, status);
    if (rime_api->get_status(to_session_id(pair.first), &status)) {
      _LoadSchemaSpecificSettings(pair.first, std::string(status.schema_id));
      _LoadAppInlinePreeditSet(pair.first, true);
      _UpdateInlinePreeditStatus(pair.first);
      pair.second.status = status;
      pair.second.status.is_ascii_mode = CreeLogicalAscii(pair.second.session_id);
      pair.second.__synced = false;
      rime_api->free_status(&status);
    }
  }
  const auto active=m_session_status_map.find(m_active_session);
  if (m_ui) m_ui->style()=active==m_session_status_map.end()?m_base_style:active->second.style;
}

BOOL RimeWithCreeHandler::ProcessKeyEvent(KeyEvent keyEvent,
                                            CreeSessionId ipc_id,
                                            EatLine eat) {
  CreePerfScope trace(L"server.process_key");

  DLOG(INFO) << "Process key event: keycode = " << keyEvent.keycode
             << ", mask = " << keyEvent.mask << ", ipc_id = " << ipc_id;
  if (m_disabled)
    return FALSE;
  RimeSessionId session_id = to_session_id(ipc_id);
  if (!session_id) return FALSE;
  auto& state = get_session_status(ipc_id);
  cree_window_trace::record(cree_window_trace::ServerKeyPath,static_cast<LONG>(state.client_revision),cree_perf::native_revision);
  if (state.pending_ascii >= 0 && CreeIdle(session_id)) {
    CreeReconcileLanguage(state);
    // Do not consume a new Chinese key in the wrong schema if switching failed.
    if (state.pending_ascii == 0 && CreeIsEnglishSchema(session_id)) {
      _Respond(ipc_id,eat);
      _UpdateUI(ipc_id);
      return FALSE;
    }
  }
  const bool release=(keyEvent.mask & ibus::RELEASE_MASK)!=0;
  const bool chord=(keyEvent.mask & (ibus::CONTROL_MASK|ibus::ALT_MASK|ibus::SUPER_MASK|ibus::META_MASK|ibus::HYPER_MASK))!=0;
  const bool left=keyEvent.keycode==ibus::Shift_L;
  const bool right=keyEvent.keycode==ibus::Shift_R;
  if (left || right) {
    state.shift_closer=0;
    auto& tap=left?state.left_shift:state.right_shift;
    auto& other=left?state.right_shift:state.left_shift;
    const auto& mode=left?m_shift_left:m_shift_right;
    const bool both=other.down;
    const auto now=GetTickCount64();
    if (!release) {
      tap.press(chord||both,now);
      other.other_key(false);
      _Respond(ipc_id,eat);return FALSE;
    }
    const bool tapped=tap.release(chord||both,now);
    // A single physical tap is the only trigger, for all six behaviors.
    // Do not let librime's shared Shift latch observe simultaneous Shift keys.
    if (!tapped || mode=="noop") {_Respond(ipc_id,eat);return FALSE;}
    if (mode=="temporary" || mode=="toggle") {
      if (mode=="toggle" && !CreeIdle(session_id)) {
        _Respond(ipc_id,eat);return FALSE;
      }
      const bool current=CreeLogicalAscii(session_id);
      if (mode=="temporary" && !CreeIdle(session_id)) {
        const char* input=rime_api->get_input(session_id);
        const std::string raw=input?input:"";
        if (!raw.empty()) {
          rime_api->clear_composition(session_id);
          if (!CreeIdle(session_id)) {_Respond(ipc_id,eat);return FALSE;}
          const bool origin=state.temporary.active()?state.temporary.origin!=0:current;
          state.temporary.reset();
          state.pending_ascii=origin?1:0;
          m_active_session=ipc_id;
          _Respond(ipc_id,eat,true,raw);
          _UpdateUI(ipc_id);
          return TRUE;
        }
      }
      if (!CreeIdle(session_id)) {
        rime_api->commit_composition(session_id);
        if (!CreeIdle(session_id)) {_Respond(ipc_id,eat);return FALSE;}
      }
      bool target;
      if (mode=="temporary") target=state.temporary.toggle(current);
      else { state.temporary.reset();target=!current; }
      state.pending_ascii=target?1:0;
      m_active_session=ipc_id;
      _Respond(ipc_id,eat);
      _UpdateUI(ipc_id);
      return TRUE;
    }
    // Replay only the validated tap into librime (no OS keyboard injection).
    // The actual key-up below applies the configured native commit semantics.
    if (state.temporary.active()) state.temporary.reset();
    rime_api->process_key(session_id,keyEvent.keycode,0);
  } else {
    state.left_shift.other_key(release);
    state.right_shift.other_key(release);
  }
  if (!release) {
    const char closer=state.shift_closer;
    state.shift_closer=0;
    if (CreeShiftPunctuation(keyEvent.keycode,(keyEvent.mask & ibus::SHIFT_MASK)!=0,release,chord)
        && state.loaded_schema_id=="wanxiang" && !CreeLogicalAscii(session_id)) {
      const char* input=rime_api->get_input(session_id);
      const std::string raw=input ? input : "";
      const bool closing=raw.empty() && closer && keyEvent.keycode==static_cast<unsigned>(closer);
      bool literal=CreePendingLatin(raw);
      if (literal) {
        // Input may still contain the codes of an already selected Han
        // segment. Never overwrite that conversion with its original keys.
        RIME_STRUCT(RimeContext, ctx);
        literal=false;
        if (rime_api->get_context(session_id,&ctx)) {
          const char* preview=ctx.composition.preedit;
          literal=preview && *preview;
          if (literal) for (unsigned char c:std::string_view(preview)) {
            if (c>=0x80) {literal=false;break;}
          }
          rime_api->free_context(&ctx);
        }
      }
      if (literal || closing) {
        const std::string text=raw+static_cast<char>(keyEvent.keycode);
        if (literal) rime_api->clear_composition(session_id);
        if (CreeIdle(session_id)) {
          if (state.temporary.active()) {
            state.pending_ascii=state.temporary.origin;
            state.temporary.reset();
          } else if(literal) {
            state.shift_closer=CreeMatchingCloser(keyEvent.keycode);
          }
          m_active_session=ipc_id;
          _Respond(ipc_id,eat,true,text);
          _UpdateUI(ipc_id);
          return TRUE;
        }
      }
    }
  }
  if (!release && keyEvent.keycode==0xffff && (keyEvent.mask & ibus::SHIFT_MASK) && !chord &&
      RIME_API_AVAILABLE(rime_api,delete_candidate_on_current_page)) {
    RIME_STRUCT(RimeContext, ctx);
    if (rime_api->get_context(session_id,&ctx)) {
      const bool hasMenu=ctx.menu.num_candidates>0 &&
          ctx.menu.highlighted_candidate_index<ctx.menu.num_candidates;
      const size_t index=ctx.menu.highlighted_candidate_index;
      rime_api->free_context(&ctx);
      if (hasMenu) {
        // Invalidate the session's transient preference as well as native learning.
        // The static dictionary candidate remains available.
        rime_api->set_property(session_id,"cree_recent_reset",std::to_string(GetTickCount64()).c_str());
        rime_api->delete_candidate_on_current_page(session_id,index);
        m_active_session=ipc_id;_Respond(ipc_id,eat);_UpdateUI(ipc_id);
        return TRUE;
      }
    }
  }
  const bool was_english_schema=CreeIsEnglishSchema(session_id);
  const bool was_raw_ascii=rime_api->get_option(session_id,"ascii_mode");
  Bool handled;
  {
    CreePerfScope engineTrace(L"rime.process_key");
    const auto cpu=cree_perf::thread_cpu_us();
    const auto started=cree_window_trace::TraceClock::now();
    handled = rime_api->process_key(session_id, keyEvent.keycode,
                                       expand_ibus_modifier(keyEvent.mask));
    const auto wall=std::chrono::duration_cast<std::chrono::microseconds>(
        cree_window_trace::TraceClock::now()-started).count();
    cree_window_trace::duration(cree_window_trace::EngineKey,started);
    if(wall>50000)cree_perf::slow_engine(wall,cpu,cree_perf::thread_cpu_us());
  }
  // Mouse selection is returned via VK_SELECT. Keep the pending mouse rank
  // for that response only. Modified keys, releases and text passthrough do
  // not supply evidence of a candidate choice.
  if (keyEvent.keycode != ibus::Select)
    state.choice.key(keyEvent.keycode, handled && !release && !chord &&
                     !(keyEvent.mask & ibus::SHIFT_MASK) && !was_raw_ascii && !was_english_schema);
  // vim_mode when keydown only
  if (!handled && !(keyEvent.mask & ibus::Modifier::RELEASE_MASK)) {
    bool isVimBackInCommandMode =
        (keyEvent.keycode == ibus::Keycode::Escape) ||
        ((keyEvent.mask & (1 << 2)) &&
         (keyEvent.keycode == ibus::Keycode::XK_c ||
          keyEvent.keycode == ibus::Keycode::XK_C ||
          keyEvent.keycode == ibus::Keycode::XK_bracketleft));
    if (isVimBackInCommandMode &&
        rime_api->get_option(session_id, "vim_mode") &&
        !rime_api->get_option(session_id, "ascii_mode")) {
      rime_api->set_option(session_id, "ascii_mode", True);
    }
  }
  // Right Shift with inline_ascii may reset its option after a composition.
  // Record the intent before that happens; preserve the existing text until commit.
  if (was_english_schema && !was_raw_ascii && CreeIsEnglishSchema(session_id) &&
      rime_api->get_option(session_id,"ascii_mode"))
    state.pending_ascii=0;
  else if (!was_english_schema && was_raw_ascii!=!!rime_api->get_option(session_id,"ascii_mode") &&
           CreeIdle(session_id))
    state.pending_ascii=rime_api->get_option(session_id,"ascii_mode") ? 1 : 0;
  if (state.temporary.active() && !release) {
    const bool idle=CreeIdle(session_id);
    const bool raw_boundary=!state.english_completion && !chord &&
      (keyEvent.keycode==ibus::space || keyEvent.keycode==ibus::Return || keyEvent.keycode==ibus::KP_Enter);
    if (state.temporary.should_restore(idle,false,keyEvent.keycode==ibus::Escape,raw_boundary)) {
      state.pending_ascii=state.temporary.origin;
      state.temporary.reset();
    }
  }
  m_active_session = ipc_id;
  _Respond(ipc_id, eat);
  _UpdateUI(ipc_id);
  return (BOOL)handled;
}

void RimeWithCreeHandler::CommitComposition(CreeSessionId ipc_id) {
  DLOG(INFO) << "Commit composition: ipc_id = " << ipc_id;
  if (m_disabled)
    return;
  get_session_status(ipc_id).choice = {};
  rime_api->commit_composition(to_session_id(ipc_id));
  _UpdateUI(ipc_id);
  m_active_session = ipc_id;
}

void RimeWithCreeHandler::ClearComposition(CreeSessionId ipc_id) {
  DLOG(INFO) << "Clear composition: ipc_id = " << ipc_id;
  if (m_disabled)
    return;
  const auto id=to_session_id(ipc_id);
  if (!id) return;
  rime_api->clear_composition(id);
  auto& state=get_session_status(ipc_id);
  state.choice = {};
  state.shift_closer=0;
  state.left_shift.reset();
    state.right_shift.reset();
  if (state.temporary.active()) {
    state.pending_ascii=state.temporary.origin;
    state.temporary.reset();
  }
  CreeReconcileLanguage(state);
  _SyncStableLanguage(ipc_id);
  if (m_active_session == ipc_id) _UpdateUI(ipc_id);
}

void RimeWithCreeHandler::SelectCandidateOnCurrentPage(
    size_t index,
    CreeSessionId ipc_id) {
  DLOG(INFO) << "select candidate on current page, ipc_id = " << ipc_id
             << ", index = " << index;
  if (m_disabled)
    return;
  if (rime_api->select_candidate_on_current_page(to_session_id(ipc_id), index)) {
    auto& choice = get_session_status(ipc_id).choice;
    choice.pending = index < static_cast<size_t>(choice.count) ?
        choice.rank(static_cast<int>(index)) : CreeChoice::None;
  }
}

bool RimeWithCreeHandler::HighlightCandidateOnCurrentPage(
    size_t index,
    CreeSessionId ipc_id,
    EatLine eat) {
  DLOG(INFO) << "highlight candidate on current page, ipc_id = " << ipc_id
             << ", index = " << index;
  bool res = rime_api->highlight_candidate_on_current_page(
      to_session_id(ipc_id), index);
  _Respond(ipc_id, eat);
  _UpdateUI(ipc_id);
  return res;
}

bool RimeWithCreeHandler::ChangePage(bool backward,
                                       CreeSessionId ipc_id,
                                       EatLine eat) {
  DLOG(INFO) << "change page, ipc_id = " << ipc_id
             << (backward ? "backward" : "foreward");
  bool res = rime_api->change_page(to_session_id(ipc_id), backward);
  _Respond(ipc_id, eat);
  _UpdateUI(ipc_id);
  return res;
}

void RimeWithCreeHandler::FocusIn(DWORD client_caps, CreeSessionId ipc_id) {
  DLOG(INFO) << "Focus in: ipc_id = " << ipc_id
             << ", client_caps = " << client_caps;
  if (m_disabled || !FindSession(ipc_id))
    return;
  m_active_session = ipc_id;
  // Status-only queries remain read-only; resolve pending changes at focus/key boundaries.
  auto& state=get_session_status(ipc_id);
  if (state.pending_ascii>=0) CreeReconcileLanguage(state);
  if (!m_global_ascii_mode && m_remember_app_language && state.pending_ascii<0 &&
      !state.temporary.active() && CreeIdle(state.session_id)) {
    const auto remembered=m_app_language.find(state.client_app);
    if (remembered!=m_app_language.end() && remembered->second!=CreeLogicalAscii(state.session_id))
      CreeRequestLanguage(state,remembered->second);
  }
  _SyncStableLanguage(ipc_id);
  _UpdateUI(ipc_id);
}

void RimeWithCreeHandler::FocusOut(DWORD param, CreeSessionId ipc_id) {
  DLOG(INFO) << "Focus out: ipc_id = " << ipc_id;
  if (m_spare_owner==ipc_id) DropSpare();
  const auto lost=m_session_status_map.find(ipc_id);
  if (lost!=m_session_status_map.end()) {
    lost->second.choice = {};
    lost->second.shift_closer = 0;
    // Fence off just the last undo, without discarding earlier preferences.
    if (!m_disabled && lost->second.session_id) {
      static std::atomic<unsigned long long> focus_epoch{0};
      rime_api->set_property(lost->second.session_id, "cree_recent_focus",
                             std::to_string(++focus_epoch).c_str());
    }
  }
  if (m_active_session != ipc_id) return;
  auto it=m_session_status_map.find(ipc_id);
  if (it!=m_session_status_map.end()) {
    auto& state=it->second;
    state.left_shift.reset();
    state.right_shift.reset();
    if (state.temporary.active() && CreeIdle(state.session_id)) {
      state.pending_ascii=state.temporary.origin;
      state.temporary.reset();
      CreeReconcileLanguage(state);
    }
  }
  if (m_ui) {m_ui->Hide();m_ui->InvalidateInputPosition();}
  m_active_session = 0;
}

void RimeWithCreeHandler::UpdateInputPosition(RECT const& rc,
                                                CreeSessionId ipc_id) {
  DLOG(INFO) << "Update input position: (" << rc.left << ", " << rc.top
             << "), ipc_id = " << ipc_id
             << ", m_active_session = " << m_active_session;
  if (m_disabled || m_active_session != ipc_id) return;
  if (!m_ui) return;
  // The TSF DLL owns the composing candidate panel. A hidden server panel
  // needs the new anchor for future status tips, not another D2D frame.
  if (_IsSessionTSF(to_session_id(ipc_id)) && !m_ui->IsShown() && !m_ui->IsCountingDown()) {
    m_ui->StageInputPosition(rc);
    cree_window_trace::record(cree_window_trace::ServerPositionStaged);
  } else {
    m_ui->UpdateInputPosition(rc);
  }
}

std::string RimeWithCreeHandler::m_message_type;
std::string RimeWithCreeHandler::m_message_value;
std::string RimeWithCreeHandler::m_message_label;
std::string RimeWithCreeHandler::m_option_name;

void RimeWithCreeHandler::OnNotify(void* context_object,
                                     uintptr_t session_id,
                                     const char* message_type,
                                     const char* message_value) {
  // may be running in a thread when deploying rime
  RimeWithCreeHandler* self =
      reinterpret_cast<RimeWithCreeHandler*>(context_object);
  if (!self || !message_type || !message_value || (cree_candidate_query && session_id!=0))
    return;
  if (!strcmp(message_type,"property") && !strncmp(message_value,"cree_rules_",11)) return;
  m_message_type = message_type;
  m_message_value = message_value;
  if (RIME_API_AVAILABLE(rime_api, get_state_label) &&
      !strcmp(message_type, "option")) {
    Bool state = message_value[0] != '!';
    const char* option_name = message_value + !state;
    m_option_name = option_name;
    const char* state_label =
        rime_api->get_state_label(session_id, option_name, state);
    if (state_label) {
      m_message_label = std::string(state_label);
    }
  }
}

void RimeWithCreeHandler::_ReadClientInfo(CreeSessionId ipc_id,
                                            LPWSTR buffer) {
  std::string app_name;
  std::string client_type;
  unsigned revision=0;
  // parse request text
  wbufferstream bs(buffer, CREE_IPC_BUFFER_LENGTH);
  std::wstring line;
  while (bs.good()) {
    std::getline(bs, line);
    if (!bs.good())
      break;
    // file ends
    if (line == L".")
      break;
    const std::wstring kClientAppKey = L"session.client_app=";
    if (starts_with(line, kClientAppKey)) {
      std::wstring lwr = line;
      to_lower(lwr);
      app_name = wtou8(lwr.substr(kClientAppKey.length()));
    }
    const std::wstring kClientTypeKey = L"session.client_type=";
    if (starts_with(line, kClientTypeKey)) {
      client_type = wtou8(line.substr(kClientTypeKey.length()));
    }
    const std::wstring prefix=L"session.client_revision=";
    if(starts_with(line,prefix)){
      const auto v=line.substr(prefix.size());
      unsigned n=0;bool valid=!v.empty()&&v.size()<=4;
      for(auto ch:v){if(ch<L'0'||ch>L'9'){valid=false;break;}n=n*10+static_cast<unsigned>(ch-L'0');}
      if(valid)revision=n;
    }
  }
  SessionStatus& session_status = get_session_status(ipc_id);
  RimeSessionId session_id = session_status.session_id;
  session_status.client_revision=revision;
  // set app specific options
  if (!app_name.empty()) {
    rime_api->set_property(session_id, "client_app", app_name.c_str());
    // Store only normalized executable identity and language bit, in RAM.
    // No text, paths or keystrokes are recorded.
    if (app_name.size()<=128 && app_name.find_first_of("/\\\r\n")==std::string::npos)
      session_status.client_app=app_name;

    auto it = m_app_options.find(app_name);
    if (it != m_app_options.end()) {
      AppOptions& options(m_app_options[it->first]);
      for (const auto& pair : options) {
        if (pair.first=="cree_english_completion") {
          session_status.english_completion=pair.second;continue;
        }
        DLOG(INFO) << "set app option: " << pair.first << " = " << pair.second;
        rime_api->set_option(session_id, pair.first.c_str(), Bool(pair.second));
      }
    }
  }
  // ime | tsf
  session_status.tsf = client_type=="tsf";
  rime_api->set_property(session_id, "client_type", client_type.c_str());
  // inline preedit
  bool inline_preedit =
      session_status.style.inline_preedit && (client_type == "tsf");
  rime_api->set_option(session_id, "inline_preedit", Bool(inline_preedit));
  // Cree candidate windows display the preedit without Rime's soft-cursor glyph.
  // Keep the real composition cursor and selection attributes intact.
  rime_api->set_option(session_id, "soft_cursor", False);
}

void RimeWithCreeHandler::_GetCandidateInfo(CandidateInfo& cinfo,
                                              RimeContext& ctx) {
  cinfo.candies.resize(ctx.menu.num_candidates);
  cinfo.comments.resize(ctx.menu.num_candidates);
  cinfo.labels.resize(ctx.menu.num_candidates);
  for (int i = 0; i < ctx.menu.num_candidates; ++i) {
    cinfo.candies[i].str = escape_string(u8tow(ctx.menu.candidates[i].text));
    if (ctx.menu.candidates[i].comment) {
      cinfo.comments[i].str =
          escape_string(u8tow(ctx.menu.candidates[i].comment));
    }
    if (RIME_STRUCT_HAS_MEMBER(ctx, ctx.select_labels) && ctx.select_labels) {
      cinfo.labels[i].str = escape_string(u8tow(ctx.select_labels[i]));
    } else if (ctx.menu.select_keys) {
      cinfo.labels[i].str =
          escape_string(std::wstring(1, ctx.menu.select_keys[i]));
    } else {
      cinfo.labels[i].str = std::to_wstring((i + 1) % 10);
    }
  }
  cinfo.highlighted = ctx.menu.highlighted_candidate_index;
  cinfo.currentPage = ctx.menu.page_no;
  cinfo.is_last_page = ctx.menu.is_last_page;
}

void RimeWithCreeHandler::StartMaintenance() {
  if (m_ui) { m_ui->Hide(); m_ui->InvalidateInputPosition(); }
  cree_perf::add(cree_perf::Maintenance);
  Finalize();
  _UpdateUI(0);
}

void RimeWithCreeHandler::EndMaintenance(DWORD result) {
  const bool was_disabled=m_disabled;
  if (m_disabled) {
    Initialize();
    _UpdateUI(0);
  }
  // A duplicate END must not detach sessions created after recovery.
  m_session_status_map.erase(0);
  if (m_ui) { m_ui->Hide(); m_ui->InvalidateInputPosition(); }
  // Notify the service lifecycle after recovery, even for unspecified
  // maintenance completion (close instead of claiming deployment success).
  if (_DeploymentResult && (result==1 || result==2 || (was_disabled&&!m_disabled)))
    _DeploymentResult(m_disabled ? 2 : result);
}

void RimeWithCreeHandler::_SyncStableLanguage(CreeSessionId ipc_id) {
  auto it=m_session_status_map.find(ipc_id);
  if (it==m_session_status_map.end() || !it->second.session_id ||
      it->second.pending_ascii>=0 || it->second.temporary.active() || !CreeIdle(it->second.session_id)) return;
  auto& state=it->second;
  const bool actual=CreeLogicalAscii(state.session_id);
  const bool changed=state.stable_ascii!=actual;
  state.stable_ascii=actual;
  if (changed && m_remember_app_language && !m_global_ascii_mode &&
      ipc_id==m_active_session && !state.client_app.empty()) {
    if (m_app_language.size()>=256 && m_app_language.find(state.client_app)==m_app_language.end())
      m_app_language.erase(m_app_language.begin());
    m_app_language[state.client_app]=actual;
  }
  if (!changed || !m_global_ascii_mode || ipc_id!=m_active_session) return;
  for (auto& pair : m_session_status_map) {
    if (pair.first==ipc_id || !pair.second.session_id) continue;
    if (pair.second.temporary.active()) {pair.second.temporary.origin=actual?1:0;pair.second.stable_ascii=actual;continue;}
    CreeRequestLanguage(pair.second,actual);
    if (pair.second.pending_ascii<0)
      pair.second.stable_ascii=CreeLogicalAscii(pair.second.session_id);
  }
}

void RimeWithCreeHandler::SetOption(CreeSessionId ipc_id,
                                      const std::string& opt,
                                      bool val) {
  auto apply = [&](CreeSessionId id) {
    auto it = m_session_status_map.find(id);
    if (it == m_session_status_map.end() || !it->second.session_id) return;
    auto sid = it->second.session_id;
    if (opt == "ascii_mode") {
      it->second.shift_closer=0;
      it->second.temporary.reset();
      CreeRequestLanguage(it->second,val);
      // The language button requests status only. Publish the new schema's
      // icon pair now, even if no key response follows this menu command.
      char schema[128]{};
      if (rime_api->get_current_schema(sid,schema,sizeof(schema)) && schema[0] &&
          it->second.loaded_schema_id!=schema && std::string(schema)!=".default") {
        _LoadSchemaSpecificSettings(id,schema);
        _LoadAppInlinePreeditSet(id,true);
        _UpdateInlinePreeditStatus(id);
      }
    } else rime_api->set_option(sid,opt.c_str(),val);
  };
  if (!ipc_id && m_global_ascii_mode && opt == "ascii_mode") {
    for (auto& pair : m_session_status_map) {
      apply(pair.first);
      if (pair.second.session_id && pair.second.pending_ascii<0)
        pair.second.stable_ascii=CreeLogicalAscii(pair.second.session_id);
    }
  } else {
    const auto target=ipc_id ? ipc_id : m_active_session;
    apply(target);
    if (opt=="ascii_mode") _SyncStableLanguage(target);
  }
  if (opt=="ascii_mode" && m_active_session &&
      (!ipc_id || ipc_id==m_active_session)) _UpdateUI(m_active_session);
}

void RimeWithCreeHandler::OnUpdateUI(std::function<void()> const& cb) {
  _UpdateUICallback = cb;
}

bool RimeWithCreeHandler::_IsDeployerRunning() {
  HANDLE hMutex = CreateMutex(NULL, TRUE, L"CreeIMEDeployerMutex");
  bool deployer_detected = hMutex && GetLastError() == ERROR_ALREADY_EXISTS;
  if (hMutex) {
    CloseHandle(hMutex);
  }
  return deployer_detected;
}

void RimeWithCreeHandler::_UpdateUI(CreeSessionId ipc_id) {
  cree_perf::Scope timing(cree_perf::ServerUI);
  CreePerfScope trace(L"server.candidate_ui");
  // if m_ui nullptr, _UpdateUI meaningless
  if (!m_ui)
    return;

  // UI::Update compares against its last rendered status. Mutating that
  // object before comparison used to leave the previous notification visible.
  Status cree_status = m_ui->status();
  cree_status.type = SCHEMA;
  Context cree_context;

  RimeSessionId session_id = to_session_id(ipc_id);
  bool is_tsf = _IsSessionTSF(session_id);

  if (ipc_id == 0)
    cree_status.disabled = m_disabled;

  _GetStatus(cree_status, ipc_id, cree_context);

  if (!is_tsf) {
    _GetContext(cree_context, session_id);
  }

  SessionStatus& session_status = get_session_status(ipc_id);
  if (session_id) m_ui->style()=session_status.style;
  if (rime_api->get_option(session_id, "inline_preedit"))
    session_status.style.client_caps |= INLINE_PREEDIT_CAPABLE;
  else
    session_status.style.client_caps &= ~INLINE_PREEDIT_CAPABLE;

  if (cree_status.composing && !is_tsf) {
    m_ui->Update(cree_context, cree_status);
    m_ui->Show();
  } else if (!_ShowMessage(cree_context, cree_status) && !is_tsf) {
    m_ui->Hide();
    m_ui->Update(cree_context, cree_status);
  }

  // Keep tray state current even when no candidate window is shown.
  m_ui->status()=cree_status;

  // Both AddSession and _GetStatus reach this refresh. A second delayed
  // thread could outlive CreeServerApp and dereference its tray callback.
  if (_UpdateUICallback) {
    cree_perf::Scope trayTime(cree_perf::Tray);
    _UpdateUICallback();
  }

  m_message_type.clear();
  m_message_value.clear();
  m_message_label.clear();
  m_option_name.clear();
}

void RimeWithCreeHandler::_LoadSchemaSpecificSettings(
    CreeSessionId ipc_id,
    const std::string& schema_id) {
  if (!m_ui)
    return;
  RimeConfig config;
  if (!rime_api->schema_open(schema_id.c_str(), &config))
    return;
  _UpdateShowNotifications(&config);
  m_ui->style() = m_base_style;
  _UpdateUIStyle(&config, m_ui, false);
  SessionStatus& session_status = get_session_status(ipc_id);
  session_status.style = m_ui->style();
  session_status.loaded_schema_id=schema_id;
  session_status.choice = {};
  Bool learning = True;
  rime_api->config_get_bool(&config,"translator/enable_user_dict",&learning);
  session_status.track_choices = session_status.tsf && schema_id=="wanxiang" && learning;
  session_status.__synced=false;
  UIStyle& style = session_status.style;
  // load schema color style config
  const int BUF_SIZE = 255;
  char buffer[BUF_SIZE + 1] = {0};
  const auto update_color_scheme = [&]() {
    std::string color_name(buffer);
    RimeConfigIterator preset = {0};
    if (rime_api->config_begin_map(
            &preset, &config, ("preset_color_schemes/" + color_name).c_str())) {
      _UpdateUIStyleColor(&config, style, color_name);
      rime_api->config_end(&preset);
    } else {
      RimeConfig creeconfig;
      if (rime_api->config_open("cree", &creeconfig)) {
        _UpdateUIStyleColor(&creeconfig, style, color_name);
        rime_api->config_close(&creeconfig);
      }
    }
  };
  const char* key =
      m_current_dark_mode ? "style/color_scheme_dark" : "style/color_scheme";
  if (rime_api->config_get_string(&config, key, buffer, BUF_SIZE))
    update_color_scheme();
  // App theme is resolved only on schema/session changes, not on each key.
  char app[256]{};
  if (rime_api->get_property(session_status.session_id,"client_app",app,sizeof(app)-1)) {
    RimeConfig wc={NULL};
    if (rime_api->config_open("cree",&wc)) {
      std::string path="app_options/"+std::string(app)+"/cree_theme";
      char theme[64]{};
      if (rime_api->config_get_string(&wc,path.c_str(),theme,sizeof(theme)-1)) {
        std::string name(theme);
        if (name=="cree_light"||name=="cree_dark"||name=="cree_custom")
          _UpdateUIStyleColor(&wc,style,name);
      }
      rime_api->config_close(&wc);
    }
  }
  // load schema icon start
  {
    const auto load_icon = [](RimeConfig& config, const char* key1,
                              const char* key2) {
      const auto user_dir = CreeUserDataPath();
      const auto shared_dir = CreeSharedDataPath();
      const int BUF_SIZE = 255;
      char buffer[BUF_SIZE + 1] = {0};
      if (rime_api->config_get_string(&config, key1, buffer, BUF_SIZE) ||
          (key2 != NULL &&
           rime_api->config_get_string(&config, key2, buffer, BUF_SIZE))) {
        auto resource = u8tow(buffer);
        if (fs::is_regular_file(user_dir / resource))
          return (user_dir / resource).wstring();
        else if (fs::is_regular_file(shared_dir / resource))
          return (shared_dir / resource).wstring();
      }
      return std::wstring();
    };
    style.current_zhung_icon =
        load_icon(config, "schema/icon", "schema/zhung_icon");
    style.current_ascii_icon = load_icon(config, "schema/ascii_icon", NULL);
    style.current_full_icon = load_icon(config, "schema/full_icon", NULL);
    style.current_half_icon = load_icon(config, "schema/half_icon", NULL);
  }
  // load schema icon end
  rime_api->config_close(&config);
}

void RimeWithCreeHandler::_LoadAppInlinePreeditSet(CreeSessionId ipc_id,
                                                     bool ignore_app_name) {
  SessionStatus& session_status = get_session_status(ipc_id);
  RimeSessionId session_id = session_status.session_id;
  char _app_name[256]{};
  rime_api->get_property(session_id, "client_app", _app_name,
                         sizeof(_app_name) - 1);
  std::string app_name(_app_name);
  // The same process can have multiple independent sessions. Never skip
  // another session's inline-preedit options based on a global app name.
  (void)ignore_app_name;
  m_last_app_name = app_name;
  bool inline_preedit = session_status.style.inline_preedit;
  bool found = false;
  if (!app_name.empty()) {
    auto it = m_app_options.find(app_name);
    if (it != m_app_options.end()) {
      AppOptions& options(m_app_options[it->first]);
      for (const auto& pair : options) {
        if (pair.first == "inline_preedit") {
          rime_api->set_option(session_id, pair.first.c_str(),
                               Bool(pair.second));
          session_status.style.inline_preedit = Bool(pair.second);
          found = true;
          break;
        }
      }
    }
  }
  if (!found) {
    session_status.style.inline_preedit = m_base_style.inline_preedit;
    // load from schema.
    RIME_STRUCT(RimeStatus, status);
    if (rime_api->get_status(session_id, &status)) {
      std::string schema_id = status.schema_id;
      RimeConfig config;
      if (rime_api->schema_open(schema_id.c_str(), &config)) {
        Bool value = False;
        if (rime_api->config_get_bool(&config, "style/inline_preedit",
                                      &value)) {
          session_status.style.inline_preedit = value;
        }
        rime_api->config_close(&config);
      }
      rime_api->free_status(&status);
    }
  }
  if (session_status.style.inline_preedit != inline_preedit) {
    session_status.__synced=false;
    _UpdateInlinePreeditStatus(ipc_id);
  }
}

bool RimeWithCreeHandler::_ShowMessage(Context& ctx, Status& status) {
  // show as auxiliary string
  std::wstring& tips(ctx.aux.str);
  bool show_icon = false;
  if (m_message_type == "deploy") {
    // Deployment feedback is shown in the settings app and tray tooltip only.
    // Never turn a candidate window into a desktop deployment notice.
    m_ui->Hide();
    m_ui->InvalidateInputPosition();
    return false;
  } else if (!add_session && !status.disabled && !status.composing &&
             status.ascii_mode!=m_ui->status().ascii_mode) {
    // Restoring ascii_punct/full_shape may emit the last option callback.
    // A language transition always takes precedence over that incidental tip.
    tips.clear();
    m_option_name="ascii_mode";
    show_icon=true;
    if (!m_show_notifications_time ||
        (!m_show_notifications.count("always") && !m_show_notifications.count("ascii_mode")))
      m_ui->Hide();
  } else if (m_message_type == "schema") {
    tips = /*L"【" + */ status.schema_name /* + L"】"*/;
  } else if (m_message_type == "option") {
    status.type = SCHEMA;
    if (m_message_value == "!ascii_mode") {
      show_icon = true;
    } else if (m_message_value == "ascii_mode") {
      show_icon = true;
    } else
      tips = u8tow(m_message_label);

    if (m_message_value == "full_shape" || m_message_value == "!full_shape")
      status.type = FULL_SHAPE;
  }
  if (tips.empty() && !show_icon)
    return m_ui->IsCountingDown();
  auto foption = m_show_notifications.find(m_option_name);
  auto falways = m_show_notifications.find("always");
  if ((!add_session && (foption != m_show_notifications.end() ||
                        falways != m_show_notifications.end())) ||
      m_message_type == "deploy") {
    m_ui->Update(ctx, status);
    if (m_show_notifications_time)
      m_ui->ShowWithTimeout(m_show_notifications_time);
    return true;
  } else {
    return m_ui->IsCountingDown();
  }
}
inline std::string _GetLabelText(const std::vector<Text>& labels,
                                 int id,
                                 const wchar_t* format) {
  wchar_t buffer[128];
  swprintf_s<128>(buffer, format, labels.at(id).str.c_str());
  return wtou8(std::wstring(buffer));
}

bool RimeWithCreeHandler::ResetLearning() {
  if (m_disabled) return false;
  HANDLE handle=CreateMutexW(nullptr,TRUE,L"CreeIMEDeployerMutex");
  const DWORD mutexError=GetLastError();
  if(!handle)return false;
  if(mutexError==ERROR_ALREADY_EXISTS){CloseHandle(handle);return false;}
  struct MutexGuard {HANDLE h;void release(){if(h){ReleaseMutex(h);CloseHandle(h);h=nullptr;}}~MutexGuard(){release();}} gate{handle};
  // Refuse while any live composition has uncommitted input.
  for (const auto& item:m_session_status_map)
    if (item.second.session_id && !CreeIdle(item.second.session_id)) return false;
  namespace fs=std::filesystem;
  const fs::path user=CreeUserDataPath();
  const DWORD rootAttr=GetFileAttributesW(user.c_str());
  if (rootAttr==INVALID_FILE_ATTRIBUTES || !(rootAttr&FILE_ATTRIBUTE_DIRECTORY) ||
      (rootAttr&FILE_ATTRIBUTE_REPARSE_POINT)) return false;
  std::vector<fs::path> sources;
  for(const wchar_t* name:{L"wanxiang.userdb",L"en.userdb",L"wanxiang_english.userdb",L"cree_expression.userdb",L"cree_name_frequency.userdb"}) {
    const auto path=user/name;
    const DWORD attr=GetFileAttributesW(path.c_str());
    if(attr==INVALID_FILE_ATTRIBUTES){
      const DWORD error=GetLastError();
      if(error==ERROR_FILE_NOT_FOUND || error==ERROR_PATH_NOT_FOUND)continue;
      return false;
    }
    if(!(attr&FILE_ATTRIBUTE_DIRECTORY) || (attr&FILE_ATTRIBUTE_REPARSE_POINT))return false;
    sources.push_back(path);
  }
  if(sources.empty()){cree_perf::clear_choices();return true;}
  const auto backup=user/(L"cree-learning-backup-"+std::to_wstring(GetCurrentProcessId())+L"-"+std::to_wstring(GetTickCount64()));
  if(!CreateDirectoryW(backup.c_str(),nullptr))return false;
  std::vector<fs::path> moved;
  moved.reserve(sources.size());
  bool ok=true;
  try{
    StartMaintenance(); // closes all Rime DB handles before any rename
    for(const auto& path:sources){
      const auto dest=backup/path.filename();
      if(!MoveFileExW(path.c_str(),dest.c_str(),MOVEFILE_WRITE_THROUGH)){ok=false;break;}
      moved.push_back(path);
    }
  }catch(...){ok=false;}
  if(!ok){
    for(auto it=moved.rbegin();it!=moved.rend();++it)
      if(!MoveFileExW((backup/it->filename()).c_str(),it->c_str(),MOVEFILE_WRITE_THROUGH))
        LOG(ERROR)<<"Cree learning rollback failed; original DB retained in learning backup";
  }
  gate.release();
  try{EndMaintenance(ok?1:2);}catch(...){return false;}
  if(ok && !m_disabled) cree_perf::clear_choices();
  return ok&&!m_disabled;
}

void RimeWithCreeHandler::ApplyCandidateRules(RimeSessionId id) {
  if (!id || !rime_api->find_session(id)) return;
  rime_api->set_property(id,"cree_rules_data",m_rules.data().c_str());
  rime_api->set_property(id,"cree_rules_version",std::to_string(m_ruleVersion).c_str());
}

bool RimeWithCreeHandler::CandidateRule(DWORD ipc,DWORD action,
                                          const std::wstring& body,EatLine eat) {
  if (m_disabled || body.size()>1024) return false;
  std::string code,word,op;
  auto id=to_session_id(ipc);
  if (!ipc) {
    if (action) return false;
    cree_rules::Table change;
    if (!cree_rules::decode(wtou8(body)+"\n",change) || change.size()!=1) return false;
    code=change.begin()->first.first;
    word=change.begin()->first.second;
    op=change.begin()->second;
  } else {
    if (m_active_session!=ipc || !OwnsSession(ipc) || !id || CreeLogicalAscii(id)) return false;
    char schema[64]{};
    if (!rime_api->get_current_schema(id,schema,sizeof(schema)) || strcmp(schema,"wanxiang")) return false;
    const auto raw=rime_api->get_input(id);
    if (!raw || !*raw) return false;
    code=raw;
    const auto index=HIWORD(action);
    const auto command=LOWORD(action);
    RIME_STRUCT(RimeContext,ctx);
    if (!rime_api->get_context(id,&ctx)) return false;
    const auto& menu=ctx.menu;
    if (index<menu.num_candidates && menu.candidates[index].text &&
        body==std::to_wstring(menu.page_no)+L"\t"+u8tow(menu.candidates[index].text))
      word=menu.candidates[index].text;
    rime_api->free_context(&ctx);
    if (word.empty()) return false;
    if (command==5) {
      // The live Rime page, index, owner and candidate text were checked
      // above. Do not commit, hide or mutate selection when creating a draft.
      if (!CreeNameEligible(u8tow(word)) || !CreeOpenNameDraft(word)) return false;
      _Respond(ipc,eat,false);
      return true;
    }
    if (command==4) {
      if (!RIME_API_AVAILABLE(rime_api,delete_candidate_on_current_page) ||
          !rime_api->delete_candidate_on_current_page(id,index)) return false;
      rime_api->set_property(id,"cree_recent_reset",std::to_string(GetTickCount64()).c_str());
      _Respond(ipc,eat);
      _UpdateUI(ipc);
      return true;
    }
    op=command==1?"top":command==2?"down":command==3?"hide":"";
    while (!word.empty() && word.back()==' ') word.pop_back();
  }
  if (!m_rules.edit(code,word,op)) return false;
  ++m_ruleVersion;
  for (const auto& it:m_session_status_map) ApplyCandidateRules(it.second.session_id);
  if(m_spare) ApplyCandidateRules(m_spare);
  if (ipc) {
    // Rebuild the active menu without a synthetic key, commit or schema switch.
    rime_api->set_option(id,"_cree_reorder",!rime_api->get_option(id,"_cree_reorder"));
    _Respond(ipc,eat);
    _UpdateUI(ipc);
  }
  return true;
}

bool RimeWithCreeHandler::QueryCandidates(const std::wstring& code, EatLine eat) {
  if (m_disabled || !eat || code.empty() || code.size()>64 ||
      !RIME_API_AVAILABLE(rime_api,set_input) ||
      !RIME_API_AVAILABLE(rime_api,candidate_list_begin) ||
      !RIME_API_AVAILABLE(rime_api,candidate_list_next) ||
      !RIME_API_AVAILABLE(rime_api,candidate_list_end)) return false;
  for (wchar_t c:code) if(c<L'a'||c>L'z') return false;
  // This query never invokes AddSession, ProcessKeyEvent, _Respond, _UpdateUI
  // or any commit/selection operation; active TSF/IME state remains untouched.
  struct Quiet { bool previous; Quiet():previous(cree_candidate_query){cree_candidate_query=true;}
    ~Quiet(){cree_candidate_query=previous;} } quiet;
  const RimeSessionId id=rime_api->create_session();
  if (!id) return false;
  struct SessionGuard { RimeSessionId id; ~SessionGuard(){rime_api->clear_composition(id);rime_api->destroy_session(id);} } session{id};
  if (!rime_api->select_schema(id,"wanxiang")) return false;
  rime_api->set_option(id,"ascii_mode",False);
  rime_api->set_property(id,"client_app","cree-candidate-preview");
  rime_api->set_property(id,"client_type","preview");
  ApplyCandidateRules(id);
  const std::string input=wtou8(code);
  if (!rime_api->set_input(id,input.c_str())) return false;
  std::wstring result=L"creeq1\n";
  RimeCandidateListIterator iter{};
  if (rime_api->candidate_list_begin(id,&iter)) {
    struct IteratorGuard { RimeCandidateListIterator* p; ~IteratorGuard(){rime_api->candidate_list_end(p);} } guard{&iter};
    const wchar_t hex[]=L"0123456789abcdef";
    for (unsigned i=0;i<48 && rime_api->candidate_list_next(&iter);++i) {
      const char* p=iter.candidate.text;
      if(!p) continue;
      const size_t len=strnlen_s(p,513);
      if(!len||len>512)continue;
      // Bound total response to well below the 64KiB pipe payload.
      if(result.size()+2*len+1>12000)break;
      for(size_t j=0;j<len;++j){
        const unsigned char b=static_cast<unsigned char>(p[j]);
        result.push_back(hex[b>>4]);result.push_back(hex[b&15]);
      }
      result.push_back(L'\n');
    }
  }
  return eat(result);
}

bool RimeWithCreeHandler::QueryStatus(DWORD ipc_id, EatLine eat) {
  return FindSession(ipc_id) && _Respond(ipc_id, eat, false);
}
bool RimeWithCreeHandler::_Respond(CreeSessionId ipc_id, EatLine eat, bool takeCommit,
                                      const std::string& literalCommit) {
  CreePerfScope trace(L"server.response");
  cree_window_trace::DurationScope phase(cree_window_trace::ServerResponse);
  std::set<std::string> actions;
  std::list<std::string> messages;

  SessionStatus& session_status = get_session_status(ipc_id);
  RimeSessionId session_id = session_status.session_id;
  std::string committed;
  RIME_STRUCT(RimeCommit, commit);
  if (takeCommit && rime_api->get_commit(session_id, &commit)) {
    actions.insert("commit");

    if (commit.text) committed=commit.text;
    rime_api->free_commit(&commit);
    if (session_status.temporary.active() && session_status.pending_ascii<0 && CreeIdle(session_id)) {
      session_status.pending_ascii=session_status.temporary.origin;
      session_status.temporary.reset();
    }
  }

  if (takeCommit) {
    const auto rank=session_status.choice.finish(!committed.empty() && literalCommit.empty());
    if (rank!=CreeChoice::None)
      cree_perf::add(static_cast<cree_perf::Counter>(cree_perf::ChoiceFirst+rank-1));
    committed+=literalCommit;
    if (!committed.empty()) {
      actions.insert("commit");
      messages.push_back(std::string("commit=")+escape_string<char>(committed)+'\n');
    }
  }
  // Consume committed text before selecting another schema (which may reset composition).
  if (takeCommit) {
    PrepareSwitch(ipc_id,session_status);
    CreeReconcileLanguage(session_status);
    session_id=session_status.session_id;
    _SyncStableLanguage(ipc_id);
  }
  bool is_composing = false;
  RIME_STRUCT(RimeStatus, status);
  if (rime_api->get_status(session_id, &status)) {
    is_composing = !!status.is_composing;
    status.is_ascii_mode = CreeLogicalAscii(session_id);
    actions.insert("status");
    messages.push_back(std::string("status.ascii_mode=") +
                       std::to_string(status.is_ascii_mode) + '\n');
    messages.push_back(std::string("status.composing=") +
                       std::to_string(status.is_composing) + '\n');
    messages.push_back(std::string("status.disabled=") +
                       std::to_string(status.is_disabled) + '\n');
    messages.push_back(std::string("status.full_shape=") +
                       std::to_string(status.is_full_shape) + '\n');
    messages.push_back(std::string("status.schema_id=") +
                       std::string(status.schema_id) + '\n');
    // Refresh the per-session style before the response, not one key later.
    // The status-only query must not mutate configuration or consume text.
    if (takeCommit && status.schema_id && std::string(status.schema_id)!=".default" &&
        session_status.loaded_schema_id!=status.schema_id) {
      _LoadSchemaSpecificSettings(ipc_id,status.schema_id);
      _LoadAppInlinePreeditSet(ipc_id,true);
      _UpdateInlinePreeditStatus(ipc_id);
    }
    if (takeCommit) session_status.status = status;
    rime_api->free_status(&status);
  } else if (!takeCommit) return false;

  RIME_STRUCT(RimeContext, ctx);
  if (takeCommit && rime_api->get_context(session_id, &ctx)) {
    if (is_composing) {
      actions.insert("ctx");
      switch (session_status.style.preedit_type) {
        case UIStyle::PREVIEW:
          if (ctx.commit_text_preview != NULL) {
            std::string first = ctx.commit_text_preview;
            messages.push_back(std::string("ctx.preedit=") +
                               escape_string<char>(first) + '\n');
            messages.push_back(
                std::string("ctx.preedit.cursor=") +
                std::to_string(utf8towcslen(first.c_str(), 0)) + ',' +
                std::to_string(utf8towcslen(first.c_str(), (int)first.size())) +
                ',' +
                std::to_string(utf8towcslen(first.c_str(), (int)first.size())) +
                '\n');
            break;
          }
          // no preview, fall back to composition
        case UIStyle::COMPOSITION:
          messages.push_back(std::string("ctx.preedit=") +
                             escape_string<char>(ctx.composition.preedit) +
                             '\n');
          if (ctx.composition.sel_start <= ctx.composition.sel_end) {
            messages.push_back(
                std::string("ctx.preedit.cursor=") +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.sel_start)) +
                ',' +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.sel_end)) +
                ',' +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.cursor_pos)) +
                '\n');
          }
          break;
        case UIStyle::PREVIEW_ALL:
          CandidateInfo cinfo;
          _GetCandidateInfo(cinfo, ctx);
          std::string topush = std::string("ctx.preedit=") +
                               escape_string<char>(ctx.composition.preedit) +
                               "  [";
          for (auto i = 0; i < ctx.menu.num_candidates; i++) {
            std::string label =
                session_status.style.label_font_point > 0
                    ? _GetLabelText(
                          cinfo.labels, i,
                          session_status.style.label_text_format.c_str())
                    : "";
            std::string comment = session_status.style.comment_font_point > 0
                                      ? wtou8(cinfo.comments.at(i).str)
                                      : "";
            std::string mark_text = session_status.style.mark_text.empty()
                                        ? "*"
                                        : wtou8(session_status.style.mark_text);
            std::string prefix =
                (i != ctx.menu.highlighted_candidate_index) ? "" : mark_text;
            topush += " " + prefix + escape_string(label) +
                      escape_string<char>(ctx.menu.candidates[i].text) + " " +
                      escape_string(comment);
          }
          messages.push_back(topush + " ]\n");
          if (ctx.composition.sel_start <= ctx.composition.sel_end) {
            messages.push_back(
                std::string("ctx.preedit.cursor=") +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.sel_start)) +
                ',' +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.sel_end)) +
                ',' +
                std::to_string(utf8towcslen(ctx.composition.preedit,
                                            ctx.composition.cursor_pos)) +
                '\n');
          }
          break;
      }
    }
    if (ctx.menu.num_candidates) {
      if (is_composing && session_status.track_choices && !session_status.status.is_ascii_mode)
        session_status.choice.menu(ctx.menu.page_no,ctx.menu.num_candidates,
                                   ctx.menu.highlighted_candidate_index,ctx.menu.select_keys);
      CandidateInfo cinfo;
      std::wstringstream ss;
      boost::archive::text_woarchive oa(ss);
      _GetCandidateInfo(cinfo, ctx);

      oa << cinfo;

      messages.push_back(std::string("ctx.cand=") + wtou8(ss.str()) + '\n');
    }
    rime_api->free_context(&ctx);
  }

  // configuration information
  actions.insert("config");
  messages.push_back(std::string("config.inline_preedit=") +
                     std::to_string((int)session_status.style.inline_preedit) +
                     '\n');

  // style
  if (!session_status.__synced) {
    std::wstringstream ss;
    boost::archive::text_woarchive oa(ss);
    oa << session_status.style;

    actions.insert("style");
    messages.push_back(std::string("style=") + wtou8(ss.str().c_str()) + '\n');
    session_status.__synced = true;
  }

  // summarize

  if (actions.empty()) {
    messages.insert(messages.begin(), std::string("action=noop\n"));
  } else {
    std::string actionList(join(actions, ","));
    messages.insert(messages.begin(),
                    std::string("action=") + actionList + '\n');
  }

  messages.push_back(std::string(".\n"));

  return std::all_of(messages.begin(), messages.end(),
                     [&eat](std::string& msg) {
                       auto wmsg = u8tow(msg);
                       return eat(wmsg);
                     });
}

static inline COLORREF blend_colors(COLORREF fcolor, COLORREF bcolor) {
  // 提取各通道的值
  BYTE fA = (fcolor >> 24) & 0xFF;  // 获取前景的 alpha 通道
  BYTE fB = (fcolor >> 16) & 0xFF;  // 获取前景的 blue 通道
  BYTE fG = (fcolor >> 8) & 0xFF;   // 获取前景的 green 通道
  BYTE fR = fcolor & 0xFF;          // 获取前景的 red 通道
  BYTE bA = (bcolor >> 24) & 0xFF;  // 获取背景的 alpha 通道
  BYTE bB = (bcolor >> 16) & 0xFF;  // 获取背景的 blue 通道
  BYTE bG = (bcolor >> 8) & 0xFF;   // 获取背景的 green 通道
  BYTE bR = bcolor & 0xFF;          // 获取背景的 red 通道
  // 将 alpha 通道转换为 [0, 1] 的浮动值
  float fAlpha = fA / 255.0f;
  float bAlpha = bA / 255.0f;
  // 计算每个通道的加权平均值
  float retAlpha = fAlpha + (1 - fAlpha) * bAlpha;
  // 混合红、绿、蓝通道
  BYTE retR = (BYTE)((fR * fAlpha + bR * bAlpha * (1 - fAlpha)) / retAlpha);
  BYTE retG = (BYTE)((fG * fAlpha + bG * bAlpha * (1 - fAlpha)) / retAlpha);
  BYTE retB = (BYTE)((fB * fAlpha + bB * bAlpha * (1 - fAlpha)) / retAlpha);
  // 返回合成后的颜色
  return (BYTE)(retAlpha * 255) << 24 | retB << 16 | retG << 8 | retR;
}
// parse color value, with fallback value
static Bool _RimeGetColor(RimeConfig* config,
                          const std::string key,
                          int& value,
                          const ColorFormat& fmt,
                          const unsigned int& fallback) {
  RimeApi* rime_api = rime_get_api();
  char color[256] = {0};
  if (!rime_api->config_get_string(config, key.c_str(), color, 256)) {
    value = fallback;
    return False;
  }
  const auto color_str = std::string(color);
  const auto make_opaque = [&](int& value) {
    value = (fmt != COLOR_RGBA) ? (value | 0xff000000)
                                : ((value << 8) | 0x000000ff);
  };
  const auto ConvertColorToAbgr = [](int color, ColorFormat fmt = COLOR_ABGR) {
    if (fmt == COLOR_ABGR)
      return color & 0xffffffff;
    else if (fmt == COLOR_ARGB)
      return ARGB2ABGR(color) & 0xffffffff;
    else
      return RGBA2ABGR(color) & 0xffffffff;
  };
  if (std::regex_match(color_str, HEX_REGEX)) {
    auto tmp = std::regex_replace(color_str, TRIMHEAD_REGEX, "").substr(0, 8);
    switch (tmp.length()) {
      case 6:  // color code without alpha, xxyyzz add alpha ff
        value = std::stoul(tmp, 0, 16);
        make_opaque(value);
        break;
      case 3:  // color hex code xyz => xxyyzz and alpha ff
        tmp = std::string(2, tmp[0]) + std::string(2, tmp[1]) +
              std::string(2, tmp[2]);
        value = std::stoul(tmp, 0, 16);
        make_opaque(value);
        break;
      case 4:  // color hex code vxyz => vvxxyyzz
        tmp = std::string(2, tmp[0]) + std::string(2, tmp[1]) +
              std::string(2, tmp[2]) + std::string(2, tmp[3]);
        value = std::stoul(tmp, 0, 16);
        break;
      case 7:
      case 8:  // color code with alpha
        value = std::stoul(tmp, 0, 16);
        break;
      default:  // invalid length
        value = fallback;
        return False;
    }
  } else {
    int tmp = 0;
    if (!rime_api->config_get_int(config, key.c_str(), &tmp)) {
      value = fallback;
      return False;
    } else
      value = tmp;
    make_opaque(value);
  }
  value = ConvertColorToAbgr(value, fmt);
  return True;
}
// parset bool type configuration to T type value trueValue / falseValue
template <typename T>
void _RimeGetBool(RimeConfig* config,
                  const char* key,
                  bool cond,
                  T& value,
                  const T& trueValue = true,
                  const T& falseValue = false) {
  RimeApi* rime_api = rime_get_api();
  Bool tempb = False;
  if (rime_api->config_get_bool(config, key, &tempb) || cond)
    value = (!!tempb) ? trueValue : falseValue;
}
//	parse string option to T type value, with fallback
template <typename T>
void _RimeParseStringOptWithFallback(RimeConfig* config,
                                     const std::string& key,
                                     T& value,
                                     const std::map<std::string, T>& amap,
                                     const T& fallback) {
  RimeApi* rime_api = rime_get_api();
  char str_buff[256] = {0};
  if (rime_api->config_get_string(config, key.c_str(), str_buff, 255)) {
    auto it = amap.find(std::string(str_buff));
    value = (it != amap.end()) ? it->second : fallback;
  } else
    value = fallback;
}

template <typename T>
void _RimeGetIntStr(RimeConfig* config,
                    const char* key,
                    T& value,
                    const char* fb_key = nullptr,
                    const void* fb_value = nullptr,
                    const std::function<void(T&)>& func = nullptr) {
  RimeApi* rime_api = rime_get_api();
  if constexpr (std::is_same<T, int>::value) {
    if (!rime_api->config_get_int(config, key, &value) && fb_key != 0)
      rime_api->config_get_int(config, fb_key, &value);
  } else if constexpr (std::is_same<T, std::wstring>::value) {
    const int BUF_SIZE = 2047;
    char buffer[BUF_SIZE + 1] = {0};
    if (rime_api->config_get_string(config, key, buffer, BUF_SIZE) ||
        rime_api->config_get_string(config, fb_key, buffer, BUF_SIZE)) {
      value = u8tow(buffer);
    } else if (fb_value) {
      value = *(T*)fb_value;
    }
  }
  if (func)
    func(value);
}

void RimeWithCreeHandler::_UpdateShowNotifications(RimeConfig* config,
                                                     bool initialize) {
  Bool show_notifications = true;
  RimeConfigIterator iter;
  if (initialize)
    m_show_notifications_base.clear();
  m_show_notifications.clear();

  if (rime_api->config_get_bool(config, "show_notifications",
                                &show_notifications)) {
    // config read as bool, for gloal all on or off
    if (show_notifications)
      m_show_notifications["always"] = true;
    if (initialize)
      m_show_notifications_base = m_show_notifications;
  } else if (rime_api->config_begin_list(&iter, config, "show_notifications")) {
    // config read as list, list item should be option name in schema
    // or key word 'schema' for schema switching tip
    while (rime_api->config_next(&iter)) {
      char buffer[256] = {0};
      if (rime_api->config_get_string(config, iter.path, buffer, 256))
        m_show_notifications[std::string(buffer)] = true;
    }
    if (initialize)
      m_show_notifications_base = m_show_notifications;
    rime_api->config_end(&iter);
  } else {
    // not configured, or incorrect type
    if (initialize)
      m_show_notifications_base["always"] = true;
    m_show_notifications = m_show_notifications_base;
  }
}

// update ui's style parameters, ui has been check before referenced
static void _UpdateUIStyle(RimeConfig* config, UI* ui, bool initialize) {
  UIStyle& style(ui->style());
  const std::function<void(std::wstring&)> rmspace = [](std::wstring& str) {
    str = std::regex_replace(str, std::wregex(L"\\s*(,|:|^|$)\\s*"), L"$1");
  };
  const std::function<void(int&)> _abs = [](int& value) { value = abs(value); };
  // get font faces
  _RimeGetIntStr(config, "style/font_face", style.font_face, 0, 0, rmspace);
  std::wstring* const pFallbackFontFace = initialize ? &style.font_face : NULL;
  _RimeGetIntStr(config, "style/label_font_face", style.label_font_face, 0,
                 pFallbackFontFace, rmspace);
  _RimeGetIntStr(config, "style/comment_font_face", style.comment_font_face, 0,
                 pFallbackFontFace, rmspace);
  // able to set label font/comment font empty, force fallback to font face.
  if (style.label_font_face.empty())
    style.label_font_face = style.font_face;
  if (style.comment_font_face.empty())
    style.comment_font_face = style.font_face;
  // get font points
  _RimeGetIntStr(config, "style/font_point", style.font_point);
  if (style.font_point <= 0)
    style.font_point = 12;
  _RimeGetIntStr(config, "style/label_font_point", style.label_font_point,
                 "style/font_point", 0, _abs);
  _RimeGetIntStr(config, "style/comment_font_point", style.comment_font_point,
                 "style/font_point", 0, _abs);
  _RimeGetIntStr(config, "style/candidate_abbreviate_length",
                 style.candidate_abbreviate_length, 0, 0, _abs);
  _RimeGetBool(config, "style/inline_preedit", initialize,
               style.inline_preedit);
  _RimeGetBool(config, "style/vertical_auto_reverse", initialize,
               style.vertical_auto_reverse);
  const std::map<std::string, UIStyle::PreeditType> _preeditMap = {
      {std::string("composition"), UIStyle::COMPOSITION},
      {std::string("preview"), UIStyle::PREVIEW},
      {std::string("preview_all"), UIStyle::PREVIEW_ALL}};
  _RimeParseStringOptWithFallback(config, "style/preedit_type",
                                  style.preedit_type, _preeditMap,
                                  style.preedit_type);
  const std::map<std::string, UIStyle::AntiAliasMode> _aliasModeMap = {
      {std::string("force_dword"), UIStyle::FORCE_DWORD},
      {std::string("cleartype"), UIStyle::CLEARTYPE},
      {std::string("grayscale"), UIStyle::GRAYSCALE},
      {std::string("aliased"), UIStyle::ALIASED},
      {std::string("default"), UIStyle::DEFAULT}};
  _RimeParseStringOptWithFallback(config, "style/antialias_mode",
                                  style.antialias_mode, _aliasModeMap,
                                  style.antialias_mode);
  const std::map<std::string, UIStyle::HoverType> _hoverTypeMap = {
      {std::string("none"), UIStyle::HoverType::NONE},
      {std::string("semi_hilite"), UIStyle::HoverType::SEMI_HILITE},
      {std::string("hilite"), UIStyle::HoverType::HILITE}};
  _RimeParseStringOptWithFallback(config, "style/hover_type", style.hover_type,
                                  _hoverTypeMap, style.hover_type);
  const std::map<std::string, UIStyle::LayoutAlignType> _alignType = {
      {std::string("top"), UIStyle::ALIGN_TOP},
      {std::string("center"), UIStyle::ALIGN_CENTER},
      {std::string("bottom"), UIStyle::ALIGN_BOTTOM}};
  _RimeParseStringOptWithFallback(config, "style/layout/align_type",
                                  style.align_type, _alignType,
                                  style.align_type);
  _RimeGetBool(config, "style/display_tray_icon", initialize,
               style.display_tray_icon);
  _RimeGetBool(config, "style/ascii_tip_follow_cursor", initialize,
               style.ascii_tip_follow_cursor);
  _RimeGetBool(config, "style/horizontal", initialize, style.layout_type,
               UIStyle::LAYOUT_HORIZONTAL, UIStyle::LAYOUT_VERTICAL);
  _RimeGetBool(config, "style/paging_on_scroll", initialize,
               style.paging_on_scroll);
  _RimeGetBool(config, "style/click_to_capture", initialize,
               style.click_to_capture, true, false);
  _RimeGetBool(config, "style/fullscreen", false, style.layout_type,
               ((style.layout_type == UIStyle::LAYOUT_HORIZONTAL)
                    ? UIStyle::LAYOUT_HORIZONTAL_FULLSCREEN
                    : UIStyle::LAYOUT_VERTICAL_FULLSCREEN),
               style.layout_type);
  _RimeGetBool(config, "style/vertical_text", false, style.layout_type,
               UIStyle::LAYOUT_VERTICAL_TEXT, style.layout_type);
  _RimeGetBool(config, "style/vertical_text_left_to_right", false,
               style.vertical_text_left_to_right);
  _RimeGetBool(config, "style/vertical_text_with_wrap", false,
               style.vertical_text_with_wrap);
  const std::map<std::string, bool> _text_orientation = {
      {std::string("horizontal"), false}, {std::string("vertical"), true}};
  bool _text_orientation_bool = false;
  _RimeParseStringOptWithFallback(config, "style/text_orientation",
                                  _text_orientation_bool, _text_orientation,
                                  _text_orientation_bool);
  if (_text_orientation_bool)
    style.layout_type = UIStyle::LAYOUT_VERTICAL_TEXT;
  _RimeGetIntStr(config, "style/label_format", style.label_text_format);
  _RimeGetIntStr(config, "style/mark_text", style.mark_text);
  _RimeGetIntStr(config, "style/layout/baseline", style.baseline, 0, 0, _abs);
  _RimeGetIntStr(config, "style/layout/linespacing", style.linespacing, 0, 0,
                 _abs);
  _RimeGetIntStr(config, "style/layout/min_width", style.min_width, 0, 0, _abs);
  _RimeGetIntStr(config, "style/layout/max_width", style.max_width, 0, 0, _abs);
  _RimeGetIntStr(config, "style/layout/min_height", style.min_height, 0, 0,
                 _abs);
  _RimeGetIntStr(config, "style/layout/max_height", style.max_height, 0, 0,
                 _abs);
  // layout (alternative to style/horizontal)
  const std::map<std::string, UIStyle::LayoutType> _layoutMap = {
      {std::string("vertical"), UIStyle::LAYOUT_VERTICAL},
      {std::string("horizontal"), UIStyle::LAYOUT_HORIZONTAL},
      {std::string("vertical_text"), UIStyle::LAYOUT_VERTICAL_TEXT},
      {std::string("vertical+fullscreen"), UIStyle::LAYOUT_VERTICAL_FULLSCREEN},
      {std::string("horizontal+fullscreen"),
       UIStyle::LAYOUT_HORIZONTAL_FULLSCREEN}};
  _RimeParseStringOptWithFallback(config, "style/layout/type",
                                  style.layout_type, _layoutMap,
                                  style.layout_type);
  // disable max_width when full screen
  if (style.layout_type == UIStyle::LAYOUT_HORIZONTAL_FULLSCREEN ||
      style.layout_type == UIStyle::LAYOUT_VERTICAL_FULLSCREEN) {
    style.max_width = 0;
    style.inline_preedit = false;
  }
  _RimeGetIntStr(config, "style/layout/border", style.border,
                 "style/layout/border_width", 0, _abs);
  _RimeGetIntStr(config, "style/layout/margin_x", style.margin_x);
  _RimeGetIntStr(config, "style/layout/margin_y", style.margin_y);
  _RimeGetIntStr(config, "style/layout/spacing", style.spacing, 0, 0, _abs);
  _RimeGetIntStr(config, "style/layout/candidate_spacing",
                 style.candidate_spacing, 0, 0, _abs);
  _RimeGetIntStr(config, "style/layout/hilite_spacing", style.hilite_spacing, 0,
                 0, _abs);
  _RimeGetIntStr(config, "style/layout/hilite_padding_x",
                 style.hilite_padding_x, "style/layout/hilite_padding", 0,
                 _abs);
  _RimeGetIntStr(config, "style/layout/hilite_padding_y",
                 style.hilite_padding_y, "style/layout/hilite_padding", 0,
                 _abs);
  _RimeGetIntStr(config, "style/layout/shadow_radius", style.shadow_radius, 0,
                 0, _abs);
  // disable shadow for fullscreen layout
  style.shadow_radius *=
      (!(style.layout_type == UIStyle::LAYOUT_HORIZONTAL_FULLSCREEN ||
         style.layout_type == UIStyle::LAYOUT_VERTICAL_FULLSCREEN));
  _RimeGetIntStr(config, "style/layout/shadow_offset_x", style.shadow_offset_x);
  _RimeGetIntStr(config, "style/layout/shadow_offset_y", style.shadow_offset_y);
  // round_corner as alias of hilited_corner_radius
  _RimeGetIntStr(config, "style/layout/hilited_corner_radius",
                 style.round_corner, "style/layout/round_corner", 0, _abs);
  // corner_radius not set, fallback to round_corner
  _RimeGetIntStr(config, "style/layout/corner_radius", style.round_corner_ex,
                 "style/layout/round_corner", 0, _abs);
  // fix padding and spacing settings
  if (style.layout_type != UIStyle::LAYOUT_VERTICAL_TEXT) {
    // hilite_padding vs spacing
    // if hilite_padding over spacing, increase spacing
    style.spacing = max(style.spacing, style.hilite_padding_y * 2);
    // hilite_padding vs candidate_spacing
    if (style.layout_type == UIStyle::LAYOUT_VERTICAL_FULLSCREEN ||
        style.layout_type == UIStyle::LAYOUT_VERTICAL) {
      // vertical, if hilite_padding_y over candidate spacing,
      // increase candidate spacing
      style.candidate_spacing =
          max(style.candidate_spacing, style.hilite_padding_y * 2);
    } else {
      // horizontal, if hilite_padding_x over candidate
      // spacing, increase candidate spacing
      style.candidate_spacing =
          max(style.candidate_spacing, style.hilite_padding_x * 2);
    }
    // hilite_padding_x vs hilite_spacing
    if (!style.inline_preedit)
      style.hilite_spacing = max(style.hilite_spacing, style.hilite_padding_x);
  } else  // LAYOUT_VERTICAL_TEXT
  {
    // hilite_padding_x vs spacing
    // if hilite_padding over spacing, increase spacing
    style.spacing = max(style.spacing, style.hilite_padding_x * 2);
    // hilite_padding vs candidate_spacing
    // if hilite_padding_x over candidate
    // spacing, increase candidate spacing
    style.candidate_spacing =
        max(style.candidate_spacing, style.hilite_padding_x * 2);
    // vertical_text_with_wrap and hilite_padding_y over candidate_spacing
    if (style.vertical_text_with_wrap)
      style.candidate_spacing =
          max(style.candidate_spacing, style.hilite_padding_y * 2);
    // hilite_padding_y vs hilite_spacing
    if (!style.inline_preedit)
      style.hilite_spacing = max(style.hilite_spacing, style.hilite_padding_y);
  }
  // fix padding and margin settings
  int scale = style.margin_x < 0 ? -1 : 1;
  style.margin_x = scale * max(style.hilite_padding_x, abs(style.margin_x));
  scale = style.margin_y < 0 ? -1 : 1;
  style.margin_y = scale * max(style.hilite_padding_y, abs(style.margin_y));
  // get enhanced_position
  _RimeGetBool(config, "style/enhanced_position", initialize,
               style.enhanced_position, true, false);
  // get color scheme
  const int BUF_SIZE = 255;
  char buffer[BUF_SIZE + 1] = {0};
  if (initialize && rime_api->config_get_string(config, "style/color_scheme",
                                                buffer, BUF_SIZE))
    _UpdateUIStyleColor(config, style);
}
// load color configs to style, by "style/color_scheme" or specific scheme name
// "color" which is default empty
static bool _UpdateUIStyleColor(RimeConfig* config,
                                UIStyle& style,
                                std::string color) {
  const int BUF_SIZE = 255;
  char buffer[BUF_SIZE + 1] = {0};
  std::string color_mark = "style/color_scheme";
  // color scheme
  if (rime_api->config_get_string(config, color_mark.c_str(), buffer,
                                  BUF_SIZE) ||
      !color.empty()) {
    std::string prefix("preset_color_schemes/");
    prefix += (color.empty()) ? buffer : color;
    // define color format, default abgr if not set
    ColorFormat fmt = COLOR_ABGR;
    const std::map<std::string, ColorFormat> _colorFmt = {
        {std::string("argb"), COLOR_ARGB},
        {std::string("rgba"), COLOR_RGBA},
        {std::string("abgr"), COLOR_ABGR}};
    _RimeParseStringOptWithFallback(config, (prefix + "/color_format"), fmt,
                                    _colorFmt, COLOR_ABGR);
#define COLOR(key, value, fallback) \
  _RimeGetColor(config, (prefix + "/" + key), value, fmt, fallback)
    COLOR("back_color", style.back_color, 0xffffffff);
    COLOR("shadow_color", style.shadow_color, 0);
    COLOR("prevpage_color", style.prevpage_color, 0);
    COLOR("nextpage_color", style.nextpage_color, 0);
    COLOR("text_color", style.text_color, 0xff000000);
    COLOR("candidate_text_color", style.candidate_text_color, style.text_color);
    COLOR("candidate_back_color", style.candidate_back_color, 0);
    COLOR("border_color", style.border_color, style.text_color);
    COLOR("hilited_text_color", style.hilited_text_color, style.text_color);
    COLOR("hilited_back_color", style.hilited_back_color, style.back_color);
    COLOR("hilited_candidate_text_color", style.hilited_candidate_text_color,
          style.hilited_text_color);
    COLOR("hilited_candidate_back_color", style.hilited_candidate_back_color,
          style.hilited_back_color);
    COLOR("hilited_candidate_shadow_color",
          style.hilited_candidate_shadow_color, 0);
    COLOR("hilited_shadow_color", style.hilited_shadow_color, 0);
    COLOR("candidate_shadow_color", style.candidate_shadow_color, 0);
    COLOR("candidate_border_color", style.candidate_border_color, 0);
    COLOR("hilited_candidate_border_color",
          style.hilited_candidate_border_color, 0);
    COLOR("label_color", style.label_text_color,
          blend_colors(style.candidate_text_color, style.candidate_back_color));
    COLOR("hilited_label_color", style.hilited_label_text_color,
          blend_colors(style.hilited_candidate_text_color,
                       style.hilited_candidate_back_color));
    COLOR("comment_text_color", style.comment_text_color,
          style.label_text_color);
    COLOR("hilited_comment_text_color", style.hilited_comment_text_color,
          style.hilited_label_text_color);
    COLOR("hilited_mark_color", style.hilited_mark_color, 0);
#undef COLOR
    return true;
  }
  return false;
}

static void _LoadAppOptions(RimeConfig* config,
                            AppOptionsByAppName& app_options) {
  app_options.clear();
  RimeConfigIterator app_iter;
  RimeConfigIterator option_iter;
  rime_api->config_begin_map(&app_iter, config, "app_options");
  while (rime_api->config_next(&app_iter)) {
    AppOptions& options(app_options[app_iter.key]);
    rime_api->config_begin_map(&option_iter, config, app_iter.path);
    while (rime_api->config_next(&option_iter)) {
      Bool value = False;
      if (rime_api->config_get_bool(config, option_iter.path, &value)) {
        options[option_iter.key] = !!value;
      }
    }
    rime_api->config_end(&option_iter);
  }
  rime_api->config_end(&app_iter);
}

void RimeWithCreeHandler::_GetStatus(Status& stat,
                                       CreeSessionId ipc_id,
                                       Context& ctx) {
  SessionStatus& session_status = get_session_status(ipc_id);
  RimeSessionId session_id = session_status.session_id;
  RIME_STRUCT(RimeStatus, status);
  if (rime_api->get_status(session_id, &status)) {
    std::string schema_id = "";
    if (status.schema_id)
      schema_id = status.schema_id;
    stat.schema_name = u8tow(status.schema_name);
    stat.schema_id = u8tow(status.schema_id);
    stat.ascii_mode = CreeLogicalAscii(session_id);
    stat.composing = !!status.is_composing;
    stat.disabled = !!status.is_disabled;
    stat.full_shape = !!status.is_full_shape;
    if (schema_id != m_last_schema_id || session_status.loaded_schema_id!=schema_id) {
      session_status.__synced = false;
      m_last_schema_id = schema_id;
      if (schema_id != ".default") {  // don't load for schema select menu
        bool inline_preedit = session_status.style.inline_preedit;
        if (session_status.loaded_schema_id!=schema_id)
          _LoadSchemaSpecificSettings(ipc_id, schema_id);
        _LoadAppInlinePreeditSet(ipc_id, true);
        if (session_status.style.inline_preedit != inline_preedit)
          // in case of inline_preedit set in schema
          _UpdateInlinePreeditStatus(ipc_id);
        // _UpdateUI refreshes the tray after committing the style.
        m_ui->style() = session_status.style;
        if (!stat.composing && !_IsSessionTSF(session_id) &&
            m_show_notifications.find("schema") != m_show_notifications.end() &&
            m_show_notifications_time > 0) {
          ctx.aux.str = stat.schema_name;
          m_ui->Update(ctx, stat);
          m_ui->ShowWithTimeout(m_show_notifications_time);
        }
      }
    }
    rime_api->free_status(&status);
  }
}

void RimeWithCreeHandler::_GetContext(Context& cree_context,
                                        RimeSessionId session_id) {
  cree_perf::Scope contextTime(cree_perf::Context);
  RIME_STRUCT(RimeContext, ctx);
  if (rime_api->get_context(session_id, &ctx)) {
    if (ctx.composition.length > 0) {
      cree_context.preedit.str = u8tow(ctx.composition.preedit);
      if (ctx.composition.sel_start < ctx.composition.sel_end) {
        TextAttribute attr;
        attr.type = HIGHLIGHTED;
        attr.range.start =
            utf8towcslen(ctx.composition.preedit, ctx.composition.sel_start);
        attr.range.end =
            utf8towcslen(ctx.composition.preedit, ctx.composition.sel_end);

        cree_context.preedit.attributes.push_back(attr);
      }
    }
    if (ctx.menu.num_candidates) {
      CandidateInfo& cinfo(cree_context.cinfo);
      _GetCandidateInfo(cinfo, ctx);
    }
    rime_api->free_context(&ctx);
  }
}

bool RimeWithCreeHandler::_IsSessionTSF(RimeSessionId session_id) {
  static char client_type[20] = {0};
  rime_api->get_property(session_id, "client_type", client_type,
                         sizeof(client_type) - 1);
  return std::string(client_type) == "tsf";
}

void RimeWithCreeHandler::_UpdateInlinePreeditStatus(CreeSessionId ipc_id) {
  if (!m_ui)
    return;
  SessionStatus& session_status = get_session_status(ipc_id);
  RimeSessionId session_id = session_status.session_id;
  // set inline_preedit option
  bool inline_preedit =
      session_status.style.inline_preedit && _IsSessionTSF(session_id);
  rime_api->set_option(session_id, "inline_preedit", Bool(inline_preedit));
  // Cree candidate windows display the preedit without Rime's soft-cursor glyph.
  // Keep the real composition cursor and selection attributes intact.
  rime_api->set_option(session_id, "soft_cursor", False);
}
