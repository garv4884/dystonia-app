import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsState {
  final bool autoStop;
  final bool flipAlarmNotify;
  /// Primary contact: the phone dialer opens for this person during SOS.
  final String primaryCallContact;
  /// Additional contacts who receive SMS during SOS (can include primary).
  final List<String> smsContacts;

  final bool isDarkMode;

  SettingsState({
    this.autoStop = true,
    this.flipAlarmNotify = true,
    this.primaryCallContact = '',
    this.smsContacts = const [],
    this.isDarkMode = true,
  });

  SettingsState copyWith({
    bool? autoStop,
    bool? flipAlarmNotify,
    String? primaryCallContact,
    List<String>? smsContacts,
    bool? isDarkMode,
  }) {
    return SettingsState(
      autoStop: autoStop ?? this.autoStop,
      flipAlarmNotify: flipAlarmNotify ?? this.flipAlarmNotify,
      primaryCallContact: primaryCallContact ?? this.primaryCallContact,
      smsContacts: smsContacts ?? this.smsContacts,
      isDarkMode: isDarkMode ?? this.isDarkMode,
    );
  }

  // ------------------------------------------------------------------
  // Backwards-compatibility getter so old code using emergencyContact
  // still compiles without changes.
  // ------------------------------------------------------------------
  String get emergencyContact => primaryCallContact;
}

class SettingsNotifier extends Notifier<SettingsState> {
  static const String _keyAutoStop = 'auto_stop';
  static const String _keyFlipAlarm = 'flip_alarm';
  // Legacy key kept so existing installs don't lose the stored number.
  static const String _keyEmergencyContact = 'emergency_contact';
  static const String _keySmsContacts = 'sms_contacts';
  static const String _keyIsDarkMode = 'is_dark_mode';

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
      primaryCallContact: prefs.getString(_keyEmergencyContact) ?? '',
      smsContacts: prefs.getStringList(_keySmsContacts) ?? [],
      isDarkMode: prefs.getBool(_keyIsDarkMode) ?? true,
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

  Future<void> toggleDarkMode(bool value) async {
    state = state.copyWith(isDarkMode: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsDarkMode, value);
  }

  Future<void> updatePrimaryContact(String number) async {
    state = state.copyWith(primaryCallContact: number);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEmergencyContact, number);
  }

  /// Legacy shim — maps old call to new method.
  Future<void> updateEmergencyContact(String number) =>
      updatePrimaryContact(number);

  Future<void> addSmsContact(String number) async {
    if (number.isEmpty || state.smsContacts.contains(number)) return;
    final updated = [...state.smsContacts, number];
    state = state.copyWith(smsContacts: updated);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keySmsContacts, updated);
  }

  Future<void> removeSmsContact(String number) async {
    final updated = state.smsContacts.where((c) => c != number).toList();
    state = state.copyWith(smsContacts: updated);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keySmsContacts, updated);
  }

  Future<void> updateSmsContacts(List<String> contacts) async {
    state = state.copyWith(smsContacts: contacts);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keySmsContacts, contacts);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
