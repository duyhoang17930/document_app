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

  /// No description provided for @cloudConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get cloudConnect;

  /// No description provided for @cloudDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get cloudDisconnect;

  /// No description provided for @cloudParentFolder.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get cloudParentFolder;

  /// No description provided for @cloudRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get cloudRefresh;

  /// No description provided for @cloudUploadFile.
  ///
  /// In en, this message translates to:
  /// **'Upload file'**
  String get cloudUploadFile;

  /// No description provided for @cloudLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get cloudLoadMore;

  /// No description provided for @signatureDrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Draw signature'**
  String get signatureDrawTitle;

  /// No description provided for @signatureDescription.
  ///
  /// In en, this message translates to:
  /// **'This is a reusable handwritten appearance, not a digital certificate.'**
  String get signatureDescription;

  /// No description provided for @signatureClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get signatureClear;

  /// No description provided for @signatureUse.
  ///
  /// In en, this message translates to:
  /// **'Use signature'**
  String get signatureUse;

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

  /// No description provided for @vipMember.
  ///
  /// In en, this message translates to:
  /// **'VIP member'**
  String get vipMember;

  /// No description provided for @vipMemberDescription.
  ///
  /// In en, this message translates to:
  /// **'Enjoy all premium features!'**
  String get vipMemberDescription;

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

  /// No description provided for @documentPreviewStyle.
  ///
  /// In en, this message translates to:
  /// **'Document preview style'**
  String get documentPreviewStyle;

  /// No description provided for @documentPreviewStyleDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a first-page preview or a file icon.'**
  String get documentPreviewStyleDescription;

  /// No description provided for @firstPagePreview.
  ///
  /// In en, this message translates to:
  /// **'First-page preview'**
  String get firstPagePreview;

  /// No description provided for @fileThumbnailIcon.
  ///
  /// In en, this message translates to:
  /// **'File thumbnail / icon'**
  String get fileThumbnailIcon;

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

  /// No description provided for @newDocument.
  ///
  /// In en, this message translates to:
  /// **'New document'**
  String get newDocument;

  /// No description provided for @newSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'New spreadsheet'**
  String get newSpreadsheet;

  /// No description provided for @newPresentation.
  ///
  /// In en, this message translates to:
  /// **'New presentation'**
  String get newPresentation;

  /// No description provided for @openFileAction.
  ///
  /// In en, this message translates to:
  /// **'Open file'**
  String get openFileAction;

  /// No description provided for @editDirectly.
  ///
  /// In en, this message translates to:
  /// **'Edit directly'**
  String get editDirectly;

  /// No description provided for @editInApp.
  ///
  /// In en, this message translates to:
  /// **'Edit in app'**
  String get editInApp;

  /// No description provided for @addTool.
  ///
  /// In en, this message translates to:
  /// **'Add tool'**
  String get addTool;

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

  /// No description provided for @scanPageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String scanPageCount(int count);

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

  /// No description provided for @addFromICloud.
  ///
  /// In en, this message translates to:
  /// **'Add from iCloud'**
  String get addFromICloud;

  /// No description provided for @addFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Add from device'**
  String get addFromDevice;

  /// No description provided for @browseDeviceFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse files on your device'**
  String get browseDeviceFiles;

  /// No description provided for @browseDeviceOrICloudFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse device and iCloud files'**
  String get browseDeviceOrICloudFiles;

  /// No description provided for @browseICloudFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse iCloud files'**
  String get browseICloudFiles;

  /// No description provided for @addFromGoogleDrive.
  ///
  /// In en, this message translates to:
  /// **'Add from Google Drive'**
  String get addFromGoogleDrive;

  /// No description provided for @browseGoogleDriveFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse files in your Google Drive'**
  String get browseGoogleDriveFiles;

  /// No description provided for @addFromDropbox.
  ///
  /// In en, this message translates to:
  /// **'Add from Dropbox'**
  String get addFromDropbox;

  /// No description provided for @browseDropboxFiles.
  ///
  /// In en, this message translates to:
  /// **'Browse files in your Dropbox'**
  String get browseDropboxFiles;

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

  /// No description provided for @conversionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Conversion successful!'**
  String get conversionSuccess;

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

  /// No description provided for @supportIntro.
  ///
  /// In en, this message translates to:
  /// **'Use this guide to work offline, understand where files are stored, and troubleshoot common document tasks.'**
  String get supportIntro;

  /// No description provided for @supportGettingStarted.
  ///
  /// In en, this message translates to:
  /// **'Getting started'**
  String get supportGettingStarted;

  /// No description provided for @supportGettingStartedBody.
  ///
  /// In en, this message translates to:
  /// **'Use Files to import DOCX, XLSX, PPTX, PDF, or images. Use Templates to create a starter document. Select a file to open it, then choose a mode from the colored header.'**
  String get supportGettingStartedBody;

  /// No description provided for @supportSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving and recovery'**
  String get supportSaving;

  /// No description provided for @supportSavingBody.
  ///
  /// In en, this message translates to:
  /// **'Tap Save or the check button after editing. Word documents also create local recovery drafts while you work. If a save fails, keep the document open and try again after checking available storage.'**
  String get supportSavingBody;

  /// No description provided for @supportPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF tools'**
  String get supportPdf;

  /// No description provided for @supportPdfBody.
  ///
  /// In en, this message translates to:
  /// **'Select a page area before inserting text, links, stamps, notes, images, or signatures. Compose mode manages pages. Redaction must be applied and confirmed before the removed content is permanently deleted.'**
  String get supportPdfBody;

  /// No description provided for @supportOffice.
  ///
  /// In en, this message translates to:
  /// **'Word, Excel, and PowerPoint'**
  String get supportOffice;

  /// No description provided for @supportOfficeBody.
  ///
  /// In en, this message translates to:
  /// **'The editors work offline and preserve many original package parts. Review complex layouts, charts, diagrams, macros, and advanced formulas after export because those features may have limited editing support.'**
  String get supportOfficeBody;

  /// No description provided for @supportCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud and device features'**
  String get supportCloud;

  /// No description provided for @supportCloudBody.
  ///
  /// In en, this message translates to:
  /// **'Cloud providers need owner-supplied OAuth configuration. Camera, OCR, printing, sharing, and provider sign-in require Android or iOS permissions and device testing.'**
  String get supportCloudBody;

  /// No description provided for @supportTroubleshooting.
  ///
  /// In en, this message translates to:
  /// **'Troubleshooting'**
  String get supportTroubleshooting;

  /// No description provided for @supportTroubleshootingBody.
  ///
  /// In en, this message translates to:
  /// **'If a file will not open, make a local copy and confirm its extension and password. If the screen is busy, wait for the current save or conversion to finish. Restart the app only after the recovery state has been saved.'**
  String get supportTroubleshootingBody;

  /// No description provided for @supportContact.
  ///
  /// In en, this message translates to:
  /// **'When asking for help'**
  String get supportContact;

  /// No description provided for @supportContactBody.
  ///
  /// In en, this message translates to:
  /// **'Include the file type, device model, operating system version, app version, the action you selected, and the exact error message. Do not send a private document unless you have removed sensitive content.'**
  String get supportContactBody;

  /// No description provided for @supportDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Core editing and conversion run locally. Files leave the device only when you explicitly share, export, print, or connect a cloud provider.'**
  String get supportDiagnostics;

  /// No description provided for @shareAppDescriptionOnly.
  ///
  /// In en, this message translates to:
  /// **'Share DocumentApp with a description. A public store link will be added when this build is published.'**
  String get shareAppDescriptionOnly;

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

  /// No description provided for @editorCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get editorCut;

  /// No description provided for @editorCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get editorCopy;

  /// No description provided for @editorPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get editorPaste;

  /// No description provided for @editorBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get editorBold;

  /// No description provided for @editorItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get editorItalic;

  /// No description provided for @editorUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get editorUnderline;

  /// No description provided for @editorSquiggly.
  ///
  /// In en, this message translates to:
  /// **'Wavy underline'**
  String get editorSquiggly;

  /// No description provided for @editorStrike.
  ///
  /// In en, this message translates to:
  /// **'Strike'**
  String get editorStrike;

  /// No description provided for @editorFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get editorFontSize;

  /// No description provided for @editorTextColor.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get editorTextColor;

  /// No description provided for @editorFillColor.
  ///
  /// In en, this message translates to:
  /// **'Fill color'**
  String get editorFillColor;

  /// No description provided for @editorAlignLeft.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get editorAlignLeft;

  /// No description provided for @editorAlignCenter.
  ///
  /// In en, this message translates to:
  /// **'Align center'**
  String get editorAlignCenter;

  /// No description provided for @editorAlignRight.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get editorAlignRight;

  /// No description provided for @editorAlignMiddle.
  ///
  /// In en, this message translates to:
  /// **'Align middle'**
  String get editorAlignMiddle;

  /// No description provided for @editorWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get editorWidth;

  /// No description provided for @editorHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get editorHeight;

  /// No description provided for @editorMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get editorMerge;

  /// No description provided for @editorUnmerge.
  ///
  /// In en, this message translates to:
  /// **'Unmerge'**
  String get editorUnmerge;

  /// No description provided for @editorNumber.
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get editorNumber;

  /// No description provided for @editorCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get editorCurrency;

  /// No description provided for @editorPercent.
  ///
  /// In en, this message translates to:
  /// **'Percent'**
  String get editorPercent;

  /// No description provided for @editorWrap.
  ///
  /// In en, this message translates to:
  /// **'Wrap'**
  String get editorWrap;

  /// No description provided for @editorBorder.
  ///
  /// In en, this message translates to:
  /// **'Border'**
  String get editorBorder;

  /// No description provided for @editorInsertRow.
  ///
  /// In en, this message translates to:
  /// **'Insert row'**
  String get editorInsertRow;

  /// No description provided for @editorDeleteRow.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get editorDeleteRow;

  /// No description provided for @editorInsertColumn.
  ///
  /// In en, this message translates to:
  /// **'Insert column'**
  String get editorInsertColumn;

  /// No description provided for @editorDeleteColumn.
  ///
  /// In en, this message translates to:
  /// **'Delete column'**
  String get editorDeleteColumn;

  /// No description provided for @editorFreezeRow.
  ///
  /// In en, this message translates to:
  /// **'Freeze row'**
  String get editorFreezeRow;

  /// No description provided for @editorFreezeColumn.
  ///
  /// In en, this message translates to:
  /// **'Freeze column'**
  String get editorFreezeColumn;

  /// No description provided for @editorInformation.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get editorInformation;

  /// No description provided for @editorLogical.
  ///
  /// In en, this message translates to:
  /// **'Logical'**
  String get editorLogical;

  /// No description provided for @editorLookup.
  ///
  /// In en, this message translates to:
  /// **'Lookup'**
  String get editorLookup;

  /// No description provided for @editorMath.
  ///
  /// In en, this message translates to:
  /// **'Math'**
  String get editorMath;

  /// No description provided for @editorCriteria.
  ///
  /// In en, this message translates to:
  /// **'Criteria'**
  String get editorCriteria;

  /// No description provided for @editorText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get editorText;

  /// No description provided for @editorStatistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get editorStatistics;

  /// No description provided for @editorDateTime.
  ///
  /// In en, this message translates to:
  /// **'Date/Time'**
  String get editorDateTime;

  /// No description provided for @editorFindReplace.
  ///
  /// In en, this message translates to:
  /// **'Find/Replace'**
  String get editorFindReplace;

  /// No description provided for @editorFillDown.
  ///
  /// In en, this message translates to:
  /// **'Fill down'**
  String get editorFillDown;

  /// No description provided for @editorFillRight.
  ///
  /// In en, this message translates to:
  /// **'Fill right'**
  String get editorFillRight;

  /// No description provided for @editorSortAscending.
  ///
  /// In en, this message translates to:
  /// **'Sort ascending'**
  String get editorSortAscending;

  /// No description provided for @editorSortDescending.
  ///
  /// In en, this message translates to:
  /// **'Sort descending'**
  String get editorSortDescending;

  /// No description provided for @editorFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get editorFilter;

  /// No description provided for @editorDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get editorDuplicate;

  /// No description provided for @editorImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get editorImage;

  /// No description provided for @editorCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get editorCamera;

  /// No description provided for @editorShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get editorShape;

  /// No description provided for @editorBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get editorBackground;

  /// No description provided for @editorBringForward.
  ///
  /// In en, this message translates to:
  /// **'Bring forward'**
  String get editorBringForward;

  /// No description provided for @editorSendBackward.
  ///
  /// In en, this message translates to:
  /// **'Send backward'**
  String get editorSendBackward;

  /// No description provided for @editorTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get editorTop;

  /// No description provided for @editorBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get editorBottom;

  /// No description provided for @editorLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get editorLink;

  /// No description provided for @editorStamp.
  ///
  /// In en, this message translates to:
  /// **'Stamp'**
  String get editorStamp;

  /// No description provided for @editorAttachment.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get editorAttachment;

  /// No description provided for @editorNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get editorNote;

  /// No description provided for @editorPen.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get editorPen;

  /// No description provided for @editorColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get editorColor;

  /// No description provided for @editorThickness.
  ///
  /// In en, this message translates to:
  /// **'Thickness'**
  String get editorThickness;

  /// No description provided for @editorErase.
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get editorErase;

  /// No description provided for @editorHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get editorHighlight;

  /// No description provided for @editorStrikeout.
  ///
  /// In en, this message translates to:
  /// **'Strikeout'**
  String get editorStrikeout;

  /// No description provided for @editorMarkText.
  ///
  /// In en, this message translates to:
  /// **'Mark text'**
  String get editorMarkText;

  /// No description provided for @editorMarkArea.
  ///
  /// In en, this message translates to:
  /// **'Mark area'**
  String get editorMarkArea;

  /// No description provided for @editorRedact.
  ///
  /// In en, this message translates to:
  /// **'Redact'**
  String get editorRedact;

  /// No description provided for @editorApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get editorApply;

  /// No description provided for @editorDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get editorDelete;

  /// No description provided for @editorNewSignature.
  ///
  /// In en, this message translates to:
  /// **'New signature'**
  String get editorNewSignature;

  /// No description provided for @editorHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get editorHistory;

  /// No description provided for @editorMoveSignature.
  ///
  /// In en, this message translates to:
  /// **'Move signature'**
  String get editorMoveSignature;

  /// No description provided for @editorResizeSignature.
  ///
  /// In en, this message translates to:
  /// **'Resize signature'**
  String get editorResizeSignature;

  /// No description provided for @editorSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get editorSearch;

  /// No description provided for @editorZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get editorZoomIn;

  /// No description provided for @editorZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get editorZoomOut;

  /// No description provided for @editorPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get editorPrevious;

  /// No description provided for @editorNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get editorNext;

  /// No description provided for @editorFlatten.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get editorFlatten;

  /// No description provided for @editorRotatePage.
  ///
  /// In en, this message translates to:
  /// **'Rotate page'**
  String get editorRotatePage;

  /// No description provided for @editorInsertPage.
  ///
  /// In en, this message translates to:
  /// **'Insert page'**
  String get editorInsertPage;

  /// No description provided for @editorDeletePage.
  ///
  /// In en, this message translates to:
  /// **'Delete page'**
  String get editorDeletePage;

  /// No description provided for @modeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get modeEdit;

  /// No description provided for @modeInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get modeInsert;

  /// No description provided for @modeFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get modeFormat;

  /// No description provided for @modeFormula.
  ///
  /// In en, this message translates to:
  /// **'Formula'**
  String get modeFormula;

  /// No description provided for @modeSign.
  ///
  /// In en, this message translates to:
  /// **'Sign'**
  String get modeSign;

  /// No description provided for @modeDraw.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get modeDraw;

  /// No description provided for @modeAnnotate.
  ///
  /// In en, this message translates to:
  /// **'Annotate'**
  String get modeAnnotate;

  /// No description provided for @modeCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get modeCompose;

  /// No description provided for @unsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get unsavedChanges;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @saveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as'**
  String get saveAs;

  /// No description provided for @goToPage.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get goToPage;

  /// No description provided for @savedLocally.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device'**
  String get savedLocally;

  /// No description provided for @editorPreviewNotice.
  ///
  /// In en, this message translates to:
  /// **'Preview may differ from the original document.'**
  String get editorPreviewNotice;

  /// No description provided for @editorUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get editorUndo;

  /// No description provided for @editorRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get editorRedo;

  /// No description provided for @recoverDraft.
  ///
  /// In en, this message translates to:
  /// **'A local recovery draft is available. Open it or discard it?'**
  String get recoverDraft;

  /// No description provided for @pdfPassword.
  ///
  /// In en, this message translates to:
  /// **'PDF password'**
  String get pdfPassword;

  /// No description provided for @pdfPasswordIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect password. Try again.'**
  String get pdfPasswordIncorrect;

  /// No description provided for @uiFormulaOrValue.
  ///
  /// In en, this message translates to:
  /// **'Formula or value'**
  String get uiFormulaOrValue;

  /// No description provided for @uiAddSheet.
  ///
  /// In en, this message translates to:
  /// **'Add sheet'**
  String get uiAddSheet;

  /// No description provided for @uiRenameSheet.
  ///
  /// In en, this message translates to:
  /// **'Rename sheet'**
  String get uiRenameSheet;

  /// No description provided for @uiMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get uiMoveLeft;

  /// No description provided for @uiMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get uiMoveRight;

  /// No description provided for @uiDeleteSheet.
  ///
  /// In en, this message translates to:
  /// **'Delete sheet'**
  String get uiDeleteSheet;

  /// No description provided for @uiSlides.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get uiSlides;

  /// No description provided for @uiInsertShape.
  ///
  /// In en, this message translates to:
  /// **'Insert shape'**
  String get uiInsertShape;

  /// No description provided for @uiDeleteDocument.
  ///
  /// In en, this message translates to:
  /// **'Delete document?'**
  String get uiDeleteDocument;

  /// No description provided for @uiPageNumber.
  ///
  /// In en, this message translates to:
  /// **'Page number'**
  String get uiPageNumber;

  /// No description provided for @uiGo.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get uiGo;

  /// No description provided for @uiFindAndReplace.
  ///
  /// In en, this message translates to:
  /// **'Find and replace'**
  String get uiFindAndReplace;

  /// No description provided for @uiFind.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get uiFind;

  /// No description provided for @uiReplaceWith.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get uiReplaceWith;

  /// No description provided for @uiReplaceAll.
  ///
  /// In en, this message translates to:
  /// **'Replace all'**
  String get uiReplaceAll;

  /// No description provided for @uiEnterText.
  ///
  /// In en, this message translates to:
  /// **'Enter text'**
  String get uiEnterText;

  /// No description provided for @uiArrangeMergeOrder.
  ///
  /// In en, this message translates to:
  /// **'Arrange merge order'**
  String get uiArrangeMergeOrder;

  /// No description provided for @uiCreateOnePDFPerPage.
  ///
  /// In en, this message translates to:
  /// **'Create one PDF per page'**
  String get uiCreateOnePDFPerPage;

  /// No description provided for @uiStartPage.
  ///
  /// In en, this message translates to:
  /// **'Start page'**
  String get uiStartPage;

  /// No description provided for @uiEndPage.
  ///
  /// In en, this message translates to:
  /// **'End page'**
  String get uiEndPage;

  /// No description provided for @uiPDFPasswordOptional.
  ///
  /// In en, this message translates to:
  /// **'PDF password (optional)'**
  String get uiPDFPasswordOptional;

  /// No description provided for @uiSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get uiSplit;

  /// No description provided for @uiUserPassword.
  ///
  /// In en, this message translates to:
  /// **'User password *'**
  String get uiUserPassword;

  /// No description provided for @uiOwnerPasswordOptional.
  ///
  /// In en, this message translates to:
  /// **'Owner password (optional)'**
  String get uiOwnerPasswordOptional;

  /// No description provided for @uiAllowPrinting.
  ///
  /// In en, this message translates to:
  /// **'Allow printing'**
  String get uiAllowPrinting;

  /// No description provided for @uiAllowCopying.
  ///
  /// In en, this message translates to:
  /// **'Allow copying'**
  String get uiAllowCopying;

  /// No description provided for @uiAllowContentEditing.
  ///
  /// In en, this message translates to:
  /// **'Allow content editing'**
  String get uiAllowContentEditing;

  /// No description provided for @uiAllowAnnotations.
  ///
  /// In en, this message translates to:
  /// **'Allow annotations'**
  String get uiAllowAnnotations;

  /// No description provided for @uiLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get uiLock;

  /// No description provided for @uiPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get uiPassword;

  /// No description provided for @uiAddFromDeviceOrICloud.
  ///
  /// In en, this message translates to:
  /// **'Add from device or iCloud'**
  String get uiAddFromDeviceOrICloud;

  /// No description provided for @uiPreviewOutput.
  ///
  /// In en, this message translates to:
  /// **'Preview output'**
  String get uiPreviewOutput;

  /// No description provided for @uiOfflineOCR.
  ///
  /// In en, this message translates to:
  /// **'Offline OCR'**
  String get uiOfflineOCR;

  /// No description provided for @uiCopyAllText.
  ///
  /// In en, this message translates to:
  /// **'Copy all text'**
  String get uiCopyAllText;

  /// No description provided for @uiNoTextRecognizedOnThisPage.
  ///
  /// In en, this message translates to:
  /// **'No text recognized on this page.'**
  String get uiNoTextRecognizedOnThisPage;

  /// No description provided for @uiCrop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get uiCrop;

  /// No description provided for @uiColorFilter.
  ///
  /// In en, this message translates to:
  /// **'Color filter'**
  String get uiColorFilter;

  /// No description provided for @uiRotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get uiRotate;

  /// No description provided for @uiDragToReorder.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get uiDragToReorder;

  /// No description provided for @uiRunOCR.
  ///
  /// In en, this message translates to:
  /// **'Run OCR'**
  String get uiRunOCR;

  /// No description provided for @uiExportPDF.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get uiExportPDF;

  /// No description provided for @uiSelectPdfArea.
  ///
  /// In en, this message translates to:
  /// **'Select an area on a page first.'**
  String get uiSelectPdfArea;

  /// No description provided for @uiSavedCopy.
  ///
  /// In en, this message translates to:
  /// **'Saved as a new local file.'**
  String get uiSavedCopy;

  /// No description provided for @noRecentTools.
  ///
  /// In en, this message translates to:
  /// **'Tools you use will appear here.'**
  String get noRecentTools;

  /// No description provided for @editorSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as'**
  String get editorSaveAs;

  /// No description provided for @editorCopyName.
  ///
  /// In en, this message translates to:
  /// **'Copy of {name}'**
  String editorCopyName(String name);

  /// No description provided for @editorSaved.
  ///
  /// In en, this message translates to:
  /// **'Document saved locally.'**
  String get editorSaved;

  /// No description provided for @editorSnapshotSaved.
  ///
  /// In en, this message translates to:
  /// **'Document snapshot saved. Newer changes are still unsaved.'**
  String get editorSnapshotSaved;

  /// No description provided for @editorSavedCopy.
  ///
  /// In en, this message translates to:
  /// **'Saved as a new local file. The original document remains open.'**
  String get editorSavedCopy;

  /// No description provided for @editorSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save document. Changes remain unsaved; please try again.'**
  String get editorSaveFailed;

  /// No description provided for @editorStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Document storage is unavailable. Please try again.'**
  String get editorStorageUnavailable;

  /// No description provided for @wordSaveFailureCode.
  ///
  /// In en, this message translates to:
  /// **'Failed step: {phase}.'**
  String wordSaveFailureCode(String phase);

  /// No description provided for @editorLibraryUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'The file was saved, but the document library could not be updated.'**
  String get editorLibraryUpdateFailed;

  /// No description provided for @wordMediaInsertImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get wordMediaInsertImage;

  /// No description provided for @wordMediaCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get wordMediaCamera;

  /// No description provided for @wordMediaReplaceImage.
  ///
  /// In en, this message translates to:
  /// **'Replace image'**
  String get wordMediaReplaceImage;

  /// No description provided for @wordMediaResizeImage.
  ///
  /// In en, this message translates to:
  /// **'Image size'**
  String get wordMediaResizeImage;

  /// No description provided for @wordMediaInsertTable.
  ///
  /// In en, this message translates to:
  /// **'Insert table'**
  String get wordMediaInsertTable;

  /// No description provided for @wordMediaTableActions.
  ///
  /// In en, this message translates to:
  /// **'Edit table'**
  String get wordMediaTableActions;

  /// No description provided for @wordMediaAddRowBefore.
  ///
  /// In en, this message translates to:
  /// **'Add row above'**
  String get wordMediaAddRowBefore;

  /// No description provided for @wordMediaAddRowAfter.
  ///
  /// In en, this message translates to:
  /// **'Add row below'**
  String get wordMediaAddRowAfter;

  /// No description provided for @wordMediaDeleteRow.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get wordMediaDeleteRow;

  /// No description provided for @wordMediaAddColumnBefore.
  ///
  /// In en, this message translates to:
  /// **'Add column left'**
  String get wordMediaAddColumnBefore;

  /// No description provided for @wordMediaAddColumnAfter.
  ///
  /// In en, this message translates to:
  /// **'Add column right'**
  String get wordMediaAddColumnAfter;

  /// No description provided for @wordMediaDeleteColumn.
  ///
  /// In en, this message translates to:
  /// **'Delete column'**
  String get wordMediaDeleteColumn;

  /// No description provided for @wordMediaMergeRight.
  ///
  /// In en, this message translates to:
  /// **'Merge with right cell'**
  String get wordMediaMergeRight;

  /// No description provided for @wordMediaSplitCell.
  ///
  /// In en, this message translates to:
  /// **'Split merged cell'**
  String get wordMediaSplitCell;

  /// No description provided for @wordMediaDeleteTable.
  ///
  /// In en, this message translates to:
  /// **'Delete table'**
  String get wordMediaDeleteTable;

  /// No description provided for @wordMediaRows.
  ///
  /// In en, this message translates to:
  /// **'Rows (1–20)'**
  String get wordMediaRows;

  /// No description provided for @wordMediaColumns.
  ///
  /// In en, this message translates to:
  /// **'Columns (1–10)'**
  String get wordMediaColumns;

  /// No description provided for @wordMediaWidth.
  ///
  /// In en, this message translates to:
  /// **'Width (px)'**
  String get wordMediaWidth;

  /// No description provided for @wordMediaHeight.
  ///
  /// In en, this message translates to:
  /// **'Height (px)'**
  String get wordMediaHeight;

  /// No description provided for @wordMediaKeepRatio.
  ///
  /// In en, this message translates to:
  /// **'Keep aspect ratio'**
  String get wordMediaKeepRatio;

  /// No description provided for @wordMediaApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get wordMediaApply;

  /// No description provided for @wordMediaCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get wordMediaCancel;

  /// No description provided for @wordMediaInvalidDimensions.
  ///
  /// In en, this message translates to:
  /// **'Enter valid dimensions within the displayed limits.'**
  String get wordMediaInvalidDimensions;

  /// No description provided for @wordMediaMediaFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the action. Select a suitable image or table cell; images must be PNG/JPEG/WebP/BMP, up to 20 MB and 16 megapixels.'**
  String get wordMediaMediaFailed;

  /// No description provided for @wordMediaComplexTable.
  ///
  /// In en, this message translates to:
  /// **'This table has vertical merges or an irregular grid. Only content editing and table deletion are currently supported.'**
  String get wordMediaComplexTable;

  /// No description provided for @wordMediaInsertDrawing.
  ///
  /// In en, this message translates to:
  /// **'Insert into Word'**
  String get wordMediaInsertDrawing;

  /// No description provided for @wordMediaDrawing.
  ///
  /// In en, this message translates to:
  /// **'Drawing'**
  String get wordMediaDrawing;

  /// No description provided for @wordMediaDrawingFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not insert the drawing. Your sketch is kept so you can retry.'**
  String get wordMediaDrawingFailed;

  /// No description provided for @wordDraftSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving draft…'**
  String get wordDraftSaving;

  /// No description provided for @wordDraftSaved.
  ///
  /// In en, this message translates to:
  /// **'Draft saved. The source file has not been updated.'**
  String get wordDraftSaved;

  /// No description provided for @wordDraftPending.
  ///
  /// In en, this message translates to:
  /// **'Changes are waiting to be saved as a draft.'**
  String get wordDraftPending;

  /// No description provided for @wordDraftFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save draft. Changes remain unsaved.'**
  String get wordDraftFailed;

  /// No description provided for @wordDraftRecovery.
  ///
  /// In en, this message translates to:
  /// **'Recover Word draft'**
  String get wordDraftRecovery;

  /// No description provided for @wordDraftRecoverPrompt.
  ///
  /// In en, this message translates to:
  /// **'A draft contains changes not saved to the source. Restore it into this editing session?'**
  String get wordDraftRecoverPrompt;

  /// No description provided for @wordDraftDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard draft'**
  String get wordDraftDiscard;

  /// No description provided for @wordDraftRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get wordDraftRestore;

  /// No description provided for @wordDraftConflict.
  ///
  /// In en, this message translates to:
  /// **'The source changed outside the app. The draft is retained separately; autosave is paused to avoid replacing the wrong version.'**
  String get wordDraftConflict;

  /// No description provided for @wordDraftOpenSource.
  ///
  /// In en, this message translates to:
  /// **'Open source'**
  String get wordDraftOpenSource;

  /// No description provided for @wordDraftCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The draft could not be read. The source was opened without applying the damaged draft.'**
  String get wordDraftCorrupt;

  /// No description provided for @wordDeleteDrawing.
  ///
  /// In en, this message translates to:
  /// **'Delete selected drawing'**
  String get wordDeleteDrawing;

  /// No description provided for @wordClearDrawings.
  ///
  /// In en, this message translates to:
  /// **'Clear all drawings'**
  String get wordClearDrawings;

  /// No description provided for @wordDownloadDocx.
  ///
  /// In en, this message translates to:
  /// **'Download DOCX'**
  String get wordDownloadDocx;

  /// No description provided for @wordOutputFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export or share DOCX. Your edits are retained.'**
  String get wordOutputFailed;

  /// No description provided for @wordPdfConverting.
  ///
  /// In en, this message translates to:
  /// **'Converting document to PDF…'**
  String get wordPdfConverting;

  /// No description provided for @wordPdfFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create a complete PDF. Word changes are retained; please retry.'**
  String get wordPdfFailed;

  /// No description provided for @wordPdfUnavailable.
  ///
  /// In en, this message translates to:
  /// **'An offline PDF renderer is unavailable on this device.'**
  String get wordPdfUnavailable;

  /// No description provided for @wordPdfDownload.
  ///
  /// In en, this message translates to:
  /// **'Save PDF to device'**
  String get wordPdfDownload;

  /// No description provided for @wordPdfTitle.
  ///
  /// In en, this message translates to:
  /// **'Converting to PDF'**
  String get wordPdfTitle;

  /// No description provided for @wordPdfPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing document'**
  String get wordPdfPreparing;

  /// No description provided for @wordPdfRendering.
  ///
  /// In en, this message translates to:
  /// **'Rendering pages'**
  String get wordPdfRendering;

  /// No description provided for @wordPdfValidating.
  ///
  /// In en, this message translates to:
  /// **'Checking PDF'**
  String get wordPdfValidating;

  /// No description provided for @wordPdfSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving PDF'**
  String get wordPdfSaving;

  /// No description provided for @wordPdfCompleted.
  ///
  /// In en, this message translates to:
  /// **'PDF created'**
  String get wordPdfCompleted;

  /// No description provided for @wordPdfCancelling.
  ///
  /// In en, this message translates to:
  /// **'Cancelling conversion'**
  String get wordPdfCancelling;

  /// No description provided for @wordPdfCancelled.
  ///
  /// In en, this message translates to:
  /// **'Conversion cancelled'**
  String get wordPdfCancelled;

  /// No description provided for @wordPdfFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not convert to PDF'**
  String get wordPdfFailedTitle;

  /// No description provided for @wordPdfCancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel conversion'**
  String get wordPdfCancelAction;

  /// No description provided for @wordPdfCancelPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for processing and cleanup to finish.'**
  String get wordPdfCancelPending;

  /// No description provided for @wordPdfProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'PDF conversion progress'**
  String get wordPdfProgressLabel;

  /// No description provided for @wordPdfPagesProcessed.
  ///
  /// In en, this message translates to:
  /// **'Processed {completed} / {total} pages'**
  String wordPdfPagesProcessed(int completed, int total);

  /// No description provided for @wordPdfPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String wordPdfPercent(int percent);

  /// No description provided for @reviewTrack.
  ///
  /// In en, this message translates to:
  /// **'Track\nchanges'**
  String get reviewTrack;

  /// No description provided for @reviewShow.
  ///
  /// In en, this message translates to:
  /// **'Show\nchanges'**
  String get reviewShow;

  /// No description provided for @reviewAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get reviewAccept;

  /// No description provided for @reviewReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reviewReject;

  /// No description provided for @reviewComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get reviewComment;

  /// No description provided for @reviewPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get reviewPrevious;

  /// No description provided for @reviewNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get reviewNext;

  /// No description provided for @reviewAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get reviewAuthor;

  /// No description provided for @reviewAuthorTitle.
  ///
  /// In en, this message translates to:
  /// **'Review author'**
  String get reviewAuthorTitle;

  /// No description provided for @reviewAuthorHint.
  ///
  /// In en, this message translates to:
  /// **'Name for new changes and comments'**
  String get reviewAuthorHint;

  /// No description provided for @reviewAddComment.
  ///
  /// In en, this message translates to:
  /// **'Add comment'**
  String get reviewAddComment;

  /// No description provided for @reviewCommentHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a comment (up to 20,000 characters)'**
  String get reviewCommentHint;

  /// No description provided for @reviewSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get reviewSave;

  /// No description provided for @reviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'No review items to display.'**
  String get reviewEmpty;

  /// No description provided for @reviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the review action. Select a change or text and retry.'**
  String get reviewFailed;

  /// No description provided for @reviewSelectChange.
  ///
  /// In en, this message translates to:
  /// **'Select a change in the review list first.'**
  String get reviewSelectChange;

  /// No description provided for @reviewNoComments.
  ///
  /// In en, this message translates to:
  /// **'This document has no comments.'**
  String get reviewNoComments;

  /// No description provided for @reviewInsertion.
  ///
  /// In en, this message translates to:
  /// **'Inserted'**
  String get reviewInsertion;

  /// No description provided for @reviewDeletion.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get reviewDeletion;

  /// No description provided for @reviewFormatting.
  ///
  /// In en, this message translates to:
  /// **'Formatting'**
  String get reviewFormatting;

  /// No description provided for @reviewUnknownAuthor.
  ///
  /// In en, this message translates to:
  /// **'Unknown author'**
  String get reviewUnknownAuthor;

  /// No description provided for @reviewNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an author name (1–120 characters).'**
  String get reviewNameRequired;

  /// No description provided for @reviewPreviousChange.
  ///
  /// In en, this message translates to:
  /// **'Previous change'**
  String get reviewPreviousChange;

  /// No description provided for @reviewNextChange.
  ///
  /// In en, this message translates to:
  /// **'Next change'**
  String get reviewNextChange;

  /// No description provided for @reviewAcceptAll.
  ///
  /// In en, this message translates to:
  /// **'Accept all'**
  String get reviewAcceptAll;

  /// No description provided for @reviewRejectAll.
  ///
  /// In en, this message translates to:
  /// **'Reject all'**
  String get reviewRejectAll;

  /// No description provided for @reviewEditComment.
  ///
  /// In en, this message translates to:
  /// **'Edit comment'**
  String get reviewEditComment;

  /// No description provided for @reviewDeleteComment.
  ///
  /// In en, this message translates to:
  /// **'Delete comment'**
  String get reviewDeleteComment;

  /// No description provided for @reviewUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This document contains review data that this editor cannot safely process. No document-wide completion is claimed. Use Microsoft Word for these changes.'**
  String get reviewUnsupported;

  /// No description provided for @reviewIdentityFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the local author name. Please retry.'**
  String get reviewIdentityFailed;

  /// No description provided for @reviewMarkupMode.
  ///
  /// In en, this message translates to:
  /// **'Markup display'**
  String get reviewMarkupMode;

  /// No description provided for @reviewAllMarkup.
  ///
  /// In en, this message translates to:
  /// **'All Markup'**
  String get reviewAllMarkup;

  /// No description provided for @reviewNoMarkup.
  ///
  /// In en, this message translates to:
  /// **'No Markup'**
  String get reviewNoMarkup;

  /// No description provided for @reviewOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get reviewOriginal;

  /// No description provided for @reviewReplacement.
  ///
  /// In en, this message translates to:
  /// **'Replaced'**
  String get reviewReplacement;

  /// No description provided for @reviewMove.
  ///
  /// In en, this message translates to:
  /// **'Moved'**
  String get reviewMove;

  /// No description provided for @reviewStructural.
  ///
  /// In en, this message translates to:
  /// **'Structure'**
  String get reviewStructural;

  /// No description provided for @reviewPdfPolicy.
  ///
  /// In en, this message translates to:
  /// **'PDF uses the final text without review markup or comment balloons. Pending changes remain in the DOCX.'**
  String get reviewPdfPolicy;

  /// No description provided for @wordPageBreak.
  ///
  /// In en, this message translates to:
  /// **'Page break'**
  String get wordPageBreak;

  /// No description provided for @wordPageBreakUnavailable.
  ///
  /// In en, this message translates to:
  /// **'A page break cannot be inserted here. Use a text position in the document body, outside tables, and finish composing first.'**
  String get wordPageBreakUnavailable;

  /// No description provided for @wordDraftBlocked.
  ///
  /// In en, this message translates to:
  /// **'Could not create a safe DOCX. Automatic retries paused for this version. Keep the document open; manual save may encounter the same error.'**
  String get wordDraftBlocked;

  /// No description provided for @wordDraftRetrying.
  ///
  /// In en, this message translates to:
  /// **'Could not create a draft. Retrying automatically; changes remain unsaved.'**
  String get wordDraftRetrying;

  /// No description provided for @wordDraftWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not write the draft file. Retrying automatically; changes remain unsaved.'**
  String get wordDraftWriteFailed;

  /// No description provided for @wordCopySaveDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Copy diagnostics'**
  String get wordCopySaveDiagnostics;

  /// No description provided for @editorNumberRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from {min} to {max}.'**
  String editorNumberRange(String min, String max);

  /// No description provided for @editorSelectRange.
  ///
  /// In en, this message translates to:
  /// **'Select a range of cells first.'**
  String get editorSelectRange;

  /// No description provided for @shapeDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond'**
  String get shapeDiamond;

  /// No description provided for @shapeRoundBubble.
  ///
  /// In en, this message translates to:
  /// **'Round speech bubble'**
  String get shapeRoundBubble;

  /// No description provided for @shapeRectBubble.
  ///
  /// In en, this message translates to:
  /// **'Rectangle speech bubble'**
  String get shapeRectBubble;

  /// No description provided for @shapePentagon.
  ///
  /// In en, this message translates to:
  /// **'Pentagon'**
  String get shapePentagon;

  /// No description provided for @shapeStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get shapeStar;

  /// No description provided for @shapeCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get shapeCircle;

  /// No description provided for @shapeTriangle.
  ///
  /// In en, this message translates to:
  /// **'Triangle'**
  String get shapeTriangle;

  /// No description provided for @shapeArrow.
  ///
  /// In en, this message translates to:
  /// **'Arrow'**
  String get shapeArrow;

  /// No description provided for @shapeDoubleArrow.
  ///
  /// In en, this message translates to:
  /// **'Double arrow'**
  String get shapeDoubleArrow;

  /// No description provided for @shapeTextBox.
  ///
  /// In en, this message translates to:
  /// **'Text box'**
  String get shapeTextBox;

  /// No description provided for @shapeLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get shapeLine;

  /// No description provided for @shapeArrowLine.
  ///
  /// In en, this message translates to:
  /// **'Arrow line'**
  String get shapeArrowLine;

  /// No description provided for @shapeSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get shapeSquare;

  /// No description provided for @shapeRoundRect.
  ///
  /// In en, this message translates to:
  /// **'Rounded rectangle'**
  String get shapeRoundRect;

  /// No description provided for @editorSelectObject.
  ///
  /// In en, this message translates to:
  /// **'Select an editable object first.'**
  String get editorSelectObject;

  /// No description provided for @editorObjectHelp.
  ///
  /// In en, this message translates to:
  /// **'Tap an object to select it. Double-tap text to edit.'**
  String get editorObjectHelp;

  /// No description provided for @pdfMovePageEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move page earlier'**
  String get pdfMovePageEarlier;

  /// No description provided for @pdfMovePageLater.
  ///
  /// In en, this message translates to:
  /// **'Move page later'**
  String get pdfMovePageLater;

  /// No description provided for @pdfPreviousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get pdfPreviousMatch;

  /// No description provided for @pdfNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get pdfNextMatch;

  /// No description provided for @pdfRedactionWarning.
  ///
  /// In en, this message translates to:
  /// **'Remove content in all marked redaction areas. Saved output will no longer contain that content. You can undo during this editing session.'**
  String get pdfRedactionWarning;

  /// No description provided for @pdfFlattenWarning.
  ///
  /// In en, this message translates to:
  /// **'Merge supported annotations into page content. They will no longer be editable annotations after reopening. You can undo during this editing session.'**
  String get pdfFlattenWarning;

  /// No description provided for @pdfDeletePageWarning.
  ///
  /// In en, this message translates to:
  /// **'Delete the current page and its contents? You can undo during this editing session.'**
  String get pdfDeletePageWarning;

  /// No description provided for @pdfDeleteItemWarning.
  ///
  /// In en, this message translates to:
  /// **'Delete the selected annotation? You can undo during this editing session.'**
  String get pdfDeleteItemWarning;

  /// No description provided for @pdfHorizontalPoints.
  ///
  /// In en, this message translates to:
  /// **'Horizontal offset (pt)'**
  String get pdfHorizontalPoints;

  /// No description provided for @pdfVerticalPoints.
  ///
  /// In en, this message translates to:
  /// **'Vertical offset (pt)'**
  String get pdfVerticalPoints;

  /// No description provided for @pdfWidthPoints.
  ///
  /// In en, this message translates to:
  /// **'Width (pt)'**
  String get pdfWidthPoints;

  /// No description provided for @pdfHeightPoints.
  ///
  /// In en, this message translates to:
  /// **'Height (pt)'**
  String get pdfHeightPoints;

  /// No description provided for @pdfAreaSelected.
  ///
  /// In en, this message translates to:
  /// **'Area selected'**
  String get pdfAreaSelected;

  /// No description provided for @pdfPageStatus.
  ///
  /// In en, this message translates to:
  /// **'Page {page} / {total} ? {zoom}%'**
  String pdfPageStatus(int page, int total, int zoom);

  /// No description provided for @pdfSearchStatus.
  ///
  /// In en, this message translates to:
  /// **'{count} matches'**
  String pdfSearchStatus(int count);

  /// No description provided for @uiContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get uiContinue;

  /// No description provided for @uiSelectedFileCount.
  ///
  /// In en, this message translates to:
  /// **'{count} files selected'**
  String uiSelectedFileCount(int count);

  /// No description provided for @uiSelectMinimumFiles.
  ///
  /// In en, this message translates to:
  /// **'Select at least {count} compatible files.'**
  String uiSelectMinimumFiles(int count);

  /// No description provided for @uiSelectOneFile.
  ///
  /// In en, this message translates to:
  /// **'Select a compatible local file to continue.'**
  String get uiSelectOneFile;

  /// No description provided for @uiNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a file name.'**
  String get uiNameRequired;

  /// No description provided for @uiCancelProcessing.
  ///
  /// In en, this message translates to:
  /// **'Cancel processing'**
  String get uiCancelProcessing;

  /// No description provided for @pdfDrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Draw on PDF'**
  String get pdfDrawTitle;

  /// No description provided for @clearDrawing.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearDrawing;

  /// No description provided for @pdfMoveItem.
  ///
  /// In en, this message translates to:
  /// **'Move item'**
  String get pdfMoveItem;

  /// No description provided for @pdfEraseItem.
  ///
  /// In en, this message translates to:
  /// **'Erase item'**
  String get pdfEraseItem;

  /// No description provided for @pdfMarkRedactionFirst.
  ///
  /// In en, this message translates to:
  /// **'Mark a PDF area for redaction first.'**
  String get pdfMarkRedactionFirst;

  /// No description provided for @pdfSelectItemFirst.
  ///
  /// In en, this message translates to:
  /// **'Select an inserted PDF item first.'**
  String get pdfSelectItemFirst;

  /// No description provided for @pdfNoSignatures.
  ///
  /// In en, this message translates to:
  /// **'No saved signatures are available offline.'**
  String get pdfNoSignatures;

  /// No description provided for @pdfSavedSignatures.
  ///
  /// In en, this message translates to:
  /// **'Saved signatures'**
  String get pdfSavedSignatures;

  /// No description provided for @deviceFilesHelp.
  ///
  /// In en, this message translates to:
  /// **'Choose a file in the system picker. Use Android Back or Cancel to return without importing.'**
  String get deviceFilesHelp;

  /// No description provided for @wordView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get wordView;

  /// No description provided for @wordEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get wordEdit;

  /// No description provided for @wordDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get wordDone;

  /// No description provided for @wordPrint.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get wordPrint;

  /// No description provided for @wordShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get wordShare;

  /// No description provided for @wordMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get wordMore;

  /// No description provided for @wordSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get wordSave;

  /// No description provided for @wordBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get wordBack;

  /// No description provided for @wordUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get wordUndo;

  /// No description provided for @wordRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get wordRedo;

  /// No description provided for @wordText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get wordText;

  /// No description provided for @wordParagraph.
  ///
  /// In en, this message translates to:
  /// **'Paragraph'**
  String get wordParagraph;

  /// No description provided for @wordInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get wordInsert;

  /// No description provided for @wordDraw.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get wordDraw;

  /// No description provided for @wordReview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get wordReview;

  /// No description provided for @wordSearch.
  ///
  /// In en, this message translates to:
  /// **'Find in document'**
  String get wordSearch;

  /// No description provided for @wordNext.
  ///
  /// In en, this message translates to:
  /// **'Next result'**
  String get wordNext;

  /// No description provided for @wordPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous result'**
  String get wordPrevious;

  /// No description provided for @wordClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get wordClose;

  /// No description provided for @wordNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get wordNoMatches;

  /// No description provided for @wordModeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not switch modes. Finish typing and try again.'**
  String get wordModeFailed;

  /// No description provided for @wordUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get wordUnsaved;

  /// No description provided for @wordLeavePrompt.
  ///
  /// In en, this message translates to:
  /// **'Save your changes before leaving this document?'**
  String get wordLeavePrompt;

  /// No description provided for @wordKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get wordKeepEditing;

  /// No description provided for @wordDiscardExit.
  ///
  /// In en, this message translates to:
  /// **'Discard and exit'**
  String get wordDiscardExit;

  /// No description provided for @wordSaveExit.
  ///
  /// In en, this message translates to:
  /// **'Save and exit'**
  String get wordSaveExit;

  /// No description provided for @wordPrintFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not prepare or send the print job. Word changes are retained.'**
  String get wordPrintFailed;

  /// No description provided for @wordPrintCancelled.
  ///
  /// In en, this message translates to:
  /// **'Printing cancelled'**
  String get wordPrintCancelled;

  /// No description provided for @wordPrintSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Print request sent to the system'**
  String get wordPrintSubmitted;

  /// No description provided for @wordReadStatus.
  ///
  /// In en, this message translates to:
  /// **'Viewing · tap Edit to make changes'**
  String get wordReadStatus;

  /// No description provided for @wordEditStatus.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get wordEditStatus;

  /// No description provided for @wordSourceSaved.
  ///
  /// In en, this message translates to:
  /// **'File saved'**
  String get wordSourceSaved;

  /// No description provided for @wordSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as'**
  String get wordSaveAs;

  /// No description provided for @wordConvert.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get wordConvert;

  /// No description provided for @wordInfo.
  ///
  /// In en, this message translates to:
  /// **'Document information'**
  String get wordInfo;

  /// No description provided for @wordDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get wordDelete;

  /// No description provided for @wordCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get wordCut;

  /// No description provided for @wordCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get wordCopy;

  /// No description provided for @wordPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get wordPaste;

  /// No description provided for @wordBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get wordBold;

  /// No description provided for @wordItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get wordItalic;

  /// No description provided for @wordUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get wordUnderline;

  /// No description provided for @wordStrike.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get wordStrike;

  /// No description provided for @wordFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get wordFont;

  /// No description provided for @wordFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get wordFontSize;

  /// No description provided for @wordFontColor.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get wordFontColor;

  /// No description provided for @wordHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get wordHighlight;

  /// No description provided for @wordAlignLeft.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get wordAlignLeft;

  /// No description provided for @wordAlignCenter.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get wordAlignCenter;

  /// No description provided for @wordAlignRight.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get wordAlignRight;

  /// No description provided for @wordAlignJustify.
  ///
  /// In en, this message translates to:
  /// **'Justify'**
  String get wordAlignJustify;

  /// No description provided for @wordBullets.
  ///
  /// In en, this message translates to:
  /// **'Bullets'**
  String get wordBullets;

  /// No description provided for @wordNumbering.
  ///
  /// In en, this message translates to:
  /// **'Numbering'**
  String get wordNumbering;

  /// No description provided for @wordIndentLess.
  ///
  /// In en, this message translates to:
  /// **'Decrease indent'**
  String get wordIndentLess;

  /// No description provided for @wordIndentMore.
  ///
  /// In en, this message translates to:
  /// **'Increase indent'**
  String get wordIndentMore;

  /// No description provided for @wordTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get wordTools;

  /// No description provided for @wordPrintPolicy.
  ///
  /// In en, this message translates to:
  /// **'Preparing a preview of the current content to choose pages and print settings.'**
  String get wordPrintPolicy;

  /// No description provided for @wordShareDocx.
  ///
  /// In en, this message translates to:
  /// **'Share DOCX'**
  String get wordShareDocx;

  /// No description provided for @wordSharePdf.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get wordSharePdf;

  /// No description provided for @wordSavingFile.
  ///
  /// In en, this message translates to:
  /// **'Saving file…'**
  String get wordSavingFile;

  /// No description provided for @wordColorName.
  ///
  /// In en, this message translates to:
  /// **'{color, select, black{Black} gray{Dark gray} red{Red} blue{Blue} green{Green} orange{Orange} purple{Purple} none{No color} yellow{Yellow} lime{Lime} cyan{Cyan} magenta{Magenta} darkYellow{Dark yellow} other{Color}}'**
  String wordColorName(String color);

  /// No description provided for @wordDrawingColor.
  ///
  /// In en, this message translates to:
  /// **'Drawing color'**
  String get wordDrawingColor;

  /// No description provided for @wordStrokeThickness.
  ///
  /// In en, this message translates to:
  /// **'Stroke width'**
  String get wordStrokeThickness;

  /// No description provided for @pdfRedactionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This page contains images, nested content, or embedded fonts that this editor cannot safely redact. No changes were applied.'**
  String get pdfRedactionUnsupported;

  /// No description provided for @zipArchiveEmpty.
  ///
  /// In en, this message translates to:
  /// **'This archive is empty.'**
  String get zipArchiveEmpty;

  /// No description provided for @zipArchiveOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a file to extract a copy to your library and open it.'**
  String get zipArchiveOpenHint;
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
