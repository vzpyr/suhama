#include "mpris_service.h"

#include <gtk/gtk.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <utility>

namespace {

constexpr const gchar* kBusName = "org.mpris.MediaPlayer2.com.vzpyr.suhama";
constexpr const gchar* kObjectPath = "/org/mpris/MediaPlayer2";
constexpr const gchar* kRootInterface = "org.mpris.MediaPlayer2";
constexpr const gchar* kPlayerInterface = "org.mpris.MediaPlayer2.Player";
constexpr const gchar* kPropertiesInterface = "org.freedesktop.DBus.Properties";
constexpr const gchar* kDefaultTrackId = "/com/vzpyr/suhama/track/0";
constexpr double kMinimumRate = 0.25;
constexpr double kMaximumRate = 3.0;

constexpr const gchar* kIntrospectionXml =
    "<node>"
    "  <interface name='org.mpris.MediaPlayer2'>"
    "    <method name='Raise'/>"
    "    <method name='Quit'/>"
    "    <property name='CanQuit' type='b' access='read'/>"
    "    <property name='Fullscreen' type='b' access='read'/>"
    "    <property name='CanSetFullscreen' type='b' access='read'/>"
    "    <property name='CanRaise' type='b' access='read'/>"
    "    <property name='HasTrackList' type='b' access='read'/>"
    "    <property name='Identity' type='s' access='read'/>"
    "    <property name='DesktopEntry' type='s' access='read'/>"
    "    <property name='SupportedUriSchemes' type='as' access='read'/>"
    "    <property name='SupportedMimeTypes' type='as' access='read'/>"
    "  </interface>"
    "  <interface name='org.mpris.MediaPlayer2.Player'>"
    "    <method name='Next'/>"
    "    <method name='Previous'/>"
    "    <method name='Pause'/>"
    "    <method name='PlayPause'/>"
    "    <method name='Stop'/>"
    "    <method name='Play'/>"
    "    <method name='Seek'>"
    "      <arg direction='in' name='Offset' type='x'/>"
    "    </method>"
    "    <method name='SetPosition'>"
    "      <arg direction='in' name='TrackId' type='o'/>"
    "      <arg direction='in' name='Position' type='x'/>"
    "    </method>"
    "    <method name='OpenUri'>"
    "      <arg direction='in' name='Uri' type='s'/>"
    "    </method>"
    "    <signal name='Seeked'>"
    "      <arg name='Position' type='x'/>"
    "    </signal>"
    "    <property name='PlaybackStatus' type='s' access='read'/>"
    "    <property name='Rate' type='d' access='readwrite'/>"
    "    <property name='Metadata' type='a{sv}' access='read'/>"
    "    <property name='Volume' type='d' access='readwrite'/>"
    "    <property name='Position' type='x' access='read'/>"
    "    <property name='MinimumRate' type='d' access='read'/>"
    "    <property name='MaximumRate' type='d' access='read'/>"
    "    <property name='CanGoNext' type='b' access='read'/>"
    "    <property name='CanGoPrevious' type='b' access='read'/>"
    "    <property name='CanPlay' type='b' access='read'/>"
    "    <property name='CanPause' type='b' access='read'/>"
    "    <property name='CanSeek' type='b' access='read'/>"
    "    <property name='CanControl' type='b' access='read'/>"
    "  </interface>"
    "</node>";

struct MprisState {
  GApplication* application = nullptr;
  MprisCommandCallback callback;
  GDBusNodeInfo* introspection = nullptr;
  GDBusConnection* connection = nullptr;
  guint owner_id = 0;
  guint root_registration_id = 0;
  guint player_registration_id = 0;
  bool active = false;

