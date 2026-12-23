#include "stdafx.h"
#include "WeaselServerImpl.h"
#include <CreePipeReply.h>
#include <CreeInputPolicy.h>
#include <cwchar>
#include <sstream>
#include <climits>
#include <mutex>
#include <thread>
#include <list>
#include <atomic>
#include <vector>
#include <cstring>
#include <Windows.h>
#include <resource.h>
#include <WeaselUtility.h>

namespace weasel {
class PipeServer : public PipeChannel<DWORD, PipeMessage> {
 public:
  using Respond = std::function<void(Msg)>;
  using ServerHandler = std::function<void(PipeMessage, Respond)>;

  PipeServer(std::wstring&& pn_cmd, SECURITY_ATTRIBUTES* s);

  void Start(ServerHandler dispatch, RequestHandler* requestHandler);
  void Drain();

 private:
  struct Worker {
    std::thread thread;
    std::mutex handleLock;
    HANDLE pipe=INVALID_HANDLE_VALUE;
  };
  // Only the listener mutates this list. Drain takes over after joining it.
  std::list<Worker> workers;
  std::atomic<bool> stopping{false};
  std::thread listener;
  ServerHandler handler;
  RequestHandler* requests=nullptr;
  void Listen();
  void _ProcessPipeThread(Worker& worker);
};
}  // namespace weasel

using namespace weasel;

extern CAppModule _Module;

ServerImpl::ServerImpl()
    : channel(std::make_unique<PipeServer>(GetPipeName(), sa.get_attr())),
      m_pRequestHandler(NULL),
      m_darkMode(IsUserDarkMode()) {
  m_hUser32Module = GetModuleHandle(_T("user32.dll"));
}

ServerImpl::~ServerImpl() {
  _Finailize();
}

void ServerImpl::_Finailize() {
  channel->Drain();
  if (IsWindow()) {
    DestroyWindow();
  }
}

LRESULT ServerImpl::OnColorChange(UINT uMsg,
                                  WPARAM wParam,
                                  LPARAM lParam,
                                  BOOL& bHandled) {
  if (IsUserDarkMode() != m_darkMode) {
    m_darkMode = IsUserDarkMode();
    m_pRequestHandler->UpdateColorTheme(m_darkMode);
  }
  return 0;
}

LRESULT ServerImpl::OnCreate(UINT uMsg,
                             WPARAM wParam,
                             LPARAM lParam,
                             BOOL& bHandled) {
  // not neccessary...
  ::SetWindowText(m_hWnd, WEASEL_IPC_WINDOW);
  return 0;
}

LRESULT ServerImpl::OnClose(UINT uMsg,
                            WPARAM wParam,
                            LPARAM lParam,
                            BOOL& bHandled) {
  Stop();
  return 0;
}

LRESULT ServerImpl::OnDestroy(UINT uMsg,
                              WPARAM wParam,
                              LPARAM lParam,
                              BOOL& bHandled) {
  bHandled = FALSE;
  return 1;
}

LRESULT ServerImpl::OnQueryEndSystemSession(UINT uMsg,
                                            WPARAM wParam,
                                            LPARAM lParam,
                                            BOOL& bHandled) {
  return TRUE;
}

LRESULT ServerImpl::OnEndSystemSession(UINT uMsg,
                                       WPARAM wParam,
                                       LPARAM lParam,
                                       BOOL& bHandled) {
  // WeaselServerApp finalizes Rime after Run drains all pipe workers.
  if (wParam) Stop();
  return 0;
}

LRESULT ServerImpl::OnCommand(UINT uMsg,
                              WPARAM wParam,
                              LPARAM lParam,
                              BOOL& bHandled) {
  UINT uID = LOWORD(wParam);
  switch (uID) {
    case ID_WEASELTRAY_ENABLE_ASCII:
      m_pRequestHandler->SetOption(lParam, "ascii_mode", true);
      return 0;
    case ID_WEASELTRAY_DISABLE_ASCII:
      m_pRequestHandler->SetOption(lParam, "ascii_mode", false);
      return 0;
    default:;
  }

  std::map<UINT, CommandHandler>::iterator it = m_MenuHandlers.find(uID);
  if (it == m_MenuHandlers.end()) {
    bHandled = FALSE;
    return 0;
  }
  it->second();  // execute command
  return 0;
}

