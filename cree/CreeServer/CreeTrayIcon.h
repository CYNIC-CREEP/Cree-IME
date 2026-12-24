#pragma once
#include <CreeUI.h>
#include <CreeIPC.h>
#include "SystemTraySDK.h"

#define WM_CREE_TRAY_NOTIFY (CREE_IPC_LAST_COMMAND + 100)

class CreeTrayIcon : public CSystemTray {
 public:
  enum CreeTrayMode {
    INITIAL,
    ZHUNG,
    ASCII,
    DISABLED,
  };

  CreeTrayIcon(cree::UI& ui);

  BOOL Create(HWND hTargetWnd);
  void Refresh();
  void DeploymentNotice(DWORD result);
  LRESULT OnTrayNotification(WPARAM wParam, LPARAM lParam) override;

 protected:
  virtual void CustomizeMenu(HMENU hMenu);

  cree::UIStyle& m_style;
  cree::Status& m_status;
  CreeTrayMode m_mode;
  std::wstring m_schema_zhung_icon;
  std::wstring m_schema_ascii_icon;
  bool m_disabled;
};
