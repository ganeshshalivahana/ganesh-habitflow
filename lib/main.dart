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
//  - saveFile: write base64 file content to Downloads/HabitFlow via MediaStore
//    (blob downloads are no-ops inside a WebView).
//  - pickImportFile: native file picker for JSON backup / CSV task import
//    (<input type=file> does not open a picker inside the WebView).
//  - startDictation: device speech recognition for the Journal voice button.
//  - notifyNow: immediate native notification (e.g. focus-timer completion).

import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

final FlutterLocalNotificationsPlugin _notifications =
    FlutterLocalNotificationsPlugin();
const FlutterSecureStorage _secure = FlutterSecureStorage();
const MethodChannel _filesChannel = MethodChannel('habitflow/files');
final SpeechToText _speech = SpeechToText();
int _notifySeq = 900000;

/// Mirrors the web app's light/dark theme (set via the setStatusBar bridge
/// message) so the area behind the system status bar matches the page.
final ValueNotifier<bool> _statusBarIsLight = ValueNotifier<bool>(true);

bool _notificationsReady = false;
tz.Location? _location;

Future<void> _initNotifications() async {
  if (_notificationsReady) return;
  try {
    await _notifications.initialize(
      settings: const InitializationSettings(
        // Dedicated monochrome vector small icon (adaptive launcher icons are
        // not valid notification small icons and can get the post rejected).
        android: AndroidInitializationSettings('ic_stat_habitflow'),
      ),
    );
  } catch (e) {
    // Notifications are best-effort; in-app banners still work.
    debugPrint('notifications init failed: $e');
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

/// Parse an "HH:mm" reminder time. Returns null for empty/invalid input.
/// Visible for testing.
({int hour, int minute})? parseReminderTime(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour: hour, minute: minute);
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

String? _lastRemindersSignature;

Future<void> _scheduleReminders(List<dynamic> reminders) async {
  // The page posts this on every state save; skip the cancel/reschedule churn
  // when the effective reminder set is unchanged.
  final signature = jsonEncode(reminders);
  if (signature == _lastRemindersSignature) return;
  await _initNotifications();
  final location = _location ?? tz.local;
  try {
    // Pending only: cancelAll() would also remove already-posted notifications
    // (e.g. a focus-complete alert posted just before a state save reschedules).
    await _notifications.cancelAllPendingNotifications();
  } catch (_) {
    return;
  }
  _lastRemindersSignature = signature;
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
    final parsed = parseReminderTime('${raw['time'] ?? ''}');
    if (parsed == null) continue;
    final hour = parsed.hour;
    final minute = parsed.minute;
    var first =
        tz.TZDateTime(location, now.year, now.month, now.day, hour, minute);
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

const NotificationDetails _reminderDetails = NotificationDetails(
  android: AndroidNotificationDetails(
    'habit_reminders',
    'Habit reminders',
    channelDescription: 'Daily reminders at each habit\u2019s scheduled time',
    importance: Importance.high,
    priority: Priority.high,
  ),
);

Future<void> _notifyNow(String title, String body) async {
  await _initNotifications();
  try {
    await _notifications.show(
      id: _notifySeq++,
      title: title,
      body: body,
      notificationDetails: _reminderDetails,
    );
  } catch (e) {
    // Best-effort: the in-app toast/banner still fired.
    debugPrint('notifyNow failed: $e');
  }
}

Future<void> _safeJs(WebViewController controller, String js) async {
  try {
    await controller.runJavaScript(js);
  } catch (_) {
    // Page/engine gone (backgrounded or closed while listening) — ignore.
  }
}

Future<void> _startDictation(WebViewController controller) async {
  Future<void> replyError(String message) => _safeJs(controller,
      'window.__hfDictationError && window.__hfDictationError(${jsonEncode(message)})');
  bool available = false;
  try {
    available = await _speech.initialize(
      onError: (error) async =>
          replyError('Voice dictation stopped (${error.errorMsg}).'),
      onStatus: (_) {},
    );
  } catch (_) {
    available = false;
  }
  if (!available) {
    await replyError(
        'Speech recognition is not available on this device — please type below.');
    return;
  }
  var sent = false;
  try {
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        pauseFor: const Duration(seconds: 4),
        listenFor: const Duration(seconds: 60),
        localeId: 'en_US',
        cancelOnError: true,
      ),
      onResult: (result) async {
        if (!result.finalResult || sent) return;
        sent = true;
        final text = result.recognizedWords.trim();
        await _safeJs(controller,
            'window.__hfDictationResult && window.__hfDictationResult(${jsonEncode(text)})');
      },
    );
  } catch (_) {
    await replyError('Microphone is unavailable or permission was denied.');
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
      _statusBarIsLight.value = isLight;
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
      ));
      break;
    case 'saveFile':
      try {
        final saved =
            await _filesChannel.invokeMethod<String>('saveToDownloads', {
          'filename': '${decoded['filename'] ?? 'habitflow-file'}',
          'mime': '${decoded['mime'] ?? 'application/octet-stream'}',
          'contentBase64': '${decoded['contentBase64'] ?? ''}',
        });
        await controller.runJavaScript(
            'window.__hfFileSaved && window.__hfFileSaved(true, ${jsonEncode(saved ?? '')})');
      } on PlatformException catch (e) {
        await controller.runJavaScript(
            'window.__hfFileSaved && window.__hfFileSaved(false, ${jsonEncode(e.message ?? 'unknown error')})');
      } catch (e) {
        await controller.runJavaScript(
            'window.__hfFileSaved && window.__hfFileSaved(false, ${jsonEncode('$e')})');
      }
      break;
    case 'notifyNow':
      await _notifyNow(
          '${decoded['title'] ?? 'HabitFlow'}', '${decoded['body'] ?? ''}');
      break;
    case 'pickImportFile':
      final kind = decoded['kind'] == 'csv' ? 'csv' : 'json';
      try {
        final file = await openFile(
          acceptedTypeGroups: [
            XTypeGroup(
              label: kind == 'csv' ? 'CSV' : 'JSON',
              extensions: [kind],
              mimeTypes: [kind == 'csv' ? 'text/csv' : 'application/json'],
            ),
          ],
        );
        if (file == null) break; // user cancelled — no toast needed
        final text = await file.readAsString();
        await controller.runJavaScript(
            'window.__hfImportFileText && window.__hfImportFileText(${jsonEncode(kind)}, ${jsonEncode(text)})');
      } catch (e) {
        await controller.runJavaScript(
            'window.__hfImportFileError && window.__hfImportFileError(${jsonEncode('$e')})');
      }
      break;
    case 'startDictation':
      await _startDictation(controller);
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
        theme: ThemeData(
            colorSchemeSeed: const Color(0xFF10B981), useMaterial3: true),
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
  final Stopwatch _loadWatch = Stopwatch();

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
          debugPrint(
              'HF_PAGE_FINISHED elapsedMs=${_loadWatch.elapsedMilliseconds}');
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
    // Hardening: the bundled page is served from the asset loader over
    // https://localhost — it never needs file:// or content:// access, and
    // mixed content is never legitimate for this app.
    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.setAllowFileAccess(false));
      unawaited(platform.setAllowContentAccess(false));
      unawaited(platform.setMixedContentMode(MixedContentMode.neverAllow));
    }
    _load();
  }

  void _load() {
    _loadWatch
      ..reset()
      ..start();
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
        child: ValueListenableBuilder<bool>(
          valueListenable: _statusBarIsLight,
          builder: (context, isLight, _) => Scaffold(
            backgroundColor: isLight ? Colors.white : const Color(0xFF03050A),
            body: SafeArea(
              child: Stack(children: [
                WebViewWidget(controller: _c),
                if (_error != null)
                  ColoredBox(
                    color: isLight ? Colors.white : const Color(0xFF03050A),
                    child: LoadErrorView(message: _error!, onRetry: _retry),
                  )
                else if (_loading)
                  const Center(child: CircularProgressIndicator()),
              ]),
            ),
          ),
        ),
      );
}
