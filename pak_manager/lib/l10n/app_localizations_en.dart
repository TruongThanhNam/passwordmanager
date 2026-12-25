// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'PAK Manager';

  @override
  String get tabCards => 'Passwords';

  @override
  String get tabGenerator => 'Generator';

  @override
  String get generatorTitle => 'Password Generator';

  @override
  String get tabSettings => 'Settings';

  @override
  String get loginCreate => 'Create Account';

  @override
  String get loginSubmit => 'Log In';

  @override
  String get loginWrong => 'Incorrect password.';

  @override
  String get loginCorrupt =>
      'Data is damaged — The password is correct but the data can\'t be read. You can use \"Erase & Create New Account\", then import your export file.';

  @override
  String get loginRetry => 'Couldn\'t check the password. Please try again.';

  @override
  String loginAttempts(int N) {
    String _temp0 = intl.Intl.pluralLogic(
      N,
      locale: localeName,
      other: '$N attempts left before your data is erased.',
      one: '1 attempt left before your data is erased.',
    );
    return '$_temp0';
  }

  @override
  String loginLockout(String time) {
    return 'Try again in $time';
  }

  @override
  String get createWarning =>
      'There is no way to recover your main password. If you forget it, you lose all your data.';

  @override
  String get createFieldMain => 'Main password';

  @override
  String get createFieldConfirm => 'Re-enter main password';

  @override
  String get pwNonAscii =>
      'Use only unaccented letters, numbers, symbols and spaces. Accented letters may be typed differently by the keyboard and lock you out.';

  @override
  String pwStrength(String level) {
    return 'Strength: $level';
  }

  @override
  String get pwStrengthLow => 'Low';

  @override
  String get pwStrengthMedium => 'Medium';

  @override
  String get pwStrengthHigh => 'High';

  @override
  String pwTooShort(int n) {
    return 'At least 15 characters ($n so far).';
  }

  @override
  String get pwTooLong => '128 characters maximum.';

  @override
  String get pwCommon =>
      'This password is too common or has been leaked. Choose another.';

  @override
  String get pwPattern => 'Don\'t use one repeated character or a sequence.';

  @override
  String get pwMismatch => 'Passwords don\'t match.';

  @override
  String get createUnavailable => 'Can\'t open app data. Restart the app.';

  @override
  String get createFailed => 'Couldn\'t create the account. Try again.';

  @override
  String get pwReveal => 'Show password';

  @override
  String get pwHide => 'Hide password';

  @override
  String get settingsLockVault => 'Lock Vault';

  @override
  String get wiping => 'Erasing data…';

  @override
  String get loginErase => 'Erase & Create New Account';

  @override
  String get eraseTitle => 'Erase all data?';

  @override
  String get eraseBody =>
      'All cards, recent passwords and drafts will be permanently erased. This can\'t be undone.';

  @override
  String get eraseHold => 'Hold for 3 seconds to erase';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonOk => 'OK';

  @override
  String get commonDone => 'Done';

  @override
  String get emptyCards => 'No cards yet. Tap + to save your first login.';

  @override
  String emptySearch(String query) {
    return 'No cards match \"$query\".';
  }

  @override
  String get searchPlaceholder => 'Search by title';

  @override
  String get searchClear => 'Clear search';

  @override
  String get cardNewTitle => 'New Card';

  @override
  String get cardEditTitle => 'Edit Card';

  @override
  String get cardMore => 'More actions';

  @override
  String get cardMenuEdit => 'Edit';

  @override
  String get cardMenuDelete => 'Delete';

  @override
  String get cardFieldTitle => 'Title';

  @override
  String get cardFieldUsername => 'Username';

  @override
  String get cardFieldPassword => 'Password';

  @override
  String get cardFieldNote => 'Note';

  @override
  String get cardRequired => 'Required';

  @override
  String get cardPasswordHidden => 'Password hidden';

  @override
  String get cardSaveFailed => 'Couldn\'t save the card. Please try again.';

  @override
  String cardDeleteTitle(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get cardDeleteBody => 'This can\'t be undone.';

  @override
  String get cardDeleteConfirm => 'Delete';

  @override
  String get cardDeleteFailed => 'Couldn\'t delete the card. Please try again.';

  @override
  String get discardTitle => 'Discard changes?';

  @override
  String get discardKeepEditing => 'Keep Editing';

  @override
  String get discardDiscard => 'Discard';

  @override
  String get draftTitle => 'Continue draft?';

  @override
  String get draftBody => 'You have an unsaved card.';

  @override
  String get draftDiscard => 'Discard Draft';

  @override
  String get draftContinue => 'Continue';

  @override
  String get generatorLength => 'Password Length';

  @override
  String get generatorUpper => 'Uppercase Letters (A–Z)';

  @override
  String get generatorLower => 'Lowercase Letters (a–z)';

  @override
  String get generatorDigits => 'Digits (0–9)';

  @override
  String get generatorSpecial => 'Special Characters';

  @override
  String get generatorRefresh => 'Generate another password';

  @override
  String get copy => 'Copy';

  @override
  String get toastCopied => 'Copied';
}
