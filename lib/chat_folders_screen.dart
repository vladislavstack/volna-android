import 'package:flutter/material.dart';
import 'main.dart';
import 'theme_manager.dart';

class ChatFoldersScreen extends StatefulWidget {
  const ChatFoldersScreen({super.key});
  @override
  State<ChatFoldersScreen> createState() => _ChatFoldersScreenState();
}

class _ChatFoldersScreenState extends State<ChatFoldersScreen> {
  bool _folderTagsEnabled = false;

  void _openCreateFolderDialog() {
    final titleCtrl = TextEditingController();
    final selectedChats = <int>{};
    bool incContacts = false;
    bool incGroups = false;
    bool incChannels = false;
    bool incBots = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final theme = VolnaThemeManager.instance.current;
          final subColor = theme.isDark ? Colors.white54 : Colors.black54;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Новая папка', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      autofocus: true,
                      maxLength: 12,
                      decoration: InputDecoration(
                        labelText: 'Название папки (до 12 символов)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Включить типы чатов', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 13.5)),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilterChip(label: const Text('Контакты'), selected: incContacts, onSelected: (v) => setModal(() => incContacts = v)),
                        FilterChip(label: const Text('Группы'), selected: incGroups, onSelected: (v) => setModal(() => incGroups = v)),
                        FilterChip(label: const Text('Каналы'), selected: incChannels, onSelected: (v) => setModal(() => incChannels = v)),
                        FilterChip(label: const Text('Боты'), selected: incBots, onSelected: (v) => setModal(() => incBots = v)),
                      ],
                    ),
                    if (tgService.chats.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text('Или выберите отдельные чаты', style: TextStyle(color: subColor, fontSize: 13)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 160,
                        child: ListView.builder(
                          itemCount: tgService.chats.take(30).length,
                          itemBuilder: (_, i) {
                            final c = tgService.chats[i];
                            final id = c['id'] as int;
                            final title = c['title']?.toString() ?? 'Чат';
                            final checked = selectedChats.contains(id);
                            return CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              activeColor: theme.primary,
                              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              value: checked,
                              onChanged: (v) => setModal(() {
                                if (v == true) {
                                  selectedChats.add(id);
                                } else {
                                  selectedChats.remove(id);
                                }
                              }),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.primary,
                          foregroundColor: theme.isDark ? Colors.black : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          final name = titleCtrl.text.trim();
                          if (name.isEmpty) return;
                          if (selectedChats.isEmpty && !incContacts && !incGroups && !incChannels && !incBots) {
                            incContacts = true;
                          }
                          tgService.createNewChatFolder(
                            name,
                            selectedChats.toList(),
                            contacts: incContacts,
                            groups: incGroups,
                            channels: incChannels,
                            bots: incBots,
                          );
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Папка «$name» создана')));
                        },
                        child: const Text('Создать папку', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
        final folders = tgService.chatFolders;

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
          appBar: AppBar(title: const Text('Папки с чатами', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
            children: [
              // Верхняя иллюстрация картотеки и описание
              Center(
                child: Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Icon(Icons.folder_copy_rounded, size: 48, color: theme.primary),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Вы можете создать папки с нужными чатами и переключаться между ними.',
                textAlign: TextAlign.center,
                style: TextStyle(color: subColor, fontSize: 13.5),
              ),
              const SizedBox(height: 18),

              // Карточка списка папок
              card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text('Папки с чатами', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    ListTile(
                      leading: Icon(Icons.drag_handle, color: subColor),
                      title: const Text('Все чаты', style: TextStyle(fontWeight: FontWeight.w600)),
                      trailing: tgService.selectedFolderId == 0 ? Icon(Icons.check, color: theme.primary, size: 18) : null,
                      onTap: () {
                        tgService.selectChatFolder(0);
                        Navigator.pop(context);
                      },
                    ),
                    ...folders.map((f) {
                      final int fId = f['id'] ?? 0;
                      final String title = f['title']?.toString() ?? 'Папка';
                      return ListTile(
                        leading: Icon(Icons.drag_handle, color: subColor),
                        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                          onPressed: () => tgService.deleteChatFolderById(fId),
                        ),
                        onTap: () {
                          tgService.selectChatFolder(fId);
                          Navigator.pop(context);
                        },
                      );
                    }),
                    const Divider(height: 1),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 13,
                        backgroundColor: theme.primary,
                        child: Icon(Icons.add, size: 18, color: theme.isDark ? Colors.black : Colors.white),
                      ),
                      title: Text('Создать новую папку', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                      onTap: _openCreateFolderDialog,
                    ),
                  ],
                ),
              ),

              // Блок «Теги для чатов»
              card(
                SwitchListTile(
                  activeColor: theme.primary,
                  title: const Text('Теги для чатов', style: TextStyle(fontWeight: FontWeight.w600)),
                  secondary: Icon(Icons.lock_outline, size: 18, color: subColor),
                  value: _folderTagsEnabled,
                  onChanged: (v) {
                    if (v) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Теги папок доступны с подпиской Telegram Premium')),
                      );
                    }
                    setState(() => _folderTagsEnabled = false);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Названия папок отображаются рядом с чатами только с Telegram Premium.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
