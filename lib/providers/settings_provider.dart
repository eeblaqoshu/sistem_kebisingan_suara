import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/app_settings.dart';

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings();

  void updateSettings(AppSettings newSettings) => state = newSettings;
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);
