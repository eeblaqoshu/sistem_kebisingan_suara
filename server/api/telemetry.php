<?php

declare(strict_types=1);

header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept, X-GEOLEQ-KEY');

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$host = getenv('MYSQL_HOST') ?: '127.0.0.1';
$port = (int) (getenv('MYSQL_PORT') ?: 3306);
$database = getenv('MYSQL_DATABASE') ?: 'geoleq_db';
$user = getenv('MYSQL_USER') ?: 'geoleq';
$password = getenv('MYSQL_PASSWORD') ?: 'geoleq123';
$apiKey = getenv('GEOLEQ_API_KEY') ?: '';

function respond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body);
    exit;
}

try {
    $pdo = new PDO(
        "mysql:host={$host};port={$port};dbname={$database};charset=utf8mb4",
        $user,
        $password,
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::ATTR_STRINGIFY_FETCHES => false,
        ],
    );
} catch (Throwable $error) {
    respond(500, ['error' => 'Database tidak dapat dihubungkan']);
}

if ($apiKey !== '' && ($_SERVER['HTTP_X_GEOLEQ_KEY'] ?? '') !== $apiKey) {
    respond(401, ['error' => 'API key tidak valid']);
}

$path = parse_url($_SERVER['REQUEST_URI'] ?? '', PHP_URL_PATH) ?: '';
$segments = array_values(array_filter(explode('/', $path)));
$phpIndex = array_search('telemetry.php', $segments, true);
if ($phpIndex !== false) {
    $segments = array_slice($segments, $phpIndex + 1);
}

$action = $segments[0] ?? '';
$deviceId = $segments[1] ?? '';

if ($action === 'nodes') {
    $statement = $pdo->query(
        'SELECT l.device_id, l.ts, l.wifi_rssi,
                COALESCE(n.name, CONCAT("Node ", l.device_id)) AS name,
                COALESCE(n.location_name, "") AS location_name,
                COALESCE(n.calib_gain, 1) AS calib_gain,
                COALESCE(n.calib_offset, 0) AS calib_offset,
                COALESCE(n.notes, "") AS notes,
                COALESCE(n.location_point_id, "") AS location_point_id,
                COALESCE(n.uptime_sec, NULL) AS uptime_sec,
                (l.ts >= UNIX_TIMESTAMP() - 120) AS is_online
         FROM telemetry_latest l
         LEFT JOIN nodes n ON n.device_id = l.device_id
         ORDER BY l.ts DESC'
    );
    respond(200, ['data' => $statement->fetchAll()]);
}

if ($action === 'locations') {
    $statement = $pdo->query(
        'SELECT id, name, latitude, longitude, category, notes, address
         FROM location_points
         UNION ALL
         SELECT CONCAT("gps_", device_id) AS id,
                CONCAT("Lokasi ", device_id) AS name,
                latitude, longitude, "umum" AS category,
                "Lokasi aktual dari GPS perangkat" AS notes,
                "" AS address
         FROM telemetry_latest
         WHERE gps_fix = 1 AND latitude != 0 AND longitude != 0
         ORDER BY id ASC'
    );
    respond(200, ['data' => $statement->fetchAll()]);
}

