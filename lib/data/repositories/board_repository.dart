import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api/api_client.dart';

typedef BoardJson = Map<String, dynamic>;

class BoardRepository {
  BoardRepository(this.api);
  final ApiClient api;

  Future<String> connect(String boothCode) async {
    final result = await api.post(
      '/boards/connect',
      body: {'boothCode': boothCode},
    );
    if (result case {'token': final String token, 'boothId': int()}
        when token.isNotEmpty) {
      return token;
    }
    throw const FormatException('메뉴판 연결 응답을 읽을 수 없어요.');
  }

  Future<BoardJson> snapshot(String token) async {
    final value = await api.get(
      '/boards/me',
      headers: {'Authorization': 'Board $token'},
    );
    if (value is BoardJson &&
        value['booth'] is BoardJson &&
        value['menus'] is List) {
      return value;
    }
    throw const FormatException('메뉴판 정보를 읽을 수 없어요.');
  }

  // 구독을 먼저 열고 첫 조회를 요청해 조회·구독 사이의 변경도 반영합니다.
  Stream<void> changes(String token, Future<void> cancel) async* {
    final request =
        http.AbortableRequest(
            'GET',
            api.buildUri('/boards/me/stream'),
            abortTrigger: cancel,
          )
          ..headers.addAll({
            'Authorization': 'Board $token',
            'Accept': 'text/event-stream',
          });
    final response = await api.sendStream(request);
    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      Object? error;
      try {
        error = jsonDecode(body);
      } on FormatException {
        error = null;
      }
      throw ApiException.fromResponse(response.statusCode, error);
    }
    yield null;
    String event = '';
    await for (final line
        in response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.startsWith('event:')) event = line.substring(6).trim();
      if (line.isEmpty) {
        if (const {
          'menu.updated',
          'booth.status',
          'qr.reissued',
        }.contains(event)) {
          yield null;
        }
        event = '';
      }
    }
  }
}
