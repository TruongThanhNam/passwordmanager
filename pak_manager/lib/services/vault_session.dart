import 'dart:async';
import 'dart:collection';

import 'package:sodium/sodium_sumo.dart';

import '../core/model/card_draft.dart';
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

/// File `cards` mới đã commit (AD-7): đã đổi tên đè lên file cũ, kể cả khi
/// fsync thư mục sau đó lỗi (`DW-3.5-1`).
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

/// Đường ra đĩa và nguồn id/thời gian của card và bản nháp cho
/// [VaultSession] (AD-3, AD-7). `AccountService` cài bằng `VaultFileCodec` +
/// `AtomicFileWriter`.
abstract interface class CardStorePort {
  /// UUIDv4 chữ thường mới, lấy từ CSPRNG (AD-16).
  String newId();

  /// Thời điểm hiện tại, UTC epoch ms (mốc `createdAt`, không phải hạn).
  int nowUtcMs();

  /// Mã hóa toàn bộ [cards] bằng [dek] rồi ghi nguyên tử `vault/cards`
  /// đúng một lần. Không ném.
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek);

  /// Mã hóa [draft] bằng [dek] rồi ghi nguyên tử `vault/draft`. `false` khi
  /// không ghi được hoặc vượt trần. Không ném.
  Future<bool> writeDraft(CardDraft draft, SecureKey dek);

  /// Xóa `vault/draft`; không có file cũng là xong (`true`). Không ném.
  Future<bool> deleteDraft();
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
///
/// Bản nháp (FR-26): phiên giữ bản nháp **mong muốn** (`null` = không có) và
/// cờ "đĩa chưa khớp". Một thao tác duy nhất ([_syncDraft]) đưa
/// `vault/draft` về đúng trạng thái đó, nên timer, [flushDraft], [upsertCard]
/// và [discardDraft] không giẫm lên nhau.
final class VaultSession {
  VaultSession({
    required SecureKey this._dek,
    required List<VaultCard> cards,
    required List<RecentEntry> recent,
    this._cardStore,
    this._draft,
  }) : _cards = _sortedCards(cards),
       _recent = List<RecentEntry>.unmodifiable(recent);

  SecureKey? _dek;
  List<VaultCard> _cards;
  List<RecentEntry> _recent;

  /// `null` = phiên không ghi được card (test, phiên giả): [upsertCard] trả
  /// [CardSaveFailed], [deleteCard] trả [CardDeleteFailed], [newCardId] trả
  /// `null`.
  final CardStorePort? _cardStore;

  /// Từ thay đổi đầu tiên chưa ghi tới lúc bắt đầu ghi bản nháp. Gõ tiếp
  /// không lùi hạn; phần còn lại của 500 ms dành cho chính lần ghi.
  static const Duration draftDebounce = Duration(milliseconds: 300);

  /// Số lần ghi tối đa trong một [flushDraft]: người dùng còn gõ trong lúc
  /// ghi thì ghi lại, nhưng không giữ chân trình tự khóa mãi.
  static const int _maxFlushPasses = 3;

  /// Bản nháp mong muốn; `null` = không có bản nháp.
  CardDraft? _draft;

  /// `true` khi `vault/draft` chưa khớp [_draft].
  bool _draftStale = false;

