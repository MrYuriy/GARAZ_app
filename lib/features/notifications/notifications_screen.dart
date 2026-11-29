import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/providers.dart';
import 'notifications_repository.dart';

/// Powiadomienia e-mail: who gets an email when an incident is reported.
/// Administrators only.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  NotificationSettings? _settings;
  bool _loading = false;
  String? _error;

  NotificationsRepository get _repo => ref.read(notificationsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await _repo.load();
      if (mounted) setState(() => _settings = s);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) _say(e.toString());
    }
  }

  Future<void> _edit([NotificationRecipient? r]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RecipientDialog(recipient: r),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(NotificationRecipient r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Usunąć adresata?')),
        content: Text(r.email),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Anuluj'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Usuń'))),
        ],
      ),
    );
    if (ok == true) await _run(() => _repo.delete(r.id));
  }

  Future<void> _test([NotificationRecipient? r]) async {
    try {
      final sent = await _repo.sendTest(email: r?.email);
      if (mounted) _say(tr('Wiadomość testowa wysłana: {emails}', {'emails': sent.join(', ')}));
    } catch (e) {
      if (mounted) _say(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    final theme = Theme.of(context);
    final items = s?.recipients ?? const <NotificationRecipient>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Powiadomienia e-mail')),
        actions: [
          IconButton(
            tooltip: tr('Wyślij test do wszystkich aktywnych'),
            onPressed: s == null || !s.mailConfigured || !items.any((r) => r.active) ? null : _test,
            icon: const Icon(Icons.outgoing_mail),
          ),
          IconButton(tooltip: tr('Odśwież'), onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr('Dodaj adresata')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          if (_loading) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              tr(
                'Po każdym nowym zgłoszeniu (awaria, uszkodzenie, kolizja) aktywni adresaci dostają e-mail ze szczegółami i linkiem do zgłoszenia.',
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (s != null && !s.mailConfigured)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: Icon(Icons.warning_amber, color: theme.colorScheme.onErrorContainer),
                title: Text(
                  tr('Serwer nie ma ustawień poczty (SMTP) — wiadomości nie są wysyłane.'),
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (s != null && items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr('Brak adresatów. Dodaj pierwszy adres e-mail.'), textAlign: TextAlign.center),
            ),
          for (final r in items) ...[
            ListTile(
              leading: Icon(r.active ? Icons.mark_email_read_outlined : Icons.notifications_off_outlined),
              title: Text(r.email, style: r.active ? null : TextStyle(color: theme.disabledColor)),
              subtitle: Text([?r.name, if (!r.active) tr('wstrzymany')].join(' · ')),
              onTap: () => _edit(r),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: r.active,
                    onChanged: (v) => _run(() => _repo.update(r.id, active: v)),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) => switch (v) {
                      'test' => _test(r),
                      'edit' => _edit(r),
                      _ => _delete(r),
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'test',
                        enabled: s?.mailConfigured ?? false,
                        child: Text(tr('Wyślij wiadomość testową')),
                      ),
                      PopupMenuItem(value: 'edit', child: Text(tr('Edytuj'))),
                      PopupMenuItem(value: 'delete', child: Text(tr('Usuń'))),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _RecipientDialog extends ConsumerStatefulWidget {
  const _RecipientDialog({this.recipient});

  final NotificationRecipient? recipient;

  @override
  ConsumerState<_RecipientDialog> createState() => _RecipientDialogState();
}

class _RecipientDialogState extends ConsumerState<_RecipientDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.recipient?.email);
  late final _name = TextEditingController(text: widget.recipient?.name);
  bool _busy = false;
  String? _error;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(notificationsRepositoryProvider);
    final email = _email.text.trim(), name = _name.text.trim();
    try {
      final r = widget.recipient;
      if (r == null) {
        await repo.create(email: email, name: name.isEmpty ? null : name);
      } else {
        await repo.update(r.id, email: email == r.email ? null : email, name: name);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.recipient == null ? tr('Nowy adresat') : tr('Edytuj adresata')),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(labelText: tr('Adres e-mail')),
                validator: (v) => _emailPattern.hasMatch(v?.trim() ?? '') ? null : tr('Podaj poprawny adres e-mail'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _name,
                decoration: InputDecoration(labelText: tr('Opis (opcjonalnie)'), hintText: tr('np. Kierownik zmiany')),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(tr('Anuluj'))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Zapisz'))),
      ],
    );
  }
}
