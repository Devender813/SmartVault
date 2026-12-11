#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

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
  flutter::MethodChannel<flutter::EncodableValue> storage(
      flutter_controller_->engine()->messenger(), "smartvault/storage",
      &flutter::StandardMethodCodec::GetInstance());
  storage.SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() != "getStorageStats") {
      result->NotImplemented();
      return;
    }
    wchar_t windows_path[MAX_PATH] = {};
    wchar_t volume[MAX_PATH] = {};
    ULARGE_INTEGER total = {}, free = {};
    const UINT length = GetWindowsDirectoryW(windows_path, MAX_PATH);
    if (!length || length >= MAX_PATH ||
        !GetVolumePathNameW(windows_path, volume, MAX_PATH) ||
        !GetDiskFreeSpaceExW(volume, &free, &total, nullptr)) {
      result->Error("STORAGE_UNAVAILABLE", "Windows could not read the system volume.");
      return;
    }
    using Value = flutter::EncodableValue;
    flutter::EncodableMap stats;
    stats[Value("totalBytes")] = Value(static_cast<int64_t>(total.QuadPart));
    stats[Value("usedBytes")] = Value(static_cast<int64_t>(total.QuadPart - free.QuadPart));
    stats[Value("availableBytes")] = Value(static_cast<int64_t>(free.QuadPart));
    // System drive roots are represented by their ASCII drive letter and colon.
    if (volume[1] == L':') {
      stats[Value("volume")] = Value(std::string(1, static_cast<char>(volume[0])) + ":");
    }
    result->Success(Value(stats));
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