DWORD ServerImpl::OnCommand(WEASEL_IPC_COMMAND uMsg,
                            DWORD wParam,
                            DWORD lParam) {
  BOOL handled = TRUE;
  OnCommand(uMsg, wParam, lParam, handled);
  return handled;
}

int ServerImpl::Start() {
  std::wstring instanceName = L"(CreeIME)ServerInstance-";
  instanceName += getUsername();
  HANDLE hMutexOneInstance = ::CreateMutex(NULL, FALSE, instanceName.c_str());
  bool areYouOK = (::GetLastError() == ERROR_ALREADY_EXISTS ||
                   ::GetLastError() == ERROR_ACCESS_DENIED);

  if (areYouOK) {
    return 0;  // assure single instance
  }

  HWND hwnd = Create(NULL);

  return (int)hwnd;
}

int ServerImpl::Stop() {
  // DO NOT exit process or finalize here
  // Let WeaselServer handle this
  PostMessage(WM_QUIT);
  return 0;
}

static std::mutex g_api_mutex;

int ServerImpl::Run() {
  channel->Start([this](PipeMessage msg, PipeServer::Respond resp) {
    HandlePipeMessage(msg, resp);
  }, m_pRequestHandler);

  CMessageLoop theLoop;
  _Module.AddMessageLoop(&theLoop);
  int nRet = theLoop.Run();
  channel->Drain();
  _Module.RemoveMessageLoop();
  return nRet;
}

DWORD ServerImpl::OnEcho(WEASEL_IPC_COMMAND uMsg, DWORD wParam, DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  const auto session = m_pRequestHandler->FindSession(lParam);
  if (session && wParam == 1) {
    auto eat = [this](std::wstring& msg) -> bool { *channel << msg; return true; };
    return m_pRequestHandler->QueryStatus(lParam, eat) ? session : 0;
  }
  return session;
}

DWORD ServerImpl::OnUpdateInputPositionFull(WEASEL_IPC_COMMAND, DWORD wParam, DWORD lParam) {
  if (!m_pRequestHandler || wParam!=0 || !lParam || !m_pRequestHandler->FindSession(lParam)) return 0;
  const auto* body=reinterpret_cast<const wchar_t*>(channel->ReceiveBuffer()-sizeof(PipeMessage));
  const size_t len=wcsnlen_s(body,96);
  if (!len || len>=96) return 0;
  long long l=0,t=0,r=0,b=0;wchar_t extra=0;
  std::wistringstream stream(std::wstring(body,len));
  if (!(stream>>l>>t>>r>>b) || (stream>>extra) ||
      l<LONG_MIN||l>LONG_MAX||t<LONG_MIN||t>LONG_MAX||r<LONG_MIN||r>LONG_MAX||b<LONG_MIN||b>LONG_MAX) return 0;
  RECT rc{static_cast<LONG>(l),static_cast<LONG>(t),static_cast<LONG>(r),static_cast<LONG>(b)};
  if(!CreeValidCaret(rc.left,rc.top,rc.right,rc.bottom))return 0;
  if (static_cast<long long>(rc.right)-rc.left>32768 || static_cast<long long>(rc.bottom)-rc.top>32768) return 0;
  // No lossy coordinate compression or null-HWND logical conversion.
  m_pRequestHandler->UpdateInputPosition(rc,lParam);
  return 1;
}
DWORD ServerImpl::OnCandidateRule(WEASEL_IPC_COMMAND, DWORD action, DWORD session) {
  if (!m_pRequestHandler || (session && !m_pRequestHandler->OwnsSession(session))) return 0;
  auto body=reinterpret_cast<const wchar_t*>(channel->ReceiveBuffer()-sizeof(PipeMessage));
  auto n=wcsnlen_s(body,1025);
  if (!n || n>1024) return 0;
  auto eat=[this](std::wstring& msg)->bool{*channel << msg;return true;};
  return m_pRequestHandler->CandidateRule(session,action,std::wstring(body,n),eat)?1:0;
}

