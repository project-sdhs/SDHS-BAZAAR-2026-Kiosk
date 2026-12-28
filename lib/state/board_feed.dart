import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/repositories/board_repository.dart';

typedef BoardFrame = ({String? id, String event, bool hasData});

/// 서버는 연결 위치를 data 없는 id 프레임으로도 보냅니다.
Stream<BoardFrame> boardFrames(Stream<List<int>> bytes) {
  String? id;
  var event = '';
  var hasData = false;
  return bytes
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .expand<BoardFrame>((line) {
        if (line.isEmpty) {
          final frames = <BoardFrame>[
            if (id != null || hasData) (id: id, event: event, hasData: hasData),
          ];
          id = null;
          event = '';
          hasData = false;
          return frames;
        }
        final colon = line.indexOf(':');
        final field = colon < 0 ? line : line.substring(0, colon);
        var value = colon < 0 ? '' : line.substring(colon + 1);
        if (value.startsWith(' ')) value = value.substring(1);
        switch (field) {
          case 'id':
            if (!value.contains('\u0000')) id = value;
          case 'event':
            event = value;
          case 'data':
            hasData = true;
        }
        return const [];
      });
}

enum BoardFeedStatus { idle, connecting, live, retrying }

class BoardFeed extends ChangeNotifier {
  BoardFeed(this.repo) {
    repo.addListener(_sessionChanged);
    if (repo.connection == BoardConnection.connected) _sessionChanged();
  }

  final BoardRepository repo;
  BoardFeedStatus status = BoardFeedStatus.idle;
  Map<String, dynamic>? snapshot;
  String? _cursor;
  Completer<void>? _session;
  Timer? _retry;
  static const _delays = [3, 6, 12, 30];

  void _cancel() {
    _retry?.cancel();
    final active = _activeAttempt;
    if (active != null && !active.isCompleted) active.complete();
    _activeAttempt = null;
    _session?.complete();
    _session = null;
  }

  void _sessionChanged() {
    _cancel();
    _cursor = null;
    snapshot = null;
    if (repo.connection != BoardConnection.connected) {
      status = BoardFeedStatus.idle;
      notifyListeners();
      return;
    }
    final session = Completer<void>();
    _session = session;
    unawaited(_subscribe(session, 0));
  }

  Future<void> _subscribe(Completer<void> session, int failures) async {
    if (session.isCompleted) return;
    status = failures == 0
        ? BoardFeedStatus.connecting
        : BoardFeedStatus.retrying;
    notifyListeners();
    final attempt = Completer<void>();
    _activeAttempt = attempt;
    StreamIterator<BoardFrame>? frames;
    // KIO-02의 authenticated가 스트림 시작 시 받은 401도 처리합니다.
    try {
      final stream = await repo.authenticated(
        (headers) => repo.api.openBoardStream(
          headers: {
            ...headers,
            if (_cursor != null && _cursor!.isNotEmpty)
              'Last-Event-ID': _cursor!,
          },
          abort: attempt.future,
        ),
      );
      if (session.isCompleted) return;
      frames = StreamIterator(boardFrames(stream));
      while (await frames.moveNext()) {
        final frame = frames.current;
        if (session.isCompleted) return;
        final needsRefresh =
            snapshot == null ||
            (frame.hasData &&
                const {
                  'resync',
                  'menu.updated',
                  'booth.status',
                  'qr.reissued',
                }.contains(frame.event));
        if (needsRefresh) {
          final next = await repo.snapshot();
          if (session.isCompleted) return;
          if (next is! Map<String, dynamic>) {
            throw const FormatException('메뉴판 정보를 읽을 수 없어요.');
          }
          snapshot = next;
        }
        // 최신 데이터를 반영한 뒤에만 재전송 위치를 옮깁니다.
        if (frame.id != null) _cursor = frame.id;
        failures = 0;
        status = BoardFeedStatus.live;
        notifyListeners();
      }
    } on Exception {
      // 세션 만료·교체 시 리스너가 이 세션을 이미 취소했습니다.
    } finally {
      if (!attempt.isCompleted) attempt.complete();
      if (frames != null) unawaited(frames.cancel());
      if (identical(_activeAttempt, attempt)) _activeAttempt = null;
    }
    if (session.isCompleted) return;
    status = BoardFeedStatus.retrying;
    notifyListeners();
    _retry = Timer(
      Duration(seconds: _delays[failures.clamp(0, 3)]),
      () => _subscribe(session, failures + 1),
    );
  }

  Completer<void>? _activeAttempt;

  @override
  void dispose() {
    repo.removeListener(_sessionChanged);
    _cancel();
    super.dispose();
  }
}
