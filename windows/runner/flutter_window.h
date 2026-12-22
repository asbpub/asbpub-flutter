#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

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
  bool tray_icon_active_ = false;
  std::string pending_notification_link_;

  void ShowWindowsToastNotification(const std::wstring& title,
                                    const std::wstring& body,
                                    const std::string& link);
  void RemoveTrayIcon();
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
