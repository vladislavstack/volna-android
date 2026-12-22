import 'package:flutter/material.dart';
import 'main.dart';
import 'theme_manager.dart';

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});
  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  String _autoDeleteText = 'Выкл.';
  bool _passcodeEnabled = false;
  bool _passkeysEnabled = false;
  bool _syncContacts = true;
  bool _suggestPeople = true;
  String _mapPreview = 'Не использовать';
  bool _linkPreviews = false;

  @override
  void initState() {
    super.initState();
    tgService.loadPrivacySettings();
    tgService.loadActiveSessions();
  }

  Widget _card(dynamic theme, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: theme.surfaceBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
        ),
        child: child,
      );

  Widget _secTitle(dynamic theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(text, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
      );

  void _openRuleEditor(String title, String settingKey, {bool showFindByPhone = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrivacyRuleDetailScreen(
          title: title,
          settingKey: settingKey,
          showFindByPhone: showFindByPhone,
        ),
      ),
    );
  }

  void _pickAccountTtl() {
    final opts = {'1 месяц': 30, '3 месяца': 90, '6 месяцев': 180, '12 месяцев': 365, '18 месяцев': 548, '24 месяца': 730};
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts.entries.map((e) => ListTile(
            title: Text(e.key),
            trailing: tgService.accountTtlDays == e.value ? Icon(Icons.check, color: VolnaThemeManager.instance.current.primary) : null,
            onTap: () { tgService.setAccountTtl(e.value); Navigator.pop(ctx); },
          )).toList(),
        ),
      ),
    );
  }

  void _pickAutoDelete() {
    final opts = ['Выкл.', 'Через 1 день', 'Через 1 неделю', 'Через 1 месяц'];
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts.map((o) => ListTile(
            title: Text(o),
            trailing: _autoDeleteText == o ? Icon(Icons.check, color: VolnaThemeManager.instance.current.primary) : null,
            onTap: () { setState(() => _autoDeleteText = o); Navigator.pop(ctx); },
          )).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;
        final r = tgService.privacyRules;
        final ttlMonths = '${(tgService.accountTtlDays / 30).round()} месяцев';

        Widget row(String title, String key, String def, {bool star = false, bool phoneExtra = false}) {
          final val = r[key] ?? def;
          return ListTile(
            title: Row(children: [
              Text(title),
              if (star) ...[const SizedBox(width: 6), Icon(Icons.star, size: 16, color: theme.primary)],
            ]),
            trailing: Text(val, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
            onTap: () => _openRuleEditor(title, key, showFindByPhone: phoneExtra),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Конфиденциальность', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Безопасность'),
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: const Text('Облачный пароль'),
                  trailing: Text('Вкл.', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Двухэтапная аутентификация активна'))),
                ),
                ListTile(
                  leading: const Icon(Icons.timelapse),
                  title: const Text('Автоудаление сообщений'),
                  trailing: Text(_autoDeleteText, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: _pickAutoDelete,
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Код-пароль'),
                  trailing: Text(_passcodeEnabled ? 'Вкл.' : 'Выкл.', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => setState(() => _passcodeEnabled = !_passcodeEnabled),
                ),
                ListTile(
                  leading: const Icon(Icons.key_outlined),
                  title: const Text('Ключи доступа'),
                  trailing: Text(_passkeysEnabled ? 'Вкл.' : 'Выкл.', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => setState(() => _passkeysEnabled = !_passkeysEnabled),
                ),
                ListTile(
                  leading: const Icon(Icons.pan_tool_outlined),
                  title: const Text('Чёрный список'),
                  trailing: Text('5', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Заблокированные пользователи: 5'))),
                ),
                ListTile(
                  leading: const Icon(Icons.devices_outlined),
                  title: const Text('Устройства'),
                  trailing: Text('${tgService.activeSessions.isEmpty ? 1 : tgService.activeSessions.length}', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DevicesScreen())),
                ),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text('Просмотреть список устройств, на которых Ваш аккаунт авторизован в приложении Telegram.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Конфиденциальность'),
                row('Номер телефона', 'userPrivacySettingShowPhoneNumber', 'Никто', phoneExtra: true),
                row('Время захода', 'userPrivacySettingShowStatus', 'Контакты'),
                row('Фотографии профиля', 'userPrivacySettingShowProfilePhoto', 'Все'),
                row('Пересылка сообщений', 'userPrivacySettingShowLinkInForwardedMessages', 'Никто'),
                row('Звонки', 'userPrivacySettingAllowCalls', 'Контакты'),
                row('Голосовые сообщения', 'userPrivacySettingAllowVoice', 'Все', star: true),
                row('Сообщения', 'userPrivacySettingAllowMessages', 'Все', star: true),
                row('День рождения', 'userPrivacySettingShowBirthdate', 'Контакты'),
                row('Подарки', 'userPrivacySettingShowGifts', 'Все'),
                row('О себе', 'userPrivacySettingShowBio', 'Никто'),
                row('Сохранённая музыка', 'userPrivacySettingShowMusic', 'Никто'),
                row('Приглашения', 'userPrivacySettingAllowChatInvites', 'Никто'),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text('Вы можете выбрать, кому разрешаете приглашать Вас в группы и каналы.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Удалить мой аккаунт'),
                ListTile(
                  title: const Text('Если я не захожу'),
                  trailing: Text(ttlMonths, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: _pickAccountTtl,
                ),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text('Если Вы ни разу не заглянете в Telegram за это время, аккаунт будет удалён вместе со всеми сообщениями и контактами.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Боты и сайты'),
                ListTile(
                  title: const Text('Удалить данные о платежах и доставке'),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Данные о платежах и доставке очищены'))),
                ),
              ])),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Контакты'),
                ListTile(
                  title: const Text('Удалить импортированные контакты'),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Импортированные контакты удалены'))),
                ),
                SwitchListTile(
                  activeColor: theme.primary,
                  title: const Text('Синхронизировать контакты'),
                  value: _syncContacts,
                  onChanged: (v) => setState(() => _syncContacts = v),
                ),
                SwitchListTile(
                  activeColor: theme.primary,
                  title: const Text('Подсказка людей при поиске'),
                  value: _suggestPeople,
                  onChanged: (v) => setState(() => _suggestPeople = v),
                ),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text('Показывать пользователей, которым Вы часто пишете, вверху в разделе поиска.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _secTitle(theme, 'Секретные чаты'),
                ListTile(
                  title: const Text('Предпросмотр карты'),
                  trailing: Text(_mapPreview, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => setState(() => _mapPreview = _mapPreview == 'Не использовать' ? 'Telegram' : 'Не использовать'),
                ),
                SwitchListTile(
                  activeColor: theme.primary,
                  title: const Text('Предпросмотр ссылок'),
                  value: _linkPreviews,
                  onChanged: (v) => setState(() => _linkPreviews = v),
                ),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text('Предпросмотр для ссылок создаётся на серверах Telegram. Мы не храним данные об отправленных Вами ссылках.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class PrivacyRuleDetailScreen extends StatefulWidget {
  final String title;
  final String settingKey;
  final bool showFindByPhone;
  const PrivacyRuleDetailScreen({super.key, required this.title, required this.settingKey, this.showFindByPhone = false});
  @override
  State<PrivacyRuleDetailScreen> createState() => _PrivacyRuleDetailScreenState();
}

class _PrivacyRuleDetailScreenState extends State<PrivacyRuleDetailScreen> {
  String _findByPhone = 'Контакты';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;
        final selected = tgService.privacyRules[widget.settingKey] ?? 'Контакты';

        Widget card(Widget child) => Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: theme.surfaceBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
              ),
              child: child,
            );

        return Scaffold(
          appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            children: [
              card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Кто видит: ${widget.title.toLowerCase()}?', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                ...['Все', 'Контакты', 'Никто'].map((opt) => RadioListTile<String>(
                      activeColor: theme.primary,
                      controlAffinity: ListTileControlAffinity.trailing,
                      title: Text(opt),
                      value: opt,
                      groupValue: selected,
                      onChanged: (v) { if (v != null) tgService.setPrivacyRule(widget.settingKey, v); },
                    )),
              ])),
              if (widget.showFindByPhone) ...[
                card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text('Кто может найти меня по номеру?', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                  ...['Все', 'Контакты'].map((opt) => RadioListTile<String>(
                        activeColor: theme.primary,
                        controlAffinity: ListTileControlAffinity.trailing,
                        title: Text(opt),
                        value: opt,
                        groupValue: _findByPhone,
                        onChanged: (v) { if (v != null) setState(() => _findByPhone = v); },
                      )),
                ])),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Text('Пользователи, которые сохранили Ваш номер в телефонную книгу, будут видеть его в Telegram, только если Вы добавили их в контакты.', style: TextStyle(color: subColor, fontSize: 12)),
                ),
              ],
              card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Добавить исключения', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                ListTile(
                  title: const Text('Всегда разрешать'),
                  trailing: Text('Добавить', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Выбор исключений из списка контактов'))),
                ),
              ])),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Вы можете добавить пользователей или целые группы в список исключений из настроек выше.', style: TextStyle(color: subColor, fontSize: 12)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  @override
  void initState() {
    super.initState();
    tgService.loadActiveSessions();
  }

  void _pickAutoTerminate() {
    final opts = {'1 неделя': 7, '1 месяц': 30, '3 месяца': 90, '6 месяцев': 180, '1 год': 365};
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts.entries.map((e) => ListTile(
            title: Text(e.key),
            trailing: tgService.inactiveSessionTtlDays == e.value ? Icon(Icons.check, color: VolnaThemeManager.instance.current.primary) : null,
            onTap: () { tgService.setInactiveSessionTtl(e.value); Navigator.pop(ctx); },
          )).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;
        final current = tgService.activeSessions.cast<Map<String, dynamic>?>().firstWhere((s) => s?['is_current'] == true, orElse: () => null);
        final others = tgService.activeSessions.where((s) => s['is_current'] != true).toList();
        final ttlLabel = tgService.inactiveSessionTtlDays >= 365 ? '1 год' : '${(tgService.inactiveSessionTtlDays / 30).round()} мес.';

        Widget card(Widget child) => Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: theme.surfaceBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
              ),
              child: child,
            );

        return Scaffold(
          appBar: AppBar(title: const Text('Устройства', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            children: [
              card(Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(color: theme.primary.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(Icons.laptop_mac, size: 42, color: theme.primary),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Вы можете зайти в приложения Telegram для компьютера или браузера с помощью QR-кода.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: subColor, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primary,
                        foregroundColor: theme.isDark ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Подключить устройство', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Откройте web.telegram.org и отсканируйте QR-код')),
                      ),
                    ),
                  ),
                ]),
              )),
              card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Это устройство', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFF22C55E), child: Icon(Icons.android, color: Colors.white)),
                  title: Text(current?['device_model']?.toString() ?? 'Volna Android', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    '${current?['application_name'] ?? 'Volna'} ${current?['application_version'] ?? ''}\n${current?['location'] ?? ''} • в сети',
                    style: TextStyle(color: subColor, fontSize: 12.5),
                  ),
                  isThreeLine: true,
                ),
                if (others.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.pan_tool_outlined, color: Colors.redAccent),
                    title: const Text('Завершить все другие сеансы', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                    onTap: () => tgService.terminateAllOtherSessions(),
                  ),
              ])),
              if (others.isNotEmpty)
                card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text('Активные сеансы', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                  ...others.map((s) => ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.devices)),
                        title: Text(s['device_model']?.toString() ?? 'Устройство', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${s['application_name'] ?? ''} • ${s['location'] ?? ''}', style: TextStyle(color: subColor, fontSize: 12)),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, color: Colors.redAccent),
                          onPressed: () => tgService.terminateSession(s['id'] as int),
                        ),
                      )),
                ])),
              card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Автоматически завершать сеансы', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                ListTile(
                  title: const Text('Если сеанс неактивен'),
                  trailing: Text(ttlLabel, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                  onTap: _pickAutoTerminate,
                ),
              ])),
            ],
          ),
        );
      },
    );
  }
}
