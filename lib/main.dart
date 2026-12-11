// HabitFlow (Flutter). Runs the bundled index.html (all CSS/JS/fonts local,
// under assets/, works offline) inside a WebView, so every feature, screen
// and behaviour is exactly the same as the web version.
//
// Native bridge ("HabitFlowNative" JavaScriptChannel):
//  - getSecureConfig / setSecureConfig: Supabase URL/anon key/vault ID and the
//    Todoist token live in Keystore-backed secure storage, never in the
//    plaintext localStorage state blob.
//  - scheduleReminders: daily native notifications at each habit's reminder
//    time (fire with the app closed; inexact alarms, no exact-alarm permission).
//  - requestNotificationPermission: Android POST_NOTIFICATIONS prompt.
//  - setStatusBar: match the Android status bar to the web light/dark theme.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:webview_flutter/webview_flutter.dart';

final FlutterLocalNotificationsPlugin _notifications =
    FlutterLocalNotificationsPlugin();
const FlutterSecureStorage _secure = FlutterSecureStorage();

bool _notificationsReady = false;
tz.Location? _location;

Future<void> _initNotifications() async {
  if (_notificationsReady) return;
  try {
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  } catch (_) {
    // Notifications are best-effort; in-app banners still work.
  }
  try {
    tzdata.initializeTimeZones();
    final name = (await FlutterTimezone.getLocalTimezone()).identifier;
    _location = tz.getLocation(name);
  } catch (_) {
    try {
      _location = tz.getLocation('Asia/Kolkata');
    } catch (_) {
      _location = tz.local;
    }
  }
  _notificationsReady = true;
}

/// Stable short notification id derived from a habit id (1000..800999).
/// Visible for testing.
int habitReminderId(String habitId) {
  var hash = 0;
  for (final unit in habitId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return 1000 + (hash % 800000);
}

Future<void> _scheduleReminders(List<dynamic> reminders) async {
  await _initNotifications();
  final location = _location ?? tz.local;
  try {
    await _notifications.cancelAll();
  } catch (_) {
    return;
  }
  const details = NotificationDetails(
    android: AndroidNotificationDetails(
      'habit_reminders',
      'Habit reminders',
      channelDescription: 'Daily reminders at each habit\u2019s scheduled time',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );
  final now = tz.TZDateTime.now(location);
  for (final raw in reminders) {
    if (raw is! Map) continue;
    final time = RegExp(r'^(\d{1,2}):(\d{2})$')
        .firstMatch('${raw['time'] ?? ''}'.trim());
    if (time == null) continue;
    final hour = int.parse(time.group(1)!);
    final minute = int.parse(time.group(2)!);
    if (hour > 23 || minute > 59) continue;
    var first = tz.TZDateTime(
        location, now.year, now.month, now.day, hour, minute);
    if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
    final name = '${raw['name'] ?? 'Habit'}';
    final streak = raw['streak'];
    final fallback = '${raw['fallback'] ?? ''}'.trim();
    final body = StringBuffer('Keep your ${streak ?? 0}d streak alive!');
    if (fallback.isNotEmpty) body.write(' 2-min fallback: $fallback');
    try {
      await _notifications.zonedSchedule(
        id: habitReminderId('${raw['id'] ?? name}'),
        scheduledDate: first,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
        title: 'HabitFlow: $name',
        body: body.toString(),
      );
    } catch (_) {
      // One bad entry must not stop the rest.
    }
  }
}

Future<void> _handleNativeMessage(
    WebViewController controller, String raw) async {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return;
  }
  if (decoded is! Map) return;
  switch (decoded['method']) {
    case 'getSecureConfig':
      final values = <String, String>{};
      for (final key in const [
        'supabaseUrl',
        'supabaseAnonKey',
        'supabaseUserId',
        'todoistToken',
      ]) {
        values[key] = await _secure.read(key: key) ?? '';
      }
      final payload = jsonEncode(values);
      await controller.runJavaScript(
          'window.__hfApplySecureConfig && window.__hfApplySecureConfig(${jsonEncode(payload)})');
      break;
    case 'setSecureConfig':
      for (final key in const [
        'supabaseUrl',
        'supabaseAnonKey',
        'supabaseUserId',
        'todoistToken',
      ]) {
        final value = '${decoded[key] ?? ''}';
        if (value.isEmpty) {
          await _secure.delete(key: key);
        } else {
          await _secure.write(key: key, value: value);
        }
      }
      break;
    case 'scheduleReminders':
      final list = decoded['reminders'];
      await _scheduleReminders(list is List ? list : const []);
      break;
    case 'requestNotificationPermission':
      await _initNotifications();
      bool granted = false;
      try {
        final android = _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        granted = await android?.requestNotificationsPermission() ?? false;
      } catch (_) {
        granted = false;
      }
      await controller.runJavaScript(
          'window.__hfNotificationPermission && window.__hfNotificationPermission($granted)');
      break;
    case 'setStatusBar':
      final isLight = decoded['isLight'] == true;
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
      ));
      break;
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  unawaited(_initNotifications());
  runApp(const HabitFlowApp());
}