DWORD ServerImpl::OnResetLearning(WEASEL_IPC_COMMAND, DWORD wParam, DWORD lParam) {
  if (!m_pRequestHandler || wParam!=0 || lParam!=0) return 0;
  return m_pRequestHandler->ResetLearning()?1:0;
}
DWORD ServerImpl::OnQueryCandidates(WEASEL_IPC_COMMAND, DWORD wParam, DWORD lParam) {
  if (!m_pRequestHandler || wParam!=0 || lParam!=0) return 0;
  // The server stores the request payload at buffer[0], not at the legacy
  // ReceiveBuffer offset (sizeof(PipeMessage)). Preserve old session handling.
  const auto* body=reinterpret_cast<const wchar_t*>(channel->ReceiveBuffer()-sizeof(PipeMessage));
  const size_t len=wcsnlen_s(body,65);
  if (!len || len>64) return 0;
  const std::wstring code(body,len);
  for (wchar_t c:code) if(c<L'a'||c>L'z') return 0;
  auto eat=[this](std::wstring& msg)->bool { *channel<<msg; return true; };
  return m_pRequestHandler->QueryCandidates(code,eat)?1:0;
}

DWORD ServerImpl::OnStartSession(WEASEL_IPC_COMMAND uMsg,
                                 DWORD wParam,
                                 DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  return m_pRequestHandler->AddSession(
      reinterpret_cast<LPWSTR>(channel->ReceiveBuffer()),
      [this](std::wstring& msg) -> bool {
        *channel << msg;
        return true;
      });
}

DWORD ServerImpl::OnEndSession(WEASEL_IPC_COMMAND uMsg,
                               DWORD wParam,
                               DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  return m_pRequestHandler->RemoveSession(lParam);
}

DWORD ServerImpl::OnKeyEvent(WEASEL_IPC_COMMAND uMsg,
                             DWORD wParam,
                             DWORD lParam) {
  if (!m_pRequestHandler /* || !m_pSharedMemory*/)
    return 0;

  auto eat = [this](std::wstring& msg) -> bool {
    *channel << msg;
    return true;
  };
  return m_pRequestHandler->ProcessKeyEvent(KeyEvent(wParam), lParam, eat);
}

DWORD ServerImpl::OnShutdownServer(WEASEL_IPC_COMMAND uMsg,
                                   DWORD wParam,
                                   DWORD lParam) {
  Stop();
  return 0;
}

DWORD ServerImpl::OnFocusIn(WEASEL_IPC_COMMAND uMsg,
                            DWORD wParam,
                            DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  m_pRequestHandler->FocusIn(wParam, lParam);
  return 0;
}

DWORD ServerImpl::OnFocusOut(WEASEL_IPC_COMMAND uMsg,
                             DWORD wParam,
                             DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  m_pRequestHandler->FocusOut(wParam, lParam);
  return 0;
}

