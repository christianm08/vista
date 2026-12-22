import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../theme.dart' show Device;

/// Errore da mostrare così com'è.
class DriveException implements Exception {
  const DriveException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Codice da inserire sul telefono o sul PC per collegare l'account.
class DriveCode {
  const DriveCode({
    required this.userCode,
    required this.url,
    required this.deviceCode,
    required this.expiresAt,
    required this.interval,
  });

  final String userCode;
  final String url;
  final String deviceCode;
  final DateTime expiresAt;
  final Duration interval;
}

/// Un backup presente su Drive.
class DriveFile {
  const DriveFile(this.id, this.device, this.modified);
  final String id;

  /// Il dispositivo che l'ha salvato.
  final String device;
  final DateTime modified;
}

/// Backup su Google Drive (`drive.file`: Vista vede solo i file che crea lei).
/// La cartella nascosta (`drive.appdata`) non si può usare: Google la rifiuta
/// per il collegamento con codice.
///
/// L'account si collega con un codice da inserire altrove (OAuth per TV):
/// funziona uguale su TV, telefono e PC. Ogni dispositivo ha il suo file, così
/// uno appena installato non sovrascrive il backup di un altro.
class DriveBackup extends ChangeNotifier {
  DriveBackup({
    this.clientId = const String.fromEnvironment('GOOGLE_CLIENT_ID'),
    this.clientSecret = const String.fromEnvironment('GOOGLE_CLIENT_SECRET'),
  });

  static final instance = DriveBackup();

  final String clientId;
  final String clientSecret;

  static const _key = 'vista.drive';
  static const _prefix = 'Backup Vista - ';
  static const _every = Duration(days: 1);
  static const _timeout = Duration(seconds: 30);
  static const _oauth = 'https://oauth2.googleapis.com';
  static const _files = 'https://www.googleapis.com/drive/v3/files';
  static const _uploads = 'https://www.googleapis.com/upload/drive/v3/files';
  static const _expired =
      'Il collegamento a Google Drive è scaduto: collega di nuovo l\'account.';

  final _secure = const FlutterSecureStorage();

  String _refresh = '';
  String _device = '';
  String _fileId = '';
  DateTime? _savedAt;
  String _error = '';

  String _access = '';
  DateTime _accessUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool _saving = false;

  /// La build contiene le chiavi di Google (vedi README).
  bool get available => clientId.isNotEmpty && clientSecret.isNotEmpty;
  bool get connected => _refresh.isNotEmpty;

  /// Ultimo salvataggio riuscito da questo dispositivo.
  DateTime? get savedAt => _savedAt;

  /// Perché l'ultimo salvataggio non è riuscito (vuoto se è andato bene).
  String get error => _error;

  Future<void> load() async {
    if (!available) return;
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _refresh = j['refresh'] as String? ?? '';
      _device = j['device'] as String? ?? '';
      _error = j['error'] as String? ?? '';
      _fileId = j['file'] as String? ?? '';
      if (j['savedAt'] case final int ms) {
        _savedAt = DateTime.fromMillisecondsSinceEpoch(ms);
      }
      notifyListeners();
    } catch (_) {
      // Dati illeggibili: come non collegato.
    }
  }

  Future<void> _persist() async {
    await _secure.write(
      key: _key,
      value: jsonEncode({
        'refresh': _refresh,
        'device': _device,
        'file': _fileId,
        'savedAt': _savedAt?.millisecondsSinceEpoch,
      }),
    );
    notifyListeners();
  }

  // --- collegamento ------------------------------------------------------------

  Future<DriveCode> requestCode() async {
    final (status, j) = await _post('$_oauth/device/code', {
      'client_id': clientId,
      'scope': 'https://www.googleapis.com/auth/drive.file',
    });
    if (status != 200) {
      throw const DriveException('Google non risponde: riprova più tardi.');
    }
    return DriveCode(
      userCode: j['user_code'] as String,
      url: j['verification_url'] as String,
      deviceCode: j['device_code'] as String,
      expiresAt: DateTime.now().add(Duration(seconds: j['expires_in'] as int)),
      interval: Duration(seconds: j['interval'] as int? ?? 5),
    );
  }

  /// Aspetta che il codice venga inserito. `true` se l'account è collegato,
  /// `false` se nel frattempo si è annullato.
  Future<bool> waitForApproval(DriveCode code, bool Function() canceled) async {
    var interval = code.interval;
    while (DateTime.now().isBefore(code.expiresAt)) {
      await Future<void>.delayed(interval);
      if (canceled()) return false;
      final int status;
      final Map<String, dynamic> j;
      try {
        (status, j) = await _post('$_oauth/token', {
          'client_id': clientId,
          'client_secret': clientSecret,
          'device_code': code.deviceCode,
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        });
      } on DriveException {
        continue; // rete assente (es. app in background): si riprova
      }
      if (canceled()) return false;
      if (status == 200) {
        _setAccess(j);
        _refresh = j['refresh_token'] as String;
        _device = _newDevice();
        _fileId = '';
        _savedAt = null;
        _error = '';
        await _persist();
        return true;
      }
      switch (j['error']) {
        case 'authorization_pending':
          break;
        case 'slow_down':
          interval += const Duration(seconds: 5);
        case 'access_denied':
          throw const DriveException('Collegamento rifiutato.');
        default:
          throw const DriveException('Collegamento non riuscito: riprova.');
      }
    }
    throw const DriveException('Il codice è scaduto: riprova.');
  }

