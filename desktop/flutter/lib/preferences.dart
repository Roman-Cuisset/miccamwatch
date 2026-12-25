import 'dart:async';

import 'package:flutter/material.dart';

import 'preferences_model.dart';
import 'snapshot.dart' show protocolVersion;
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

/// Own above navigation, alongside the microphone client. Both use the native
/// controls.session, but neither shares IDs, pending work, or capability state.
class PreferenceCommandClient extends ChangeNotifier {
  PreferenceCommandClient({
    required Future<void> Function(Map<String, dynamic>) send,
    Duration timeout = const Duration(seconds: 15),
  }) : _send = send, _timeout = timeout;

  final Future<void> Function(Map<String, dynamic>) _send;
  final Duration _timeout;
  final Set<String> _retiredSessions = {};
  static final _sessionPattern = RegExp(r'^[0-9a-f]{32}$');
  PreferenceView? _view;
  String _session = '';
  int _observedSequence = 0;
  int _nextId = 1;
  bool _connected = false;
  bool _valid = false;
  bool _disposed = false;
  _PendingPreference? _pending;
  String? _state;
  String? _code;
  String? _detail;
  String? _error;
  PreferenceKey? _feedbackKey;

  PreferenceView? get view => _view;
  String get session => _session;
  int get observedSequence => _observedSequence;
  bool get connected => _connected;
  bool get pending => _pending != null;
  int? get pendingId => _pending?.id;
  PreferenceKey? get pendingKey => _pending?.key;
  String? get state => _state;
  String? get code => _code;
  String? get detail => _detail;
  /// Local localization key; native code/detail remain separate.
  String? get error => _error;
  PreferenceKey? get feedbackKey => _feedbackKey;

  bool canChange(PreferenceKey key) => disabledReasonFor(key) == null;

  String? disabledReasonFor(PreferenceKey key) {
    if (_disposed) return 'unavailable';
    if (!_connected) return 'disconnected';
    if (_pending != null) return 'busy';
    final current = _view;
    if (!_valid || current == null || !current.available ||
        current.values == null) return 'unavailable';
    if (_nextId > 0xffffffff) return 'exhausted';
    if (!current.writable) return 'readOnly';
    if (key == PreferenceKey.desktopAppearance && current.values!.desktopAppearance == null) {
      return 'unavailable';
    }
    if (key == PreferenceKey.automaticUpdates && current.values!.automaticUpdates == null) {
      return 'unavailable';
    }
    if (key == PreferenceKey.monochromeIcons && current.values!.monochromeIcons == null) {
      return 'unavailable';
    }
    if (key == PreferenceKey.profile && !current.profileWritable) {
      return 'profileReadOnly';
    }
    return null;
  }

  /// Only a newer snapshot can replace native values or complete a ticket.
  /// Re-delivery can update connectivity, never replay an outcome.
  void update(PreferenceView view, String session, int observedSequence,
      bool connected) {
    if (_disposed || _retiredSessions.contains(session)) return;
    if (session == _session && observedSequence < _observedSequence) {
      if (!connected && _connected) {
        _connected = false;
        notifyListeners();
      }
      return;
    }
    final wasConnected = _connected;
    final wasValid = _valid;
    _connected = connected;
    if (!_sessionPattern.hasMatch(session) || observedSequence <= 0 ||
        observedSequence > 0x7fffffffffffffff) {
      _valid = false;
      // A read-only initial snapshot can still explain native availability.
      final viewChanged = _session.isEmpty && !identical(_view, view);
      if (_session.isEmpty) _view = view;
      if (_connected != wasConnected || _valid != wasValid || viewChanged) {
        notifyListeners();
      }
      return;
    }
    if (session != _session) {
      if (_session.isNotEmpty) _retiredSessions.add(_session);
      _pending?.timer?.cancel();
      _pending = null;
      _session = session;
      _observedSequence = 0;
      _nextId = 1;
      _state = null;
      _code = null;
      _detail = null;
      _error = null;
      _feedbackKey = null;
    }
    _valid = true;
    if (observedSequence == _observedSequence) {
      if (_connected != wasConnected || _valid != wasValid) {
        notifyListeners();
      }
      return;
    }
    _observedSequence = observedSequence;
    _view = view;
    final outcome = view.command;
    final operation = _pending;
    // Never reuse a native ticket already visible before this client sent work.
    // An inherited/re-delivered outcome is not a result for a new operation.
    if (operation == null && outcome != null && outcome.id >= _nextId) {
      _nextId = outcome.id + 1;
    }
    if (outcome != null && operation != null &&
        observedSequence > operation.observedSequence &&
        outcome.id == operation.id && outcome.key == operation.key &&
        outcome.value == operation.value) {
      if (outcome.state == 'accepted') {
        // Acceptance cannot undo uncertainty about delivery/completion.
        if (_state != 'uncertain') {
          _state = outcome.state;
          _code = outcome.code;
          _detail = outcome.detail;
        }
      } else {
        operation.timer?.cancel();
        _pending = null;
        _state = outcome.state;
        _code = outcome.code;
        _detail = outcome.detail;
        _error = null;
      }
    }
    notifyListeners();
  }

