import 'dart:async';
import 'dart:collection';

import 'package:sodium/sodium_sumo.dart';

import '../core/model/recent_entry.dart';
import '../core/model/vault_card.dart';

/// Kết quả của mọi method đọc/thao tác trên [VaultSession] (AD-6): phiên đã
/// khóa thì luôn là [SessionLocked], không có I/O.
sealed class SessionResult<T> {
  const SessionResult();
}

/// Phiên còn mở; [value] là kết quả thật.
final class SessionOk<T> extends SessionResult<T> {
  const SessionOk(this.value);

  final T value;

  /// Không lộ dữ liệu giải mã (AD-22).
  @override
  String toString() => 'SessionOk(<hidden>)';
}

/// Phiên đã khóa: thao tác không chạy.
final class SessionLocked<T> extends SessionResult<T> {
  const SessionLocked();

  @override
  String toString() => 'SessionLocked()';
}

/// Kết quả một lần ghi `vault/cards` qua [CardStorePort.write].
sealed class CardWriteResult {
  const CardWriteResult();
}

/// File `cards` mới đã commit (AD-7).
final class CardWriteSuccess extends CardWriteResult {
  const CardWriteSuccess();

  @override
  String toString() => 'CardWriteSuccess()';
}

/// Không mã hóa hay không ghi được; file `cards` cũ còn nguyên.
final class CardWriteFailure extends CardWriteResult {
  const CardWriteFailure();

  @override
  String toString() => 'CardWriteFailure()';
}

/// Bản mã hóa vượt trần đọc của lần mở khóa (`DW-2.5-2`): không ghi gì, để
/// không bao giờ ghi ra file mà lần mở sau đọc thành `corrupt`.
final class CardWriteTooLarge extends CardWriteResult {
  const CardWriteTooLarge();

  @override
  String toString() => 'CardWriteTooLarge()';
}

/// Đường ra đĩa và nguồn id/thời gian của card cho [VaultSession] (AD-3,
/// AD-7). `AccountService` cài bằng `VaultFileCodec` + `AtomicFileWriter`.
abstract interface class CardStorePort {
  /// UUIDv4 chữ thường mới, lấy từ CSPRNG (AD-16).
  String newId();

  /// Thời điểm hiện tại, UTC epoch ms (mốc `createdAt`, không phải hạn).
  int nowUtcMs();

  /// Mã hóa toàn bộ [cards] bằng [dek] rồi ghi nguyên tử `vault/cards`
  /// đúng một lần. Không ném.
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek);
}

/// Kết quả [VaultSession.upsertCard] khi phiên còn mở.
sealed class CardSaveResult {
  const CardSaveResult();
}

/// Card đã nằm trên đĩa và trong danh sách của phiên.
final class CardSaved extends CardSaveResult {
  const CardSaved(this.card);

  final VaultCard card;

  /// Không lộ nội dung card (AD-22).
  @override
  String toString() => 'CardSaved($card)';
}

/// Ghi lỗi; danh sách trong RAM không đổi, gọi lại được với cùng id.
final class CardSaveFailed extends CardSaveResult {
  const CardSaveFailed();

  @override
  String toString() => 'CardSaveFailed()';
}

/// Danh sách mới vượt trần kích thước file; không ghi, RAM không đổi.
final class CardSaveTooLarge extends CardSaveResult {
  const CardSaveTooLarge();

  @override
  String toString() => 'CardSaveTooLarge()';
}

/// Kết quả [VaultSession.deleteCard] khi phiên còn mở.
sealed class CardDeleteResult {
  const CardDeleteResult();
}

/// Card không còn trên đĩa và trong danh sách của phiên.
final class CardDeleted extends CardDeleteResult {
  const CardDeleted();

  @override
  String toString() => 'CardDeleted()';
}

/// Không ghi được; card còn nguyên trong RAM, gọi lại được.
final class CardDeleteFailed extends CardDeleteResult {
  const CardDeleteFailed();

  @override
  String toString() => 'CardDeleteFailed()';
}

/// Một thao tác trong hàng đợi tuần tự.
final class _QueuedOp<T> {
  _QueuedOp(this.op);

  final FutureOr<T> Function(SecureKey dek) op;
  final Completer<SessionResult<T>> completer = Completer<SessionResult<T>>();

  Future<void> start(SecureKey dek) async {
    try {
      completer.complete(SessionOk<T>(await op(dek)));
    } on Object catch (error, stack) {
      completer.completeError(error, stack);
    }
  }

  void cancel() => completer.complete(SessionLocked<T>());
}