  std::string playback_status = "Stopped";
  std::string track_id = kDefaultTrackId;
  std::string title;
  std::string artist;
  std::string art_url;
  int64_t duration_us = 0;
  int64_t anchor_position_us = 0;
  int64_t anchor_monotonic_us = 0;
  double rate = 1.0;
  double volume = 1.0;
  bool can_go_next = false;
  bool can_go_previous = false;
  bool can_play = true;
  bool can_pause = true;
  bool can_seek = true;
};

MprisState g_mpris;

std::string sanitize_track_id(const std::string& raw) {
  std::string suffix;
  suffix.reserve(raw.size());
  for (unsigned char ch : raw) {
    if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
        (ch >= '0' && ch <= '9') || ch == '_') {
      suffix.push_back(static_cast<char>(ch));
    }
  }
  if (suffix.empty()) {
    return kDefaultTrackId;
  }
  return std::string("/com/vzpyr/suhama/track/") + suffix;
}

int64_t clamp_position(int64_t position_us) {
  if (position_us < 0) {
    return 0;
  }
  if (g_mpris.duration_us > 0 && position_us > g_mpris.duration_us) {
    return g_mpris.duration_us;
  }
  return position_us;
}

int64_t current_position_us() {
  int64_t position = g_mpris.anchor_position_us;
  if (g_mpris.playback_status == "Playing" && g_mpris.anchor_monotonic_us > 0) {
    const int64_t elapsed_us =
        g_get_monotonic_time() - g_mpris.anchor_monotonic_us;
    if (elapsed_us > 0) {
      position += static_cast<int64_t>(elapsed_us * g_mpris.rate);
    }
  }
  return clamp_position(position);
}

void set_position_anchor(int64_t position_us) {
  g_mpris.anchor_position_us = clamp_position(position_us);
  g_mpris.anchor_monotonic_us = g_get_monotonic_time();
}

void reset_playback_state() {
  g_mpris.playback_status = "Stopped";
  g_mpris.track_id = kDefaultTrackId;
  g_mpris.title.clear();
  g_mpris.artist.clear();
  g_mpris.art_url.clear();
  g_mpris.duration_us = 0;
  g_mpris.anchor_position_us = 0;
  g_mpris.anchor_monotonic_us = 0;
  g_mpris.rate = 1.0;
  g_mpris.volume = 1.0;
  g_mpris.can_go_next = false;
  g_mpris.can_go_previous = false;
  g_mpris.can_play = true;
  g_mpris.can_pause = true;
  g_mpris.can_seek = true;
}

bool is_window_fullscreen() {
  if (g_mpris.application == nullptr || !GTK_IS_APPLICATION(g_mpris.application)) {
    return false;
  }
  GList* windows =
      gtk_application_get_windows(GTK_APPLICATION(g_mpris.application));
  if (windows == nullptr || windows->data == nullptr) {
    return false;
  }
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(windows->data));
  if (gdk_window == nullptr) {
    return false;
  }
  return (gdk_window_get_state(gdk_window) & GDK_WINDOW_STATE_FULLSCREEN) != 0;
}

GVariant* build_metadata_variant() {
  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
  const gchar* track_id =
      g_mpris.track_id.empty() ? kDefaultTrackId : g_mpris.track_id.c_str();
  g_variant_builder_add(
      &builder,
      "{sv}",
      "mpris:trackid",
      g_variant_new_object_path(track_id));
  if (g_mpris.duration_us > 0) {
    g_variant_builder_add(
        &builder,
        "{sv}",
        "mpris:length",
        g_variant_new_int64(g_mpris.duration_us));
  }
  if (!g_mpris.art_url.empty()) {
    g_variant_builder_add(
        &builder,
        "{sv}",
        "mpris:artUrl",
        g_variant_new_string(g_mpris.art_url.c_str()));
  }
  if (!g_mpris.title.empty()) {
    g_variant_builder_add(
        &builder,
        "{sv}",
        "xesam:title",
        g_variant_new_string(g_mpris.title.c_str()));
  }
  if (!g_mpris.artist.empty()) {
    GVariantBuilder artist_builder;
    g_variant_builder_init(&artist_builder, G_VARIANT_TYPE_STRING_ARRAY);
    g_variant_builder_add(&artist_builder, "s", g_mpris.artist.c_str());
    g_variant_builder_add(
        &builder,
        "{sv}",
        "xesam:artist",
        g_variant_builder_end(&artist_builder));
  }
  return g_variant_builder_end(&builder);
}