DWORD ServerImpl::OnUpdateInputPosition(WEASEL_IPC_COMMAND uMsg,
                                        DWORD wParam,
                                        DWORD lParam) {
  if (!m_pRequestHandler)
    return 0;
  /*
   * 移位标志 = 1bit == 0
   * height: 0~127 = 7bit
   * top:-2048~2047 = 12bit（有符号）
   * left:-2048~2047 = 12bit（有符号）
   *
   * 高解析度下：
   * 移位标志 = 1bit == 1
   * height: 0~254 = 7bit（舍弃低1位）
   * top: -4096~4094 = 12bit（有符号，舍弃低1位）
   * left: -4096~4094 = 12bit（有符号，舍弃低1位）
   */
  RECT rc;
  int hi_res = (wParam >> 31) & 0x01;
  rc.left = ((wParam & 0x7ff) - (wParam & 0x800)) << hi_res;
  rc.top = (((wParam >> 12) & 0x7ff) - ((wParam >> 12) & 0x800)) << hi_res;
  const int width = 6;
  int height = ((wParam >> 24) & 0x7f) << hi_res;
  rc.right = rc.left + width;
  rc.bottom = rc.top + height;

  {
    using PPTLPFPMDPI = BOOL(WINAPI*)(HWND, LPPOINT);
    PPTLPFPMDPI PhysicalToLogicalPointForPerMonitorDPI =
        (PPTLPFPMDPI)::GetProcAddress(m_hUser32Module,
                                      "PhysicalToLogicalPointForPerMonitorDPI");
    POINT lt = {rc.left, rc.top};
    POINT rb = {rc.right, rc.bottom};
    if (PhysicalToLogicalPointForPerMonitorDPI &&
        PhysicalToLogicalPointForPerMonitorDPI(NULL, &lt) &&
        PhysicalToLogicalPointForPerMonitorDPI(NULL, &rb))
      rc = {lt.x, lt.y, rb.x, rb.y};
  }

  m_pRequestHandler->UpdateInputPosition(rc, lParam);
  return 0;
}

DWORD ServerImpl::OnStartMaintenance(WEASEL_IPC_COMMAND uMsg,
                                     DWORD wParam,
                                     DWORD lParam) {
  if (m_pRequestHandler)
    m_pRequestHandler->StartMaintenance();
  return 0;
}

DWORD ServerImpl::OnEndMaintenance(WEASEL_IPC_COMMAND uMsg,
                                   DWORD wParam,
                                   DWORD lParam) {
  if (m_pRequestHandler)
    m_pRequestHandler->EndMaintenance(wParam);
  return 0;
}

DWORD ServerImpl::OnCommitComposition(WEASEL_IPC_COMMAND uMsg,
                                      DWORD wParam,
                                      DWORD lParam) {
  if (m_pRequestHandler)
    m_pRequestHandler->CommitComposition(lParam);
  return 0;
}

DWORD ServerImpl::OnClearComposition(WEASEL_IPC_COMMAND uMsg,
                                     DWORD wParam,
                                     DWORD lParam) {
  if (m_pRequestHandler)
    m_pRequestHandler->ClearComposition(lParam);
  return 0;
}

DWORD ServerImpl::OnSelectCandidateOnCurrentPage(WEASEL_IPC_COMMAND uMsg,
                                                 DWORD wParam,
                                                 DWORD lParam) {
  if (m_pRequestHandler)
    m_pRequestHandler->SelectCandidateOnCurrentPage(wParam, lParam);
  return 0;
}

DWORD ServerImpl::OnHighlightCandidateOnCurrentPage(WEASEL_IPC_COMMAND uMsg,
                                                    DWORD wParam,
                                                    DWORD lParam) {
  if (m_pRequestHandler) {
    auto eat = [this](std::wstring& msg) -> bool {
      *channel << msg;
      return true;
    };
    m_pRequestHandler->HighlightCandidateOnCurrentPage(wParam, lParam, eat);
  }
  return 0;
}

DWORD ServerImpl::OnChangePage(WEASEL_IPC_COMMAND uMsg,
                               DWORD wParam,
                               DWORD lParam) {
  if (m_pRequestHandler) {
    auto eat = [this](std::wstring& msg) -> bool {
      *channel << msg;
      return true;
    };
    m_pRequestHandler->ChangePage(wParam, lParam, eat);
  }
  return 0;
}

#define MAP_PIPE_MSG_HANDLE(__msg, __wParam, __lParam) \
  {                                                    \
    auto lParam = __lParam;                            \
    auto wParam = __wParam;                            \
    LRESULT _result = 0;                               \
    switch (__msg) {
#define PIPE_MSG_HANDLE(__msg, __func)       \
  case __msg:                                \
    _result = __func(__msg, wParam, lParam); \
    break;

#define END_MAP_PIPE_MSG_HANDLE(__result) \
  }                                       \
  __result = _result;                     \
  }

