#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* canal_portapapeles;
  // Lo que ha llegado de otros programas y Dart aún no ha pedido.
  FlMethodChannel* canal_entrada;
  GPtrArray* pendientes;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Entrega a Dart, sin interpretar, el HTML copiado en otra aplicación. Si no
// lo ofrece, la respuesta es nula.
static void html_recibido_cb(GtkClipboard* portapapeles,
                             GtkSelectionData* datos,
                             gpointer user_data) {
  g_autoptr(FlMethodCall) llamada = FL_METHOD_CALL(user_data);
  gint longitud = 0;
  const guchar* bytes =
      gtk_selection_data_get_data_with_length(datos, &longitud);
  g_autoptr(FlValue) html = bytes != nullptr && longitud > 0
                                ? fl_value_new_uint8_list(bytes, longitud)
                                : fl_value_new_null();
  fl_method_call_respond_success(llamada, html, nullptr);
}

static void llamada_portapapeles_cb(FlMethodChannel* canal,
                                    FlMethodCall* llamada,
                                    gpointer user_data) {
  if (g_strcmp0(fl_method_call_get_name(llamada), "html") != 0) {
    fl_method_call_respond_not_implemented(llamada, nullptr);
    return;
  }
  gtk_clipboard_request_contents(
      gtk_clipboard_get(GDK_SELECTION_CLIPBOARD),
      gdk_atom_intern_static_string("text/html"), html_recibido_cb,
      g_object_ref(llamada));
}

static void llamada_entrada_cb(FlMethodChannel* canal,
                               FlMethodCall* llamada,
                               gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (g_strcmp0(fl_method_call_get_name(llamada), "pendientes") != 0) {
    fl_method_call_respond_not_implemented(llamada, nullptr);
    return;
  }
  g_autoptr(FlValue) lista = fl_value_new_list();
  for (guint i = 0; i < self->pendientes->len; i++) {
    const gchar* dato =
        static_cast<const gchar*>(g_ptr_array_index(self->pendientes, i));
    g_autoptr(FlValue) entrada = fl_value_new_map();
    fl_value_set_string_take(entrada, "argumento", fl_value_new_string(dato));
    fl_value_append(lista, entrada);
  }
  g_ptr_array_set_size(self->pendientes, 0);
  fl_method_call_respond_success(llamada, lista, nullptr);
}

// Implements GApplication::open. Llega también lo que se abre con Notekat ya
// en marcha: el segundo proceso lo entrega aquí y termina.
static void my_application_open(GApplication* application,
                                GFile** archivos,
                                gint cantidad,
                                const gchar* pista) {
  MyApplication* self = MY_APPLICATION(application);
  for (gint i = 0; i < cantidad; i++) {
    gchar* ruta = g_file_get_path(archivos[i]);
    g_ptr_array_add(self->pendientes,
                    ruta != nullptr ? ruta : g_file_get_uri(archivos[i]));
  }
  g_application_activate(application);
  if (self->canal_entrada != nullptr) {
    fl_method_channel_invoke_method(self->canal_entrada, "llega", nullptr,
                                    nullptr, nullptr, nullptr);
  }
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Dos procesos escribirían a la vez en la misma bóveda: volver a abrir
  // Notekat enseña la ventana que ya hay.
  GList* ventanas = gtk_application_get_windows(GTK_APPLICATION(application));
  if (ventanas != nullptr) {
    gtk_window_present(GTK_WINDOW(ventanas->data));
    return;
  }

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);
  // La aplicación dibuja su cabecera. Si el marco se retira con la ventana ya
  // creada, en Wayland GTK descuenta su sombra y encoge en cada apertura.
  gtk_window_set_decorated(window, FALSE);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "Notekat");
  gtk_window_set_icon_name(window, "notekat");
  // El portable carga el mismo icono sin instalarlo en el tema del escritorio.
  g_autofree gchar* ejecutable = g_file_read_link("/proc/self/exe", nullptr);
  if (ejecutable != nullptr) {
    g_autofree gchar* carpeta = g_path_get_dirname(ejecutable);
    g_autofree gchar* icono = g_build_filename(
        carpeta, "data", "icons", "hicolor", "512x512", "apps", "notekat.png",
        nullptr);
    g_autoptr(GError) error_icono = nullptr;
    if (!gtk_window_set_icon_from_file(window, icono, &error_icono)) {
      g_warning("No se ha podido cargar el icono de Notekat: %s",
                error_icono->message);
    }
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_clear_object(&self->canal_portapapeles);
  self->canal_portapapeles = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "notekat/portapapeles", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->canal_portapapeles, llamada_portapapeles_cb, nullptr, nullptr);

  self->canal_entrada = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "notekat/entrada", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->canal_entrada, llamada_entrada_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  // Otra bóveda en otra ventana, a petición expresa.
  gchar** entradas = self->dart_entrypoint_arguments;
  if (entradas[0] != nullptr && g_str_equal(entradas[0], "--otra-ventana")) {
    g_application_set_flags(
        application, static_cast<GApplicationFlags>(
                         g_application_get_flags(application) |
                         G_APPLICATION_NON_UNIQUE));
    entradas++;
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  // Las rutas se resuelven desde la carpeta de quien llama. Las opciones no
  // son archivos.
  g_autoptr(GPtrArray) archivos = g_ptr_array_new_with_free_func(g_object_unref);
  for (; *entradas != nullptr; entradas++) {
    if (!g_str_has_prefix(*entradas, "-")) {
      g_ptr_array_add(archivos, g_file_new_for_commandline_arg(*entradas));
    }
  }
  if (archivos->len > 0) {
    g_application_open(application,
                       reinterpret_cast<GFile**>(archivos->pdata),
                       static_cast<gint>(archivos->len), "");
  } else {
    g_application_activate(application);
  }
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->canal_portapapeles);
  g_clear_object(&self->canal_entrada);
  g_clear_pointer(&self->pendientes, g_ptr_array_unref);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->pendientes = g_ptr_array_new_with_free_func(g_free);
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  // En depuración, «flutter run» convive con el Notekat instalado.
#ifdef NDEBUG
  const int opciones = G_APPLICATION_HANDLES_OPEN;
#else
  const int opciones = G_APPLICATION_HANDLES_OPEN | G_APPLICATION_NON_UNIQUE;
#endif
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     opciones, nullptr));
}
