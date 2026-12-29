#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>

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

// Clave del registro donde se guarda la posición y el estado de la ventana
// (normal, maximizada o minimizada) entre una ejecución y la siguiente.
constexpr const wchar_t kWindowPlacementKey[] = L"Software\\MoneyBox\\Window";
// Clave usada por versiones anteriores (MoneyStorage); solo se lee como
// respaldo si todavía no existe la nueva.
constexpr const wchar_t kLegacyWindowPlacementKey[] =
    L"Software\\MoneyStorage\\Window";
constexpr const wchar_t kWindowPlacementValue[] = L"Placement";

// Convierte cualquier variante de "minimizado" en SW_SHOWMINIMIZED y deja
// solo los tres estados que nos interesa recordar.
int NormalizeShowCommand(UINT show_command) {
  switch (show_command) {
    case SW_SHOWMAXIMIZED:
      return SW_SHOWMAXIMIZED;
    case SW_SHOWMINIMIZED:
    case SW_SHOWMINNOACTIVE:
    case SW_MINIMIZE:
      return SW_SHOWMINIMIZED;
    default:
      return SW_SHOWNORMAL;
  }
}

// Ajusta el rectángulo normal guardado para que la ventana siempre abra
// completamente visible: respeta el tamaño mínimo (1024x680 lógicos), no
// supera el área de trabajo del monitor y queda dentro de ella.
void ClampToWorkArea(RECT* rect) {
  HMONITOR monitor = MonitorFromRect(rect, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor, &info)) {
    return;
  }
  const RECT work = info.rcWork;
  const int work_width = work.right - work.left;
  const int work_height = work.bottom - work.top;
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const double scale = dpi / 96.0;
  const int min_width = Scale(1024, scale);
  const int min_height = Scale(680, scale);

  int width = rect->right - rect->left;
  int height = rect->bottom - rect->top;
  if (width < min_width) width = min_width;
  if (height < min_height) height = min_height;
  if (width > work_width) width = work_width;
  if (height > work_height) height = work_height;

  int left = rect->left;
  int top = rect->top;
  if (left + width > work.right) left = work.right - width;
  if (top + height > work.bottom) top = work.bottom - height;
  if (left < work.left) left = work.left;
  if (top < work.top) top = work.top;

  rect->left = left;
  rect->top = top;
  rect->right = left + width;
  rect->bottom = top + height;
}

// Lee la última posición/estado guardados. Devuelve false si no hay datos
// válidos (primer arranque, valor corrupto o de otra versión).
bool LoadSavedPlacement(WINDOWPLACEMENT* placement, int* show_command) {
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kWindowPlacementKey, 0, KEY_QUERY_VALUE,
                    &key) != ERROR_SUCCESS) {
    if (RegOpenKeyExW(HKEY_CURRENT_USER, kLegacyWindowPlacementKey, 0,
                      KEY_QUERY_VALUE, &key) != ERROR_SUCCESS) {
      return false;
    }
  }
  WINDOWPLACEMENT stored{};
  DWORD type = 0;
  DWORD bytes = sizeof(stored);
  const LONG result =
      RegQueryValueExW(key, kWindowPlacementValue, nullptr, &type,
                       reinterpret_cast<LPBYTE>(&stored), &bytes);
  RegCloseKey(key);
  if (result != ERROR_SUCCESS || type != REG_BINARY ||
      bytes != sizeof(stored) || stored.length != sizeof(WINDOWPLACEMENT)) {
    return false;
  }
  if (stored.rcNormalPosition.right <= stored.rcNormalPosition.left ||
      stored.rcNormalPosition.bottom <= stored.rcNormalPosition.top) {
    return false;
  }

  ClampToWorkArea(&stored.rcNormalPosition);
  stored.length = sizeof(WINDOWPLACEMENT);
  stored.flags = 0;
  *show_command = NormalizeShowCommand(stored.showCmd);
  // El rectángulo normal se aplica oculto en ApplySavedPlacement(), que deja
  // la ventana ya maximizada (sin mostrarla) si ése era su estado; Show() solo
  // la hace visible en el estado recordado.
  stored.showCmd = SW_SHOWNORMAL;
  *placement = stored;
  return true;
}

