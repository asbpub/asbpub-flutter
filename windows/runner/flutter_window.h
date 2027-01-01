#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "asb_video_quote.h"
#include "win32_window.h"

struct ITaskbarList3;

inline constexpr wchar_t kAsbSingleInstanceMutexName[] =
    L"Local\\AsbPubAppSingleInstanceMutex_B9F2E4D1";
inline constexpr wchar_t kAsbInstanceWindowPropName[] =
    L"AsbPubAppMainWindowProp_B9F2E4D1";
inline constexpr wchar_t kAsbActivateInstanceMsgName[] =
    L"AsbPubAppActivateExistingInstance_B9F2E4D1";

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Platform channel handling native window security (`setSecureScreen`).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      system_bars_channel_;

  // Platform channel handling native Windows notifications (`ir.asbpub.app/push`).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      push_channel_;
  std::unique_ptr<AsbVideoQuoteBridge> video_quote_bridge_;
  bool tray_icon_active_ = false;
  bool force_quit_ = false;
  bool notifications_enabled_ = true;
  int badge_count_ = 0;
  UINT taskbar_created_msg_ = 0;
  UINT activate_instance_msg_ = 0;
  ITaskbarList3* taskbar_list_ = nullptr;
  HICON badge_overlay_icon_ = nullptr;
  std::string pending_notification_link_;

  void ShowWindowsToastNotification(const std::wstring& title,
                                    const std::wstring& body,
                                    const std::string& link);
  void EnsureTrayIcon();
  void UpdateTrayTooltip();
  void ShowTrayContextMenu();
  void HideToTray();
  void RestoreFromTray();
  void RemoveTrayIcon();
  void InitTaskbarList();
  void SetBadgeCount(int count);
  void ApplyTaskbarBadge();
  HICON CreateBadgeIcon(int count);
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