  /// Compare against the latest native field, never an optimistic UI selection.
  /// Delivery failure/timeout retains the ticket; there is no automatic retry.
  Future<void> request(PreferenceKey key, Object value) async {
    if (_disposed) return;
    final blocked = disabledReasonFor(key);
    if (blocked != null || !isPreferenceValue(key, value)) {
      _error = blocked ?? 'invalidValue';
      notifyListeners();
      return;
    }
    final expected = _view!.values!.valueFor(key);
    if (expected == value) return;
    final operation = _PendingPreference(
        _nextId++, key, value, _observedSequence);
    _pending = operation;
    _feedbackKey = key;
    _state = 'pending';
    _code = null;
    _detail = null;
    _error = null;
    final envelope = <String, dynamic>{
      'type': 'preferences_command',
      'protocol_version': protocolVersion,
      'request': <String, dynamic>{
        'session': _session,
        'id': operation.id,
        'action': 'set_preference',
        'observed_sequence': _observedSequence,
        'key': key.wireName,
        'value': encodePreferenceValue(value),
        'expected_value': encodePreferenceValue(expected),
      },
    };
    operation.timer = Timer(_timeout, () {
      if (_disposed || !identical(_pending, operation)) return;
      _state = 'uncertain';
      _code = 'client_timeout';
      _detail = null;
      notifyListeners();
    });
    notifyListeners();
    try {
      await _send(envelope);
    } catch (_) {
      if (_disposed || !identical(_pending, operation)) return;
      operation.timer?.cancel();
      _state = 'uncertain';
      _code = 'client_transport_error';
      _detail = null;
      _error = 'sendFailed';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pending?.timer?.cancel();
    super.dispose();
  }
}

class _PendingPreference {
  _PendingPreference(this.id, this.key, this.value, this.observedSequence);
  final int id;
  final PreferenceKey key;
  final Object value;
  final int observedSequence;
  Timer? timer;
}

/// The caller owns the client; leaving this panel never cancels or resends work.
class PreferencesPanel extends StatelessWidget {
  const PreferencesPanel({
    super.key,
    required this.client,
    required this.locale,
    this.nativePlatform,
    this.advanced = true,
    this.showAlerts = true,
    this.showHistory = true,
    this.showAssessment = true,
  });
  final PreferenceCommandClient client;
  final String locale;
  final String? nativePlatform;
  final bool advanced;
  final bool showAlerts;
  final bool showHistory;
  final bool showAssessment;