  /// Scollega l'account da questo dispositivo. I backup restano su Drive.
  /// [reason]: perché si è scollegato da solo; resta visibile finché non lo si
  /// ricollega.
  Future<void> disconnect({String reason = ''}) async {
    // Il permesso non si revoca: varrebbe anche per gli altri dispositivi.
    _refresh = '';
    _access = '';
    _fileId = '';
    _savedAt = null;
    _error = reason;
    if (reason.isEmpty) {
      await _secure.delete(key: _key);
    } else {
      await _secure.write(key: _key, value: jsonEncode({'error': reason}));
    }
    notifyListeners();
  }

  // --- backup --------------------------------------------------------------------

  /// Salva se è passato almeno un giorno dall'ultima volta. Gli errori non
  /// disturbano: si leggono in Impostazioni e si riprova al giro dopo.
  Future<void> saveIfDue(Map<String, dynamic> Function() backup) async {
    final last = _savedAt;
    if (!connected ||
        (last != null && DateTime.now().difference(last) < _every)) {
      return;
    }
    try {
      await save(backup());
    } on DriveException {
      // In [error].
    }
  }

  Future<void> save(Map<String, dynamic> backup) async {
    if (_saving) return;
    _saving = true;
    try {
      final body = utf8.encode(jsonEncode(backup));
      if (_fileId.isEmpty || !await _update(body)) {
        final (status, j) = await _json(
          'POST',
          _files,
          body: jsonEncode({'name': '$_prefix$_device.json'}),
        );
        if (status != 200) throw _failure(status);
        _fileId = j['id'] as String;
        if (!await _update(body)) throw _failure(404);
      }
      _savedAt = DateTime.now();
      _error = '';
      await _persist();
    } on DriveException catch (e) {
      _error = e.message;
      notifyListeners();
      rethrow;
    } finally {
      _saving = false;
    }
  }

  /// `false` se il file non c'è più o è nel cestino (Drive lo aggiornerebbe
  /// lo stesso, per poi eliminarlo).
  Future<bool> _update(List<int> body) async {
    final (status, j) = await _json(
      'PATCH',
      '$_uploads/$_fileId?uploadType=media&fields=trashed',
      body: body,
    );
    if (status == 404) return false;
    if (status != 200) throw _failure(status);
    return j['trashed'] != true;
  }

  /// I backup di tutti i dispositivi, il più recente per primo.
  Future<List<DriveFile>> list() async {
    final (status, j) = await _json(
      'GET',
      '$_files?q=trashed%3Dfalse&orderBy=modifiedTime%20desc&pageSize=50'
          '&fields=files(id,name,modifiedTime,size)',
    );
    if (status != 200) throw _failure(status);
    return [
      for (final f in j['files'] as List? ?? const [])
        if (f is Map && f['size'] != '0')
          DriveFile(
            f['id'] as String,
            (f['name'] as String)
                .replaceFirst(_prefix, '')
                .replaceFirst(RegExp(r'\.json$'), ''),
            DateTime.parse(f['modifiedTime'] as String).toLocal(),
          ),
    ];
  }

  /// Il testo di un backup.
  Future<String> read(DriveFile f) async {
    final res = await _send('GET', '$_files/${f.id}?alt=media');
    if (res.statusCode != 200) throw _failure(res.statusCode);
    return utf8.decode(res.bodyBytes);
  }

  // --- richieste -----------------------------------------------------------------

  /// Mai la risposta del server: può contenere i token.
  static DriveException _failure(int status) =>
      DriveException('Google Drive non risponde (errore $status).');

  static const _offline = DriveException('Google Drive non è raggiungibile.');

  static String _newDevice() {
    final kind = Device.isTv
        ? 'TV'
        : defaultTargetPlatform == TargetPlatform.windows
        ? 'PC'
        : 'Telefono';
    final id = Random.secure().nextInt(0x10000).toRadixString(16);
    return '$kind ${id.padLeft(4, '0').toUpperCase()}';
  }

  void _setAccess(Map<String, dynamic> j) {
    _access = j['access_token'] as String;
    // Un minuto di margine.
    _accessUntil = DateTime.now().add(
      Duration(seconds: (j['expires_in'] as int) - 60),
    );
  }

  Future<String> _token() async {
    if (DateTime.now().isBefore(_accessUntil)) return _access;
    if (!connected) throw const DriveException(_expired);
    final (status, j) = await _post('$_oauth/token', {
      'client_id': clientId,
      'client_secret': clientSecret,
      'refresh_token': _refresh,
      'grant_type': 'refresh_token',
    });
    if (j['error'] == 'invalid_grant') {
      await disconnect(reason: _expired);
      throw const DriveException(_expired);
    }
    if (status != 200) throw _failure(status);
    _setAccess(j);
    return _access;
  }

  Future<http.Response> _send(String method, String url, {Object? body}) async {
    final token = await _token();
    try {
      final req = http.Request(method, Uri.parse(url))
        ..headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        req.headers['Content-Type'] = 'application/json; charset=UTF-8';
        req.bodyBytes = body is String ? utf8.encode(body) : body as List<int>;
      }
      final client = http.Client();
      try {
        return await http.Response.fromStream(
          await client.send(req).timeout(_timeout),
        ).timeout(_timeout);
      } finally {
        client.close();
      }
    } catch (_) {
      throw _offline;
    }
  }

  Future<(int, Map<String, dynamic>)> _json(
    String method,
    String url, {
    Object? body,
  }) async => _decode(await _send(method, url, body: body));

  Future<(int, Map<String, dynamic>)> _post(
    String url,
    Map<String, String> form,
  ) async {
    try {
      return _decode(
        await http.post(Uri.parse(url), body: form).timeout(_timeout),
      );
    } catch (_) {
      throw _offline;
    }
  }

  static (int, Map<String, dynamic>) _decode(http.Response res) {
    try {
      return (
        res.statusCode,
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (_) {
      return (res.statusCode, const {});
    }
  }
}
