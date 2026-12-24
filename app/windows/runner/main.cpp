#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Una Vista per volta: due aperte insieme si sovrascriverebbero i dati. Se ce
// n'è già una la porta davanti e restituisce false; se si sta chiudendo (o
// aprendo) aspetta fino a 10 secondi. L'installer riconosce Vista aperta dallo
// stesso mutex.
bool IsOnlyInstance() {
  const HANDLE mutex = ::CreateMutexW(nullptr, FALSE, L"VistaAperta");
  if (mutex == nullptr) {
    return true;
  }
  for (int i = 0; i < 100; ++i) {
    if (::WaitForSingleObject(mutex, 100) != WAIT_TIMEOUT) {
      return true;
    }
    const HWND open =
        ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Vista");
    if (open != nullptr) {
      if (::IsIconic(open)) {
        ::ShowWindow(open, SW_RESTORE);
      }
      ::SetForegroundWindow(open);
      return false;
    }
  }
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
#ifndef _DEBUG
  if (!IsOnlyInstance()) {
    return EXIT_SUCCESS;
  }
#endif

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
  Win32Window::Size size(1440, 860);
  if (!window.Create(L"Vista", origin, size)) {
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