  @override
  Widget build(BuildContext context) {
    final labels = _PreferenceLabels(locale);
    final c = McwColors.of(context);
    return AnimatedBuilder(animation: client, builder: (context, _) {
      final view = client.view;
      final values = view?.values;
      final preferenceFeedback = client.feedbackKey != null &&
          client.feedbackKey != PreferenceKey.desktopAppearance &&
          client.feedbackKey != PreferenceKey.automaticUpdates &&
          client.feedbackKey != PreferenceKey.monochromeIcons;
      final gate = client.disabledReasonFor(PreferenceKey.historyEnabled);
      Widget note(String text, {Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.only(top: 4),
        child: Text(text, style: c.muted),
      );
      Widget group(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: McwSpace.cardGap),
        child: McwSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: c.cardTitle),
              const SizedBox(height: McwSpace.sm),
              ...children,
            ],
          ),
        ),
      );
      Widget toggle(PreferenceKey key, String title, bool value) => Semantics(
        identifier: 'preferences.${key.name}',
        enabled: client.canChange(key),
        child: McwSwitchRow(
          title: Text(labels[title], style: c.body.copyWith(fontWeight: FontWeight.w500)),
          value: value,
          onChanged: client.canChange(key)
              ? (value) => client.request(key, value)
              : null,
        ),
      );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (gate != null && gate != 'busy') ...[
          McwNoticeBanner(text: labels[gate], tone: McwStatusTone.warning),
          const SizedBox(height: McwSpace.sm),
        ],
        if (view?.reason case final String reason when advanced && reason.isNotEmpty) ...[
          Text(reason, style: c.muted),
          const SizedBox(height: McwSpace.sm),
        ],
        if (view != null && values != null) ...[
          if (showAlerts) group(labels['capture'], [
            toggle(PreferenceKey.notificationsEnabled, 'notifications',
                values.notificationsEnabled),
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: McwStatusBadge(
                  key: const ValueKey('preferences.pauseStatus'),
                  label: labels[!values.notificationsEnabled
                      ? 'notificationsOff'
                      : values.notificationsPaused ? 'pauseActive' : 'pauseInactive'],
                  tone: !values.notificationsEnabled
                      ? McwStatusTone.unknown
                      : values.notificationsPaused
                          ? McwStatusTone.warning
                          : McwStatusTone.protected,
                  icon: !values.notificationsEnabled
                      ? Icons.notifications_off_outlined
                      : values.notificationsPaused
                          ? Icons.pause_circle_outline
                          : Icons.notifications_active_outlined,
                  compact: true,
                ),
              ),
            ),
            if (!values.notificationsEnabled)
              note(labels[values.notificationsPaused ? 'pauseActive' : 'pauseInactive'],
                  key: const ValueKey('preferences.nativePauseStatus')),
            if (values.pauseNotificationsUntil case final String deadline) ...[
              note(labels['pauseDeadline']),
              SelectableText(deadline,
                  key: const ValueKey('preferences.pauseDeadline'),
                  style: c.numeric),
            ],
            const SizedBox(height: McwSpace.sm + 2),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                key: const ValueKey('preferences.pause'),
                style: mcwTonalButtonStyle(context),
                onPressed: values.notificationsEnabled &&
                    client.canChange(PreferenceKey.notificationPause)
                    ? () => client.request(
                        PreferenceKey.notificationPause, PauseDirective.pause(30))
                    : null,
                icon: const Icon(Icons.pause_circle_outline, size: McwSize.iconMd),
                label: Text(labels['pause30Minutes']),
              ),
              OutlinedButton.icon(
                key: const ValueKey('preferences.customPause'),
                style: mcwSecondaryButtonStyle(context),
                onPressed: values.notificationsEnabled && client.canChange(PreferenceKey.notificationPause)
                    ? () => _customPause(context, labels) : null,
                icon: const Icon(Icons.schedule, size: McwSize.iconMd),
                label: Text(labels['pauseCustom']),
              ),
              OutlinedButton.icon(
                key: const ValueKey('preferences.resume'),
                style: mcwSecondaryButtonStyle(context),
                onPressed: values.pauseNotificationsUntil != null &&
                    client.canChange(PreferenceKey.notificationPause)
                    ? () => client.request(PreferenceKey.notificationPause, const PauseDirective.resume())
                    : null,
                icon: const Icon(Icons.play_circle_outline, size: McwSize.iconMd),
                label: Text(labels['resumeNotifications']),
              ),
            ]),
            note(labels['pauseScope']),
            if (!view.effects.captureNotificationsSupported)
              note(labels['notificationsUnsupported'],
                  key: const ValueKey('preferences.notificationsUnsupported')),
            const SizedBox(height: McwSpace.md),
            Divider(color: c.borderSubtle, height: 1),
            const SizedBox(height: McwSpace.xs),
            toggle(PreferenceKey.soundEnabled, 'sound', values.soundEnabled),
            if (!view.effects.captureSoundsSupported)
              note(labels['soundsUnsupported'],
                  key: const ValueKey('preferences.soundsUnsupported')),
            note(labels['toastsSeparate']),
          ]),
          if (showHistory) group(labels['history'], [
            toggle(PreferenceKey.historyEnabled, 'recordHistory',
                values.historyEnabled),
            note(labels['historyScope']),
            note(labels[!view.effects.historyRecordingSupported
                ? 'historyUnsupported'
                : view.effects.historyRecordingActive
                    ? 'historyActive' : 'historyInactive'],
                key: const ValueKey('preferences.historyStatus')),
          ]),
          if (advanced && showAssessment) group(labels['assessment'], [
            Text(labels['assessmentScope'], style: c.secondary),
            const SizedBox(height: McwSpace.sm + 2),
            InputDecorator(
              decoration: InputDecoration(
                labelText: labels['savedProfile'],
                isDense: true,
                enabled: client.canChange(PreferenceKey.profile),
              ),
              child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                value: values.profile,
                isExpanded: true,
                isDense: true,
                dropdownColor: c.surfaceElevated,
                itemHeight: null,
                style: c.body,
                items: [for (final profile in assessmentProfiles)
                  DropdownMenuItem(value: profile, child: Text(labels[profile]))],
                onChanged: client.canChange(PreferenceKey.profile)
                    ? (value) {
                        if (value != null) {
                          client.request(PreferenceKey.profile, value);
                        }
                      } : null,
              )),
            ),
            const SizedBox(height: McwSpace.sm),
            McwKeyValueRow(
              label: labels['appliedProfile'],
              value: view.appliedProfile == null ? labels['unknown'] : labels[view.appliedProfile!],
            ),
            if (nativePlatform != null)
              note(labels[nativePlatform == 'windows'
                  ? (view.appliedProfile == null
                      ? 'profileEffect_unknown'
                      : 'profileEffect_${view.appliedProfile}')
                  : 'profileEffect_unix'],
                  key: const ValueKey('preferences.profileEffect')),
            if (client.disabledReasonFor(PreferenceKey.profile) == 'profileReadOnly')
              note(labels['profileReadOnly']),
          ]),
        ],
        if (preferenceFeedback && client.state != null && (advanced || client.state != 'succeeded')) Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
            key: const ValueKey('preferences.commandStatus'),
            liveRegion: true,
            child: McwNoticeBanner(
              text: labels[client.state!],
              tone: const ['failed', 'rejected', 'uncertain'].contains(client.state)
                  ? McwStatusTone.active
                  : client.state == 'succeeded'
                      ? McwStatusTone.protected
                      : McwStatusTone.info,
            ),
          ),
        ),
        if (preferenceFeedback && client.state == 'succeeded' && !advanced)
          Semantics(
            key: const ValueKey('preferences.commandStatus'),
            liveRegion: true,
            label: labels['succeeded'],
            child: const SizedBox(width: 1, height: 1),
          ),
        if (client.detail case final String detail when preferenceFeedback && advanced &&
            const ['failed', 'rejected', 'uncertain'].contains(client.state) && detail.isNotEmpty)
          note(detail),
        if (preferenceFeedback && client.error != null) note(labels[client.error!]),
      ]);
    });
  }

  Future<void> _customPause(BuildContext context, _PreferenceLabels labels) async {
    final session = client.session;
    final previous = client.view?.values?.pauseNotificationsUntil;
    var input = '30';
    final form = GlobalKey<FormState>();
    final minutes = await showDialog<int>(context: context, builder: (context) => AlertDialog(
      title: Text(labels['pauseCustom']),
      content: Form(key: form, child: TextFormField(
        key: const ValueKey('preferences.pauseMinutes'), initialValue: input,
        onChanged: (value) => input = value, autofocus: true,
        keyboardType: TextInputType.number, decoration: InputDecoration(labelText: labels['pauseMinutes']),
        validator: (value) {
          final number = int.tryParse(value ?? '');
          return number != null && number >= 1 && number <= 10080 ? null : labels['pauseRange'];
        })),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(labels['cancel'])),
        FilledButton(onPressed: () {
          if (form.currentState!.validate()) Navigator.pop(context, int.parse(input));
        }, child: Text(labels['confirm'])),
      ]));
    if (!context.mounted || minutes == null) return;
    if (session != client.session || previous != client.view?.values?.pauseNotificationsUntil) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(labels['pauseChanged'])));
      return;
    }
    await client.request(PreferenceKey.notificationPause, PauseDirective.pause(minutes));
  }
}

