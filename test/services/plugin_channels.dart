import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the native side of flutter_local_notifications and
/// flutter_timezone, and records every call made to them.
class PluginChannels {
  static const notifications =
      MethodChannel('dexterous.com/flutter/local_notifications');
  static const timeZoneChannel = MethodChannel('flutter_timezone');

  final List<MethodCall> calls = [];

  /// Returned by flutter_timezone, unless [timeZoneError] is set.
  String timeZone = 'America/New_York';
  Object? timeZoneError;

  /// Returned by the permission requests.
  bool? permissionResult = true;

  /// Methods that fail with a PlatformException.
  final Set<String> failMethods = {};

  /// Calls for which this returns true fail with a PlatformException.
  bool Function(MethodCall call)? failWhen;

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(notifications, (call) async {
      calls.add(call);
      if (failMethods.contains(call.method) || (failWhen?.call(call) ?? false)) {
        throw PlatformException(code: 'error', message: '${call.method} failed');
      }
      switch (call.method) {
        case 'initialize':
          return true;
        case 'requestNotificationsPermission':
        case 'requestPermissions':
          return permissionResult;
        case 'pendingNotificationRequests':
          return <Object>[];
      }
      return null;
    });
    _messenger.setMockMethodCallHandler(timeZoneChannel, (call) async {
      calls.add(call);
      if (timeZoneError != null) throw timeZoneError!;
      return timeZone;
    });
  }

  void uninstall() {
    _messenger.setMockMethodCallHandler(notifications, null);
    _messenger.setMockMethodCallHandler(timeZoneChannel, null);
  }

  List<String> get methods => [for (final call in calls) call.method];

  List<MethodCall> callsTo(String method) =>
      [for (final call in calls) if (call.method == method) call];

  List<MethodCall> get schedules => callsTo('zonedSchedule');

  List<int> get scheduledIds =>
      [for (final call in schedules) call.arguments['id'] as int];

  List<int> get cancelledIds => [
        for (final call in callsTo('cancel'))
          (call.arguments is Map ? call.arguments['id'] : call.arguments)
              as int,
      ];

  /// Schedules for the local date of [date], in the order they were made
  List<MethodCall> schedulesOn(DateTime date) {
    final prefix = '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}T';
    return [
      for (final call in schedules)
        if ((call.arguments['scheduledDateTime'] as String).startsWith(prefix))
          call,
    ];
  }
}
