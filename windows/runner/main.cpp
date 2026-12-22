#include <app_links/app_links_plugin_c_api.h>
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

struct WindowSearchContext {
  HWND found = nullptr;
};

BOOL CALLBACK EnumAsbWindowsProc(HWND hwnd, LPARAM lparam) {
  auto* ctx = reinterpret_cast<WindowSearchContext*>(lparam);
  if (::GetPropW(hwnd, kAsbInstanceWindowPropName) != nullptr) {
    ctx->found = hwnd;
    return FALSE;
  }
  return TRUE;
}

HWND FindExistingAsbWindow() {
  WindowSearchContext ctx{};
  ::EnumWindows(EnumAsbWindowsProc, reinterpret_cast<LPARAM>(&ctx));
  if (ctx.found != nullptr) {
    return ctx.found;
  }
  return ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW",
                       L"\u0646\u0634\u0631 \u0627\u0633\u0628");
}

struct ScopedMutex {
  HANDLE handle = nullptr;
  explicit ScopedMutex(HANDLE h) : handle(h) {}
  ScopedMutex(const ScopedMutex&) = delete;
  ScopedMutex& operator=(const ScopedMutex&) = delete;
  ~ScopedMutex() {
    if (handle != nullptr) {
      ::ReleaseMutex(handle);
      ::CloseHandle(handle);
    }
  }
};

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kAsbSingleInstanceMutexName);
  const DWORD mutex_error = ::GetLastError();
  if (single_instance_mutex != nullptr &&
      mutex_error == ERROR_ALREADY_EXISTS) {
    HWND existing = nullptr;
    for (int attempt = 0; attempt < 20; ++attempt) {
      existing = FindExistingAsbWindow();
      if (existing != nullptr) {
        break;
      }
      ::Sleep(50);
    }
    if (existing != nullptr) {
      DWORD existing_pid = 0;
      ::GetWindowThreadProcessId(existing, &existing_pid);
      if (existing_pid != 0) {
        ::AllowSetForegroundWindow(existing_pid);
      }
      SendAppLink(existing);
      const UINT activate_msg =
          ::RegisterWindowMessageW(kAsbActivateInstanceMsgName);
      if (activate_msg != 0) {
        ::PostMessageW(existing, activate_msg, 0, 0);
      }
      if (!::IsWindowVisible(existing)) {
        ::ShowWindow(existing, SW_SHOW);
      }
      if (::IsIconic(existing)) {
        ::ShowWindow(existing, SW_RESTORE);
      }
      ::SetForegroundWindow(existing);
    }
    ::CloseHandle(single_instance_mutex);
    return EXIT_SUCCESS;
  }
  ScopedMutex single_instance_guard(single_instance_mutex);
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 800);
  if (!window.Create(L"\u0646\u0634\u0631 \u0627\u0633\u0628", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