class _PreferenceLabels {
  _PreferenceLabels(String locale)
      : _index = const ['en', 'fr', 'de', 'es', 'ja', 'zh', 'ru'].indexOf(locale);
  final int _index;
  String operator [](String key) {
    final values = _labels[key];
    return values == null ? key : values[_index < 0 ? 0 : _index];
  }
}

const _labels = <String, List<String>>{
  'pauseCustom': ['Other duration…', 'Autre durée…', 'Andere Dauer…', 'Otra duración…', '別の期間…', '其他时长…', 'Другой срок…'],
  'pauseMinutes': ['Minutes', 'Minutes', 'Minuten', 'Minutos', '分', '分钟', 'Минуты'],
  'pauseRange': ['Enter 1–10080 minutes.', 'Saisissez 1 à 10080 minutes.', '1–10080 Minuten eingeben.', 'Introduzca 1–10080 minutos.', '1〜10080 分を入力してください。', '请输入1至10080分钟。', 'Введите от 1 до 10080 минут.'],
  'pauseChanged': ['Pause context changed. Read the new state and try again.', 'Le contexte de pause a changé. Relisez l’état et réessayez.', 'Pausenkontext geändert. Neuen Zustand prüfen und erneut versuchen.', 'Cambió la pausa. Consulte el estado nuevo e inténtelo de nuevo.', '一時停止の状況が変わりました。新しい状態を確認して再試行してください。', '暂停状态已更改。请读取新状态后重试。', 'Состояние паузы изменилось. Проверьте новое состояние и повторите.'],
  'cancel': ['Cancel', 'Annuler', 'Abbrechen', 'Cancelar', 'キャンセル', '取消', 'Отмена'],
  'confirm': ['Confirm', 'Confirmer', 'Bestätigen', 'Confirmar', '確認', '确认', 'Подтвердить'],
  'capture': ['Capture alerts', 'Alertes de capture', 'Aufnahmehinweise', 'Avisos de captura', 'キャプチャ通知', '采集提醒', 'Оповещения о захвате'],
  'notifications': ['Capture notifications', 'Notifications de capture', 'Aufnahmebenachrichtigungen', 'Notificaciones de captura', 'キャプチャの通知', '采集通知', 'Уведомления о захвате'],
  'pause30Minutes': ['Pause 30 min', 'Pause 30 min', '30 Min. pausieren', 'Pausar 30 min', '30 分間一時停止', '暂停 30 分钟', 'Пауза на 30 мин'],
  'resumeNotifications': ['Resume', 'Reprendre', 'Fortsetzen', 'Reanudar', '再開', '恢复', 'Возобновить'],
  'pauseActive': ['Paused by native.', 'En pause selon le moteur.', 'Nativ pausiert.', 'En pausa según el motor.', 'ネイティブ側で一時停止中です。', '原生端报告已暂停。', 'Нативный модуль сообщает о паузе.'],
  'pauseInactive': ['Not paused according to native.', 'Aucune pause selon le moteur.', 'Laut nativem Status nicht pausiert.', 'Sin pausa según el motor.', 'ネイティブ側では一時停止していません。', '原生端报告未暂停。', 'По данным нативного модуля паузы нет.'],
  'pauseDeadline': ['Saved pause deadline (UTC)', 'Fin de pause enregistrée (UTC)', 'Gespeichertes Pausenende (UTC)', 'Fin de pausa guardada (UTC)', '保存済みの一時停止期限（UTC）', '已保存的暂停截止时间（UTC）', 'Сохранённый срок паузы (UTC)'],
  'notificationsOff': [
    'Notifications are off. Resuming only clears the pause; it does not turn notifications on.',
    'Les notifications sont désactivées. Reprendre efface seulement la pause, sans les activer.',
    'Benachrichtigungen sind aus. Fortsetzen löscht nur die Pause und schaltet sie nicht ein.',
    'Las notificaciones están desactivadas. Reanudar solo elimina la pausa; no las activa.',
    '通知は無効です。再開は一時停止を解除するだけで、通知を有効にはしません。',
    '通知已关闭。恢复仅清除暂停，不会开启通知。',
    'Уведомления выключены. Возобновление только отменяет паузу, но не включает уведомления.',
  ],
  'pauseScope': [
    'Rust sets the pause deadline and reports expiry. Pause does not change protection or monitoring.',
    'Rust fixe la fin de pause et signale son expiration. La pause ne modifie ni la protection ni la surveillance.',
    'Rust setzt das Pausenende und meldet dessen Ablauf. Die Pause ändert weder Schutz noch Überwachung.',
    'Rust establece el fin de la pausa e informa de su vencimiento. La pausa no cambia la protección ni la monitorización.',
    'Rust が一時停止の期限を設定し、終了を通知します。一時停止は保護や監視を変更しません。',
    'Rust 设置暂停截止时间并报告到期状态。暂停不会更改保护或监控。',
    'Rust задаёт срок паузы и сообщает об истечении. Пауза не изменяет защиту или мониторинг.',
  ],
  'sound': ['Capture sounds', 'Sons de capture', 'Aufnahmeklänge', 'Sonidos de captura', 'キャプチャの通知音', '采集提示音', 'Звуки захвата'],
  'notificationsUnsupported': [
    'This preference can be saved, but capture notifications are unavailable in this runtime.',
    'Ce choix peut être enregistré, mais les notifications de capture sont indisponibles dans ce mode.',
    'Diese Einstellung kann gespeichert werden; Aufnahmebenachrichtigungen sind in dieser Laufzeit nicht verfügbar.',
    'Esta preferencia se puede guardar, pero los avisos de captura no están disponibles en este entorno.',
    '設定は保存できますが、この実行環境ではキャプチャ通知を利用できません。',
    '可以保存此偏好，但当前运行环境不支持采集通知。',
    'Настройку можно сохранить, но уведомления о захвате в этой среде недоступны.',
  ],
  'soundsUnsupported': [
    'This preference can be saved, but capture sounds are unavailable in this runtime.',
    'Ce choix peut être enregistré, mais les sons de capture sont indisponibles dans ce mode.',
    'Diese Einstellung kann gespeichert werden; Aufnahmeklänge sind in dieser Laufzeit nicht verfügbar.',
    'Esta preferencia se puede guardar, pero los sonidos de captura no están disponibles en este entorno.',
    '設定は保存できますが、この実行環境ではキャプチャの通知音を利用できません。',
    '可以保存此偏好，但当前运行环境不支持采集提示音。',
    'Настройку можно сохранить, но звуки захвата в этой среде недоступны.',
  ],
  'toastsSeparate': [
    'On Windows, these settings also govern native operation and error notifications.',
    'Sous Windows, ces réglages contrôlent aussi les notifications natives d’opération et d’erreur.',
    'Unter Windows gelten diese Einstellungen auch für native Betriebs- und Fehlerbenachrichtigungen.',
    'En Windows, estos ajustes también controlan las notificaciones nativas de operaciones y errores.',
    'Windows では、この設定は操作やエラーのネイティブ通知にも適用されます。',
    '在 Windows 上，这些设置也控制原生操作和错误通知。',
    'В Windows эти настройки также управляют системными уведомлениями об операциях и ошибках.',
  ],
  'history': ['History', 'Historique', 'Verlauf', 'Historial', '履歴', '历史记录', 'История'],
  'recordHistory': ['Record future activity', 'Enregistrer l’activité future', 'Künftige Aktivitäten aufzeichnen', 'Registrar actividad futura', '今後のアクティビティを記録', '记录今后的活动', 'Записывать будущую активность'],
  'historyScope': [
    'Controls future history recording only. Does not clear, delete, or change retention of existing history.',
    'Concerne seulement les futurs enregistrements. Ne supprime pas l’historique existant et ne modifie pas sa conservation.',
    'Gilt nur für künftige Aufzeichnungen. Vorhandener Verlauf wird weder gelöscht noch seine Aufbewahrung geändert.',
    'Solo controla los registros futuros. No borra el historial existente ni cambia su retención.',
    '今後の履歴記録のみを設定します。既存の履歴の消去・削除・保存期間変更は行いません。',
    '仅控制今后的历史记录，不会清空、删除现有历史或更改其保留期限。',
    'Управляет только будущими записями. Не очищает и не удаляет историю и не меняет срок её хранения.',
  ],
  'historyUnsupported': ['History recording is not available in this runtime.', 'L’enregistrement de l’historique est indisponible dans ce mode.', 'Verlaufsaufzeichnung ist in dieser Laufzeit nicht verfügbar.', 'El registro del historial no está disponible en este entorno.', 'この実行環境では履歴を記録できません。', '当前运行环境不支持历史记录。', 'Запись истории в этой среде недоступна.'],
  'historyActive': ['Native history recording is active.', 'L’enregistrement natif est actif.', 'Native Verlaufsaufzeichnung ist aktiv.', 'El registro nativo del historial está activo.', 'ネイティブの履歴記録は動作中です。', '原生历史记录正在运行。', 'Нативная запись истории активна.'],
  'historyInactive': ['Native history recording is inactive.', 'L’enregistrement natif est inactif.', 'Native Verlaufsaufzeichnung ist inaktiv.', 'El registro nativo del historial está inactivo.', 'ネイティブの履歴記録は停止中です。', '原生历史记录未运行。', 'Нативная запись истории неактивна.'],
  'assessment': ['Assessment', 'Évaluation', 'Bewertung', 'Evaluación', '評価', '评估', 'Оценка'],
  'assessmentScope': [
    'Profiles guide assessment, not permissions or blocking. Saved selection and the policy actually applied by the collector are separate.',
    'Les profils guident l’évaluation, pas les autorisations ni le blocage. Le choix enregistré est distinct de la politique appliquée par le collecteur.',
    'Profile steuern die Bewertung, nicht Berechtigungen oder Sperren. Gespeicherte Auswahl und tatsächlich angewandte Erfassungsrichtlinie sind getrennt.',
    'Los perfiles orientan la evaluación, no los permisos ni el bloqueo. La selección guardada es independiente de la política aplicada por el recopilador.',
    'プロファイルは評価の指針であり、権限やブロックの設定ではありません。保存した選択とコレクターが実際に適用したポリシーは別です。',
    '配置用于指导评估，而非权限控制或阻止采集。保存的选择与采集器实际应用的策略相互独立。',
    'Профили задают оценку, а не разрешения или блокировку. Сохранённый выбор и фактически применённая сборщиком политика различаются.',
  ],
  'savedProfile': ['Saved profile', 'Profil enregistré', 'Gespeichertes Profil', 'Perfil guardado', '保存済みプロファイル', '已保存的配置', 'Сохранённый профиль'],
  'appliedProfile': ['Applied profile', 'Profil appliqué', 'Angewandtes Profil', 'Perfil aplicado', '適用中のプロファイル', '已应用的配置', 'Применённый профиль'],
  'profileEffect_balanced': ['Uses the standard capture assessment.', 'Applique l’évaluation standard des accès.', 'Verwendet die Standardbewertung für Aufnahmezugriffe.', 'Aplica la evaluación estándar de los accesos de captura.', '標準のキャプチャ評価を適用します。', '使用标准采集访问评估。', 'Применяет стандартную оценку доступа к захвату.'],
  'profileEffect_meeting': ['Uses the same capture assessment as Balanced.', 'Applique la même évaluation des accès que le profil Équilibré.', 'Bewertet Aufnahmezugriffe wie das Profil Ausgewogen.', 'Evalúa los accesos de captura igual que el perfil Equilibrado.', 'バランスと同じキャプチャ評価を適用します。', '使用与均衡配置相同的采集访问评估。', 'Оценивает доступ к захвату так же, как сбалансированный профиль.'],
  'profileEffect_development': ['Uses the conservative assessment setting. Capture risk is evaluated as in Balanced.', 'Sélectionne l’évaluation prudente. Le risque des accès est évalué comme avec le profil Équilibré.', 'Wählt die zurückhaltende Bewertung. Das Aufnahmerisiko wird wie im Profil Ausgewogen bewertet.', 'Selecciona la evaluación conservadora. El riesgo de captura se evalúa igual que en Equilibrado.', '保守的な評価設定を選びます。キャプチャのリスク評価はバランスと同じです。', '选择保守评估设置。采集风险的评估与均衡配置相同。', 'Выбирает консервативную настройку. Риск захвата оценивается как в сбалансированном профиле.'],
  'profileEffect_private': ['The strict assessment classifies unexplained capture as suspicious.', 'L’évaluation stricte classe les accès inexpliqués comme suspects.', 'Die strenge Bewertung stuft ungeklärte Aufnahmen als verdächtig ein.', 'La evaluación estricta clasifica la captura sin explicación como sospechosa.', '厳格な評価では、理由が不明なキャプチャを不審と判定します。', '严格评估会将无法解释的采集标为可疑。', 'Строгая оценка относит необъяснённый захват к подозрительному.'],
  'profileEffect_unknown': ['The applied assessment profile is not confirmed; the saved choice alone does not determine active risk evaluation.', 'Le profil d’évaluation appliqué n’est pas confirmé ; le choix enregistré ne détermine pas à lui seul l’évaluation active.', 'Das angewandte Bewertungsprofil ist nicht bestätigt; die gespeicherte Auswahl bestimmt die aktive Risikobewertung nicht allein.', 'El perfil de evaluación aplicado no está confirmado; la selección guardada no determina por sí sola la evaluación activa.', '適用中の評価プロファイルが未確認のため、保存済みの選択だけでは現在のリスク評価を判断できません。', '已应用的评估配置尚未确认，仅凭已保存的选择无法确定当前生效的风险评估。', 'Применённый профиль оценки не подтверждён; один лишь сохранённый выбор не определяет текущую оценку риска.'],
  'profileEffect_unix': ['All four profiles currently use the same capture risk assessment on this system.', 'Sur ce système, les quatre profils évaluent actuellement le risque des accès de la même manière.', 'Auf diesem System bewerten derzeit alle vier Profile das Aufnahmerisiko gleich.', 'En este sistema, los cuatro perfiles evalúan actualmente el riesgo de captura del mismo modo.', 'このシステムでは、現在どのプロファイルでもキャプチャのリスク評価は同じです。', '在此系统上，四个配置目前采用相同的采集风险评估。', 'В этой системе все четыре профиля сейчас одинаково оценивают риск захвата.'],
  'unknown': ['Unknown', 'Inconnu', 'Unbekannt', 'Desconocido', '不明', '未知', 'Неизвестно'],
  'private': ['Private', 'Privé', 'Privat', 'Privado', 'プライベート', '私密', 'Приватный'],
  'meeting': ['Meeting', 'Réunion', 'Besprechung', 'Reunión', '会議', '会议', 'Встреча'],
  'development': ['Development', 'Développement', 'Entwicklung', 'Desarrollo', '開発', '开发', 'Разработка'],
  'balanced': ['Balanced', 'Équilibré', 'Ausgewogen', 'Equilibrado', 'バランス', '均衡', 'Сбалансированный'],
  'pending': ['Sending preference…', 'Envoi du choix…', 'Einstellung wird gesendet…', 'Enviando preferencia…', '設定を送信中…', '正在发送偏好…', 'Отправка настройки…'],
  'accepted': ['Accepted by native; saving is not yet confirmed.', 'Accepté par le moteur ; l’enregistrement n’est pas encore confirmé.', 'Nativ angenommen; Speicherung noch nicht bestätigt.', 'Aceptado por el motor; el guardado aún no está confirmado.', 'ネイティブ側で受理されました。保存はまだ確認されていません。', '原生端已接受，但尚未确认保存。', 'Принято нативным модулем; сохранение ещё не подтверждено.'],
  'succeeded': ['Saved by native. Applied behavior is reported separately.', 'Enregistré par le moteur. L’application effective est indiquée séparément.', 'Nativ gespeichert. Tatsächliche Anwendung wird separat angezeigt.', 'Guardado por el motor. El comportamiento aplicado se indica por separado.', 'ネイティブ側で保存されました。実際の適用状況は別途表示されます。', '原生端已保存。实际生效情况另行显示。', 'Сохранено нативным модулем. Применение отображается отдельно.'],
  'failed': ['Saving failed. Native values remain authoritative.', 'Échec de l’enregistrement. Les valeurs natives font foi.', 'Speichern fehlgeschlagen. Native Werte bleiben maßgeblich.', 'Error al guardar. Los valores nativos siguen siendo la referencia.', '保存に失敗しました。ネイティブ側の値が正となります。', '保存失败，以原生值为准。', 'Не удалось сохранить. Нативные значения остаются источником истины.'],
  'rejected': ['Change rejected. Review the latest native values.', 'Modification refusée. Vérifiez les dernières valeurs natives.', 'Änderung abgelehnt. Aktuelle native Werte prüfen.', 'Cambio rechazado. Revise los últimos valores nativos.', '変更は拒否されました。最新のネイティブ値を確認してください。', '更改被拒绝，请查看最新原生值。', 'Изменение отклонено. Проверьте последние нативные значения.'],
  'uncertain': ['Completion is uncertain. No automatic retry; wait for native confirmation or a new session.', 'Résultat incertain. Aucun nouvel essai automatique ; attendez la confirmation native ou une nouvelle session.', 'Abschluss ungewiss. Kein automatischer Wiederholungsversuch; native Bestätigung oder neue Sitzung abwarten.', 'Finalización incierta. Sin reintento automático; espere confirmación nativa o una nueva sesión.', '完了状態は不明です。自動再試行は行いません。ネイティブ側の確認または新しいセッションを待ってください。', '完成情况不确定。不会自动重试，请等待原生确认或新会话。', 'Завершение не подтверждено. Автоповтора нет; дождитесь нативного подтверждения или новой сессии.'],
  'unavailable': ['Preferences are not available yet.', 'Les préférences ne sont pas encore disponibles.', 'Einstellungen sind noch nicht verfügbar.', 'Las preferencias aún no están disponibles.', '設定はまだ利用できません。', '偏好设置尚不可用。', 'Настройки пока недоступны.'],
  'disconnected': ['Native connection is offline. Changes are disabled.', 'Connexion native hors ligne. Modifications désactivées.', 'Native Verbindung getrennt. Änderungen deaktiviert.', 'Conexión nativa desconectada. Cambios deshabilitados.', 'ネイティブ接続がありません。変更できません。', '原生连接已断开，无法更改。', 'Нативное соединение отсутствует. Изменения отключены.'],
  'busy': ['A preference change is pending.', 'Une modification est en cours.', 'Eine Einstellungsänderung steht aus.', 'Hay un cambio de preferencia pendiente.', '設定の変更を処理中です。', '偏好更改正在等待处理。', 'Изменение настройки ожидает завершения.'],
  'readOnly': ['This native session is read-only.', 'Cette session native est en lecture seule.', 'Diese native Sitzung ist schreibgeschützt.', 'Esta sesión nativa es de solo lectura.', 'このネイティブセッションは読み取り専用です。', '此原生会话为只读。', 'Эта нативная сессия доступна только для чтения.'],
  'profileReadOnly': ['The native configuration fixes the assessment profile; it cannot be changed here.', 'La configuration native fixe le profil d’évaluation ; il ne peut pas être modifié ici.', 'Die native Konfiguration legt das Bewertungsprofil fest; hier nicht änderbar.', 'La configuración nativa fija el perfil de evaluación; no se puede cambiar aquí.', '評価プロファイルはネイティブ構成で固定されているため、ここでは変更できません。', '原生配置已固定评估配置，无法在此更改。', 'Профиль оценки задан нативной конфигурацией; здесь его изменить нельзя.'],
  'exhausted': ['Command IDs exhausted; a new native session is required.', 'Identifiants épuisés ; une nouvelle session native est requise.', 'Befehls-IDs ausgeschöpft; neue native Sitzung erforderlich.', 'Identificadores agotados; se requiere una nueva sesión nativa.', 'コマンド ID を使い切りました。新しいネイティブセッションが必要です。', '命令编号已耗尽，需要新原生会话。', 'Идентификаторы исчерпаны; нужна новая нативная сессия.'],
  'invalidValue': ['Invalid preference value. Nothing was sent.', 'Valeur invalide. Rien n’a été envoyé.', 'Ungültiger Einstellungswert. Nichts gesendet.', 'Valor de preferencia no válido. No se envió nada.', '設定値が無効です。何も送信されませんでした。', '偏好值无效，未发送任何内容。', 'Недопустимое значение. Ничего не отправлено.'],
  'sendFailed': ['Delivery is uncertain. The change will not be retried automatically.', 'Livraison incertaine. La modification ne sera pas renvoyée automatiquement.', 'Zustellung ungewiss. Die Änderung wird nicht automatisch erneut gesendet.', 'Entrega incierta. El cambio no se reintentará automáticamente.', '配信状態は不明です。変更を自動再送しません。', '传送情况不确定，不会自动重试。', 'Доставка не подтверждена. Автоматической повторной отправки не будет.'],
};
