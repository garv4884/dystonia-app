import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsState {
  final bool autoStop;
  final bool flipAlarmNotify;
  final String emergencyContact;

  SettingsState({
    this.autoStop = true,
    this.flipAlarmNotify = true,
    this.emergencyContact = '',
  });

  SettingsState copyWith({
    bool? autoStop,
    bool? flipAlarmNotify,
    String? emergencyContact,
  }) {
    return SettingsState(
      autoStop: autoStop ?? this.autoStop,
      flipAlarmNotify: flipAlarmNotify ?? this.flipAlarmNotify,
      emergencyContact: emergencyContact ?? this.emergencyContact,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  static const String _keyAutoStop = 'auto_stop';
  static const String _keyFlipAlarm = 'flip_alarm';
  static const String _keyEmergencyContact = 'emergency_contact';

  @override
  SettingsState build() {
    _loadSettings();
    return SettingsState();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    state = state.copyWith(
      autoStop: prefs.getBool(_keyAutoStop) ?? true,
      flipAlarmNotify: prefs.getBool(_keyFlipAlarm) ?? true,
      emergencyContact: prefs.getString(_keyEmergencyContact) ?? '',
    );
  }

  Future<void> toggleAutoStop(bool value) async {
    state = state.copyWith(autoStop: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoStop, value);
  }

  Future<void> toggleFlipAlarmNotify(bool value) async {
    state = state.copyWith(flipAlarmNotify: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFlipAlarm, value);
  }

  Future<void> updateEmergencyContact(String number) async {
    state = state.copyWith(emergencyContact: number);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEmergencyContact, number);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
