#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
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
  // Phone-portrait default window size (roughly 9:19.5).
  Win32Window::Size size(430, 930);
  if (!window.Create(L"\u8d63\u9752\u4e8c\u8bfe\u4ee3\u7406\u5e73\u53f0", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  // Center the window on the monitor's work area, shrinking it proportionally
  // when the default portrait size does not fit.
  HWND hwnd = window.GetHandle();
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO monitor_info = {sizeof(MONITORINFO)};
  if (::GetMonitorInfo(monitor, &monitor_info)) {
    RECT window_rect;
    if (::GetWindowRect(hwnd, &window_rect)) {
      int width = window_rect.right - window_rect.left;
      int height = window_rect.bottom - window_rect.top;
      const int work_width = monitor_info.rcWork.right - monitor_info.rcWork.left;
      const int work_height = monitor_info.rcWork.bottom - monitor_info.rcWork.top;
      const int max_width = work_width - 32;
      const int max_height = work_height - 32;
      if (width > max_width || height > max_height) {
        const double scale = std::min(
            static_cast<double>(max_width) / width,
            static_cast<double>(max_height) / height);
        width = static_cast<int>(width * scale);
        height = static_cast<int>(height * scale);
        ::SetWindowPos(hwnd, nullptr, 0, 0, width, height,
                       SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      }
      ::SetWindowPos(
          hwnd, nullptr,
          monitor_info.rcWork.left + (work_width - width) / 2,
          monitor_info.rcWork.top + (work_height - height) / 2,
          0, 0, SWP_NOZORDER | SWP_NOSIZE);
    }
  }

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