template <typename _Resp>
void ServerImpl::HandlePipeMessage(PipeMessage pipe_msg, _Resp resp) {
  DWORD result;

  // Retain plain ECHO for compatibility and independent liveness probes.
  // Mutating session commands and status bodies require the originating pipe.
  switch (pipe_msg.Msg) {
    case WEASEL_IPC_ECHO:
      if (pipe_msg.wParam==0) break;
      [[fallthrough]];
    case WEASEL_IPC_END_SESSION:
    case WEASEL_IPC_PROCESS_KEY_EVENT:
    case WEASEL_IPC_FOCUS_IN:
    case WEASEL_IPC_FOCUS_OUT:
    case WEASEL_IPC_UPDATE_INPUT_POS:
    case WEASEL_IPC_UPDATE_INPUT_POS_FULL:
    case WEASEL_IPC_COMMIT_COMPOSITION:
    case WEASEL_IPC_CLEAR_COMPOSITION:
    case WEASEL_IPC_SELECT_CANDIDATE_ON_CURRENT_PAGE:
    case WEASEL_IPC_HIGHLIGHT_CANDIDATE_ON_CURRENT_PAGE:
    case WEASEL_IPC_CHANGE_PAGE:
    case WEASEL_IPC_TRAY_COMMAND:
      if (pipe_msg.Msg==WEASEL_IPC_TRAY_COMMAND && !pipe_msg.lParam) break;
      if (!m_pRequestHandler || !m_pRequestHandler->OwnsSession(pipe_msg.lParam)) {
        cree_perf::add(cree_perf::OwnerMismatch);
        resp(0);
        return;
      }
      break;
    default: break;
  }
  MAP_PIPE_MSG_HANDLE(pipe_msg.Msg, pipe_msg.wParam, pipe_msg.lParam)
  PIPE_MSG_HANDLE(WEASEL_IPC_ECHO, OnEcho)
  PIPE_MSG_HANDLE(WEASEL_IPC_START_SESSION, OnStartSession)
  PIPE_MSG_HANDLE(WEASEL_IPC_END_SESSION, OnEndSession)
  PIPE_MSG_HANDLE(WEASEL_IPC_PROCESS_KEY_EVENT, OnKeyEvent)
  PIPE_MSG_HANDLE(WEASEL_IPC_SHUTDOWN_SERVER, OnShutdownServer)
  PIPE_MSG_HANDLE(WEASEL_IPC_FOCUS_IN, OnFocusIn)
  PIPE_MSG_HANDLE(WEASEL_IPC_FOCUS_OUT, OnFocusOut)
  PIPE_MSG_HANDLE(WEASEL_IPC_UPDATE_INPUT_POS, OnUpdateInputPosition)
  PIPE_MSG_HANDLE(WEASEL_IPC_START_MAINTENANCE, OnStartMaintenance)
  PIPE_MSG_HANDLE(WEASEL_IPC_END_MAINTENANCE, OnEndMaintenance)
  PIPE_MSG_HANDLE(WEASEL_IPC_COMMIT_COMPOSITION, OnCommitComposition)
  PIPE_MSG_HANDLE(WEASEL_IPC_CLEAR_COMPOSITION, OnClearComposition);
  PIPE_MSG_HANDLE(WEASEL_IPC_SELECT_CANDIDATE_ON_CURRENT_PAGE,
                  OnSelectCandidateOnCurrentPage);
  PIPE_MSG_HANDLE(WEASEL_IPC_HIGHLIGHT_CANDIDATE_ON_CURRENT_PAGE,
                  OnHighlightCandidateOnCurrentPage);
  PIPE_MSG_HANDLE(WEASEL_IPC_CHANGE_PAGE, OnChangePage);
  PIPE_MSG_HANDLE(WEASEL_IPC_QUERY_CANDIDATES, OnQueryCandidates);
  PIPE_MSG_HANDLE(WEASEL_IPC_UPDATE_INPUT_POS_FULL, OnUpdateInputPositionFull);
  PIPE_MSG_HANDLE(WEASEL_IPC_CANDIDATE_RULE, OnCandidateRule);
  PIPE_MSG_HANDLE(WEASEL_IPC_RESET_LEARNING, OnResetLearning);
  PIPE_MSG_HANDLE(WEASEL_IPC_TRAY_COMMAND, OnCommand);
  END_MAP_PIPE_MSG_HANDLE(result);

  resp(result);
}