/// Một phiên đã mở khóa (AD-6, AD-22): chủ duy nhất của DEK và dữ liệu giải
/// mã. Mỗi lần tạo tài khoản hoặc mở khóa sinh một instance mới.
///
/// Mọi thao tác dùng DEK đi qua hàng đợi tuần tự [run]. Sau [lock], mọi
/// method trả [SessionLocked] và không làm I/O. Chỉ `SessionController` gọi
/// [lock] (ngoài các nhánh hủy phiên chưa trao cho `SessionGate`).
///
/// Card luôn được giữ theo thứ tự hiển thị (FR-18): `createdAt` giảm dần,
/// hòa thì id tăng dần.
final class VaultSession {
  VaultSession({
    required SecureKey this._dek,
    required List<VaultCard> cards,
    required List<RecentEntry> recent,
    this._cardStore,
  }) : _cards = _sortedCards(cards),
       _recent = List<RecentEntry>.unmodifiable(recent);

  SecureKey? _dek;
  List<VaultCard> _cards;
  List<RecentEntry> _recent;

  /// `null` = phiên không ghi được card (test, phiên giả): [upsertCard] trả
  /// [CardSaveFailed], [deleteCard] trả [CardDeleteFailed], [newCardId] trả
  /// `null`.
  final CardStorePort? _cardStore;

  final StreamController<void> _cardsChanged = StreamController<void>.broadcast(
    sync: true,
  );

  final Queue<_QueuedOp<Object?>> _queue = Queue<_QueuedOp<Object?>>();

  /// Thao tác đang chạy; `null` khi rảnh.
  Future<void>? _running;

  /// Số lời gọi [idle] đang giữ hàng đợi (op chưa chạy không được bắt đầu).
  int _holds = 0;

  /// `true` sau [lock]: DEK đã hủy, dữ liệu giải mã đã bỏ tham chiếu.
  bool get isLocked => _dek == null;

  /// Card đã giải mã, theo thứ tự hiển thị (bất biến).
  SessionResult<List<VaultCard>> readCards() =>
      isLocked ? const SessionLocked() : SessionOk(_cards);

  /// Phát mỗi khi danh sách card trong RAM đổi (chỉ sau khi ghi đĩa thành
  /// công). Broadcast; đóng khi [lock].
  Stream<void> get cardsChanged => _cardsChanged.stream;

  /// Id cho card sắp tạo (cấp lúc mở form, AD-6): bấm Lưu nhiều lần hay ghi
  /// lại sau lỗi là upsert cùng id, không sinh card trùng. `null` khi phiên
  /// đã khóa hoặc không có [CardStorePort].
  String? newCardId() {
    final store = _cardStore;
    if (isLocked || store == null) {
      return null;
    }
    return store.newId();
  }

  /// Thêm card mới hoặc thay card cùng [id] (AD-3, AD-7), trong hàng đợi
  /// tuần tự [run]: dựng danh sách mới → ghi `vault/cards` đúng một lần →
  /// chỉ khi ghi xong mới thay danh sách trong RAM và phát [cardsChanged].
  ///
  /// Card mới lấy `createdAt` = [CardStorePort.nowUtcMs] lúc op chạy; id đã
  /// có giữ `createdAt` cũ nên không đổi vị trí (FR-18). Phiên đã khóa →
  /// [SessionLocked], không I/O. Không ném.
  Future<SessionResult<CardSaveResult>> upsertCard({
    required String id,
    required String title,
    required String username,
    required String password,
    required String note,
  }) {
    final store = _cardStore;
    return run<CardSaveResult>((dek) async {
      if (store == null) {
        return const CardSaveFailed();
      }
      try {
        final index = _cards.indexWhere((c) => c.id == id);
        final card = VaultCard(
          id: id,
          title: title,
          username: username,
          password: password,
          note: note,
          createdAt: index < 0 ? store.nowUtcMs() : _cards[index].createdAt,
        );
        final next = index < 0
            ? [card, ..._cards]
            : [
                for (final c in _cards)
                  if (c.id == id) card else c,
              ];
        final sorted = _sortedCards(next);
        switch (await store.write(sorted, dek)) {
          case CardWriteSuccess():
            // Khóa trong lúc ghi: file đã commit nhưng phiên đã bỏ dữ liệu.
            if (!isLocked) {
              _cards = sorted;
              _cardsChanged.add(null);
            }
            return CardSaved(card);
          case CardWriteFailure():
            return const CardSaveFailed();
          case CardWriteTooLarge():
            return const CardSaveTooLarge();
        }
      } on Object {
        return const CardSaveFailed();
      }
    });
  }

