import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';

enum BoardConnection { disconnected, connected, replaced, expired }

/// 연결 화면과 메뉴판이 공유하는 기기 인증 상태.
class BoardRepository extends ChangeNotifier {
  BoardRepository(this.api, {FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final ApiClient api;
  final FlutterSecureStorage _storage;
  static const _key = 'board_device_token';
  String? _token;
  BoardConnection _connection = BoardConnection.disconnected;
  BoardConnection get connection => _connection;

  // 저장 · 삭제 순서를 보장해 늦게 도착한 이전 기기의 401이 새 토큰을 지우지 않게 해요.
  Future<void> _pending = Future.value();
  Future<T> _inOrder<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  bool _restored = false;
  Future<void> restore() => _inOrder(() async {
    if (_restored) return;
    final saved = await _storage.read(key: _key);
    _restored = true;
    _set(
      saved,
      saved == null ? BoardConnection.disconnected : BoardConnection.connected,
    );
  });

  Future<int> connect(String boothCode) => _inOrder(() async {
    if (!RegExp(r'^\d{6}$').hasMatch(boothCode)) {
      throw const FormatException('부스 코드는 숫자 6자리예요.');
    }
    final result = await api.post(
      '/boards/connect',
      body: {'boothCode': boothCode},
    );
    if (result case {'token': final String token, 'boothId': final int id}
        when token.isNotEmpty) {
      await _storage.write(key: _key, value: token);
      _restored = true;
      _set(token, BoardConnection.connected);
      return id;
    }
    throw const FormatException('메뉴판 연결 응답을 읽을 수 없어요.');
  });

  Future<T> authenticated<T>(
    Future<T> Function(Map<String, String> headers) send,
  ) async {
    await restore();
    final token = _token;
    if (token == null) throw StateError('부스 연결이 필요해요.');
    try {
      return await send({'Authorization': 'Board $token'});
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _inOrder(() async {
          if (token != _token) return;
          await _storage.delete(key: _key);
          _set(null, switch (error.code) {
            'BOARD_REPLACED' => BoardConnection.replaced,
            'TOKEN_EXPIRED' => BoardConnection.expired,
            _ => BoardConnection.disconnected,
          });
        });
      }
      rethrow;
    }
  }

  /// 운영자가 기기 교체 안내를 확인한 뒤 코드 입력으로 돌아갑니다.
  void acknowledgeReplacement() {
    if (_connection == BoardConnection.replaced) {
      _set(null, BoardConnection.disconnected);
    }
  }

  Future<Object?> snapshot() =>
      authenticated((headers) => api.get('/boards/me', headers: headers));

  void _set(String? token, BoardConnection state) {
    _token = token;
    _connection = state;
    notifyListeners();
  }
}
