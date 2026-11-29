import '../../core/api_client.dart';

/// An address emailed about every new incident.
class NotificationRecipient {
  const NotificationRecipient({required this.id, required this.email, this.name, required this.active});

  final int id;
  final String email;
  final String? name;
  final bool active;

  factory NotificationRecipient.fromJson(Map<String, dynamic> j) => NotificationRecipient(
    id: j['id'] as int,
    email: j['email'] as String,
    name: j['name'] as String?,
    active: j['active'] as bool,
  );
}

class NotificationSettings {
  const NotificationSettings({required this.mailConfigured, required this.recipients});

  /// False while the server has no SMTP settings: nothing is sent then.
  final bool mailConfigured;
  final List<NotificationRecipient> recipients;
}

class NotificationsRepository {
  NotificationsRepository(this._api);

  final ApiClient _api;

  Future<NotificationSettings> load() async {
    final m = ((await _api.send((d) => d.get('/notification-recipients'))) as Map).cast<String, dynamic>();
    return NotificationSettings(
      mailConfigured: m['mail_configured'] as bool,
      recipients: [
        for (final r in m['recipients'] as List) NotificationRecipient.fromJson((r as Map).cast<String, dynamic>()),
      ],
    );
  }

  Future<NotificationRecipient> create({required String email, String? name}) async {
    final data = await _api.send((d) => d.post('/notification-recipients', data: {'email': email, 'name': name}));
    return NotificationRecipient.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<NotificationRecipient> update(int id, {String? email, String? name, bool? active}) async {
    final data = await _api.send(
      (d) => d.patch('/notification-recipients/$id', data: {'email': ?email, 'name': ?name, 'active': ?active}),
    );
    return NotificationRecipient.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<void> delete(int id) => _api.send((d) => d.delete('/notification-recipients/$id'));

  /// Sends the test message now; returns who got it.
  Future<List<String>> sendTest({String? email}) async {
    final data = await _api.send((d) => d.post('/notification-recipients/test', data: {'email': ?email}));
    return [for (final e in (data as Map)['sent_to'] as List) e as String];
  }
}
