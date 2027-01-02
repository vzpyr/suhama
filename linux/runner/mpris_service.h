#pragma once

#include <gio/gio.h>
#include <glib.h>

#include <cstdint>
#include <functional>
#include <string>

struct MprisMetadata {
  std::string track_id;
  std::string title;
  std::string artist;
  std::string art_url;
  int64_t duration_us = 0;
};

struct MprisStateUpdate {
  std::string playback_status;
  MprisMetadata metadata;
  int64_t position_us = 0;
  double rate = 1.0;
  double volume = 1.0;
  bool can_go_next = false;
  bool can_go_previous = false;
  bool can_play = true;
  bool can_pause = true;
  bool can_seek = true;
  bool has_rate = false;
  bool has_volume = false;
  bool has_position = false;
  bool has_metadata = false;
  bool has_playback_status = false;
};

enum class MprisCommandKind {
  kPlay,
  kPause,
  kPlayPause,
  kStop,
  kNext,
  kPrevious,
  kSeek,
  kSetPosition,
  kSetVolume,
  kSetRate,
};

struct MprisCommand {
  MprisCommandKind kind = MprisCommandKind::kPlay;
  int64_t value_i64 = 0;
  double value_f64 = 0.0;
};

using MprisCommandCallback = std::function<void(const MprisCommand&)>;

void suhama_mpris_init(GApplication* application, MprisCommandCallback callback);
void suhama_mpris_activate();
void suhama_mpris_deactivate();
void suhama_mpris_update(const MprisStateUpdate& update);
void suhama_mpris_seeked(int64_t position_us);
void suhama_mpris_shutdown();
