#ifndef RUNNER_ENTRADA_H_
#define RUNNER_ENTRADA_H_

#include <windows.h>

#include <optional>
#include <string>
#include <vector>

// Los archivos y enlaces de la orden con la que se abre Notekat, con las rutas
// completas. Las opciones («-…») no lo son.
std::vector<std::string> ArgumentosDeEntrada();

// Con otro Notekat del mismo ejecutable en marcha, se los entrega para que no
// haya dos escribiendo en la misma bóveda. Devuelve si los ha recogido.
bool EntregarAlAbierto(const std::vector<std::string>& argumentos);

// Lee lo que ha enviado EntregarAlAbierto. Vacío si el mensaje no es suyo.
std::optional<std::vector<std::string>> LeerEntrega(LPARAM lparam);

#endif  // RUNNER_ENTRADA_H_