if ($_SERVER['REQUEST_METHOD'] === 'DELETE' && $action === 'nodes' && $deviceId !== '') {
    $statement = $pdo->prepare('DELETE FROM nodes WHERE device_id = ?');
    $statement->execute([$deviceId]);
    respond(200, ['success' => true, 'device_id' => $deviceId]);
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $body = json_decode((string) file_get_contents('php://input'), true);
    if (!is_array($body)) {
        respond(400, ['error' => 'Payload JSON tidak valid']);
    }

    if ($action === 'nodes' && $deviceId !== '') {
        $statement = $pdo->prepare(
            'INSERT INTO nodes (
                device_id, name, location_name, calib_gain, calib_offset,
                notes, location_point_id
             ) VALUES (?, ?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE
                name=VALUES(name), location_name=VALUES(location_name),
                calib_gain=VALUES(calib_gain), calib_offset=VALUES(calib_offset),
                notes=VALUES(notes), location_point_id=VALUES(location_point_id)'
        );
        $statement->execute([
            $deviceId,
            (string) ($body['name'] ?? 'Node ' . $deviceId),
            (string) ($body['location_name'] ?? ''),
            (float) ($body['calib_gain'] ?? 1),
            (float) ($body['calib_offset'] ?? 0),
            (string) ($body['notes'] ?? ''),
            (string) ($body['location_point_id'] ?? ''),
        ]);
        respond(200, ['success' => true, 'device_id' => $deviceId]);
    }

    if ($action === 'locations') {
        $locationId = trim((string) ($body['id'] ?? $body['location_id'] ?? ''));
        if ($locationId === '') {
            respond(400, ['error' => 'id lokasi wajib diisi']);
        }
        $statement = $pdo->prepare(
            'INSERT INTO location_points (
                id, name, latitude, longitude, category, notes, address
             ) VALUES (?, ?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE
                name=VALUES(name), latitude=VALUES(latitude),
                longitude=VALUES(longitude), category=VALUES(category),
                notes=VALUES(notes), address=VALUES(address)'
        );
        $statement->execute([
            $locationId,
            (string) ($body['name'] ?? 'Lokasi Perangkat'),
            (float) ($body['latitude'] ?? 0),
            (float) ($body['longitude'] ?? 0),
            (string) ($body['category'] ?? 'umum'),
            (string) ($body['notes'] ?? ''),
            (string) ($body['address'] ?? ''),
        ]);
        respond(200, ['success' => true, 'id' => $locationId]);
    }

    $deviceId = trim((string) ($body['device_id'] ?? $body['deviceId'] ?? ''));
    $ts = (int) ($body['ts'] ?? 0);
    $leqDba = (float) ($body['leq_dba'] ?? $body['leqDba'] ?? $body['mic_db'] ?? 0);

    if ($deviceId === '' || $ts <= 0) {
        respond(400, ['error' => 'device_id dan ts wajib diisi']);
    }

    $rawTimestamp = trim((string) ($body['timestampIso'] ?? $body['timestamp_iso'] ?? $body['timestamp'] ?? ''));
    $timestampIso = ($rawTimestamp !== '' && !ctype_digit($rawTimestamp))
        ? $rawTimestamp
        : date('c', $ts);
    $category = (string) ($body['category'] ?? 'green');
    $isAnomaly = !empty($body['is_anomaly']) || !empty($body['isAnomaly']) ? 1 : 0;
    $anomalyType = (string) ($body['anomaly_type'] ?? $body['anomalyType'] ?? 'normal');
    $gpsFix = !empty($body['gps_fix']) || !empty($body['gpsFix']) ? 1 : 0;
    $latitude = (float) ($body['latitude'] ?? $body['lat'] ?? 0);
    $longitude = (float) ($body['longitude'] ?? $body['lng'] ?? $body['lon'] ?? 0);
    $micDb = array_key_exists('mic_db', $body) ? (float) $body['mic_db'] : null;
    $micP2P = array_key_exists('mic_p2p', $body) ? (int) $body['mic_p2p'] : null;
    $micAvgRaw = array_key_exists('mic_avg_raw', $body) ? (int) $body['mic_avg_raw'] : null;
    $satellites = array_key_exists('satellites', $body) ? (int) $body['satellites'] : null;
    $wifiRssi = array_key_exists('wifi_rssi', $body) ? (int) $body['wifi_rssi'] : null;

    $columns = [
        'device_id', 'ts', 'timestamp_iso', 'leq_dba', 'mic_db', 'mic_p2p',
        'mic_avg_raw', 'category', 'is_anomaly', 'anomaly_type', 'gps_fix',
        'latitude', 'longitude', 'satellites', 'wifi_rssi',
    ];
    $placeholders = implode(', ', array_fill(0, count($columns), '?'));
    $values = [
        $deviceId, $ts, $timestampIso, $leqDba, $micDb, $micP2P,
        $micAvgRaw, $category, $isAnomaly, $anomalyType, $gpsFix,
        $latitude, $longitude, $satellites, $wifiRssi,
    ];

    $insert = $pdo->prepare(
        'INSERT INTO telemetry_readings (' . implode(', ', $columns) . ')
         VALUES (' . $placeholders . ')
         ON DUPLICATE KEY UPDATE
         timestamp_iso=VALUES(timestamp_iso), leq_dba=VALUES(leq_dba),
         mic_db=VALUES(mic_db), mic_p2p=VALUES(mic_p2p),
         mic_avg_raw=VALUES(mic_avg_raw), category=VALUES(category),
         is_anomaly=VALUES(is_anomaly), anomaly_type=VALUES(anomaly_type),
         gps_fix=VALUES(gps_fix), latitude=VALUES(latitude),
         longitude=VALUES(longitude), satellites=VALUES(satellites),
         wifi_rssi=VALUES(wifi_rssi)'
    );
    $insert->execute($values);

    $latest = $pdo->prepare(
        'INSERT INTO telemetry_latest (
            device_id, ts, timestamp_iso, leq_dba, mic_db, mic_p2p,
            mic_avg_raw, category, is_anomaly, anomaly_type, gps_fix,
            latitude, longitude, satellites, wifi_rssi
         ) VALUES (' . $placeholders . ')
         ON DUPLICATE KEY UPDATE
         ts=VALUES(ts), timestamp_iso=VALUES(timestamp_iso),
         leq_dba=VALUES(leq_dba), mic_db=VALUES(mic_db),
         mic_p2p=VALUES(mic_p2p), mic_avg_raw=VALUES(mic_avg_raw),
         category=VALUES(category), is_anomaly=VALUES(is_anomaly),
         anomaly_type=VALUES(anomaly_type), gps_fix=VALUES(gps_fix),
         latitude=VALUES(latitude), longitude=VALUES(longitude),
         satellites=VALUES(satellites), wifi_rssi=VALUES(wifi_rssi)'
    );
    $latest->execute($values);

    respond(200, ['success' => true, 'device_id' => $deviceId, 'ts' => $ts]);
}

if ($action === 'latest' && $deviceId !== '') {
    $statement = $pdo->prepare('SELECT * FROM telemetry_latest WHERE device_id = ?');
    $statement->execute([$deviceId]);
    $row = $statement->fetch();
    if (!$row) {
        respond(404, ['error' => 'Data perangkat belum tersedia']);
    }
    respond(200, ['data' => $row]);
}

if ($action === 'readings' && $deviceId !== '') {
    $start = (int) ($_GET['start'] ?? 0);
    $end = (int) ($_GET['end'] ?? time());
    $statement = $pdo->prepare(
        'SELECT * FROM telemetry_readings
         WHERE device_id = ? AND ts >= ? AND ts <= ?
         ORDER BY ts ASC'
    );
    $statement->execute([$deviceId, $start, $end]);
    respond(200, ['data' => $statement->fetchAll()]);
}

respond(404, ['error' => 'Endpoint tidak ditemukan']);