class HabitFlowApp extends StatelessWidget {
  const HabitFlowApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'HabitFlow',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF10B981), useMaterial3: true),
        home: const HabitFlowPage(),
      );
}

/// Shown when the bundled page fails to load (or takes too long), with retry.
class LoadErrorView extends StatelessWidget {
  const LoadErrorView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Color(0xFF64748B)),
              const SizedBox(height: 16),
              const Text(
                'HabitFlow couldn\u2019t load',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}

class HabitFlowPage extends StatefulWidget {
  const HabitFlowPage({super.key});

  @override
  State<HabitFlowPage> createState() => _HabitFlowPageState();
}

class _HabitFlowPageState extends State<HabitFlowPage> {
  late final WebViewController _c;
  bool _loading = true;
  String? _error;
  Timer? _loadTimeout;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'HabitFlowNative',
        onMessageReceived: (message) =>
            unawaited(_handleNativeMessage(_c, message.message)),
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          _loadTimeout?.cancel();
          if (mounted) {
            setState(() {
              _loading = false;
              _error = null;
            });
          }
        },
        onWebResourceError: (error) {
          // Sub-resource failures (e.g. an optional remote import) must not
          // blank the whole app; only a main-frame failure shows this screen.
          if (error.isForMainFrame != true) return;
          _loadTimeout?.cancel();
          if (mounted) {
            setState(() {
              _loading = false;
              _error =
                  'The app failed to load (${error.errorCode}). Please retry.';
            });
          }
        },
      ));
    _load();
  }

  void _load() {
    _loadTimeout?.cancel();
    // DOM storage (localStorage persistence) is enabled by default in the
    // Android WebView controller; the bundled page + vendor assets are local,
    // so a load that takes this long indicates a real failure.
    _loadTimeout = Timer(const Duration(seconds: 20), () {
      if (mounted && _loading) {
        setState(() {
          _loading = false;
          _error = 'Loading is taking too long. Please retry.';
        });
      }
    });
    unawaited(_c.loadFlutterAsset('assets/index.html'));
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load();
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    super.dispose();
  }

  // Android Back: the web app is the source of truth for in-page back steps
  // (open modal/dialog -> close it; Tasks sub-view/overlay -> step back;
  // mobile sidebar -> close; earlier tab -> go there). Only when JS reports
  // "at root" (false) do we exit. WebView-history is used only as a fallback
  // while the page JS is not ready yet (null result / evaluation failure) —
  // relying on it alone was buggy: with a modal open on the dashboard there
  // is no history entry to pop, so Back exited the app instead of closing it.
  Future<void> _onBack() async {
    if (_error != null) {
      await SystemNavigator.pop();
      return;
    }
    try {
      final result = await _c.runJavaScriptReturningResult(
          'window.__hfHandleAndroidBack ? window.__hfHandleAndroidBack() : null');
      if (result == true) return;
      if (result == false) {
        await SystemNavigator.pop();
        return;
      }
      // null: page not ready yet — fall through to WebView history.
    } catch (_) {
      // Fall through to WebView history below.
    }
    if (await _c.canGoBack()) {
      await _c.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Stack(children: [
              WebViewWidget(controller: _c),
              if (_error != null)
                ColoredBox(
                  color: Colors.white,
                  child: LoadErrorView(message: _error!, onRetry: _retry),
                )
              else if (_loading)
                const Center(child: CircularProgressIndicator()),
            ]),
          ),
        ),
      );
}
