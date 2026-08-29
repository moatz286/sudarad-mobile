import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app.dart';
import 'core/services/foreground_task_service.dart';
import 'core/services/local_notification_service.dart';
import 'core/services/push_notification_service.dart';
import 'core/services/storage_service.dart';

/// App entry point. Initializes everything that must be ready before the
/// first frame — date formatting (for [DateFormat] locale data), local
/// storage (Hive + secure storage), the foreground-task plugin registration,
/// local notifications, and Firebase (for push) — then mounts [SudaradApp]
/// inside a Riverpod [ProviderScope].
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  await StorageService.instance.init();
  ForegroundTaskService.init();
  await LocalNotificationService.instance.init();
  await PushNotificationService.initFirebase();
  runApp(const ProviderScope(child: SudaradApp()));
}