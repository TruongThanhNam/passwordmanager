import 'vault_card.dart';

/// Loại form của một bản nháp (AD-20, key `mode`).
enum CardDraftMode {
  /// S9: card chưa có trong `cards`.
  create,

  /// S10: sửa card đang có trong `cards`.
  edit,
}

/// Bản nháp của form card trong file `draft` (FR-26, AD-20). Bất biến; field
/// bắt buộc của card có thể còn trống.
///
/// Chứa bí mật: [toString] chỉ lộ [mode], [cardId] và [updatedAt] (AD-22).
final class CardDraft {
  const CardDraft({
    required this.mode,
    required this.cardId,
    required this.title,
    required this.username,
    required this.password,
    required this.note,
    required this.updatedAt,
  });

  final CardDraftMode mode;

  /// UUIDv4 chữ thường: id cấp lúc mở form ([CardDraftMode.create]) hoặc id
  /// của card đang sửa ([CardDraftMode.edit]).
  final String cardId;
  final String title;
  final String username;
  final String password;

  /// Note rỗng là `""`.
  final String note;

  /// UTC epoch ms.
  final int updatedAt;

  /// `true` khi bốn field giống hệt [card].
  bool hasSameContentAs(VaultCard card) =>
      title == card.title &&
      username == card.username &&
      password == card.password &&
      note == card.note;

  /// `true` khi không còn gì để làm tiếp với bản nháp này (AD-7):
  /// [CardDraftMode.create] mà card đã có trong [cards] (đã lưu, app chết
  /// trước khi xóa bản nháp); [CardDraftMode.edit] mà card không còn hoặc nội
  /// dung giống hệt card.
  bool isRedundantFor(Iterable<VaultCard> cards) {
    final saved = cards.where((c) => c.id == cardId).firstOrNull;
    return switch (mode) {
      CardDraftMode.create => saved != null,
      CardDraftMode.edit => saved == null || hasSameContentAs(saved),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is CardDraft &&
      other.mode == mode &&
      other.cardId == cardId &&
      other.title == title &&
      other.username == username &&
      other.password == password &&
      other.note == note &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(mode, cardId, title, username, password, note, updatedAt);

  @override
  String toString() =>
      'CardDraft(${mode.name}, cardId: $cardId, updatedAt: $updatedAt)';
}
