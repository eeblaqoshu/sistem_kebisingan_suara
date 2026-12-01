-- Schema Database MySQL untuk Aplikasi GeoLeq
-- Jalankan script ini di MySQL (phpMyAdmin, MySQL Workbench, atau CLI `mysql -u root -p < database/schema.sql`)

CREATE DATABASE IF NOT EXISTS geoleq_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE geoleq_db;

CREATE TABLE IF NOT EXISTS nodes (
  device_id VARCHAR(64) PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  location_name VARCHAR(255) NULL,
  calib_gain DOUBLE NOT NULL DEFAULT 1,
  calib_offset DOUBLE NOT NULL DEFAULT 0,
  notes TEXT NULL,
  location_point_id VARCHAR(64) NULL,
  uptime_sec INT NULL,
  created_at VARCHAR(64) NULL,
  created_by VARCHAR(128) NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS location_points (
  id VARCHAR(64) PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  latitude DOUBLE NOT NULL,
  longitude DOUBLE NOT NULL,
  category VARCHAR(32) NOT NULL DEFAULT 'umum',
  notes TEXT NULL,
  address TEXT NULL,
  created_at VARCHAR(64) NULL,
  created_by VARCHAR(128) NULL,
  INDEX idx_location_coordinates (latitude, longitude)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS telemetry_latest (
  device_id VARCHAR(64) PRIMARY KEY,
  ts BIGINT NOT NULL,
  timestamp_iso VARCHAR(64) NOT NULL,
  leq_dba DOUBLE NOT NULL,
  mic_db DOUBLE NULL,
  mic_p2p INT NULL,
  mic_avg_raw INT NULL,
  category VARCHAR(32) NOT NULL,
  is_anomaly TINYINT(1) NOT NULL DEFAULT 0,
  anomaly_type VARCHAR(32) NOT NULL DEFAULT 'normal',
  gps_fix TINYINT(1) NOT NULL DEFAULT 0,
  latitude DOUBLE NOT NULL DEFAULT 0,
  longitude DOUBLE NOT NULL DEFAULT 0,
  satellites INT NULL,
  wifi_rssi INT NULL,
  INDEX idx_latest_ts (ts)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS telemetry_readings (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  device_id VARCHAR(64) NOT NULL,
  ts BIGINT NOT NULL,
  timestamp_iso VARCHAR(64) NOT NULL,
  leq_dba DOUBLE NOT NULL,
  mic_db DOUBLE NULL,
  mic_p2p INT NULL,
  mic_avg_raw INT NULL,
  category VARCHAR(32) NOT NULL,
  is_anomaly TINYINT(1) NOT NULL DEFAULT 0,
  anomaly_type VARCHAR(32) NOT NULL DEFAULT 'normal',
  gps_fix TINYINT(1) NOT NULL DEFAULT 0,
  latitude DOUBLE NOT NULL DEFAULT 0,
  longitude DOUBLE NOT NULL DEFAULT 0,
  satellites INT NULL,
  wifi_rssi INT NULL,
  UNIQUE KEY uq_device_ts (device_id, ts),
  INDEX idx_telemetry_device_ts (device_id, ts)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS measurement_sessions (
  id VARCHAR(64) PRIMARY KEY,
  name VARCHAR(255) NOT NULL,
  purpose TEXT NOT NULL,
  node_ids_json JSON NOT NULL,
  location_point_ids_json JSON NOT NULL,
  status VARCHAR(32) NOT NULL DEFAULT 'ended',
  start_ts BIGINT NOT NULL,
  end_ts BIGINT NULL,
  notes TEXT NULL,
  calib_snapshot_json JSON NOT NULL,
  threshold_snapshot_json JSON NOT NULL,
  created_by VARCHAR(128) NULL,
  created_at VARCHAR(64) NULL,
  INDEX idx_sessions_start_ts (start_ts)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS session_reports (
  session_id VARCHAR(64) PRIMARY KEY,
  node_ids_json JSON NOT NULL,
  period_start_ts BIGINT NOT NULL,
  period_end_ts BIGINT NOT NULL,
  sample_count INT NOT NULL DEFAULT 0,
  no_gps_count INT NOT NULL DEFAULT 0,
  baseline_minutes INT NOT NULL DEFAULT 5,
  final_minutes INT NOT NULL DEFAULT 5,
  baseline_leq DOUBLE NOT NULL DEFAULT 0,
  final_leq DOUBLE NOT NULL DEFAULT 0,
  delta_leq DOUBLE NOT NULL DEFAULT 0,
  leq_period DOUBLE NOT NULL DEFAULT 0,
  lmax DOUBLE NOT NULL DEFAULT 0,
  lmax_ts BIGINT NULL,
  lmin DOUBLE NOT NULL DEFAULT 0,
  l10 DOUBLE NOT NULL DEFAULT 0,
  l50 DOUBLE NOT NULL DEFAULT 0,
  l90 DOUBLE NOT NULL DEFAULT 0,
  pct_green DOUBLE NOT NULL DEFAULT 0,
  pct_yellow DOUBLE NOT NULL DEFAULT 0,
  pct_red DOUBLE NOT NULL DEFAULT 0,
  anomaly_count INT NOT NULL DEFAULT 0,
  anomaly_breakdown_json JSON NOT NULL,
  auto_conclusion TEXT NOT NULL,
  user_conclusion TEXT NULL,
  threshold_snapshot_json JSON NOT NULL,
  calib_snapshot_json JSON NOT NULL,
  created_at VARCHAR(64) NULL,
  updated_at VARCHAR(64) NULL,
  created_by VARCHAR(128) NULL,
  CONSTRAINT fk_reports_session
    FOREIGN KEY (session_id) REFERENCES measurement_sessions(id)
    ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS session_events (
  id VARCHAR(64) PRIMARY KEY,
  session_id VARCHAR(64) NOT NULL,
  ts BIGINT NOT NULL,
  type VARCHAR(32) NOT NULL,
  kind VARCHAR(64) NOT NULL,
  title VARCHAR(255) NOT NULL,
  notes TEXT NULL,
  device_id VARCHAR(64) NULL,
  data_json JSON NULL,
  INDEX idx_events_session_ts (session_id, ts),
  CONSTRAINT fk_events_session
    FOREIGN KEY (session_id) REFERENCES measurement_sessions(id)
    ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS session_readings (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  session_id VARCHAR(64) NOT NULL,
  device_id VARCHAR(64) NOT NULL,
  ts BIGINT NOT NULL,
  timestamp_iso VARCHAR(64) NOT NULL,
  leq_dba DOUBLE NOT NULL,
  category VARCHAR(32) NOT NULL,
  is_anomaly TINYINT(1) NOT NULL DEFAULT 0,
  anomaly_type VARCHAR(32) NOT NULL DEFAULT 'normal',
  gps_fix TINYINT(1) NOT NULL DEFAULT 0,
  latitude DOUBLE NOT NULL DEFAULT 0,
  longitude DOUBLE NOT NULL DEFAULT 0,
  INDEX idx_readings_session_ts (session_id, ts),
  CONSTRAINT fk_readings_session
    FOREIGN KEY (session_id) REFERENCES measurement_sessions(id)
    ON DELETE CASCADE
) ENGINE=InnoDB;