PipeServer::PipeServer(std::wstring&& pn_cmd, SECURITY_ATTRIBUTES* s)
    : PipeChannel(std::move(pn_cmd), s) {}

void PipeServer::Start(ServerHandler dispatch, RequestHandler* requestHandler) {
  handler=std::move(dispatch);
  requests=requestHandler;
  listener=std::thread([this]{Listen();});
}

void PipeServer::Listen() {
  while (!stopping.load()) {
    HANDLE pipe=INVALID_HANDLE_VALUE;
    try {
      pipe=_ConnectServerPipe(pname);
      if (stopping.load()) {
        _FinalizePipe(pipe);
        break;
      }
      for (auto it=workers.begin(); it!=workers.end();) {
        if (WaitForSingleObject(it->thread.native_handle(),0)==WAIT_OBJECT_0) {
          it->thread.join();
          it=workers.erase(it);
        } else ++it;
      }
      workers.emplace_back();
      auto* worker=&workers.back();
      worker->pipe=pipe;
      try {
        worker->thread=std::thread([this,worker]{_ProcessPipeThread(*worker);});
      } catch (...) {
        workers.pop_back();
        throw;
      }
    } catch (...) {
      _FinalizePipe(pipe);
      if (!stopping.load()) std::this_thread::sleep_for(std::chrono::milliseconds(20));
    }
  }
}

// Only called on the window owner. Service pending synchronous HWND calls
// during shutdown, never join while holding the engine or pipe handle lock.
static void PumpSentMessages() {
  MSG msg{};
  PeekMessageW(&msg,nullptr,0,0,PM_NOREMOVE|PM_QS_SENDMESSAGE);
}

void PipeServer::Drain() {
  if (!listener.joinable() || stopping.exchange(true)) return;
  // A cancel may race the next ConnectNamedPipe. Recheck until the thread
  // actually exits. This listener never runs Rime or storage operations.
  while (WaitForSingleObject(listener.native_handle(),5)==WAIT_TIMEOUT) {
    CancelSynchronousIo(listener.native_handle());
    PumpSentMessages();
  }
  listener.join();
  while (!workers.empty()) {
    for (auto& w:workers) {
      std::lock_guard guard(w.handleLock);
      if (w.pipe!=INVALID_HANDLE_VALUE) CancelIoEx(w.pipe,nullptr);
    }
    auto& thread=workers.front().thread;
    if (WaitForSingleObject(thread.native_handle(),5)==WAIT_OBJECT_0) {
      thread.join();
      workers.pop_front();
    } else {
      PumpSentMessages();
    }
  }
  handler={};
  requests=nullptr;
}

// A sessionless edit comes only from the settings executable installed
// alongside this service. TSF edits additionally verify the live candidate.
static bool IsSettingsPipe(HANDLE pipe) {
  ULONG pid=0;
  if (!GetNamedPipeClientProcessId(pipe,&pid)) return false;
  HANDLE client=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid);
  if (!client) return false;
  wchar_t target[32768]{},self[32768]{};
  DWORD n=_countof(target);
  BOOL ok=QueryFullProcessImageNameW(client,0,target,&n);
  CloseHandle(client);
  DWORD size=GetModuleFileNameW(nullptr,self,_countof(self));
  if (!ok || !size || size>=_countof(self)) return false;
  const auto dir=std::wstring(self,size);
  const auto slash=dir.rfind(L'\\');
  return slash!=std::wstring::npos &&
      _wcsicmp((dir.substr(0,slash+1)+L"CreeIMESettings.exe").c_str(),target)==0;
}

