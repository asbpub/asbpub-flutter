#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

namespace {

constexpr UINT kAsbTrayCallbackMsg = WM_APP + 42;
constexpr UINT kAsbTrayIconId = 1001;

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) return L"";
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, input.c_str(), static_cast<int>(input.size()), nullptr, 0);
  if (needed <= 0) return L"";
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, input.c_str(), static_cast<int>(input.size()),
                      out.data(), needed);
  return out;
}

void CopyTruncatedWide(wchar_t* dst, size_t dst_count, const std::wstring& src) {
  if (!dst || dst_count == 0) return;
  const size_t n = std::min(src.size(), dst_count - 1);
  if (n > 0) {
    wcsncpy_s(dst, dst_count, src.c_str(), n);
  }
  dst[n] = L'\0';
}

}  // namespace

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
          if (IsFullscreen()) {
            ToggleFullscreen();
          } else {
            const bool zoomed = ::IsZoomed(GetHandle()) != 0;
            ::ShowWindow(GetHandle(), zoomed ? SW_RESTORE : SW_MAXIMIZE);
          }
          result->Success(flutter::EncodableValue(::IsZoomed(GetHandle()) != 0));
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
        if (call.method_name() == "copyImageToClipboard") {
          bool copied = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            const std::vector<uint8_t>* png_bytes = nullptr;
            const std::vector<uint8_t>* rgba_bytes = nullptr;
            int width = 0;
            int height = 0;

            auto p_it = args->find(flutter::EncodableValue("png"));
            if (p_it != args->end()) {
              png_bytes = std::get_if<std::vector<uint8_t>>(&p_it->second);
            }
            auto r_it = args->find(flutter::EncodableValue("rgba"));
            if (r_it != args->end()) {
              rgba_bytes = std::get_if<std::vector<uint8_t>>(&r_it->second);
            }
            auto w_it = args->find(flutter::EncodableValue("width"));
            if (w_it != args->end()) {
              if (const auto* v = std::get_if<int32_t>(&w_it->second)) {
                width = *v;
              } else if (const auto* v64 = std::get_if<int64_t>(&w_it->second)) {
                width = static_cast<int>(*v64);
              }
            }
            auto h_it = args->find(flutter::EncodableValue("height"));
            if (h_it != args->end()) {
              if (const auto* v = std::get_if<int32_t>(&h_it->second)) {
                height = *v;
              } else if (const auto* v64 = std::get_if<int64_t>(&h_it->second)) {
                height = static_cast<int>(*v64);
              }
            }

            if (::OpenClipboard(GetHandle())) {
              ::EmptyClipboard();

              if (rgba_bytes && width > 0 && height > 0) {
                const size_t expected =
                    static_cast<size_t>(width) * static_cast<size_t>(height) * 4;
                if (rgba_bytes->size() >= expected) {
                  const size_t dib_size = sizeof(BITMAPINFOHEADER) + expected;
                  HGLOBAL h_dib = ::GlobalAlloc(GMEM_MOVEABLE, dib_size);
                  if (h_dib) {
                    auto* dst_base =
                        static_cast<uint8_t*>(::GlobalLock(h_dib));
                    if (dst_base) {
                      auto* bih =
                          reinterpret_cast<BITMAPINFOHEADER*>(dst_base);
                      ZeroMemory(bih, sizeof(BITMAPINFOHEADER));
                      bih->biSize = sizeof(BITMAPINFOHEADER);
                      bih->biWidth = width;
                      bih->biHeight = height;  // bottom-up DIB
                      bih->biPlanes = 1;
                      bih->biBitCount = 32;
                      bih->biCompression = BI_RGB;
                      bih->biSizeImage = static_cast<DWORD>(expected);

                      uint8_t* dst = dst_base + sizeof(BITMAPINFOHEADER);
                      const uint8_t* src = rgba_bytes->data();
                      const size_t stride = static_cast<size_t>(width) * 4;
                      for (int y = 0; y < height; ++y) {
                        const uint8_t* src_row =
                            src + static_cast<size_t>(height - 1 - y) * stride;
                        uint8_t* dst_row = dst + static_cast<size_t>(y) * stride;
                        for (int x = 0; x < width; ++x) {
                          const size_t o = static_cast<size_t>(x) * 4;
                          const uint8_t r = src_row[o + 0];
                          const uint8_t g = src_row[o + 1];
                          const uint8_t b = src_row[o + 2];
                          const uint8_t a = src_row[o + 3];
                          dst_row[o + 0] = b;
                          dst_row[o + 1] = g;
                          dst_row[o + 2] = r;
                          dst_row[o + 3] = a;
                        }
                      }
                      ::GlobalUnlock(h_dib);
                      if (::SetClipboardData(CF_DIB, h_dib)) {
                        copied = true;
                      } else {
                        ::GlobalFree(h_dib);
                      }
                    } else {
                      ::GlobalFree(h_dib);
                    }
                  }
                }
              }

              if (png_bytes && !png_bytes->empty()) {
                const UINT png_fmt = ::RegisterClipboardFormatW(L"PNG");
                if (png_fmt != 0) {
                  HGLOBAL h_png =
                      ::GlobalAlloc(GMEM_MOVEABLE, png_bytes->size());
                  if (h_png) {
                    void* dst_png = ::GlobalLock(h_png);
                    if (dst_png) {
                      memcpy(dst_png, png_bytes->data(), png_bytes->size());
                      ::GlobalUnlock(h_png);
                      if (::SetClipboardData(png_fmt, h_png)) {
                        copied = true;
                      } else {
                        ::GlobalFree(h_png);
                      }
                    } else {
                      ::GlobalFree(h_png);
                    }
                  }
                }
              }

              ::CloseClipboard();
            }
          }
          result->Success(flutter::EncodableValue(copied));
          return;
        }
        // Mobile-only system bar / orientation calls succeed as clean no-ops.
        result->Success();
      });

  push_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "ir.asbpub.app/push",
          &flutter::StandardMethodCodec::GetInstance());
  push_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "hasPermission" ||
            call.method_name() == "requestPermission") {
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "consumeInitialLink") {
          result->Success(flutter::EncodableValue());
          return;
        }
        if (call.method_name() == "showLocalNotification") {
          std::string title;
          std::string body;
          std::string link;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto t_it = args->find(flutter::EncodableValue("title"));
            if (t_it != args->end()) {
              if (const auto* v = std::get_if<std::string>(&t_it->second)) {
                title = *v;
              }
            }
            auto b_it = args->find(flutter::EncodableValue("body"));
            if (b_it != args->end()) {
              if (const auto* v = std::get_if<std::string>(&b_it->second)) {
                body = *v;
              }
            }
            auto l_it = args->find(flutter::EncodableValue("link"));
            if (l_it != args->end()) {
              if (const auto* v = std::get_if<std::string>(&l_it->second)) {
                link = *v;
              }
            }
          }
          ShowWindowsToastNotification(Utf8ToWide(title), Utf8ToWide(body),
                                       link);
          result->Success(flutter::EncodableValue(true));
          return;
        }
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

