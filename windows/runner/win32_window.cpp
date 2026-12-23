#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <shellapi.h>
#include <windowsx.h>

#include <cwchar>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

constexpr int kAutoHideTaskbarThicknessPx = 2;

// Resolves the maximized window rect for |monitor|, shrinking any monitor edge
// that hosts an auto-hidden Windows taskbar by 2px so hovering at that screen
// edge still wakes Explorer's taskbar instead of being swallowed by our window.
RECT ResolveMaximizedWorkRect(HMONITOR monitor, const MONITORINFO& mi) {
  RECT rect = mi.rcWork;

  APPBARDATA state_abd{};
  state_abd.cbSize = sizeof(state_abd);
  const UINT_PTR state = SHAppBarMessage(ABM_GETSTATE, &state_abd);
  if ((state & ABS_AUTOHIDE) == 0) {
    return rect;
  }

  auto has_autohide_bar = [&mi](UINT edge) -> bool {
    APPBARDATA abd{};
    abd.cbSize = sizeof(abd);
    abd.uEdge = edge;
    abd.rc = mi.rcMonitor;
    return SHAppBarMessage(ABM_GETAUTOHIDEBAREX, &abd) != 0;
  };

  bool on_bottom = has_autohide_bar(ABE_BOTTOM);
  bool on_top = has_autohide_bar(ABE_TOP);
  bool on_left = has_autohide_bar(ABE_LEFT);
  bool on_right = has_autohide_bar(ABE_RIGHT);

  auto mark_edge_from_rect = [&mi, &on_bottom, &on_top, &on_left,
                              &on_right](const RECT& tr) {
    if ((tr.right - tr.left) >= (tr.bottom - tr.top)) {
      if ((tr.top - mi.rcMonitor.top) < (mi.rcMonitor.bottom - tr.bottom)) {
        on_top = true;
      } else {
        on_bottom = true;
      }
    } else {
      if ((tr.left - mi.rcMonitor.left) < (mi.rcMonitor.right - tr.right)) {
        on_left = true;
      } else {
        on_right = true;
      }
    }
  };

  // Fallback 1: Primary monitor Shell_TrayWnd (Windows 10/11 can return 0
  // from ABM_GETAUTOHIDEBAREX for the primary taskbar).
  if (!on_bottom && !on_top && !on_left && !on_right) {
    HWND primary_tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    if (primary_tray != nullptr &&
        MonitorFromWindow(primary_tray, MONITOR_DEFAULTTONEAREST) == monitor) {
      APPBARDATA pos_abd{};
      pos_abd.cbSize = sizeof(pos_abd);
      pos_abd.hWnd = primary_tray;
      if (SHAppBarMessage(ABM_GETTASKBARPOS, &pos_abd) != 0) {
        switch (pos_abd.uEdge) {
          case ABE_TOP:
            on_top = true;
            break;
          case ABE_BOTTOM:
            on_bottom = true;
            break;
          case ABE_LEFT:
            on_left = true;
            break;
          case ABE_RIGHT:
            on_right = true;
            break;
          default:
            break;
        }
      }
      if (!on_bottom && !on_top && !on_left && !on_right) {
        RECT tr{};
        if (GetWindowRect(primary_tray, &tr)) {
          mark_edge_from_rect(tr);
        }
      }
    }
  }

  // Fallback 2: Secondary monitors where ABM_GETAUTOHIDEBAREX does not always
  // report Shell_SecondaryTrayWnd on Windows 10/11.
  if (!on_bottom && !on_top && !on_left && !on_right) {
    HWND sec = nullptr;
    while ((sec = FindWindowExW(nullptr, sec, L"Shell_SecondaryTrayWnd",
                                nullptr)) != nullptr) {
      if (MonitorFromWindow(sec, MONITOR_DEFAULTTONEAREST) == monitor) {
        RECT tr{};
        if (GetWindowRect(sec, &tr)) {
          mark_edge_from_rect(tr);
        }
        break;
      }
    }
  }

  // Fallback 3: Windows 11 single-monitor XAML safety net when auto-hide is
  // active and the work area equals the full monitor rect.
  if (!on_bottom && !on_top && !on_left && !on_right &&
      EqualRect(&mi.rcWork, &mi.rcMonitor)) {
    on_bottom = true;
  }

  if (on_bottom && rect.bottom == mi.rcMonitor.bottom) {
    rect.bottom -= kAutoHideTaskbarThicknessPx;
  }
  if (on_top && rect.top == mi.rcMonitor.top) {
    rect.top += kAutoHideTaskbarThicknessPx;
  }
  if (on_left && rect.left == mi.rcMonitor.left) {
    rect.left += kAutoHideTaskbarThicknessPx;
  }
  if (on_right && rect.right == mi.rcMonitor.right) {
    rect.right -= kAutoHideTaskbarThicknessPx;
  }

  return rect;
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  int window_width = Scale(size.width, scale_factor);
  int window_height = Scale(size.height, scale_factor);
  int window_x = Scale(origin.x, scale_factor);
  int window_y = Scale(origin.y, scale_factor);

  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (GetMonitorInfoW(monitor, &mi)) {
    const int work_w = mi.rcWork.right - mi.rcWork.left;
    const int work_h = mi.rcWork.bottom - mi.rcWork.top;
    if (window_width > work_w) window_width = work_w;
    if (window_height > work_h) window_height = work_h;
    window_x = mi.rcWork.left + (work_w - window_width) / 2;
    window_y = mi.rcWork.top + (work_h - window_height) / 2;
  }

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      window_x, window_y, window_width, window_height,
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  HINSTANCE instance = GetModuleHandle(nullptr);
  HICON big_icon = static_cast<HICON>(LoadImageW(
      instance, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0));
  HICON small_icon = static_cast<HICON>(LoadImageW(
      instance, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
  if (big_icon) {
    SendMessage(window, WM_SETICON, ICON_BIG,
                reinterpret_cast<LPARAM>(big_icon));
  }
  if (small_icon) {
    SendMessage(window, WM_SETICON, ICON_SMALL,
                reinterpret_cast<LPARAM>(small_icon));
  }

  // Keep native drop shadow and Windows 11 rounded corners on a custom
  // frameless titlebar by extending a 1px DWM frame into the client area.
  MARGINS margins = {0, 0, 1, 0};
  DwmExtendFrameIntoClientArea(window, &margins);
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                   SWP_NOACTIVATE);

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_GETMINMAXINFO: {
      auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
      HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
      double scale_factor = dpi / 96.0;
      mmi->ptMinTrackSize.x = Scale(420, scale_factor);
      mmi->ptMinTrackSize.y = Scale(640, scale_factor);
      if (!is_fullscreen_) {
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (GetMonitorInfoW(monitor, &mi)) {
          const RECT work = ResolveMaximizedWorkRect(monitor, mi);
          mmi->ptMaxPosition.x = work.left - mi.rcMonitor.left;
          mmi->ptMaxPosition.y = work.top - mi.rcMonitor.top;
          mmi->ptMaxSize.x = work.right - work.left;
          mmi->ptMaxSize.y = work.bottom - work.top;
        }
      }
      return 0;
    }

    case WM_NCCALCSIZE: {
      if (wparam == TRUE) {
        if (is_fullscreen_) {
          return 0;
        }
        auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
        if (::IsZoomed(hwnd)) {
          HMONITOR monitor =
              MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
          MONITORINFO mi{};
          mi.cbSize = sizeof(mi);
          if (GetMonitorInfoW(monitor, &mi)) {
            params->rgrc[0] = ResolveMaximizedWorkRect(monitor, mi);
          }
        }
        return 0;
      }
      break;
    }

    case WM_NCHITTEST: {
      if (!is_fullscreen_ && !::IsZoomed(hwnd)) {
        RECT rc{};
        GetWindowRect(hwnd, &rc);
        const int x = GET_X_LPARAM(lparam);
        const int y = GET_Y_LPARAM(lparam);
        HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
        int border = Scale(6, dpi / 96.0);
        if (border < 6) border = 6;

        const bool left = x >= rc.left && x < rc.left + border;
        const bool right = x < rc.right && x >= rc.right - border;
        const bool top = y >= rc.top && y < rc.top + border;
        const bool bottom = y < rc.bottom && y >= rc.bottom - border;

        if (top && left) return HTTOPLEFT;
        if (top && right) return HTTOPRIGHT;
        if (bottom && left) return HTBOTTOMLEFT;
        if (bottom && right) return HTBOTTOMRIGHT;
        if (top) return HTTOP;
        if (bottom) return HTBOTTOM;
        if (left) return HTLEFT;
        if (right) return HTRIGHT;
      }
      return HTCLIENT;
    }

    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_SETTINGCHANGE: {
      const bool is_tray_settings =
          lparam != 0 &&
          wcscmp(reinterpret_cast<const wchar_t*>(lparam), L"TraySettings") ==
              0;
      if ((wparam == SPI_SETWORKAREA || is_tray_settings) && ::IsZoomed(hwnd) &&
          !is_fullscreen_) {
        HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (GetMonitorInfoW(monitor, &mi)) {
          const RECT work = ResolveMaximizedWorkRect(monitor, mi);
          SetWindowPos(hwnd, nullptr, work.left, work.top,
                       work.right - work.left, work.bottom - work.top,
                       SWP_FRAMECHANGED | SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      break;
    }

    case WM_DISPLAYCHANGE:
      if (::IsZoomed(hwnd) && !is_fullscreen_) {
        HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (GetMonitorInfoW(monitor, &mi)) {
          const RECT work = ResolveMaximizedWorkRect(monitor, mi);
          SetWindowPos(hwnd, nullptr, work.left, work.top,
                       work.right - work.left, work.bottom - work.top,
                       SWP_FRAMECHANGED | SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      break;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (child_content_ && child_orig_wndproc_) {
    SetWindowLongPtrW(child_content_, GWLP_WNDPROC,
                      reinterpret_cast<LONG_PTR>(child_orig_wndproc_));
    RemovePropW(child_content_, L"AsbWin32Parent");
    child_orig_wndproc_ = nullptr;
  }

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

// static
LRESULT CALLBACK Win32Window::ChildWndProc(HWND hwnd,
                                           UINT message,
                                           WPARAM wparam,
                                           LPARAM lparam) noexcept {
  auto* that =
      reinterpret_cast<Win32Window*>(GetPropW(hwnd, L"AsbWin32Parent"));
  if (!that) {
    return DefWindowProcW(hwnd, message, wparam, lparam);
  }
  if (message == WM_NCHITTEST && that->window_handle_ && !that->is_fullscreen_ &&
      !::IsZoomed(that->window_handle_)) {
    RECT rc{};
    if (GetWindowRect(that->window_handle_, &rc)) {
      const int x = GET_X_LPARAM(lparam);
      const int y = GET_Y_LPARAM(lparam);
      HMONITOR monitor =
          MonitorFromWindow(that->window_handle_, MONITOR_DEFAULTTONEAREST);
      UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
      int border = Scale(6, dpi / 96.0);
      if (border < 6) border = 6;
      if (x < rc.left + border || x >= rc.right - border ||
          y < rc.top + border || y >= rc.bottom - border) {
        return HTTRANSPARENT;
      }
    }
  }
  WNDPROC orig = that->child_orig_wndproc_;
  if (message == WM_NCDESTROY) {
    SetWindowLongPtrW(hwnd, GWLP_WNDPROC, reinterpret_cast<LONG_PTR>(orig));
    RemovePropW(hwnd, L"AsbWin32Parent");
    if (that->child_content_ == hwnd) {
      that->child_content_ = nullptr;
      that->child_orig_wndproc_ = nullptr;
    }
  }
  return orig ? CallWindowProcW(orig, hwnd, message, wparam, lparam)
              : DefWindowProcW(hwnd, message, wparam, lparam);
}

bool Win32Window::ToggleFullscreen() {
  if (!window_handle_) return false;
  if (!is_fullscreen_) {
    pre_fullscreen_style_ = GetWindowLongPtrW(window_handle_, GWL_STYLE);
    pre_fullscreen_placement_.length = sizeof(WINDOWPLACEMENT);
    GetWindowPlacement(window_handle_, &pre_fullscreen_placement_);
    HMONITOR monitor =
        MonitorFromWindow(window_handle_, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (GetMonitorInfoW(monitor, &mi)) {
      is_fullscreen_ = true;
      const LONG_PTR fs_style =
          (pre_fullscreen_style_ &
           ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE | WS_MINIMIZE)) |
          WS_POPUP | WS_VISIBLE;
      SetWindowLongPtrW(window_handle_, GWL_STYLE, fs_style);
      MARGINS no_margins = {0, 0, 0, 0};
      DwmExtendFrameIntoClientArea(window_handle_, &no_margins);
      const int fs_w = mi.rcMonitor.right - mi.rcMonitor.left;
      const int fs_h = mi.rcMonitor.bottom - mi.rcMonitor.top;
      SetWindowPos(window_handle_, HWND_TOP, mi.rcMonitor.left,
                   mi.rcMonitor.top, fs_w, fs_h,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
      if (child_content_ != nullptr) {
        MoveWindow(child_content_, 0, 0, fs_w, fs_h, TRUE);
      }
    }
  } else {
    is_fullscreen_ = false;
    SetWindowLongPtrW(window_handle_, GWL_STYLE, pre_fullscreen_style_);
    MARGINS margins = {0, 0, 1, 0};
    DwmExtendFrameIntoClientArea(window_handle_, &margins);
    SetWindowPlacement(window_handle_, &pre_fullscreen_placement_);
    SetWindowPos(window_handle_, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                     SWP_FRAMECHANGED);
  }
  return is_fullscreen_;
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  if (content && !child_orig_wndproc_) {
    SetPropW(content, L"AsbWin32Parent", this);
    child_orig_wndproc_ = reinterpret_cast<WNDPROC>(
        SetWindowLongPtrW(content, GWLP_WNDPROC,
                          reinterpret_cast<LONG_PTR>(Win32Window::ChildWndProc)));
  }
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}
