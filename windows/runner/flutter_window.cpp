#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <objbase.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wingdi.h>

#include <algorithm>
#include <cmath>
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
constexpr UINT kAsbTrayMenuOpen = 2001;
constexpr UINT kAsbTrayMenuQuit = 2002;
constexpr UINT kAsbTrayMenuToggleNotif = 2003;

constexpr const wchar_t* kAsbAppNameW = L"\u0646\u0634\u0631 \u0627\u0633\u0628";
constexpr const wchar_t* kAsbAppNameDashW = L"\u0646\u0634\u0631 \u0627\u0633\u0628 \u2014 ";
constexpr const wchar_t* kAsbNewNotifSuffixW = L" \u0627\u0639\u0644\u0627\u0646 \u062a\u0627\u0632\u0647";
constexpr const wchar_t* kAsbTrayOpenW = L"\u0628\u0627\u0632 \u06a9\u0631\u062f\u0646 \u0646\u0634\u0631 \u0627\u0633\u0628";
constexpr const wchar_t* kAsbTrayDisableNotifW = L"\u063a\u06cc\u0631\u0641\u0639\u0627\u0644 \u06a9\u0631\u062f\u0646 \u0627\u0639\u0644\u0627\u0646\u200c\u0647\u0627";
constexpr const wchar_t* kAsbTrayEnableNotifW = L"\u0641\u0639\u0627\u0644 \u06a9\u0631\u062f\u0646 \u0627\u0639\u0644\u0627\u0646\u200c\u0647\u0627";
constexpr const wchar_t* kAsbTrayQuitW = L"\u062e\u0631\u0648\u062c \u0627\u0632 \u0646\u0634\u0631 \u0627\u0633\u0628";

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

  ::SetPropW(GetHandle(), kAsbInstanceWindowPropName,
             reinterpret_cast<HANDLE>(1));
  activate_instance_msg_ =
      ::RegisterWindowMessageW(kAsbActivateInstanceMsgName);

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
        if (call.method_name() == "windowHideToTray") {
          HideToTray();
          result->Success();
          return;
        }
        if (call.method_name() == "windowQuit" ||
            call.method_name() == "windowClose") {
          force_quit_ = true;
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
        if (call.method_name() == "setNotificationsEnabled") {
          bool enabled = true;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto e_it = args->find(flutter::EncodableValue("enabled"));
            if (e_it != args->end()) {
              if (const auto* v = std::get_if<bool>(&e_it->second)) {
                enabled = *v;
              }
            }
          }
          notifications_enabled_ = enabled;
          result->Success();
          return;
        }
        if (call.method_name() == "setBadgeCount") {
          int count = 0;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto c_it = args->find(flutter::EncodableValue("count"));
            if (c_it != args->end()) {
              if (const auto* v = std::get_if<int32_t>(&c_it->second)) {
                count = *v;
              } else if (const auto* v64 = std::get_if<int64_t>(&c_it->second)) {
                count = static_cast<int>(*v64);
              }
            }
          }
          SetBadgeCount(count);
          result->Success();
          return;
        }
        result->Success();
      });

  taskbar_created_msg_ = ::RegisterWindowMessageW(L"TaskbarButtonCreated");
  InitTaskbarList();
  EnsureTrayIcon();

  video_quote_bridge_ = std::make_unique<AsbVideoQuoteBridge>(
      GetHandle(), flutter_controller_->engine()->messenger());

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

void FlutterWindow::InitTaskbarList() {
  if (taskbar_list_) {
    taskbar_list_->Release();
    taskbar_list_ = nullptr;
  }
  ITaskbarList3* tbl = nullptr;
  if (SUCCEEDED(::CoCreateInstance(CLSID_TaskbarList, nullptr,
                                   CLSCTX_INPROC_SERVER, IID_ITaskbarList3,
                                   reinterpret_cast<void**>(&tbl))) &&
      tbl) {
    if (SUCCEEDED(tbl->HrInit())) {
      taskbar_list_ = tbl;
    } else {
      tbl->Release();
    }
  }
}