void FlutterWindow::ShowWindowsToastNotification(const std::wstring& title,
                                                 const std::wstring& body,
                                                 const std::string& link) {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd;
  nid.uID = kAsbTrayIconId;
  nid.uFlags = NIF_ICON | NIF_TIP | NIF_INFO | NIF_MESSAGE;
  nid.uCallbackMessage = kAsbTrayCallbackMsg;
  nid.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON;
  HICON app_icon = LoadIconW(GetModuleHandleW(nullptr),
                             MAKEINTRESOURCEW(IDI_APP_ICON));
  nid.hIcon = app_icon;
  nid.hBalloonIcon = app_icon;
  CopyTruncatedWide(nid.szTip, sizeof(nid.szTip) / sizeof(wchar_t),
                    L"نشر اسب");
  CopyTruncatedWide(nid.szInfoTitle,
                    sizeof(nid.szInfoTitle) / sizeof(wchar_t),
                    title.empty() ? L"نشر اسب" : title);
  CopyTruncatedWide(nid.szInfo, sizeof(nid.szInfo) / sizeof(wchar_t), body);
  pending_notification_link_ = link;
  Shell_NotifyIconW(tray_icon_active_ ? NIM_MODIFY : NIM_ADD, &nid);
  tray_icon_active_ = true;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_icon_active_) return;
  HWND hwnd = GetHandle();
  if (hwnd) {
    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(nid);
    nid.hWnd = hwnd;
    nid.uID = kAsbTrayIconId;
    Shell_NotifyIconW(NIM_DELETE, &nid);
  }
  tray_icon_active_ = false;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  push_channel_ = nullptr;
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
    case kAsbTrayCallbackMsg:
      if (lparam == NIN_BALLOONUSERCLICK) {
        if (::IsIconic(hwnd)) {
          ::ShowWindow(hwnd, SW_RESTORE);
        }
        ::SetForegroundWindow(hwnd);
        if (push_channel_ && !pending_notification_link_.empty()) {
          push_channel_->InvokeMethod(
              "onNotificationTap",
              std::make_unique<flutter::EncodableValue>(
                  pending_notification_link_));
          pending_notification_link_.clear();
        }
        RemoveTrayIcon();
        return 0;
      }
      if (lparam == NIN_BALLOONTIMEOUT || lparam == NIN_BALLOONHIDE) {
        RemoveTrayIcon();
        return 0;
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
