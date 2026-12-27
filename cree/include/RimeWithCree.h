#pragma once
#include <CreeIPC.h>
#include <CreeUI.h>
#include <CreeInputPolicy.h>
#include <CreeChoice.h>
#include <CreeCandidateRules.h>
#include <map>
#include <cstdint>
#include <string>

#include <rime_api.h>

struct CaseInsensitiveCompare {
  bool operator()(const std::string& str1, const std::string& str2) const {
    std::string str1Lower, str2Lower;
    std::transform(str1.begin(), str1.end(), std::back_inserter(str1Lower),
                   [](char c) { return std::tolower(c); });
    std::transform(str2.begin(), str2.end(), std::back_inserter(str2Lower),
                   [](char c) { return std::tolower(c); });
    return str1Lower < str2Lower;
  }
};

typedef std::map<std::string, bool> AppOptions;
typedef std::map<std::string, AppOptions, CaseInsensitiveCompare>
    AppOptionsByAppName;

struct SessionStatus {
  SessionStatus() : style(cree::UIStyle()), __synced(false), session_id(0) {
    RIME_STRUCT(RimeStatus, status);
  }
  cree::UIStyle style;
  RimeStatus status;
  bool __synced;
  int pending_ascii = -1;
  // Stable language at an idle boundary, not temporary inline ASCII.
  bool stable_ascii = false;
  std::string client_app;
  unsigned client_revision=0; // absent/unknown for older clients
  bool tsf = false;
  bool track_choices = false;
  CreeChoice choice;
  bool english_completion = false;
  CreeRightShiftTap left_shift, right_shift;
  char shift_closer=0;  // one adjacent closing symbol while Shift stays held
  CreeTemporaryLanguage temporary;
  std::string loaded_schema_id;
  RimeSessionId session_id;
  std::uint64_t owner=0;
};
typedef std::map<DWORD, SessionStatus> SessionStatusMap;
typedef DWORD CreeSessionId;
class RimeWithCreeHandler : public cree::RequestHandler {
 public:
  RimeWithCreeHandler(cree::UI* ui);
  virtual ~RimeWithCreeHandler();
  virtual void Initialize();
  virtual void Finalize();
  virtual DWORD FindSession(CreeSessionId ipc_id);
  virtual bool QueryStatus(DWORD ipc_id, EatLine eat);
  virtual bool QueryCandidates(const std::wstring& code, EatLine eat);
  bool CandidateRule(DWORD ipc, DWORD action, const std::wstring& body, EatLine eat) override;
  virtual bool ResetLearning();
  virtual DWORD AddSession(LPWSTR buffer, EatLine eat = 0);
  virtual DWORD RemoveSession(CreeSessionId ipc_id);
  bool OwnsSession(DWORD ipc_id) const override;
  void ReleaseConnectionSessions() override;
  virtual BOOL ProcessKeyEvent(cree::KeyEvent keyEvent,
                               CreeSessionId ipc_id,
                               EatLine eat);
  virtual void CommitComposition(CreeSessionId ipc_id);
  virtual void ClearComposition(CreeSessionId ipc_id);
  virtual void SelectCandidateOnCurrentPage(size_t index,
                                            CreeSessionId ipc_id);
  virtual bool HighlightCandidateOnCurrentPage(size_t index,
                                               CreeSessionId ipc_id,
                                               EatLine eat);
  virtual bool ChangePage(bool backward, CreeSessionId ipc_id, EatLine eat);
  virtual void FocusIn(DWORD param, CreeSessionId ipc_id);
  virtual void FocusOut(DWORD param, CreeSessionId ipc_id);
  virtual void UpdateInputPosition(RECT const& rc, CreeSessionId ipc_id);
  virtual void StartMaintenance();
  virtual void EndMaintenance(DWORD result = 0);
  virtual void SetOption(CreeSessionId ipc_id,
                         const std::string& opt,
                         bool val);
  virtual void UpdateColorTheme(BOOL darkMode);

  void OnUpdateUI(std::function<void()> const& cb);
  void OnDeploymentResult(std::function<void(DWORD)> const& cb) { _DeploymentResult = cb; }

 private:
  void _Setup();
  bool _IsDeployerRunning();
  void _UpdateUI(CreeSessionId ipc_id);
  void _SyncStableLanguage(CreeSessionId ipc_id);
  void _LoadSchemaSpecificSettings(CreeSessionId ipc_id,
                                   const std::string& schema_id);
  void _LoadAppInlinePreeditSet(CreeSessionId ipc_id,
                                bool ignore_app_name = false);
  bool _ShowMessage(cree::Context& ctx, cree::Status& status);
  bool _Respond(CreeSessionId ipc_id, EatLine eat, bool takeCommit = true,
                const std::string& literalCommit = {});
  void _ReadClientInfo(CreeSessionId ipc_id, LPWSTR buffer);
  void _GetCandidateInfo(cree::CandidateInfo& cinfo, RimeContext& ctx);
  void _GetStatus(cree::Status& stat,
                  CreeSessionId ipc_id,
                  cree::Context& ctx);
  void _GetContext(cree::Context& ctx, RimeSessionId session_id);
  void _UpdateShowNotifications(RimeConfig* config, bool initialize = false);

  bool _IsSessionTSF(RimeSessionId session_id);
  void _UpdateInlinePreeditStatus(CreeSessionId ipc_id);

  RimeSessionId to_session_id(CreeSessionId ipc_id) {
    auto it=m_session_status_map.find(ipc_id);
    return it==m_session_status_map.end()?0:it->second.session_id;
  }
  SessionStatus& get_session_status(CreeSessionId ipc_id) {
    return m_session_status_map[ipc_id];
  }
  SessionStatus& new_session_status(CreeSessionId ipc_id) {
    return m_session_status_map[ipc_id] = SessionStatus();
  }

  AppOptionsByAppName m_app_options;
  cree::UI* m_ui;  // reference
  DWORD m_active_session;
  bool m_disabled;
  std::string m_last_schema_id;
  std::string m_last_app_name;
  cree::UIStyle m_base_style;
  std::map<std::string, bool> m_show_notifications;
  std::map<std::string, bool> m_show_notifications_base;
  std::function<void()> _UpdateUICallback;
  std::function<void(DWORD)> _DeploymentResult;

  static void OnNotify(void* context_object,
                       uintptr_t session_id,
                       const char* message_type,
                       const char* message_value);
  static std::string m_message_type;
  static std::string m_message_value;
  static std::string m_message_label;
  static std::string m_option_name;
  // At most one dormant, empty engine in the entire service. It belongs
  // to one live IPC session and is released on focus loss, EOF or teardown.
  DWORD m_spare_owner=0;
  RimeSessionId m_spare=0;
  void DropSpare();
  void PrepareSwitch(DWORD ipc,SessionStatus& state);
  cree_rules::Store m_rules;
  uint64_t m_ruleVersion=1;
  uint64_t m_englishRun=0;
  void ApplyCandidateRules(RimeSessionId id);
  SessionStatusMap m_session_status_map;
  bool m_current_dark_mode;
  bool m_global_ascii_mode;
  bool m_remember_app_language=false;
  std::map<std::string,bool> m_app_language;
  std::string m_shift_left = "commit_code";
  std::string m_shift_right = "temporary";
  int m_show_notifications_time;
  DWORD m_next_session;
};