GVariant* build_empty_string_array() {
  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE_STRING_ARRAY);
  return g_variant_builder_end(&builder);
}

void emit_properties_changed(
    const gchar* interface_name,
    GVariantBuilder* changed_builder) {
  if (!g_mpris.active || g_mpris.connection == nullptr) {
    g_variant_builder_clear(changed_builder);
    return;
  }
  GVariant* changed = g_variant_builder_end(changed_builder);
  GVariantBuilder invalidated_builder;
  g_variant_builder_init(&invalidated_builder, G_VARIANT_TYPE_STRING_ARRAY);
  g_autoptr(GError) error = nullptr;
  g_dbus_connection_emit_signal(
      g_mpris.connection,
      nullptr,
      kObjectPath,
      kPropertiesInterface,
      "PropertiesChanged",
      g_variant_new(
          "(s@a{sv}@as)",
          interface_name,
          changed,
          g_variant_builder_end(&invalidated_builder)),
      &error);
}

void emit_command(const MprisCommand& command) {
  if (g_mpris.callback) {
    g_mpris.callback(command);
  }
}

void handle_root_method_call(
    GDBusConnection* connection,
    const gchar* sender,
    const gchar* object_path,
    const gchar* interface_name,
    const gchar* method_name,
    GVariant* parameters,
    GDBusMethodInvocation* invocation,
    gpointer user_data) {
  if (g_strcmp0(method_name, "Raise") == 0) {
    if (g_mpris.application != nullptr &&
        GTK_IS_APPLICATION(g_mpris.application)) {
      GList* windows =
          gtk_application_get_windows(GTK_APPLICATION(g_mpris.application));
      if (windows != nullptr && windows->data != nullptr) {
        gtk_window_present(GTK_WINDOW(windows->data));
      }
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Quit") == 0) {
    g_dbus_method_invocation_return_value(invocation, nullptr);
    if (g_mpris.application != nullptr &&
        G_IS_APPLICATION(g_mpris.application)) {
      g_application_quit(g_mpris.application);
    }
    return;
  }
  g_dbus_method_invocation_return_error(
      invocation,
      G_DBUS_ERROR,
      G_DBUS_ERROR_UNKNOWN_METHOD,
      "Unknown method %s",
      method_name);
}

GVariant* handle_root_get_property(
    GDBusConnection* connection,
    const gchar* sender,
    const gchar* object_path,
    const gchar* interface_name,
    const gchar* property_name,
    GError** error,
    gpointer user_data) {
  if (g_strcmp0(property_name, "CanQuit") == 0) {
    return g_variant_new_boolean(TRUE);
  }
  if (g_strcmp0(property_name, "Fullscreen") == 0) {
    return g_variant_new_boolean(is_window_fullscreen() ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanSetFullscreen") == 0) {
    return g_variant_new_boolean(FALSE);
  }
  if (g_strcmp0(property_name, "CanRaise") == 0) {
    return g_variant_new_boolean(TRUE);
  }
  if (g_strcmp0(property_name, "HasTrackList") == 0) {
    return g_variant_new_boolean(FALSE);
  }
  if (g_strcmp0(property_name, "Identity") == 0) {
    return g_variant_new_string("Suhama");
  }
  if (g_strcmp0(property_name, "DesktopEntry") == 0) {
    return g_variant_new_string(APPLICATION_ID);
  }
  if (g_strcmp0(property_name, "SupportedUriSchemes") == 0) {
    return build_empty_string_array();
  }
  if (g_strcmp0(property_name, "SupportedMimeTypes") == 0) {
    return build_empty_string_array();
  }
  g_set_error(
      error,
      G_DBUS_ERROR,
      G_DBUS_ERROR_UNKNOWN_PROPERTY,
      "Unknown property %s",
      property_name);
  return nullptr;
}

void handle_player_method_call(
    GDBusConnection* connection,
    const gchar* sender,
    const gchar* object_path,
    const gchar* interface_name,
    const gchar* method_name,
    GVariant* parameters,
    GDBusMethodInvocation* invocation,
    gpointer user_data) {
  if (g_strcmp0(method_name, "Play") == 0) {
    if (g_mpris.can_play) {
      MprisCommand command;
      command.kind = MprisCommandKind::kPlay;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Pause") == 0) {
    if (g_mpris.can_pause) {
      MprisCommand command;
      command.kind = MprisCommandKind::kPause;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "PlayPause") == 0) {
    MprisCommand command;
    command.kind = MprisCommandKind::kPlayPause;
    emit_command(command);
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Stop") == 0) {
    MprisCommand command;
    command.kind = MprisCommandKind::kStop;
    emit_command(command);
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Next") == 0) {
    if (g_mpris.can_go_next) {
      MprisCommand command;
      command.kind = MprisCommandKind::kNext;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Previous") == 0) {
    if (g_mpris.can_go_previous) {
      MprisCommand command;
      command.kind = MprisCommandKind::kPrevious;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "Seek") == 0) {
    gint64 offset_us = 0;
    g_variant_get(parameters, "(x)", &offset_us);
    if (g_mpris.can_seek) {
      const int64_t next = clamp_position(current_position_us() + offset_us);
      set_position_anchor(next);
      suhama_mpris_seeked(next);
      MprisCommand command;
      command.kind = MprisCommandKind::kSeek;
      command.value_i64 = offset_us;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "SetPosition") == 0) {
    const gchar* track_id = nullptr;
    gint64 position_us = 0;
    g_variant_get(parameters, "(&ox)", &track_id, &position_us);
    const std::string current_id =
        g_mpris.track_id.empty() ? kDefaultTrackId : g_mpris.track_id;
    if (g_mpris.can_seek && track_id != nullptr && current_id == track_id) {
      const int64_t next = clamp_position(position_us);
      set_position_anchor(next);
      suhama_mpris_seeked(next);
      MprisCommand command;
      command.kind = MprisCommandKind::kSetPosition;
      command.value_i64 = next;
      emit_command(command);
    }
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  if (g_strcmp0(method_name, "OpenUri") == 0) {
    g_dbus_method_invocation_return_value(invocation, nullptr);
    return;
  }
  g_dbus_method_invocation_return_error(
      invocation,
      G_DBUS_ERROR,
      G_DBUS_ERROR_UNKNOWN_METHOD,
      "Unknown method %s",
      method_name);
}

GVariant* handle_player_get_property(
    GDBusConnection* connection,
    const gchar* sender,
    const gchar* object_path,
    const gchar* interface_name,
    const gchar* property_name,
    GError** error,
    gpointer user_data) {
  if (g_strcmp0(property_name, "PlaybackStatus") == 0) {
    return g_variant_new_string(g_mpris.playback_status.c_str());
  }
  if (g_strcmp0(property_name, "Rate") == 0) {
    return g_variant_new_double(g_mpris.rate);
  }
  if (g_strcmp0(property_name, "Metadata") == 0) {
    return build_metadata_variant();
  }
  if (g_strcmp0(property_name, "Volume") == 0) {
    return g_variant_new_double(g_mpris.volume);
  }
  if (g_strcmp0(property_name, "Position") == 0) {
    return g_variant_new_int64(current_position_us());
  }
  if (g_strcmp0(property_name, "MinimumRate") == 0) {
    return g_variant_new_double(kMinimumRate);
  }
  if (g_strcmp0(property_name, "MaximumRate") == 0) {
    return g_variant_new_double(kMaximumRate);
  }
  if (g_strcmp0(property_name, "CanGoNext") == 0) {
    return g_variant_new_boolean(g_mpris.can_go_next ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanGoPrevious") == 0) {
    return g_variant_new_boolean(g_mpris.can_go_previous ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanPlay") == 0) {
    return g_variant_new_boolean(g_mpris.can_play ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanPause") == 0) {
    return g_variant_new_boolean(g_mpris.can_pause ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanSeek") == 0) {
    return g_variant_new_boolean(g_mpris.can_seek ? TRUE : FALSE);
  }
  if (g_strcmp0(property_name, "CanControl") == 0) {
    return g_variant_new_boolean(TRUE);
  }
  g_set_error(
      error,
      G_DBUS_ERROR,
      G_DBUS_ERROR_UNKNOWN_PROPERTY,
      "Unknown property %s",
      property_name);
  return nullptr;
}

gboolean handle_player_set_property(
    GDBusConnection* connection,
    const gchar* sender,
    const gchar* object_path,
    const gchar* interface_name,
    const gchar* property_name,
    GVariant* value,
    GError** error,
    gpointer user_data) {
  if (g_strcmp0(property_name, "Volume") == 0) {
    const double raw = g_variant_get_double(value);
    if (!std::isfinite(raw)) {
      return TRUE;
    }
    const double clamped = std::max(0.0, std::min(1.0, raw));
    if (std::fabs(clamped - g_mpris.volume) > 0.0001) {
      g_mpris.volume = clamped;
      GVariantBuilder builder;
      g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
      g_variant_builder_add(
          &builder,
          "{sv}",
          "Volume",
          g_variant_new_double(g_mpris.volume));
      emit_properties_changed(kPlayerInterface, &builder);
    }
    MprisCommand command;
    command.kind = MprisCommandKind::kSetVolume;
    command.value_f64 = clamped;
    emit_command(command);
    return TRUE;
  }
  if (g_strcmp0(property_name, "Rate") == 0) {
    const double raw = g_variant_get_double(value);
    if (!std::isfinite(raw) || raw <= 0.0) {
      return TRUE;
    }
    const double clamped = std::max(kMinimumRate, std::min(kMaximumRate, raw));
    set_position_anchor(current_position_us());
    if (std::fabs(clamped - g_mpris.rate) > 0.0001) {
      g_mpris.rate = clamped;
      GVariantBuilder builder;
      g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
      g_variant_builder_add(
          &builder,
          "{sv}",
          "Rate",
          g_variant_new_double(g_mpris.rate));
      emit_properties_changed(kPlayerInterface, &builder);
    }
    MprisCommand command;
    command.kind = MprisCommandKind::kSetRate;
    command.value_f64 = clamped;
    emit_command(command);
    return TRUE;
  }
  g_set_error(
      error,
      G_DBUS_ERROR,
      G_DBUS_ERROR_PROPERTY_READ_ONLY,
      "Property %s is not writable",
      property_name);
  return FALSE;
}

const GDBusInterfaceVTable kRootVTable = {
    handle_root_method_call,
    handle_root_get_property,
    nullptr,
};

const GDBusInterfaceVTable kPlayerVTable = {
    handle_player_method_call,
    handle_player_get_property,
    handle_player_set_property,
};

void unregister_objects() {
  if (g_mpris.connection != nullptr) {
    if (g_mpris.root_registration_id != 0) {
      g_dbus_connection_unregister_object(
          g_mpris.connection,
          g_mpris.root_registration_id);
      g_mpris.root_registration_id = 0;
    }
    if (g_mpris.player_registration_id != 0) {
      g_dbus_connection_unregister_object(
          g_mpris.connection,
          g_mpris.player_registration_id);
      g_mpris.player_registration_id = 0;
    }
    g_clear_object(&g_mpris.connection);
  } else {
    g_mpris.root_registration_id = 0;
    g_mpris.player_registration_id = 0;
  }
}

void on_bus_acquired(
    GDBusConnection* connection,
    const gchar* name,
    gpointer user_data) {
  if (!g_mpris.active || g_mpris.introspection == nullptr) {
    return;
  }
  unregister_objects();
  g_mpris.connection = G_DBUS_CONNECTION(g_object_ref(connection));
  GDBusInterfaceInfo* root_info =
      g_dbus_node_info_lookup_interface(g_mpris.introspection, kRootInterface);
  GDBusInterfaceInfo* player_info =
      g_dbus_node_info_lookup_interface(g_mpris.introspection, kPlayerInterface);
  if (root_info != nullptr) {
    g_autoptr(GError) error = nullptr;
    g_mpris.root_registration_id = g_dbus_connection_register_object(
        connection,
        kObjectPath,
        root_info,
        &kRootVTable,
        nullptr,
        nullptr,
        &error);
  }
  if (player_info != nullptr) {
    g_autoptr(GError) error = nullptr;
    g_mpris.player_registration_id = g_dbus_connection_register_object(
        connection,
        kObjectPath,
        player_info,
        &kPlayerVTable,
        nullptr,
        nullptr,
        &error);
  }
}

void on_name_lost(
    GDBusConnection* connection,
    const gchar* name,
    gpointer user_data) {
  unregister_objects();
}

}

void suhama_mpris_init(GApplication* application, MprisCommandCallback callback) {
  if (g_mpris.application != nullptr) {
    g_object_remove_weak_pointer(
        G_OBJECT(g_mpris.application),
        reinterpret_cast<gpointer*>(&g_mpris.application));
    g_mpris.application = nullptr;
  }
  g_mpris.application = application;
  if (g_mpris.application != nullptr) {
    g_object_add_weak_pointer(
        G_OBJECT(g_mpris.application),
        reinterpret_cast<gpointer*>(&g_mpris.application));
  }
  g_mpris.callback = std::move(callback);
  if (g_mpris.introspection == nullptr) {
    g_autoptr(GError) error = nullptr;
    g_mpris.introspection =
        g_dbus_node_info_new_for_xml(kIntrospectionXml, &error);
  }
}

void suhama_mpris_activate() {
  if (g_mpris.active) {
    return;
  }
  if (g_mpris.introspection == nullptr) {
    g_autoptr(GError) error = nullptr;
    g_mpris.introspection =
        g_dbus_node_info_new_for_xml(kIntrospectionXml, &error);
    if (g_mpris.introspection == nullptr) {
      return;
    }
  }
  g_mpris.active = true;
  g_mpris.owner_id = g_bus_own_name(
      G_BUS_TYPE_SESSION,
      kBusName,
      G_BUS_NAME_OWNER_FLAGS_NONE,
      on_bus_acquired,
      nullptr,
      on_name_lost,
      nullptr,
      nullptr);
}

void suhama_mpris_deactivate() {
  if (!g_mpris.active && g_mpris.owner_id == 0) {
    return;
  }
  g_mpris.active = false;
  unregister_objects();
  if (g_mpris.owner_id != 0) {
    g_bus_unown_name(g_mpris.owner_id);
    g_mpris.owner_id = 0;
  }
  reset_playback_state();
}

void suhama_mpris_update(const MprisStateUpdate& update) {
  GVariantBuilder builder;
  g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
  bool changed = false;

  if (update.has_metadata) {
    const std::string next_track_id = sanitize_track_id(update.metadata.track_id);
    const int64_t next_duration = std::max<int64_t>(0, update.metadata.duration_us);
    const bool metadata_changed =
        next_track_id != g_mpris.track_id ||
        update.metadata.title != g_mpris.title ||
        update.metadata.artist != g_mpris.artist ||
        update.metadata.art_url != g_mpris.art_url ||
        next_duration != g_mpris.duration_us;
    if (metadata_changed) {
      g_mpris.track_id = next_track_id;
      g_mpris.title = update.metadata.title;
      g_mpris.artist = update.metadata.artist;
      g_mpris.art_url = update.metadata.art_url;
      g_mpris.duration_us = next_duration;
      g_variant_builder_add(
          &builder,
          "{sv}",
          "Metadata",
          build_metadata_variant());
      changed = true;
    }
  }

  if (!update.has_position &&
      ((update.has_playback_status &&
        update.playback_status != g_mpris.playback_status) ||
       (update.has_rate && std::isfinite(update.rate) && update.rate > 0.0))) {
    set_position_anchor(current_position_us());
  }

  if (update.has_playback_status &&
      update.playback_status != g_mpris.playback_status) {
    g_mpris.playback_status = update.playback_status;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "PlaybackStatus",
        g_variant_new_string(g_mpris.playback_status.c_str()));
    changed = true;
  }

  if (update.has_rate && std::isfinite(update.rate) && update.rate > 0.0) {
    const double clamped_rate =
        std::max(kMinimumRate, std::min(kMaximumRate, update.rate));
    if (std::fabs(clamped_rate - g_mpris.rate) > 0.0001) {
      g_mpris.rate = clamped_rate;
      g_variant_builder_add(
          &builder,
          "{sv}",
          "Rate",
          g_variant_new_double(g_mpris.rate));
      changed = true;
    }
  }

  if (update.has_volume && std::isfinite(update.volume)) {
    const double clamped_volume = std::max(0.0, std::min(1.0, update.volume));
    if (std::fabs(clamped_volume - g_mpris.volume) > 0.0001) {
      g_mpris.volume = clamped_volume;
      g_variant_builder_add(
          &builder,
          "{sv}",
          "Volume",
          g_variant_new_double(g_mpris.volume));
      changed = true;
    }
  }

  if (update.can_go_next != g_mpris.can_go_next) {
    g_mpris.can_go_next = update.can_go_next;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "CanGoNext",
        g_variant_new_boolean(g_mpris.can_go_next ? TRUE : FALSE));
    changed = true;
  }
  if (update.can_go_previous != g_mpris.can_go_previous) {
    g_mpris.can_go_previous = update.can_go_previous;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "CanGoPrevious",
        g_variant_new_boolean(g_mpris.can_go_previous ? TRUE : FALSE));
    changed = true;
  }
  if (update.can_play != g_mpris.can_play) {
    g_mpris.can_play = update.can_play;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "CanPlay",
        g_variant_new_boolean(g_mpris.can_play ? TRUE : FALSE));
    changed = true;
  }
  if (update.can_pause != g_mpris.can_pause) {
    g_mpris.can_pause = update.can_pause;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "CanPause",
        g_variant_new_boolean(g_mpris.can_pause ? TRUE : FALSE));
    changed = true;
  }
  if (update.can_seek != g_mpris.can_seek) {
    g_mpris.can_seek = update.can_seek;
    g_variant_builder_add(
        &builder,
        "{sv}",
        "CanSeek",
        g_variant_new_boolean(g_mpris.can_seek ? TRUE : FALSE));
    changed = true;
  }

  if (update.has_position) {
    set_position_anchor(update.position_us);
  }

  if (changed) {
    emit_properties_changed(kPlayerInterface, &builder);
  } else {
    g_variant_builder_clear(&builder);
  }
}

void suhama_mpris_seeked(int64_t position_us) {
  const int64_t clamped = clamp_position(position_us);
  set_position_anchor(clamped);
  if (!g_mpris.active || g_mpris.connection == nullptr) {
    return;
  }
  g_autoptr(GError) error = nullptr;
  g_dbus_connection_emit_signal(
      g_mpris.connection,
      nullptr,
      kObjectPath,
      kPlayerInterface,
      "Seeked",
      g_variant_new("(x)", clamped),
      &error);
}

void suhama_mpris_shutdown() {
  suhama_mpris_deactivate();
  g_mpris.callback = nullptr;
  if (g_mpris.application != nullptr) {
    g_object_remove_weak_pointer(
        G_OBJECT(g_mpris.application),
        reinterpret_cast<gpointer*>(&g_mpris.application));
    g_mpris.application = nullptr;
  }
  g_clear_pointer(&g_mpris.introspection, g_dbus_node_info_unref);
}
