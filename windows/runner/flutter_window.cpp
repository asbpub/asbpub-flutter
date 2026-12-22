#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  system_bars_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "ir.asbpub.app/system_bars",
          &flutter::StandardMethodCodec::GetInstance());
  system_bars_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setSecureScreen") {
          bool secure = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("secure"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                secure = *val;
              }
            }
          }
          ::SetWindowDisplayAffinity(
              GetHandle(), secure ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE);
          result->Success();
          return;
        }
        if (call.method_name() == "windowMinimize") {
          ::ShowWindow(GetHandle(), SW_MINIMIZE);
          result->Success();
          return;
        }
        if (call.method_name() == "windowToggleMaximize") {
          const bool zoomed = ::IsZoomed(GetHandle()) != 0;
          ::ShowWindow(GetHandle(), zoomed ? SW_RESTORE : SW_MAXIMIZE);
          result->Success(flutter::EncodableValue(!zoomed));
          return;
        }
        if (call.method_name() == "windowIsMaximized") {
          result->Success(flutter::EncodableValue(::IsZoomed(GetHandle()) != 0));
          return;
        }
        if (call.method_name() == "windowToggleFullscreen") {
          result->Success(flutter::EncodableValue(ToggleFullscreen()));
          return;
        }
        if (call.method_name() == "windowIsFullscreen") {
          result->Success(flutter::EncodableValue(IsFullscreen()));
          return;
        }
        if (call.method_name() == "windowClose") {
          ::PostMessage(GetHandle(), WM_CLOSE, 0, 0);
          result->Success();
          return;
        }
        if (call.method_name() == "windowStartDrag") {
          ::ReleaseCapture();
          ::SendMessage(GetHandle(), WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
          return;
        }
        // Mobile-only system bar / orientation calls succeed as clean no-ops.
        result->Success();
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  system_bars_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
