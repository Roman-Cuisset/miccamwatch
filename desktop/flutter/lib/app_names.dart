/// Friendly local application names and safe unattributed checks.
/// Mirrors `src/app_names.rs` for immediate display in Overview, Rules and History.
bool isUnattributedApp(String? raw) {
  if (raw == null) return true;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == '—' || trimmed == '-') return true;
  final lower = trimmed.toLowerCase();
  return lower.contains('unattributed') ||
      lower.contains('non attribu') ||
      lower.contains('non identifi') ||
      lower == 'unknown' ||
      lower == 'unknown application';
}

String friendlyAppName(String? raw, {required String unattributedFallback}) {
  if (isUnattributedApp(raw)) return unattributedFallback;
  final trimmed = raw!.trim();
  final base = trimmed.split(RegExp(r'[/\\]')).last;
  var stripped = base;
  for (final ext in const ['.exe', '.EXE', '.bin', '.app']) {
    if (stripped.endsWith(ext)) {
      stripped = stripped.substring(0, stripped.length - ext.length);
      break;
    }
  }
  final lower = stripped.toLowerCase();
  final pfnBase = lower.split('_').first;
  switch (pfnBase) {
    case 'ktalk':
    case 'konturtalk':
      return 'Kontur Talk';
    case 'zoom':
    case 'zoomworkplace':
      return 'Zoom Workplace';
    case 'discord':
    case 'discordcanary':
    case 'discordptb':
      return 'Discord';
    case 'teams':
    case 'ms-teams':
    case 'msteams':
      return 'Microsoft Teams';
    case 'slack':
      return 'Slack';
    case 'telegram':
    case 'telegramdesktop':
    case 'telegrammessengerllp.telegramdesktop':
      return 'Telegram Desktop';
    case 'skype':
      return 'Skype';
    case 'whatsapp':
    case '5319275a.whatsappdesktop':
      return 'WhatsApp';
    case 'chrome':
    case 'googlechrome':
      return 'Google Chrome';
    case 'msedge':
    case 'edge':
      return 'Microsoft Edge';
    case 'firefox':
      return 'Mozilla Firefox';
    case 'brave':
      return 'Brave';
    case 'opera':
      return 'Opera';
    case 'obs':
    case 'obs32':
    case 'obs64':
      return 'OBS Studio';
    case 'nvidiabroadcast':
    case 'nvidia broadcast':
      return 'NVIDIA Broadcast';
    case 'krisp':
      return 'Krisp';
    case 'audacity':
      return 'Audacity';
    case 'windowscamera':
    case 'microsoft.windowscamera':
      return 'Windows Camera';
    case 'windowssoundrecorder':
    case 'microsoft.windowssoundrecorder':
      return 'Windows Sound Recorder';
    case 'xboxgamingoverlay':
    case 'microsoft.xboxgamingoverlay':
      return 'Xbox Game Bar';
    case 'quickassist':
    case 'microsoftcorporationii.quickassist':
      return 'Quick Assist';
    case 'bingwallpaper':
    case 'microsoft.bingwallpaper':
      return 'Bing Wallpaper';
    case 'adobeacrobatdccoreapp':
      return 'Adobe Acrobat';
    case 'openai.codex':
    case 'codex':
      return 'Codex';
    case 'raycast.raycast':
    case 'raycast':
      return 'Raycast';
    case 'windows.immersivecontrolpanel':
    case 'immersivecontrolpanel':
      return 'Windows Settings';
  }
  return stripped;
}

String translateConsentValue(String? value, String Function(String key) tr) {
  if (value == null || value.isEmpty) return '—';
  return switch (value.toLowerCase()) {
    'allow' => tr('consentAllow'),
    'deny' => tr('consentDeny'),
    'prompt' => tr('consentPrompt'),
    'ready' => tr('consentReady'),
    'observed' => tr('consentObserved'),
    _ => value,
  };
}
