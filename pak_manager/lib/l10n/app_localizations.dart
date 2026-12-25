import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi'),
  ];

  /// app.name: large title on S1 and S3; also the window/task title.
  ///
  /// In en, this message translates to:
  /// **'PAK Manager'**
  String get appName;

  /// tab.cards: tab 1 label and S7 nav title.
  ///
  /// In en, this message translates to:
  /// **'Passwords'**
  String get tabCards;

  /// tab.generator: tab 2 label.
  ///
  /// In en, this message translates to:
  /// **'Generator'**
  String get tabGenerator;

  /// generator.title: S14 nav title.
  ///
  /// In en, this message translates to:
  /// **'Password Generator'**
  String get generatorTitle;

  /// tab.settings: tab 3 label and S18 nav title.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// login.create: S1 button, S2 nav title and S2 button.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get loginCreate;

  /// login.submit: S3 button.
  ///
  /// In en, this message translates to:
  /// **'Log In'**
  String get loginSubmit;

  /// login.wrong (FR-3): inline-message under the S3 field when the password is wrong.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password.'**
  String get loginWrong;

  /// login.corrupt (FR-7): inline-message on S3 when the header is damaged or the data can't be decrypted.
  ///
  /// In en, this message translates to:
  /// **'Data is damaged — The password is correct but the data can\'t be read. You can use \"Erase & Create New Account\", then import your export file.'**
  String get loginCorrupt;

  /// login.retry (FR-7, TC-6): inline-message on S3 when the key derivation failed (an app error, not a wrong password or damaged data); the attempt is normally given back so N does not drop.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check the password. Please try again.'**
  String get loginRetry;

  /// login.attempts (FR-4): always the last inline-message line on S3; N is the number of attempts left.
  ///
  /// In en, this message translates to:
  /// **'{N, plural, =1{1 attempt left before your data is erased.} other{{N} attempts left before your data is erased.}}'**
  String loginAttempts(int N);

  /// login.lockout (FR-4): inline-message on S3 while waiting after wrong attempts 5–9, above login.attempts; time is the countdown as mm:ss, updated every second.
  ///
  /// In en, this message translates to:
  /// **'Try again in {time}'**
  String loginLockout(String time);

  /// create.warning (FR-1): paragraph above the two fields on S2.
  ///
  /// In en, this message translates to:
  /// **'There is no way to recover your main password. If you forget it, you lose all your data.'**
  String get createWarning;

  /// create.field.main: placeholder of the first S2 field.
  ///
  /// In en, this message translates to:
  /// **'Main password'**
  String get createFieldMain;

  /// create.field.confirm: placeholder of the second S2 field.
  ///
  /// In en, this message translates to:
  /// **'Re-enter main password'**
  String get createFieldConfirm;

  /// pw.nonAscii (FR-2): inline-message when the field has a non-ASCII character.
  ///
  /// In en, this message translates to:
  /// **'Use only unaccented letters, numbers, symbols and spaces. Accented letters may be typed differently by the keyboard and lock you out.'**
  String get pwNonAscii;

  /// pw.strength (FR-2): strength-meter line; level is pwStrengthLow/Medium/High.
  ///
  /// In en, this message translates to:
  /// **'Strength: {level}'**
  String pwStrength(String level);

  /// pw.strength level for zxcvbnm score 0-2.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get pwStrengthLow;

  /// pw.strength level for zxcvbnm score 3.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get pwStrengthMedium;

  /// pw.strength level for zxcvbnm score 4.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get pwStrengthHigh;

  /// pw.tooShort: n is the current length.
  ///
  /// In en, this message translates to:
  /// **'At least 15 characters ({n} so far).'**
  String pwTooShort(int n);

  /// pw.tooLong.
  ///
  /// In en, this message translates to:
  /// **'128 characters maximum.'**
  String get pwTooLong;

  /// pw.common: password is in the offline blocklist.
  ///
  /// In en, this message translates to:
  /// **'This password is too common or has been leaked. Choose another.'**
  String get pwCommon;

  /// pw.pattern: repeated character or sequential run.
  ///
  /// In en, this message translates to:
  /// **'Don\'t use one repeated character or a sequence.'**
  String get pwPattern;

  /// pw.mismatch: shown once the re-entered field is as long as the first.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match.'**
  String get pwMismatch;

  /// create.unavailable: S1, under the disabled button when storage, Sodium or the blocklist failed to load.
  ///
  /// In en, this message translates to:
  /// **'Can\'t open app data. Restart the app.'**
  String get createUnavailable;

  /// create.failed: S2, under the button when AccountService.create failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the account. Try again.'**
  String get createFailed;

  /// pw.reveal: screen-reader label of the eye button while the password is hidden.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get pwReveal;

  /// pw.hide: screen-reader label of the eye button while the password is shown.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get pwHide;

  /// settings.lockVault: S18 last block, text button that locks the vault immediately without confirmation.
  ///
  /// In en, this message translates to:
  /// **'Lock Vault'**
  String get settingsLockVault;

  /// wiping: S5, the only line on the full-screen wipe progress screen, centred under the activity indicator.
  ///
  /// In en, this message translates to:
  /// **'Erasing data…'**
  String get wiping;

  /// login.erase (FR-9): S3 text button pinned to the bottom, opens the S4 confirmation dialog; enabled in every S3 state except while a password check is running.
  ///
  /// In en, this message translates to:
  /// **'Erase & Create New Account'**
  String get loginErase;

  /// erase.title: S4 alert-dialog title.
  ///
  /// In en, this message translates to:
  /// **'Erase all data?'**
  String get eraseTitle;

  /// erase.body: S4 alert-dialog body.
  ///
  /// In en, this message translates to:
  /// **'All cards, recent passwords and drafts will be permanently erased. This can\'t be undone.'**
  String get eraseBody;

  /// erase.hold: S4 label under the hold-confirm-button; also its screen-reader label.
  ///
  /// In en, this message translates to:
  /// **'Hold for 3 seconds to erase'**
  String get eraseHold;

  /// common.cancel: dialog button that dismisses without acting (S4 now, card delete and others later).
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// common.save: right header button of the card form page-sheet (S9/S10); disabled until the required fields are filled.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// common.ok: only button of an alert-dialog that just reports something (card.deleteFailed).
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get commonOk;

  /// common.done: only button of the S15 wheel-picker bar; applies the selected length and closes the panel.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get commonDone;

  /// empty.cards (FR-20): empty-state text centred on S7 when the vault has no card.
  ///
  /// In en, this message translates to:
  /// **'No cards yet. Tap + to save your first login.'**
  String get emptyCards;

  /// empty.search (FR-19): empty-state text replacing the S7 list when no card title matches; query is the typed keyword.
  ///
  /// In en, this message translates to:
  /// **'No cards match \"{query}\".'**
  String emptySearch(String query);

  /// search.placeholder (FR-19): placeholder of the S7 search-bar.
  ///
  /// In en, this message translates to:
  /// **'Search by title'**
  String get searchPlaceholder;

  /// search.clear: accessibility label of the x button in the S7 search-bar.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClear;

  /// card.new.title: centred title of the S9 page-sheet; also the screen-reader label of the + button on S7.
  ///
  /// In en, this message translates to:
  /// **'New Card'**
  String get cardNewTitle;

  /// card.edit.title: centred title of the S10 page-sheet.
  ///
  /// In en, this message translates to:
  /// **'Edit Card'**
  String get cardEditTitle;

  /// card.more: screen-reader label of the ellipsis button on the S7 credential-card and of the S8 popup-menu it opens.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get cardMore;

  /// card.menu (first item): S8 popup-menu item that opens the S10 form.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get cardMenuEdit;

  /// card.menu (second item): S8 popup-menu item that opens the S13 confirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cardMenuDelete;

  /// card.field.title: label on the credential-card and above the S9/S10 field.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get cardFieldTitle;

  /// card.field.username: label on the credential-card and above the S9/S10 field.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get cardFieldUsername;

  /// card.field.password: label on the credential-card and above the S9/S10 field.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get cardFieldPassword;

  /// card.field.note: label on the credential-card and above the S9/S10 field (optional field, no placeholder).
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get cardFieldNote;

  /// card.required: placeholder of the three required S9/S10 fields (Title, Username, Password) while empty.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get cardRequired;

  /// card.passwordHidden: screen-reader label of the hidden password (eight fixed dots) on the S7 credential-card; the eye button next to it uses pw.reveal / pw.hide.
  ///
  /// In en, this message translates to:
  /// **'Password hidden'**
  String get cardPasswordHidden;

  /// card.saveFailed: inline-message in S9/S10 when writing the card failed or the vault would be too large; the form keeps what was typed and Save can be tapped again.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the card. Please try again.'**
  String get cardSaveFailed;

  /// card.delete.title: S13 alert-dialog title; title is the card title, cut with an ellipsis when long.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{title}\"?'**
  String cardDeleteTitle(String title);

  /// card.delete.body: S13 alert-dialog body.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone.'**
  String get cardDeleteBody;

  /// card.delete.actions (right): S13 button that deletes the card; the left button is common.cancel.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cardDeleteConfirm;

  /// card.deleteFailed: title-only alert-dialog when writing the deletion failed; the card is kept.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the card. Please try again.'**
  String get cardDeleteFailed;

  /// discard.title: S12 alert-dialog title (no body), shown on Cancel, swipe down or Android Back when the card form has changes.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardTitle;

  /// discard.actions (left, bold): S12 button that closes the dialog and keeps the form.
  ///
  /// In en, this message translates to:
  /// **'Keep Editing'**
  String get discardKeepEditing;

  /// discard.actions (right): S12 button that closes the card form without saving.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discardDiscard;

  /// draft.title: S6 alert-dialog title, shown right after login (before the card list) when an unsaved card draft exists.
  ///
  /// In en, this message translates to:
  /// **'Continue draft?'**
  String get draftTitle;

  /// draft.body: S6 alert-dialog body.
  ///
  /// In en, this message translates to:
  /// **'You have an unsaved card.'**
  String get draftBody;

  /// draft.actions (left): S6 button that deletes the draft.
  ///
  /// In en, this message translates to:
  /// **'Discard Draft'**
  String get draftDiscard;

  /// draft.actions (right, bold): S6 button that reopens the card form with the draft.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get draftContinue;

  /// generator.length: S14 row that opens the S15 wheel-picker; also the screen-reader name of S15.
  ///
  /// In en, this message translates to:
  /// **'Password Length'**
  String get generatorLength;

  /// generator.toggles: S14 switch for uppercase letters.
  ///
  /// In en, this message translates to:
  /// **'Uppercase Letters (A–Z)'**
  String get generatorUpper;

  /// generator.toggles: S14 switch for lowercase letters.
  ///
  /// In en, this message translates to:
  /// **'Lowercase Letters (a–z)'**
  String get generatorLower;

  /// generator.toggles: S14 switch for digits.
  ///
  /// In en, this message translates to:
  /// **'Digits (0–9)'**
  String get generatorDigits;

  /// generator.toggles: S14 switch for special characters.
  ///
  /// In en, this message translates to:
  /// **'Special Characters'**
  String get generatorSpecial;

  /// generator.refresh: screen-reader label of the refresh icon next to the S14 password.
  ///
  /// In en, this message translates to:
  /// **'Generate another password'**
  String get generatorRefresh;

  /// copy: Copy button next to Username and Password on the S7 credential-card (accessibility label of the doc_on_doc icon button), and the primary button on S14.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// toast.copied: S28 toast after any Copy (~1.5 s, then fades; not tappable).
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get toastCopied;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