void SaveCurrentPlacement(HWND window) {
  if (!window) {
    return;
  }
  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  if (!GetWindowPlacement(window, &placement)) {
    return;
  }
  placement.showCmd = static_cast<UINT>(NormalizeShowCommand(placement.showCmd));

  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kWindowPlacementKey, 0, nullptr, 0,
                      KEY_SET_VALUE, nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  RegSetValueExW(key, kWindowPlacementValue, 0, REG_BINARY,
                 reinterpret_cast<const BYTE*>(&placement),
                 sizeof(placement));
  RegCloseKey(key);
}

// Obtiene una métrica del sistema (bordes, barras, etc.) escalada al DPI del
// monitor indicado. Usa GetSystemMetricsForDpi si el sistema lo admite y, si
// no, recurre a GetSystemMetrics.
int SystemMetricForDpi(int index, UINT dpi) {
  using GetSystemMetricsForDpiFn = int(WINAPI*)(int, UINT);
  static GetSystemMetricsForDpiFn get_for_dpi =
      reinterpret_cast<GetSystemMetricsForDpiFn>(GetProcAddress(
          GetModuleHandleW(L"user32.dll"), "GetSystemMetricsForDpi"));
  if (get_for_dpi != nullptr) {
    return get_for_dpi(index, dpi);
  }
  return GetSystemMetrics(index);
}