  Timer? _draftTimer;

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
  ///
  /// Bản nháp cùng [id] bị xóa trong cùng op, sau khi `cards` đã ghi xong;
  /// xóa lỗi vẫn là [CardSaved]. Bản nháp còn chờ ghi thì được ghi **trước**
  /// `cards`: lần ghi nháp đó thành công thì app chết giữa hai bước để lại
  /// bản nháp giống hệt card, lần mở khóa sau bỏ nó
  /// ([CardDraft.isRedundantFor]). Ghi nháp lỗi không chặn việc lưu.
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
        if (_draft?.cardId == id) {
          await _syncDraft(dek);
        }
        switch (await store.write(sorted, dek)) {
          case CardWriteSuccess():
            // Khóa trong lúc ghi: file đã commit nhưng phiên đã bỏ dữ liệu.
            if (!isLocked) {
              _cards = sorted;
              _cardsChanged.add(null);
              if (_draft?.cardId == id) {
                _setDraft(null);
                await _syncDraft(dek);
              }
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
  ///
  /// Bản nháp cùng [id] bị xóa trong cùng op, sau khi `cards` đã ghi xong;
  /// xóa lỗi vẫn là [CardDeleted].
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
              if (_draft?.cardId == id) {
                _setDraft(null);
                await _syncDraft(dek);
              }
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

  /// Bản nháp hiện có; `null` = không có.
  SessionResult<CardDraft?> readDraft() =>
      isLocked ? const SessionLocked() : SessionOk(_draft);

  /// Form card vừa đổi (FR-26): thay bản nháp duy nhất bằng nội dung này và
  /// hẹn ghi trong [draftDebounce]. Im lặng: ghi lỗi thì thử lại ở thay đổi
  /// kế hoặc ở [flushDraft]. Phiên đã khóa hoặc không có [CardStorePort] thì
  /// không làm gì. Không ném.
  void updateDraft({
    required CardDraftMode mode,
    required String cardId,
    required String title,
    required String username,
    required String password,
    required String note,
  }) {
    final store = _cardStore;
    if (isLocked || store == null) {
      return;
    }
    _setDraft(
      CardDraft(
        mode: mode,
        cardId: cardId,
        title: title,
        username: username,
        password: password,
        note: note,
        updatedAt: store.nowUtcMs(),
      ),
    );
    _draftTimer ??= Timer(draftDebounce, () {
      _draftTimer = null;
      unawaited(run<void>(_syncDraft));
    });
  }

  /// Bỏ bản nháp và xóa `vault/draft` ngay, im lặng. Không có bản nháp và đĩa
  /// đã khớp, hoặc phiên đã khóa, thì không có I/O. Xóa lỗi thì
  /// [flushDraft] thử lại. Không ném.
  Future<void> discardDraft() async {
    if (isLocked) {
      return;
    }
    if (_draft != null) {
      _setDraft(null);
    }
    if (_draftStale) {
      await run<void>(_syncDraft);
    }
  }

  /// Đưa thay đổi bản nháp đang chờ (ghi hoặc xóa) xuống đĩa ngay; trình tự
  /// khóa gọi trước khi hủy DEK (AD-9). Lỗi bị nuốt. Không có gì chờ hoặc
  /// phiên đã khóa thì không có I/O. Không ném.
  Future<void> flushDraft() async {
    if (isLocked || !_draftStale) {
      return;
    }
    await run<void>((dek) async {
      for (var pass = 0; pass < _maxFlushPasses && _draftStale; pass++) {
        if (!await _syncDraft(dek)) {
          return;
        }
      }
    });
  }

  void _setDraft(CardDraft? draft) {
    _draft = draft;
    _draftStale = true;
    if (draft == null) {
      _draftTimer?.cancel();
      _draftTimer = null;
    }
  }

  /// Đưa `vault/draft` về [_draft] bằng một lần ghi hoặc xóa; chỉ chạy trong
  /// một op của hàng đợi. Thay đổi đến trong lúc ghi giữ [_draftStale] bật.
  /// `false` khi I/O lỗi. Không ném.
  Future<bool> _syncDraft(SecureKey dek) async {
    final store = _cardStore;
    if (isLocked || !_draftStale || store == null) {
      return true;
    }
    final target = _draft;
    try {
      final done = target == null
          ? await store.deleteDraft()
          : await store.writeDraft(target, dek);
      if (done && identical(_draft, target)) {
        _draftStale = false;
      }
      return done;
    } on Object {
      return false;
    }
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
    _setDraft(null);
    _draftStale = false;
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
