#include "flutter_window.h"

#include <algorithm>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool dark)
    : project_(project), dark_(dark) {}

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
  EmitRunnerTiming("engine_created");
  SetFrameTheme(dark_);
  window_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "miccamwatch/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HWND hwnd = GetHandle();
        if (call.method_name() == "setTheme" && call.arguments() &&
            std::holds_alternative<bool>(*call.arguments())) {
          SetFrameTheme(std::get<bool>(*call.arguments()));
          result->Success();
        } else if (call.method_name() == "systemAppsDark") {
          result->Success(flutter::EncodableValue(SystemAppsDark()));
        } else if (call.method_name() == "startDrag") {
          if (hwnd) {
            ReleaseCapture();
            PostMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          }
          result->Success();
        } else if (call.method_name() == "minimize") {
          if (hwnd) ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (call.method_name() == "toggleMaximize") {
          if (hwnd) ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
          result->Success();
        } else if (call.method_name() == "isMaximized") {
          result->Success(flutter::EncodableValue(hwnd ? (IsZoomed(hwnd) != FALSE) : false));
        } else if (call.method_name() == "close") {
          if (hwnd) PostMessageW(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  // Force WM_NCCALCSIZE(wParam=TRUE) immediately so the native caption bar
  // is removed before the window is shown.
  if (HWND hwnd = GetHandle()) {
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                     SWP_NOZORDER | SWP_NOACTIVATE);
  }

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
  window_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_NCCALCSIZE && wparam == TRUE) {
    // Integrate a custom 40 px Flutter title bar while preserving native
    // resize borders, Windows Snap, rounded corners and multi-monitor DPI.
    auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    if (IsZoomed(hwnd)) {
      MONITORINFO mi = {};
      mi.cbSize = sizeof(mi);
      if (GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mi)) {
        params->rgrc[0] = mi.rcWork;
      }
    } else {
      const UINT raw_dpi = FlutterDesktopGetDpiForHWND(hwnd);
      const UINT dpi = raw_dpi > 0 ? raw_dpi : 96;
      const int frame_x = GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) +
                          GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      const int frame_y = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                          GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      params->rgrc[0].left += frame_x;
      params->rgrc[0].right -= frame_x;
      params->rgrc[0].bottom -= frame_y;
    }
    return 0;
  }
  if (message == WM_NCACTIVATE) {
    // Prevent Win32 from repainting a stale non-client caption bar on focus changes.
    return DefWindowProcW(hwnd, message, wparam, -1);
  }
  if (message == WM_NCHITTEST && !IsZoomed(hwnd)) {
    const LRESULT hit = DefWindowProcW(hwnd, message, wparam, lparam);
    if (hit == HTCLIENT) {
      POINT pt = {static_cast<LONG>(static_cast<short>(LOWORD(lparam))),
                  static_cast<LONG>(static_cast<short>(HIWORD(lparam)))};
      RECT rc = {};
      GetWindowRect(hwnd, &rc);
      const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
      const int resize_border = MulDiv(5, dpi > 0 ? dpi : 96, 96);
      if (pt.y >= rc.top && pt.y < rc.top + resize_border) {
        if (pt.x < rc.left + resize_border * 2) return HTTOPLEFT;
        if (pt.x >= rc.right - resize_border * 2) return HTTOPRIGHT;
        return HTTOP;
      }
    }
    return hit;
  }
  if (message == WM_SIZE && window_channel_) {
    window_channel_->InvokeMethod(
        "windowMaximized",
        std::make_unique<flutter::EncodableValue>(IsZoomed(hwnd) != FALSE));
  }
  if ((message == WM_SETTINGCHANGE || message == WM_THEMECHANGED) &&
      window_channel_) {
    window_channel_->InvokeMethod("systemAppsDark",
        std::make_unique<flutter::EncodableValue>(SystemAppsDark()));
  }
  if (message == WM_GETMINMAXINFO) {
    const UINT window_dpi = GetDpiForWindow(hwnd);
    const UINT dpi = window_dpi == 0 ? 96 : window_dpi;
    RECT minimum = {0, 0, MulDiv(640, static_cast<int>(dpi), 96),
                    MulDiv(440, static_cast<int>(dpi), 96)};
    AdjustWindowRectExForDpi(
        &minimum, static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE)), FALSE,
        static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_EXSTYLE)), dpi);
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    limits->ptMinTrackSize.x = minimum.right - minimum.left;
    limits->ptMinTrackSize.y = minimum.bottom - minimum.top;
    MONITORINFO monitor_info = {};
    monitor_info.cbSize = sizeof(monitor_info);
    if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &monitor_info)) {
      const RECT& work = monitor_info.rcWork;
      limits->ptMinTrackSize.x = std::min(limits->ptMinTrackSize.x, work.right - work.left);
      limits->ptMinTrackSize.y = std::min(limits->ptMinTrackSize.y, work.bottom - work.top);
    }
    return 0;
  }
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
