#include "entrada.h"

#include "utils.h"

namespace {

constexpr const wchar_t kClaseVentana[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
// «NKat»: distingue este mensaje de los de otros programas.
constexpr ULONG_PTR kMarca = 0x4E4B6174;
constexpr DWORD kMaximoBytes = 1024 * 1024;

std::wstring EjecutableDe(DWORD proceso) {
  HANDLE abierto =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, proceso);
  if (abierto == nullptr) {
    return std::wstring();
  }
  std::wstring ruta(32768, L'\0');
  DWORD longitud = static_cast<DWORD>(ruta.size());
  if (!::QueryFullProcessImageNameW(abierto, 0, ruta.data(), &longitud)) {
    longitud = 0;
  }
  ::CloseHandle(abierto);
  ruta.resize(longitud);
  return ruta;
}

// La ventana de otro proceso con este mismo ejecutable, si la hay.
HWND VentanaAbierta() {
  const DWORD propio = ::GetCurrentProcessId();
  const std::wstring ejecutable = EjecutableDe(propio);
  if (ejecutable.empty()) {
    return nullptr;
  }
  HWND ventana = nullptr;
  while ((ventana = ::FindWindowExW(nullptr, ventana, kClaseVentana,
                                    nullptr)) != nullptr) {
    DWORD proceso = 0;
    ::GetWindowThreadProcessId(ventana, &proceso);
    if (proceso != propio && EjecutableDe(proceso) == ejecutable) {
      return ventana;
    }
  }
  return nullptr;
}

std::wstring RutaCompleta(const wchar_t* argumento) {
  const std::wstring texto(argumento);
  if (texto.rfind(L"notekat:", 0) == 0 || texto.rfind(L"file:", 0) == 0) {
    return texto;
  }
  const DWORD necesaria =
      ::GetFullPathNameW(argumento, 0, nullptr, nullptr);
  if (necesaria == 0) {
    return texto;
  }
  std::wstring ruta(necesaria, L'\0');
  const DWORD escrita =
      ::GetFullPathNameW(argumento, necesaria, ruta.data(), nullptr);
  if (escrita == 0 || escrita >= necesaria) {
    return texto;
  }
  ruta.resize(escrita);
  return ruta;
}

}  // namespace

std::vector<std::string> ArgumentosDeEntrada() {
  std::vector<std::string> argumentos;
  int cantidad = 0;
  wchar_t** lista = ::CommandLineToArgvW(::GetCommandLineW(), &cantidad);
  if (lista == nullptr) {
    return argumentos;
  }
  for (int i = 1; i < cantidad; i++) {
    if (lista[i][0] == L'\0' || lista[i][0] == L'-') {
      continue;
    }
    std::string argumento = Utf8FromUtf16(RutaCompleta(lista[i]).c_str());
    if (!argumento.empty()) {
      argumentos.push_back(std::move(argumento));
    }
  }
  ::LocalFree(lista);
  return argumentos;
}

bool EntregarAlAbierto(const std::vector<std::string>& argumentos) {
  if (argumentos.empty()) {
    return false;
  }
  HWND ventana = VentanaAbierta();
  if (ventana == nullptr) {
    return false;
  }
  // Los argumentos van uno tras otro, cada uno terminado en cero.
  std::string datos;
  for (const std::string& argumento : argumentos) {
    datos += argumento;
    datos.push_back('\0');
  }
  if (datos.size() > kMaximoBytes) {
    return false;
  }
  COPYDATASTRUCT envio{};
  envio.dwData = kMarca;
  envio.cbData = static_cast<DWORD>(datos.size());
  envio.lpData = datos.data();
  DWORD_PTR respuesta = 0;
  DWORD proceso = 0;
  ::GetWindowThreadProcessId(ventana, &proceso);
  ::AllowSetForegroundWindow(proceso);
  return ::SendMessageTimeoutW(ventana, WM_COPYDATA, 0,
                               reinterpret_cast<LPARAM>(&envio),
                               SMTO_ABORTIFHUNG, 5000, &respuesta) != 0 &&
         respuesta == TRUE;
}

std::optional<std::vector<std::string>> LeerEntrega(LPARAM lparam) {
  const auto* envio = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
  if (envio == nullptr || envio->dwData != kMarca ||
      envio->lpData == nullptr || envio->cbData == 0 ||
      envio->cbData > kMaximoBytes) {
    return std::nullopt;
  }
  const std::string datos(static_cast<const char*>(envio->lpData),
                          envio->cbData);
  std::vector<std::string> argumentos;
  size_t inicio = 0;
  while (inicio < datos.size()) {
    const size_t fin = datos.find('\0', inicio);
    if (fin == std::string::npos) {
      return std::nullopt;
    }
    if (fin > inicio) {
      argumentos.push_back(datos.substr(inicio, fin - inicio));
    }
    inicio = fin + 1;
  }
  return argumentos;
}