  /// Gỡ card [id] (FR-25, AD-3, AD-7), trong hàng đợi tuần tự [run]: ghi
  /// `vault/cards` không còn card đúng một lần → chỉ khi ghi xong mới thay
  /// danh sách trong RAM và phát [cardsChanged]. [id] không còn trong danh
  /// sách → [CardDeleted], không ghi. Phiên đã khóa → [SessionLocked], không
  /// I/O. Không ném.
  Future<SessionResult<CardDeleteResult>> deleteCard(String id) {
    final store = _cardStore;
    return run<CardDeleteResult>((dek) async {
      if (!_cards.any((c) => c.id == id)) {
        return const CardDeleted();
      }
      if (store == null) {
        return const CardDeleteFailed();
      }
      try {
        // Bỏ một phần tử không đổi thứ tự hiển thị.
        final next = List<VaultCard>.unmodifiable(
          _cards.where((c) => c.id != id),
        );
        switch (await store.write(next, dek)) {
          case CardWriteSuccess():
            // Khóa trong lúc ghi: file đã commit nhưng phiên đã bỏ dữ liệu.
            if (!isLocked) {
              _cards = next;
              _cardsChanged.add(null);
            }
            return const CardDeleted();
          case CardWriteFailure() || CardWriteTooLarge():
            return const CardDeleteFailed();
        }
      } on Object {
        return const CardDeleteFailed();
      }
    });
  }

  /// Mục Recent đã giải mã.
  SessionResult<List<RecentEntry>> readRecent() =>
      isLocked ? const SessionLocked() : SessionOk(_recent);

  /// Xếp [op] vào hàng đợi tuần tự; [op] nhận DEK khi tới lượt. Phiên đã
  /// khóa (lúc gọi hoặc lúc tới lượt) thì trả [SessionLocked], [op] không
  /// chạy. Lỗi của [op] được trả qua `Future` này, hàng đợi vẫn chạy tiếp.
  Future<SessionResult<T>> run<T>(FutureOr<T> Function(SecureKey dek) op) {
    if (isLocked) {
      return Future<SessionResult<T>>.value(SessionLocked<T>());
    }
    final queued = _QueuedOp<T>(op);
    _queue.add(queued);
    _pump();
    return queued.completer.future;
  }

  /// Chờ thao tác đang chạy (nếu có) xong. Trong lúc chờ, và cho tới hết
  /// lượt microtask hiện tại sau đó, op đã xếp hàng chưa được bắt đầu: người
  /// gọi (trình tự khóa AD-9) kịp [lock] để chúng trả [SessionLocked]. Không
  /// khóa thì hàng đợi chạy tiếp ở lượt event-loop kế.
  Future<void> idle() async {
    _holds++;
    try {
      while (_running != null) {
        await _running;
      }
    } finally {
      Timer.run(() {
        _holds--;
        _pump();
      });
    }
  }

  /// Không bắt đầu op nào nữa (op đang chạy vẫn chạy tiếp); op đã/sẽ xếp
  /// hàng chờ tới [lock] rồi trả [SessionLocked]. Trình tự khóa gọi ở bước
  /// đầu để hook chậm không mở đường cho op mới chạy với DEK.
  void holdQueue() => _holds++;

  void _pump() {
    if (_running != null || _holds > 0 || _queue.isEmpty) {
      return;
    }
    final dek = _dek;
    if (dek == null) {
      _cancelQueued();
      return;
    }
    final next = _queue.removeFirst();
    final running = next.start(dek);
    _running = running;
    unawaited(
      running.whenComplete(() {
        _running = null;
        _pump();
      }),
    );
  }

  void _cancelQueued() {
    while (_queue.isNotEmpty) {
      _queue.removeFirst().cancel();
    }
  }

  /// Hủy DEK (`SecureKey.dispose` ghi đè vùng nhớ khóa), bỏ mọi tham chiếu
  /// tới dữ liệu giải mã và trả [SessionLocked] cho mọi op chưa chạy. Gọi
  /// nhiều lần không lỗi.
  void lock() {
    final dek = _dek;
    _dek = null;
    _cards = const [];
    _recent = const [];
    _cancelQueued();
    unawaited(_cardsChanged.close());
    try {
      dek?.dispose();
    } on Object {
      // Khóa đã hủy ở nơi khác: không còn gì để xóa.
    }
  }

  /// Không lộ DEK hay nội dung card (AD-22).
  @override
  String toString() => isLocked
      ? 'VaultSession(locked)'
      : 'VaultSession(cards: ${_cards.length}, recent: ${_recent.length})';
}

/// Bản sao bất biến của [cards] theo thứ tự hiển thị (FR-18): `createdAt`
/// giảm dần, hòa thì id tăng dần.
List<VaultCard> _sortedCards(Iterable<VaultCard> cards) =>
    List<VaultCard>.unmodifiable(
      <VaultCard>[...cards]..sort((a, b) {
        final byTime = b.createdAt.compareTo(a.createdAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      }),
    );