void FlutterWindow::EnsureTrayIcon() {
  HWND hwnd = GetHandle();
  if (!hwnd || tray_icon_active_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd;
  nid.uID = kAsbTrayIconId;
  nid.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE;
  nid.uCallbackMessage = kAsbTrayCallbackMsg;
  nid.hIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                          MAKEINTRESOURCEW(IDI_APP_ICON));
  const std::wstring tip =
      badge_count_ > 0
          ? (std::wstring(kAsbAppNameDashW) + std::to_wstring(badge_count_) +
             kAsbNewNotifSuffixW)
          : std::wstring(kAsbAppNameW);
  CopyTruncatedWide(nid.szTip, sizeof(nid.szTip) / sizeof(wchar_t), tip);
  if (::Shell_NotifyIconW(NIM_ADD, &nid)) {
    tray_icon_active_ = true;
  }
}

void FlutterWindow::UpdateTrayTooltip() {
  HWND hwnd = GetHandle();
  if (!hwnd || !tray_icon_active_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd;
  nid.uID = kAsbTrayIconId;
  nid.uFlags = NIF_TIP;
  const std::wstring tip =
      badge_count_ > 0
          ? (std::wstring(kAsbAppNameDashW) + std::to_wstring(badge_count_) +
             kAsbNewNotifSuffixW)
          : std::wstring(kAsbAppNameW);
  CopyTruncatedWide(nid.szTip, sizeof(nid.szTip) / sizeof(wchar_t), tip);
  ::Shell_NotifyIconW(NIM_MODIFY, &nid);
}

void FlutterWindow::ShowTrayContextMenu() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenuW(menu, MF_STRING, kAsbTrayMenuOpen, kAsbTrayOpenW);
  ::AppendMenuW(
      menu, MF_STRING, kAsbTrayMenuToggleNotif,
      notifications_enabled_ ? kAsbTrayDisableNotifW : kAsbTrayEnableNotifW);
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kAsbTrayMenuQuit, kAsbTrayQuitW);
  ::SetMenuDefaultItem(menu, kAsbTrayMenuOpen, FALSE);

  POINT pt{};
  ::GetCursorPos(&pt);
  ::SetForegroundWindow(hwnd);
  ::TrackPopupMenuEx(
      menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | TPM_LAYOUTRTL, pt.x, pt.y, hwnd,
      nullptr);
  ::PostMessageW(hwnd, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
}

void FlutterWindow::HideToTray() {
  EnsureTrayIcon();
  HWND hwnd = GetHandle();
  if (hwnd) {
    ::ShowWindow(hwnd, SW_HIDE);
  }
}

void FlutterWindow::RestoreFromTray() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  ::AllowSetForegroundWindow(ASFW_ANY);
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOW);
  }
  ::BringWindowToTop(hwnd);
  if (!::SetForegroundWindow(hwnd)) {
    ::SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    ::SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    ::SetForegroundWindow(hwnd);
  }
  SetBadgeCount(0);
  if (push_channel_) {
    push_channel_->InvokeMethod("onWindowFocused", nullptr);
  }
}