void PipeServer::_ProcessPipeThread(Worker& worker) {
  const HANDLE pipe=worker.pipe;
  cree_perf::enter(cree_perf::Connections);
  cree_perf::enter(cree_perf::Workers);
  cree_perf::add(cree_perf::Accepted);
  try {
    // Reuse per-connection response storage; the engine lock only covers
    // shared Rime request/response construction, never the client pipe write.
    std::vector<char> reply;
    while (!stopping.load()) {
      Res msg{};
      // Blocking receive uses per-connection storage. Previously every client
      // overwrote the shared channel buffer before acquiring the API lock.
      DWORD count = 0;
      // Includes idle time between requests, never charged to engine work.
      const auto readStart=cree_perf::Clock::now();
      BOOL ok = ReadFile(pipe, &msg, sizeof(msg), &count, NULL);
      DWORD error = GetLastError();
      if (count != sizeof(msg)) {
        if (ok || (error!=ERROR_BROKEN_PIPE && error!=ERROR_NO_DATA))
          cree_perf::add(cree_perf::TransportErrors);
        break;
      }
      std::vector<char> request_body;
      if (!ok) {
        if (error != ERROR_MORE_DATA) break;
        request_body.resize(buff_size, 0);
        if (!ReadFile(pipe, request_body.data(), static_cast<DWORD>(buff_size),
                      &count, NULL)) break;
      }
      if (msg.Msg==WEASEL_IPC_CANDIDATE_RULE && !msg.lParam &&
          (msg.wParam || !IsSettingsPipe(pipe))) break;
      {
        cree_perf::elapsed(cree_perf::PipeRead,readStart);
        const auto waiting=cree_perf::Clock::now();
        std::lock_guard guard(g_api_mutex);
        cree_perf::elapsed(cree_perf::LockWait,waiting);
        cree_perf::Scope holding(cree_perf::LockHold);
        ClearBufferStream();
        memset(buffer.get(), 0, buff_size);
        if (!request_body.empty())
          memcpy(buffer.get(), request_body.data(), count);
        reply.clear();
        handler(msg, [this, &reply](Msg resp) {
          cree_perf::Scope building(cree_perf::BuildReply);
          static_assert(sizeof(Msg)==sizeof(std::uint32_t), "wire reply header");
          CreeBuildPipeReply(reply, static_cast<std::uint32_t>(resp),
                             buffer.get(), buff_size, has_body);
          ClearBufferStream();
        });
      }
      if(reply.empty())break;
      // One message, same header/body layout as _Send. A non-reading client
      // can no longer block every other client while holding g_api_mutex.
      cree_perf::Scope writing(cree_perf::ServerWrite);
      _WritePipe(pipe,reply.size(),reply.data());
    }
  } catch (...) {
    cree_perf::add(cree_perf::TransportErrors);
    // Transport errors close this connection; no key/commit replay.
  }
  // Covers EOF, malformed input, and START succeeding before write failure.
  try {
    std::lock_guard guard(g_api_mutex);
    if (requests) requests->ReleaseConnectionSessions();
  } catch (...) {
    cree_perf::add(cree_perf::TransportErrors);
  }
  {
    std::lock_guard guard(worker.handleLock);
    _FinalizePipe(worker.pipe);
  }
  cree_perf::add(cree_perf::Closed);
  cree_perf::add(cree_perf::Connections,-1);
  cree_perf::add(cree_perf::Workers,-1);
}

// weasel::Server

Server::Server() : m_pImpl(new ServerImpl) {}

Server::~Server() {
  if (m_pImpl)
    delete m_pImpl;
}

int Server::Start() {
  return m_pImpl->Start();
}

int Server::Stop() {
  return m_pImpl->Stop();
}

int Server::Run() {
  return m_pImpl->Run();
}

void Server::SetRequestHandler(RequestHandler* pHandler) {
  m_pImpl->SetRequestHandler(pHandler);
}

void Server::AddMenuHandler(UINT uID, CommandHandler handler) {
  m_pImpl->AddMenuHandler(uID, handler);
}

HWND Server::GetHWnd() {
  return m_pImpl->m_hWnd;
}