// Coloca la ventana (todavía oculta) en su rectángulo normal guardado y, si
// se cerró maximizada, la deja ya maximizada antes de crear el contenido de
// Flutter. Así el primer fotograma se dibuja al tamaño definitivo y no se
// produce el destello blanco al redimensionar la vista justo después de
// mostrarla. No se usa SetWindowPlacement porque ese API muestra la ventana.
void ApplySavedPlacement(HWND window, const WINDOWPLACEMENT& placement,
                         int show_command) {
  const RECT normal = placement.rcNormalPosition;
  const int normal_width = normal.right - normal.left;
  const int normal_height = normal.bottom - normal.top;

  if (show_command != SW_SHOWMAXIMIZED) {
    SetWindowPos(window, nullptr, normal.left, normal.top, normal_width,
                 normal_height, SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOREDRAW);
    return;
  }

  HMONITOR monitor = MonitorFromRect(&normal, MONITOR_DEFAULTTONEAREST);
  RECT maximized = normal;
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (GetMonitorInfoW(monitor, &info)) {
    const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    // Una ventana maximizada ocupa el área de trabajo más el borde invisible
    // que Windows deja fuera de la pantalla (marco + borde relleno).
    const int frame_x = SystemMetricForDpi(SM_CXFRAME, dpi) +
                        SystemMetricForDpi(SM_CXPADDEDBORDER, dpi);
    const int frame_y = SystemMetricForDpi(SM_CYFRAME, dpi) +
                        SystemMetricForDpi(SM_CXPADDEDBORDER, dpi);
    maximized.left = info.rcWork.left - frame_x;
    maximized.top = info.rcWork.top - frame_y;
    maximized.right = info.rcWork.right + frame_x;
    maximized.bottom = info.rcWork.bottom + frame_y;
  }

  // Primero fijamos el rectángulo normal (Windows lo usará al restaurar) y
  // después el estilo y el rectángulo de ventana maximizada.
  SetWindowPos(window, nullptr, normal.left, normal.top, normal_width,
               normal_height, SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOREDRAW);
  const LONG_PTR style = GetWindowLongPtr(window, GWL_STYLE);
  SetWindowLongPtr(window, GWL_STYLE, style | WS_MAXIMIZE);
  SetWindowPos(window, nullptr, maximized.left, maximized.top,
               maximized.right - maximized.left,
               maximized.bottom - maximized.top,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_NOREDRAW);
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
  HICON icon_ = nullptr;
  HICON icon_small_ = nullptr;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASSEXW window_class{};
    window_class.cbSize = sizeof(window_class);
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    // Iconos de la aplicación (barra de título, Alt+Tab y barra de tareas).
    // Se cargan del recurso ICO con el tamaño adecuado para cada uso.
    icon_ = static_cast<HICON>(LoadImage(
        window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON), IMAGE_ICON,
        GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON),
        LR_DEFAULTCOLOR));
    icon_small_ = static_cast<HICON>(LoadImage(
        window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
        LR_DEFAULTCOLOR));
    if (!icon_) {
      icon_ = LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    }
    if (!icon_small_) {
      icon_small_ = icon_;
    }
    window_class.hIcon = icon_;
    window_class.hIconSm = icon_small_;
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClassExW(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  if (icon_small_ && icon_small_ != icon_) {
    DestroyIcon(icon_small_);
  }
  if (icon_) {
    DestroyIcon(icon_);
  }
  icon_ = nullptr;
  icon_small_ = nullptr;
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

  int window_x = Scale(origin.x, scale_factor);
  int window_y = Scale(origin.y, scale_factor);
  int window_width = Scale(size.width, scale_factor);
  int window_height = Scale(size.height, scale_factor);

  // Ajusta la ventana al área de trabajo del monitor (sin barra de tareas)
  // para que la aplicación siempre abra completamente visible.
  RECT work_area;
  if (::SystemParametersInfo(SPI_GETWORKAREA, 0, &work_area, 0)) {
    const int max_width =
        static_cast<int>((work_area.right - work_area.left) * 0.94);
    const int max_height =
        static_cast<int>((work_area.bottom - work_area.top) * 0.94);
    if (window_width > max_width) window_width = max_width;
    if (window_height > max_height) window_height = max_height;
    if (window_x + window_width > work_area.right) {
      window_x = work_area.right - window_width;
    }
    if (window_y + window_height > work_area.bottom) {
      window_y = work_area.bottom - window_height;
    }
    if (window_x < work_area.left) window_x = work_area.left;
    if (window_y < work_area.top) window_y = work_area.top;
  }

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      window_x, window_y, window_width, window_height,
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  // La barra de tareas y la barra de título usan estos iconos desde el primer
  // fotograma, antes de que Flutter termine de dibujar.
  auto big_icon = reinterpret_cast<HICON>(GetClassLongPtr(window, GCLP_HICON));
  auto small_icon =
      reinterpret_cast<HICON>(GetClassLongPtr(window, GCLP_HICONSM));
  if (big_icon) {
    SendMessage(window, WM_SETICON, ICON_BIG,
                reinterpret_cast<LPARAM>(big_icon));
  }
  if (small_icon) {
    SendMessage(window, WM_SETICON, ICON_SMALL,
                reinterpret_cast<LPARAM>(small_icon));
    SendMessage(window, WM_SETICON, ICON_SMALL2,
                reinterpret_cast<LPARAM>(small_icon));
  }

  // Restaura la última posición y el último estado (normal, maximizada o
  // minimizada) guardados al cerrar la ventana.
  WINDOWPLACEMENT placement{};
  int show_command = SW_SHOWNORMAL;
  if (LoadSavedPlacement(&placement, &show_command)) {
    ApplySavedPlacement(window, placement, show_command);
    show_command_ = show_command;
    saved_placement_ = placement;
    has_saved_placement_ = true;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  if (!window_handle_) {
    return false;
  }
  const bool was_visible = ShowWindow(window_handle_, show_command_) != FALSE;
  if (show_command_ == SW_SHOWMAXIMIZED && has_saved_placement_) {
    // Al pre-maximizar la ventana oculta, Windows puede perder el rectángulo
    // normal guardado. Lo reafirmamos ahora que ya está visible y maximizada:
    // SetWindowPlacement con SW_SHOWMAXIMIZED no cambia el tamaño ni provoca
    // parpadeo, solo fija la posición y el tamaño que tendrá al restaurarse.
    WINDOWPLACEMENT placement = saved_placement_;
    placement.length = sizeof(placement);
    placement.flags = 0;
    placement.showCmd = SW_SHOWMAXIMIZED;
    SetWindowPlacement(window_handle_, &placement);
  }
  return was_visible;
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
    case WM_DESTROY:
      // Guardamos el estado (normal, maximizada o minimizada) y la posición
      // antes de que desaparezca la ventana.
      SaveCurrentPlacement(hwnd);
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
    case WM_GETMINMAXINFO: {
      // Tamaño mínimo de la ventana (en píxeles físicos según el DPI) para que
      // la barra lateral y las páginas sigan siendo utilizables.
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
      double scale = dpi / 96.0;
      info->ptMinTrackSize.x = Scale(1024, scale);
      info->ptMinTrackSize.y = Scale(680, scale);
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

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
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