HICON FlutterWindow::CreateBadgeIcon(int count) {
  constexpr int kSize = 32;
  BITMAPINFO bi{};
  bi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bi.bmiHeader.biWidth = kSize;
  bi.bmiHeader.biHeight = -kSize;  // top-down
  bi.bmiHeader.biPlanes = 1;
  bi.bmiHeader.biBitCount = 32;
  bi.bmiHeader.biCompression = BI_RGB;

  void* bits = nullptr;
  HDC screen_dc = ::GetDC(nullptr);
  HDC mem_dc = ::CreateCompatibleDC(screen_dc);
  HBITMAP color_bmp = ::CreateDIBSection(screen_dc, &bi, DIB_RGB_COLORS, &bits,
                                         nullptr, 0);
  ::ReleaseDC(nullptr, screen_dc);
  if (!mem_dc || !color_bmp || !bits) {
    if (color_bmp) ::DeleteObject(color_bmp);
    if (mem_dc) ::DeleteDC(mem_dc);
    return nullptr;
  }

  HGDIOBJ old_bmp = ::SelectObject(mem_dc, color_bmp);
  auto* pixels = static_cast<uint32_t*>(bits);

  // Fill background circle (brand ochre #D49A00 with crisp dark rim #1A1A1A).
  for (int y = 0; y < kSize; ++y) {
    for (int x = 0; x < kSize; ++x) {
      const double dx = static_cast<double>(x) - 15.5;
      const double dy = static_cast<double>(y) - 15.5;
      const double d = std::sqrt(dx * dx + dy * dy);
      if (d <= 13.8) {
        pixels[y * kSize + x] = 0xFFD49A00u;
      } else if (d <= 15.2) {
        pixels[y * kSize + x] = 0xFF1A1A1Au;
      } else {
        pixels[y * kSize + x] = 0x00000000u;
      }
    }
  }

  const std::wstring label =
      count > 9 ? L"9+" : std::to_wstring(count);
  const int font_height = count > 9 ? -15 : -19;
  HFONT font = ::CreateFontW(font_height, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE,
                             DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                             CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY,
                             DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
  HGDIOBJ old_font = font ? ::SelectObject(mem_dc, font) : nullptr;
  ::SetBkMode(mem_dc, TRANSPARENT);
  ::SetTextColor(mem_dc, RGB(255, 255, 255));
  RECT rc{0, 0, kSize, kSize};
  ::DrawTextW(mem_dc, label.c_str(), static_cast<int>(label.size()), &rc,
              DT_CENTER | DT_VCENTER | DT_SINGLELINE);
  if (old_font) ::SelectObject(mem_dc, old_font);
  if (font) ::DeleteObject(font);
  ::GdiFlush();

  // Fix alpha channel after GDI DrawTextW (which clears alpha to 0 on text pixels).
  for (int y = 0; y < kSize; ++y) {
    for (int x = 0; x < kSize; ++x) {
      const double dx = static_cast<double>(x) - 15.5;
      const double dy = static_cast<double>(y) - 15.5;
      const double d = std::sqrt(dx * dx + dy * dy);
      uint32_t& px = pixels[y * kSize + x];
      if (d <= 14.5) {
        px = (px & 0x00FFFFFFu) | 0xFF000000u;
      } else if (d <= 15.5) {
        const uint32_t a = static_cast<uint32_t>(
            std::clamp((15.5 - d) * 255.0, 0.0, 255.0));
        px = (px & 0x00FFFFFFu) | (a << 24);
      } else {
        px = 0x00000000u;
      }
    }
  }

  ::SelectObject(mem_dc, old_bmp);
  ::DeleteDC(mem_dc);

  HBITMAP mask_bmp = ::CreateBitmap(kSize, kSize, 1, 1, nullptr);
  ICONINFO ii{};
  ii.fIcon = TRUE;
  ii.hbmMask = mask_bmp;
  ii.hbmColor = color_bmp;
  HICON icon = ::CreateIconIndirect(&ii);
  if (mask_bmp) ::DeleteObject(mask_bmp);
  ::DeleteObject(color_bmp);
  return icon;
}

void FlutterWindow::ApplyTaskbarBadge() {
  HWND hwnd = GetHandle();
  if (!hwnd || !taskbar_list_) return;
  if (badge_count_ > 0 && badge_overlay_icon_) {
    const std::wstring desc =
        std::to_wstring(badge_count_) + kAsbNewNotifSuffixW;
    taskbar_list_->SetOverlayIcon(hwnd, badge_overlay_icon_, desc.c_str());
  } else {
    taskbar_list_->SetOverlayIcon(hwnd, nullptr, L"");
  }
}

void FlutterWindow::SetBadgeCount(int count) {
  const int clamped = std::clamp(count, 0, 99);
  badge_count_ = clamped;
  if (badge_overlay_icon_) {
    ::DestroyIcon(badge_overlay_icon_);
    badge_overlay_icon_ = nullptr;
  }
  if (clamped > 0) {
    badge_overlay_icon_ = CreateBadgeIcon(clamped);
  }
  ApplyTaskbarBadge();
  UpdateTrayTooltip();
}

void FlutterWindow::ShowWindowsToastNotification(const std::wstring& title,
                                                 const std::wstring& body,
                                                 const std::string& link) {
  HWND hwnd = GetHandle();
  if (!hwnd) return;
  EnsureTrayIcon();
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
  const std::wstring tip =
      badge_count_ > 0
          ? (std::wstring(kAsbAppNameDashW) + std::to_wstring(badge_count_) +
             kAsbNewNotifSuffixW)
          : std::wstring(kAsbAppNameW);
  CopyTruncatedWide(nid.szTip, sizeof(nid.szTip) / sizeof(wchar_t), tip);
  CopyTruncatedWide(nid.szInfoTitle,
                    sizeof(nid.szInfoTitle) / sizeof(wchar_t),
                    title.empty() ? std::wstring(kAsbAppNameW) : title);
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
  if (badge_overlay_icon_) {
    ::DestroyIcon(badge_overlay_icon_);
    badge_overlay_icon_ = nullptr;
  }
  if (taskbar_list_) {
    taskbar_list_->Release();
    taskbar_list_ = nullptr;
  }
  RemoveTrayIcon();
  if (video_quote_bridge_) {
    video_quote_bridge_->Shutdown();
    video_quote_bridge_ = nullptr;
  }
  push_channel_ = nullptr;
  system_bars_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  if (HWND hwnd = GetHandle()) {
    ::RemovePropW(hwnd, kAsbInstanceWindowPropName);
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

  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    InitTaskbarList();
    ApplyTaskbarBadge();
    return 0;
  }
  if (activate_instance_msg_ != 0 && message == activate_instance_msg_) {
    RestoreFromTray();
    return 0;
  }
  if (message == kAsbVideoQuoteDispatchMsg && video_quote_bridge_) {
    video_quote_bridge_->DrainUiCallbacks();
    return 0;
  }

  switch (message) {
    case kAsbTrayCallbackMsg:
      if (lparam == NIN_BALLOONUSERCLICK) {
        RestoreFromTray();
        if (push_channel_ && !pending_notification_link_.empty()) {
          push_channel_->InvokeMethod(
              "onNotificationTap",
              std::make_unique<flutter::EncodableValue>(
                  pending_notification_link_));
          pending_notification_link_.clear();
        }
        return 0;
      }
      if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK) {
        RestoreFromTray();
        return 0;
      }
      if (lparam == WM_RBUTTONUP || lparam == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
        return 0;
      }
      break;
    case WM_COMMAND:
      if (LOWORD(wparam) == kAsbTrayMenuOpen) {
        RestoreFromTray();
        return 0;
      }
      if (LOWORD(wparam) == kAsbTrayMenuToggleNotif) {
        notifications_enabled_ = !notifications_enabled_;
        if (push_channel_) {
          push_channel_->InvokeMethod("onToggleNotifications", nullptr);
        }
        return 0;
      }
      if (LOWORD(wparam) == kAsbTrayMenuQuit) {
        force_quit_ = true;
        ::PostMessage(hwnd, WM_CLOSE, 0, 0);
        return 0;
      }
      break;
    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE && badge_count_ > 0) {
        SetBadgeCount(0);
        if (push_channel_) {
          push_channel_->InvokeMethod("onWindowFocused", nullptr);
        }
      }
      break;
    case WM_QUERYENDSESSION:
      return TRUE;
    case WM_ENDSESSION:
      if (wparam != 0) {
        force_quit_ = true;
        RemoveTrayIcon();
        ::DestroyWindow(hwnd);
        ::PostQuitMessage(0);
      }
      return 0;
    case WM_CLOSE:
      if (!force_quit_) {
        HideToTray();
        return 0;
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
