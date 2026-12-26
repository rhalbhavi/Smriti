import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models/gentle_recall.dart';
import '../../core/localization/app_strings.dart';
import '../../core/models/everyday_records.dart';
import '../../core/services/gentle_recall_service.dart';
import '../../core/services/photo_library_repository.dart';
import '../../shared/widgets/gentle_recall_card.dart';

class MyContactsScreen extends StatefulWidget {
  const MyContactsScreen({
    super.key,
    this.contacts,
    this.onContactsChanged,
    this.recallService,
    this.recallStories = const [],
    this.recallSuggestionsEnabled = true,
    this.onRecallStorySaved,
    this.onOpenChatWithContext,
    this.contributor,
  });

  final List<ContactRecord>? contacts;
  final ValueChanged<List<ContactRecord>>? onContactsChanged;
  final GentleRecallService? recallService;
  final List<RecallStory> recallStories;
  final bool recallSuggestionsEnabled;
  final ValueChanged<RecallStory>? onRecallStorySaved;
  final ValueChanged<GentleRecallContext>? onOpenChatWithContext;
  final String? contributor;

  @override
  State<MyContactsScreen> createState() => _MyContactsScreenState();
}

class _MyContactsScreenState extends State<MyContactsScreen>
    with SingleTickerProviderStateMixin {
  late final GentleRecallService _recallService =
      widget.recallService ?? GentleRecallService();
  final List<ContactRecord> _localContacts = [];
  final PhotoLibraryRepository _photoRepository = PhotoLibraryRepository();
  final Map<String, Future<Uint8List?>> _contactImages = {};
  String _search = '';
  late final TabController _tabs = TabController(length: 2, vsync: this);

  List<ContactRecord> get _contacts => widget.contacts ?? _localContacts;

  void _mutateContacts(void Function(List<ContactRecord> list) edit) {
    if (widget.contacts != null && widget.onContactsChanged != null) {
      final copy = [...widget.contacts!];
      edit(copy);
      widget.onContactsChanged!(copy);
    } else {
      setState(() => edit(_localContacts));
    }
  }

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _contacts
        .where(
          (item) => '${item.name} ${item.relationship}'.toLowerCase().contains(
            _search.toLowerCase(),
          ),
        )
        .toList();
    final birthdays = _contacts.where((item) => item.birthday != null).toList()
      ..sort(
        (a, b) => _daysUntil(a.birthday!).compareTo(_daysUntil(b.birthday!)),
      );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  AppStrings.of(context).get('contacts'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          labelStyle: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w500,
          ),
          tabs: const [
            Tab(text: 'Contacts'),
            Tab(text: 'Birthdays'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_contactsList(visible), _birthdayList(birthdays)],
          ),
        ),
      ],
    );
  }

  Widget _contactsList(List<ContactRecord> visible) => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
    children: [
      TextField(
        decoration: const InputDecoration(
          labelText: 'Search contacts',
          prefixIcon: Icon(Icons.search),
          border: OutlineInputBorder(),
        ),
        onChanged: (value) => setState(() => _search = value),
      ),
      const SizedBox(height: 16),
      if (_contacts.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.people_outline, size: 42),
                SizedBox(height: 12),
                Text(
                  'People who matter to you',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text('Your saved contacts will appear here.'),
              ],
            ),
          ),
        )
      else if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('No contacts match that search.'),
        )
      else
        ...visible.map(
          (contact) => Card(
            child: ListTile(
              leading: _contactAvatar(contact),
              title: Text(contact.name),
              subtitle: Text(
                contact.phone.isEmpty
                    ? _subtitle(contact)
                    : '${_relationLabel(contact)}${_relationLabel(contact).isEmpty ? '' : ' · '}${contact.phone}',
              ),
              onTap: () => _showContactProfile(contact),
              trailing: PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'edit') _edit(contact);
                  if (action == 'delete') _delete(contact);
                  if (action == 'restore') _restorePhoto(contact);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  if (contact.previousPhotoAssetId != null)
                    const PopupMenuItem(
                      value: 'restore',
                      child: Text('Restore previous photo'),
                    ),
                ],
              ),
            ),
          ),
        ),
      const SizedBox(height: 8),
      const Text(
        'Contacts and photos you choose for them stay in your private Smara account.',
      ),
    ],
  );

  Widget _contactAvatar(ContactRecord contact) {
    final id = contact.photoAssetId;
    if (id == null) {
      return const CircleAvatar(child: Icon(Icons.person_outline));
    }
    final future = _contactImages.putIfAbsent(id, () async {
      final snapshot = await _photoRepository.load();
      final photo = snapshot.photos.where((item) => item.id == id).firstOrNull;
      return photo == null ? null : _photoRepository.readBytes(photo);
    });
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snapshot) => snapshot.data == null
          ? const CircleAvatar(child: Icon(Icons.person_outline))
          : CircleAvatar(backgroundImage: MemoryImage(snapshot.data!)),
    );
  }

  void _restorePhoto(ContactRecord contact) {
    final previous = contact.previousPhotoAssetId;
    if (previous == null) return;
    _mutateContacts((items) {
      final index = items.indexWhere((item) => item.id == contact.id);
      if (index < 0) return;
      items[index] = contact.copyWith(
        photoAssetId: previous,
        previousPhotoAssetId: contact.photoAssetId,
        photoSource: 'Restored previous contact photo',
      );
    });
  }

  Widget _birthdayList(List<ContactRecord> birthdays) => birthdays.isEmpty
      ? const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Birthdays saved in your contacts will appear here.',
              textAlign: TextAlign.center,
            ),
          ),
        )
      : ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          children: [
            for (final person in birthdays)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cake_outlined),
                  title: Text(person.name),
                  subtitle: Text(
                    '${_birthdayLabel(person.birthday!)}${_relationLabel(person).isEmpty ? '' : ' · ${_relationLabel(person)}'}',
                  ),
                  trailing: Text(
                    _daysUntil(person.birthday!) == 0
                        ? 'Today'
                        : 'In ${_daysUntil(person.birthday!)} days',
                  ),
                ),
              ),
          ],
        );

  String _relationLabel(ContactRecord contact) {
    final rel = contact.relationship.trim();
    if (rel.isEmpty || !contact.relationshipConfirmed) return '';
    return rel;
  }

  String _subtitle(ContactRecord contact) {
    final rel = _relationLabel(contact);
    if (contact.birthday == null) return rel;
    return rel.isEmpty
        ? 'Birthday ${_birthdayLabel(contact.birthday!)}'
        : '$rel · Birthday ${_birthdayLabel(contact.birthday!)}';
  }

  int _daysUntil(DateTime date) {
    final now = DateTime.now();
    var next = DateTime(now.year, date.month, date.day);
    if (next.isBefore(DateTime(now.year, now.month, now.day))) {
      next = DateTime(now.year + 1, date.month, date.day);
    }
    return next.difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  String _birthdayLabel(DateTime date) => '${date.day}/${date.month}';

  Future<void> _showContactProfile(ContactRecord contact) async {
    final sharedStories = widget.recallStories
        .where(
          (story) =>
              story.contextType == RecallContextType.contact &&
              story.contentId == contact.name,
        )
        .toList();
    final details = <String, String>{'Name': contact.name};
    if (contact.relationshipConfirmed &&
        contact.relationship.trim().isNotEmpty) {
      details['Relationship'] = contact.relationship.trim();
    }
    if (contact.birthday != null) {
      details['Birthday'] = _birthdayLabel(contact.birthday!);
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(contact.name),
        content: SizedBox(
          width: 520,
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: ListView(
            children: [
              if (contact.phone.trim().isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_outlined),
                  title: const Text('Phone'),
                  subtitle: Text(contact.phone),
                ),
              Text(
                'Shared Memories',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (sharedStories.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Stories shared about this person will appear here.',
                  ),
                )
              else
                for (final story in sharedStories)
                  Card(
                    child: ListTile(
                      title: Text(story.title),
                      subtitle: Text(story.text),
                    ),
                  ),
              if (widget.recallSuggestionsEnabled)
                GentleRecallCard(
                  contextData: GentleRecallContext(
                    type: RecallContextType.contact,
                    subject: contact.name,
                    contentId: contact.name,
                    confirmedDetails: details,
                    savedStories: sharedStories,
                    languageCode: Localizations.localeOf(context).languageCode,
                  ),
                  service: _recallService,
                  contributor: widget.contributor,
                  onStorySaved: widget.onRecallStorySaved,
                  onOpenChat: widget.onOpenChatWithContext,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(ContactRecord existing) async {
    final result =
        await showDialog<
          ({
            String name,
            String relation,
            bool confirmed,
            String phone,
            DateTime? birthday,
          })
        >(
          context: context,
          builder: (context) => _ContactDialog(contact: existing),
        );
    if (result != null && result.name.trim().isNotEmpty && mounted) {
      _mutateContacts((list) {
        final rel = result.relation.trim();
        final contact = ContactRecord(
          id: existing.id,
          name: result.name.trim(),
          relationship: rel,
          relationshipConfirmed: rel.isNotEmpty && result.confirmed,
          phone: result.phone.trim(),
          birthday: result.birthday,
          updatedAt: existing.updatedAt,
          photoAssetId: existing.photoAssetId,
          photoSource: existing.photoSource,
          previousPhotoAssetId: existing.previousPhotoAssetId,
        );
        final index = list.indexOf(existing);
        if (index >= 0) list[index] = contact;
      });
    }
  }

  Future<void> _delete(ContactRecord contact) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('Remove ${contact.name} from this session?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) _mutateContacts((list) => list.remove(contact));
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({required this.contact});
  final ContactRecord contact;

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  late final TextEditingController name;
  late final TextEditingController relation;
  late final TextEditingController phone;
  bool confirmed = true;
  DateTime? birthday;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.contact.name);
    relation = TextEditingController(text: widget.contact.relationship);
    phone = TextEditingController(text: widget.contact.phone);
    confirmed = widget.contact.relationshipConfirmed;
    birthday = widget.contact.birthday;
  }

  @override
  void dispose() {
    name.dispose();
    relation.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Contact details'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: relation,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Relationship (optional)',
              ),
            ),
            if (relation.text.trim().isNotEmpty)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: confirmed,
                onChanged: (value) =>
                    setState(() => confirmed = value ?? false),
                title: const Text('Confirm relationship'),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cake_outlined),
              title: Text(
                birthday == null
                    ? 'Add birthday (optional)'
                    : 'Birthday: ${birthday!.day}/${birthday!.month}',
              ),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: birthday ?? DateTime(2000, 1, 1),
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                  helpText: 'Choose birthday',
                );
                if (picked != null) setState(() => birthday = picked);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (
          name: name.text,
          relation: relation.text,
          confirmed: confirmed,
          phone: phone.text,
          birthday: birthday,
        )),
        child: const Text('Save'),
      ),
    ],
  );
}
