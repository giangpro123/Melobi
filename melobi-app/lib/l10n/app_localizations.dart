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
  /// In vi, this message translates to:
  /// **'Melobi'**
  String get appName;

  /// No description provided for @stageTitle.
  ///
  /// In vi, this message translates to:
  /// **'Sân khấu'**
  String get stageTitle;

  /// No description provided for @stageHint.
  ///
  /// In vi, this message translates to:
  /// **'Kéo bạn nhỏ lên sân khấu để vào ban nhạc.'**
  String get stageHint;

  /// No description provided for @bandPlay.
  ///
  /// In vi, this message translates to:
  /// **'Phát'**
  String get bandPlay;

  /// No description provided for @bandStop.
  ///
  /// In vi, this message translates to:
  /// **'Dừng'**
  String get bandStop;

  /// No description provided for @joinBand.
  ///
  /// In vi, this message translates to:
  /// **'Vào ban nhạc'**
  String get joinBand;

  /// No description provided for @leaveBand.
  ///
  /// In vi, this message translates to:
  /// **'Rời ban nhạc'**
  String get leaveBand;

  /// No description provided for @onStage.
  ///
  /// In vi, this message translates to:
  /// **'Đang trên sân khấu'**
  String get onStage;

  /// No description provided for @openInstrument.
  ///
  /// In vi, this message translates to:
  /// **'Chơi nhạc cụ này'**
  String get openInstrument;

  /// No description provided for @mascotHello.
  ///
  /// In vi, this message translates to:
  /// **'Chào bạn nhỏ!'**
  String get mascotHello;

  /// No description provided for @mascotDrag.
  ///
  /// In vi, this message translates to:
  /// **'Kéo bạn lên sân khấu nhé!'**
  String get mascotDrag;

  /// No description provided for @mascotPlay.
  ///
  /// In vi, this message translates to:
  /// **'Bấm con dấu đỏ để chơi nhạc nào!'**
  String get mascotPlay;

  /// No description provided for @mascotTouch.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào bạn để chơi đàn nhé!'**
  String get mascotTouch;

  /// No description provided for @mascotName.
  ///
  /// In vi, this message translates to:
  /// **'Nốt nhạc Melobi'**
  String get mascotName;

  /// No description provided for @playerNeedHelp.
  ///
  /// In vi, this message translates to:
  /// **'Bạn có cần giúp không?'**
  String get playerNeedHelp;

  /// No description provided for @playerShowWhere.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào chỗ màu vàng nhé!'**
  String get playerShowWhere;

  /// No description provided for @playerHelpLabel.
  ///
  /// In vi, this message translates to:
  /// **'Nhờ giúp đỡ'**
  String get playerHelpLabel;

  /// No description provided for @patternA.
  ///
  /// In vi, this message translates to:
  /// **'Điệu 1'**
  String get patternA;

  /// No description provided for @patternB.
  ///
  /// In vi, this message translates to:
  /// **'Điệu 2'**
  String get patternB;

  /// No description provided for @patternMine.
  ///
  /// In vi, this message translates to:
  /// **'Điệu của bạn'**
  String get patternMine;

  /// No description provided for @changePattern.
  ///
  /// In vi, this message translates to:
  /// **'Đổi điệu'**
  String get changePattern;

  /// No description provided for @cardListen.
  ///
  /// In vi, this message translates to:
  /// **'Nghe thử'**
  String get cardListen;

  /// No description provided for @cardReadFact.
  ///
  /// In vi, this message translates to:
  /// **'Nghe kể'**
  String get cardReadFact;

  /// No description provided for @factBau.
  ///
  /// In vi, this message translates to:
  /// **'Đàn bầu chỉ có một dây thôi! Tay phải chạm nhẹ vào dây, tay trái uốn cần đàn cho nốt nhạc lượn lên lượn xuống.'**
  String get factBau;

  /// No description provided for @factTranh.
  ///
  /// In vi, this message translates to:
  /// **'Đàn tranh có mười sáu dây. Mỗi dây đứng trên một con nhạn nhỏ, gảy vào nghe trong như suối chảy.'**
  String get factTranh;

  /// No description provided for @factSao.
  ///
  /// In vi, this message translates to:
  /// **'Sáo trúc làm từ ống tre. Bạn thổi ngang qua lỗ thổi, rồi bịt các lỗ bấm để đổi nốt nhạc.'**
  String get factSao;

  /// No description provided for @factTrung.
  ///
  /// In vi, this message translates to:
  /// **'Đàn t\'rưng của Tây Nguyên làm bằng những ống tre dài ngắn khác nhau. Ống dài kêu trầm, ống ngắn kêu thanh.'**
  String get factTrung;

  /// No description provided for @factTrong.
  ///
  /// In vi, this message translates to:
  /// **'Trống cơm có tên như vậy vì người ta dán một chút cơm lên mặt trống để chỉnh tiếng. Bạn vỗ bằng tay nhé!'**
  String get factTrong;

  /// No description provided for @factGong.
  ///
  /// In vi, this message translates to:
  /// **'Cồng chiêng bằng đồng của đồng bào Tây Nguyên. Mỗi người giữ một chiếc, cả nhóm cùng đánh thành bài.'**
  String get factGong;

  /// No description provided for @regionBau.
  ///
  /// In vi, this message translates to:
  /// **'Miền Bắc'**
  String get regionBau;

  /// No description provided for @regionTranh.
  ///
  /// In vi, this message translates to:
  /// **'Khắp Việt Nam'**
  String get regionTranh;

  /// No description provided for @regionSao.
  ///
  /// In vi, this message translates to:
  /// **'Làng quê Bắc Bộ'**
  String get regionSao;

  /// No description provided for @regionTrung.
  ///
  /// In vi, this message translates to:
  /// **'Tây Nguyên'**
  String get regionTrung;

  /// No description provided for @regionTrong.
  ///
  /// In vi, this message translates to:
  /// **'Đồng bằng Bắc Bộ'**
  String get regionTrong;

  /// No description provided for @regionGong.
  ///
  /// In vi, this message translates to:
  /// **'Tây Nguyên'**
  String get regionGong;

  /// No description provided for @storyStart.
  ///
  /// In vi, this message translates to:
  /// **'Chào bạn nhỏ! Các bạn nhạc công đang cần bạn giúp đấy!'**
  String get storyStart;

  /// No description provided for @storyHelpBau.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn chơi đàn bầu nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpBau;

  /// No description provided for @storyHelpTranh.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn chơi đàn tranh nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpTranh;

  /// No description provided for @storyHelpSao.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn thổi sáo trúc nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpSao;

  /// No description provided for @storyHelpTrung.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn chơi đàn t\'rưng nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpTrung;

  /// No description provided for @storyHelpTrong.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn đánh trống cơm nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpTrong;

  /// No description provided for @storyHelpGong.
  ///
  /// In vi, this message translates to:
  /// **'Giúp bạn đánh cồng chiêng nhé! Chạm vào bạn ấy nào!'**
  String get storyHelpGong;

  /// No description provided for @lessonStart.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào chỗ sáng lên nhé!'**
  String get lessonStart;

  /// No description provided for @lessonGood.
  ///
  /// In vi, this message translates to:
  /// **'Đúng rồi!'**
  String get lessonGood;

  /// No description provided for @lessonOops.
  ///
  /// In vi, this message translates to:
  /// **'Ối, thử lại nhé!'**
  String get lessonOops;

  /// No description provided for @lessonInTimeOffer.
  ///
  /// In vi, this message translates to:
  /// **'Giỏi lắm! Bây giờ thử chơi theo nhịp nhé?'**
  String get lessonInTimeOffer;

  /// No description provided for @lessonInTimeStart.
  ///
  /// In vi, this message translates to:
  /// **'Chạm khi vòng tròn khép lại nhé!'**
  String get lessonInTimeStart;

  /// No description provided for @lessonDone.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn thành rồi! Bạn ấy lên sân khấu nào!'**
  String get lessonDone;

  /// No description provided for @storyReplay.
  ///
  /// In vi, this message translates to:
  /// **'Cả ban nhạc chơi lại từ đầu nào!'**
  String get storyReplay;

  /// No description provided for @storyConcert.
  ///
  /// In vi, this message translates to:
  /// **'Cả sáu bạn đã sẵn sàng! Cùng nghe cả bài hát nào!'**
  String get storyConcert;

  /// No description provided for @storyFreePlay.
  ///
  /// In vi, this message translates to:
  /// **'Giờ thì bạn tự chơi nhé! Kéo các bạn lên sân khấu nào!'**
  String get storyFreePlay;

  /// No description provided for @storyWait.
  ///
  /// In vi, this message translates to:
  /// **'Bạn ấy xong rồi! Giúp một bạn khác nhé!'**
  String get storyWait;

  /// No description provided for @lessonPlayInTime.
  ///
  /// In vi, this message translates to:
  /// **'Chơi theo nhịp'**
  String get lessonPlayInTime;

  /// No description provided for @lessonSkipInTime.
  ///
  /// In vi, this message translates to:
  /// **'Lên sân khấu'**
  String get lessonSkipInTime;

  /// No description provided for @storyRestart.
  ///
  /// In vi, this message translates to:
  /// **'Chơi lại từ đầu'**
  String get storyRestart;

  /// No description provided for @storyRestartHint.
  ///
  /// In vi, this message translates to:
  /// **'Các bạn nhạc công lại cần giúp từ đầu'**
  String get storyRestartHint;

  /// No description provided for @settings.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In vi, this message translates to:
  /// **'Ngôn ngữ'**
  String get language;

  /// No description provided for @languageVi.
  ///
  /// In vi, this message translates to:
  /// **'Tiếng Việt'**
  String get languageVi;

  /// No description provided for @languageEn.
  ///
  /// In vi, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @adultMode.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ người lớn'**
  String get adultMode;

  /// No description provided for @adultHoldHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhấn giữ 3 giây để mở'**
  String get adultHoldHint;

  /// No description provided for @freeScale.
  ///
  /// In vi, this message translates to:
  /// **'Chơi tự do'**
  String get freeScale;

  /// No description provided for @instrumentCard.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ nhạc cụ'**
  String get instrumentCard;

  /// No description provided for @instrumentCardFact.
  ///
  /// In vi, this message translates to:
  /// **'Một câu chuyện ngắn về nhạc cụ sẽ ở đây.'**
  String get instrumentCardFact;

  /// No description provided for @playSound.
  ///
  /// In vi, this message translates to:
  /// **'Nghe thử'**
  String get playSound;

  /// No description provided for @back.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get back;

  /// No description provided for @close.
  ///
  /// In vi, this message translates to:
  /// **'Đóng'**
  String get close;

  /// No description provided for @pinEnter.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã PIN'**
  String get pinEnter;

  /// No description provided for @pinCreate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mã PIN gồm 4 số'**
  String get pinCreate;

  /// No description provided for @pinConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mã PIN'**
  String get pinConfirm;

  /// No description provided for @pinWrong.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN chưa đúng'**
  String get pinWrong;

  /// No description provided for @pinMismatch.
  ///
  /// In vi, this message translates to:
  /// **'Hai mã PIN không giống nhau'**
  String get pinMismatch;

  /// No description provided for @pinDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get pinDelete;

  /// No description provided for @pinChange.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mã PIN'**
  String get pinChange;

  /// No description provided for @pinChanged.
  ///
  /// In vi, this message translates to:
  /// **'Đã đổi mã PIN'**
  String get pinChanged;

  /// No description provided for @tempo.
  ///
  /// In vi, this message translates to:
  /// **'Nhịp độ'**
  String get tempo;

  /// No description provided for @key.
  ///
  /// In vi, this message translates to:
  /// **'Giọng'**
  String get key;

  /// No description provided for @scale.
  ///
  /// In vi, this message translates to:
  /// **'Thang âm'**
  String get scale;

  /// No description provided for @reverb.
  ///
  /// In vi, this message translates to:
  /// **'Vang'**
  String get reverb;

  /// No description provided for @master.
  ///
  /// In vi, this message translates to:
  /// **'Âm lượng tổng'**
  String get master;

  /// No description provided for @maxConnection.
  ///
  /// In vi, this message translates to:
  /// **'Kết nối Max'**
  String get maxConnection;

  /// No description provided for @maxHost.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ IP của máy chạy Max'**
  String get maxHost;

  /// No description provided for @scaleBac.
  ///
  /// In vi, this message translates to:
  /// **'Bắc'**
  String get scaleBac;

  /// No description provided for @scaleNam.
  ///
  /// In vi, this message translates to:
  /// **'Nam'**
  String get scaleNam;

  /// No description provided for @scaleTayNguyen.
  ///
  /// In vi, this message translates to:
  /// **'Tây Nguyên'**
  String get scaleTayNguyen;

  /// No description provided for @scaleUnlocked.
  ///
  /// In vi, this message translates to:
  /// **'Tự do'**
  String get scaleUnlocked;

  /// No description provided for @hintSwipe.
  ///
  /// In vi, this message translates to:
  /// **'Chạm và vuốt ngón tay để chơi.'**
  String get hintSwipe;

  /// No description provided for @hintGotIt.
  ///
  /// In vi, this message translates to:
  /// **'Đã hiểu'**
  String get hintGotIt;

  /// No description provided for @instrumentPlaceholder.
  ///
  /// In vi, this message translates to:
  /// **'Nhạc cụ sẽ ở đây'**
  String get instrumentPlaceholder;

  /// No description provided for @openCard.
  ///
  /// In vi, this message translates to:
  /// **'Xem thẻ'**
  String get openCard;

  /// No description provided for @loadingProgress.
  ///
  /// In vi, this message translates to:
  /// **'Đã tải {percent}%'**
  String loadingProgress(int percent);

  /// No description provided for @loading.
  ///
  /// In vi, this message translates to:
  /// **'Đang chuẩn bị nhạc cụ…'**
  String get loading;

  /// No description provided for @soundError.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được âm thanh trên máy này.'**
  String get soundError;

  /// No description provided for @volume.
  ///
  /// In vi, this message translates to:
  /// **'Âm lượng'**
  String get volume;

  /// No description provided for @save.
  ///
  /// In vi, this message translates to:
  /// **'Lưu'**
  String get save;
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
