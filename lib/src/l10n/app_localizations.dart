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

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'DocumentApp'**
  String get appName;

  /// No description provided for @workspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'DocumentApp'**
  String get workspaceTitle;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// No description provided for @recentTools.
  ///
  /// In en, this message translates to:
  /// **'Recent tools'**
  String get recentTools;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @toggleView.
  ///
  /// In en, this message translates to:
  /// **'Toggle view'**
  String get toggleView;

  /// No description provided for @select.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get select;

  /// No description provided for @selected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get selected;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @fileInfo.
  ///
  /// In en, this message translates to:
  /// **'File info'**
  String get fileInfo;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @deleteConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This file will be removed from the app.'**
  String get deleteConfirmation;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @doc.
  ///
  /// In en, this message translates to:
  /// **'Doc'**
  String get doc;

  /// No description provided for @sheet.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get sheet;

  /// No description provided for @slide.
  ///
  /// In en, this message translates to:
  /// **'Slide'**
  String get slide;

  /// No description provided for @mergePdf.
  ///
  /// In en, this message translates to:
  /// **'Merge PDF'**
  String get mergePdf;

  /// No description provided for @lockPdf.
  ///
  /// In en, this message translates to:
  /// **'Lock PDF'**
  String get lockPdf;

  /// No description provided for @fileExtensions.
  ///
  /// In en, this message translates to:
  /// **'File extensions'**
  String get fileExtensions;

  /// No description provided for @fileExtensionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Show or hide file extensions.'**
  String get fileExtensionsDescription;

  /// No description provided for @support.
  ///
  /// In en, this message translates to:
  /// **'Help & Support'**
  String get support;

  /// No description provided for @security.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get security;

  /// No description provided for @terms.
  ///
  /// In en, this message translates to:
  /// **'Terms of use'**
  String get terms;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get licenses;

  /// No description provided for @rateApp.
  ///
  /// In en, this message translates to:
  /// **'Rate this app'**
  String get rateApp;

  /// No description provided for @shareApp.
  ///
  /// In en, this message translates to:
  /// **'Share app'**
  String get shareApp;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get version;

  /// No description provided for @appFolder.
  ///
  /// In en, this message translates to:
  /// **'In-app folder'**
  String get appFolder;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get files;

  /// No description provided for @favorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// No description provided for @favorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get favorite;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @noFiles.
  ///
  /// In en, this message translates to:
  /// **'Import a document to see it here.'**
  String get noFiles;

  /// No description provided for @tools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get tools;

  /// No description provided for @templates.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get templates;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create or import'**
  String get create;

  /// No description provided for @importFile.
  ///
  /// In en, this message translates to:
  /// **'Import file'**
  String get importFile;

  /// No description provided for @recentDocuments.
  ///
  /// In en, this message translates to:
  /// **'Recent documents'**
  String get recentDocuments;

  /// No description provided for @noRecentDocuments.
  ///
  /// In en, this message translates to:
  /// **'Your recent documents will appear here.'**
  String get noRecentDocuments;

  /// No description provided for @welcome.
  ///
  /// In en, this message translates to:
  /// **'Make every document work for you.'**
  String get welcome;

  /// No description provided for @welcomeMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit, organize, scan, and export from one private workspace.'**
  String get welcomeMessage;

  /// No description provided for @openFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse files'**
  String get openFiles;

  /// No description provided for @toolsMessage.
  ///
  /// In en, this message translates to:
  /// **'Useful document actions, ready when you need them.'**
  String get toolsMessage;

  /// No description provided for @templatesMessage.
  ///
  /// In en, this message translates to:
  /// **'Start quickly with a clean, editable template.'**
  String get templatesMessage;

  /// No description provided for @blankDocument.
  ///
  /// In en, this message translates to:
  /// **'Blank document'**
  String get blankDocument;

  /// No description provided for @meetingNotes.
  ///
  /// In en, this message translates to:
  /// **'Meeting notes'**
  String get meetingNotes;

  /// No description provided for @budgetSheet.
  ///
  /// In en, this message translates to:
  /// **'Budget sheet'**
  String get budgetSheet;

  /// No description provided for @projectSlides.
  ///
  /// In en, this message translates to:
  /// **'Project slides'**
  String get projectSlides;

  /// No description provided for @settingsMessage.
  ///
  /// In en, this message translates to:
  /// **'Personalize the workspace and privacy choices.'**
  String get settingsMessage;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @systemTheme.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemTheme;

  /// No description provided for @lightTheme.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get darkTheme;

  /// No description provided for @privacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// No description provided for @showThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Show thumbnails'**
  String get showThumbnails;

  /// No description provided for @showThumbnailsDescription.
  ///
  /// In en, this message translates to:
  /// **'Show document previews in the file library.'**
  String get showThumbnailsDescription;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockDescription.
  ///
  /// In en, this message translates to:
  /// **'Biometric adapter is planned and remains disabled for now.'**
  String get appLockDescription;

  /// No description provided for @aboutPrivacy.
  ///
  /// In en, this message translates to:
  /// **'No ads, tracking, payments, or paywalls.'**
  String get aboutPrivacy;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'This workspace is ready for the next feature phase.'**
  String get comingSoon;

  /// No description provided for @createDocument.
  ///
  /// In en, this message translates to:
  /// **'Create document'**
  String get createDocument;

  /// No description provided for @scanDocument.
  ///
  /// In en, this message translates to:
  /// **'Scan document'**
  String get scanDocument;

  /// No description provided for @pdfTool.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get pdfTool;

  /// No description provided for @printTool.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get printTool;

  /// No description provided for @shareTool.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareTool;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @offlineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get offlineTitle;

  /// No description provided for @offlineMessage.
  ///
  /// In en, this message translates to:
  /// **'Local documents are available. Connect to use online services.'**
  String get offlineMessage;

  /// No description provided for @permissionTitle.
  ///
  /// In en, this message translates to:
  /// **'File access needed'**
  String get permissionTitle;

  /// No description provided for @permissionMessage.
  ///
  /// In en, this message translates to:
  /// **'Choose the file again to grant access.'**
  String get permissionMessage;

  /// No description provided for @unsupportedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get unsupportedTitle;

  /// No description provided for @unsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'This operation is not supported for this document or device.'**
  String get unsupportedMessage;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorTitle;

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'The action could not be completed. Try again.'**
  String get actionFailed;

  /// No description provided for @actionBusy.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get actionBusy;

  /// No description provided for @actionSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get actionSucceeded;

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import the file. Check access and try again.'**
  String get importFailed;

  /// No description provided for @scanFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not scan. Check camera access and try again.'**
  String get scanFailed;

  /// No description provided for @documentRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a document to continue.'**
  String get documentRequired;

  /// No description provided for @resultRequired.
  ///
  /// In en, this message translates to:
  /// **'A conversion result is required.'**
  String get resultRequired;

  /// No description provided for @toolInputRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a tool and its input files to continue.'**
  String get toolInputRequired;

  /// No description provided for @scanPagesRequired.
  ///
  /// In en, this message translates to:
  /// **'Scan pages are required.'**
  String get scanPagesRequired;

  /// No description provided for @ocrPagesRequired.
  ///
  /// In en, this message translates to:
  /// **'OCR pages are required.'**
  String get ocrPagesRequired;

  /// No description provided for @toolOutputRequired.
  ///
  /// In en, this message translates to:
  /// **'A tool output is required.'**
  String get toolOutputRequired;

  /// No description provided for @pageNotFound.
  ///
  /// In en, this message translates to:
  /// **'This page is unavailable.'**
  String get pageNotFound;

  /// No description provided for @deviceFiles.
  ///
  /// In en, this message translates to:
  /// **'Device files'**
  String get deviceFiles;

  /// No description provided for @localCopyNotice.
  ///
  /// In en, this message translates to:
  /// **'Files are copied into this app. Originals remain unchanged.'**
  String get localCopyNotice;

  /// No description provided for @cloudUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Cloud connection is unavailable. Use Device files to import from an installed provider.'**
  String get cloudUnavailable;

  /// No description provided for @moveFile.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get moveFile;

  /// No description provided for @folderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// No description provided for @allFiles.
  ///
  /// In en, this message translates to:
  /// **'All files'**
  String get allFiles;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @sizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sizeLabel;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get chooseFile;

  /// No description provided for @renameFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not rename. Use a unique name and keep the file extension.'**
  String get renameFailed;

  /// No description provided for @singlePdfRequired.
  ///
  /// In en, this message translates to:
  /// **'Select one PDF to print or share.'**
  String get singlePdfRequired;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @lastWeek.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get lastWeek;

  /// No description provided for @olderFiles.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get olderFiles;

  /// No description provided for @conversionComplete.
  ///
  /// In en, this message translates to:
  /// **'Conversion complete'**
  String get conversionComplete;

  /// No description provided for @annotate.
  ///
  /// In en, this message translates to:
  /// **'Annotate'**
  String get annotate;

  /// No description provided for @sign.
  ///
  /// In en, this message translates to:
  /// **'Sign'**
  String get sign;

  /// No description provided for @pdfTools.
  ///
  /// In en, this message translates to:
  /// **'PDF tools'**
  String get pdfTools;

  /// No description provided for @allTools.
  ///
  /// In en, this message translates to:
  /// **'All tools'**
  String get allTools;

  /// No description provided for @conversion.
  ///
  /// In en, this message translates to:
  /// **'Conversion'**
  String get conversion;

  /// No description provided for @otherTools.
  ///
  /// In en, this message translates to:
  /// **'Other tools'**
  String get otherTools;

  /// No description provided for @wordToPdf.
  ///
  /// In en, this message translates to:
  /// **'Word to PDF'**
  String get wordToPdf;

  /// No description provided for @excelToPdf.
  ///
  /// In en, this message translates to:
  /// **'Excel to PDF'**
  String get excelToPdf;

  /// No description provided for @pptToPdf.
  ///
  /// In en, this message translates to:
  /// **'Slides to PDF'**
  String get pptToPdf;

  /// No description provided for @pdfToWord.
  ///
  /// In en, this message translates to:
  /// **'PDF to Word'**
  String get pdfToWord;

  /// No description provided for @pdfToImage.
  ///
  /// In en, this message translates to:
  /// **'PDF to image'**
  String get pdfToImage;

  /// No description provided for @imageToPdf.
  ///
  /// In en, this message translates to:
  /// **'Images to PDF'**
  String get imageToPdf;

  /// No description provided for @splitPdf.
  ///
  /// In en, this message translates to:
  /// **'Split PDF'**
  String get splitPdf;

  /// No description provided for @unlockPdf.
  ///
  /// In en, this message translates to:
  /// **'Unlock PDF'**
  String get unlockPdf;

  /// No description provided for @compressFiles.
  ///
  /// In en, this message translates to:
  /// **'Compress files'**
  String get compressFiles;

  /// No description provided for @ocrTool.
  ///
  /// In en, this message translates to:
  /// **'Recognize text'**
  String get ocrTool;

  /// No description provided for @conversionLimit.
  ///
  /// In en, this message translates to:
  /// **'Office conversion preserves text, not the original layout. Review the output before sharing.'**
  String get conversionLimit;

  /// No description provided for @storeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No store listing is available for this build.'**
  String get storeUnavailable;

  /// No description provided for @shareAppUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No public app link is available for this build.'**
  String get shareAppUnavailable;

  /// No description provided for @supportMessage.
  ///
  /// In en, this message translates to:
  /// **'Import a file from Files, or create one from Templates. Changes are stored on this device. Use the document menu to save, print or share.'**
  String get supportMessage;

  /// No description provided for @termsMessage.
  ///
  /// In en, this message translates to:
  /// **'Keep backups of important documents. Preview converted files before sharing. You retain ownership of your documents.'**
  String get termsMessage;

  /// No description provided for @englishLanguage.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get englishLanguage;

  /// No description provided for @vietnameseLanguage.
  ///
  /// In en, this message translates to:
  /// **'Tiếng Việt'**
  String get vietnameseLanguage;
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
