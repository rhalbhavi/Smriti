import 'package:flutter/material.dart';

class _Contact {
  const _Contact(
      {required this.name,
      required this.relationship,
      this.phone = '',
      this.birthday});
  final String name;
  final String relationship;
  final String phone;
  final DateTime? birthday;
}

class MyContactsScreen extends StatefulWidget {
  const MyContactsScreen({super.key});
  @override
  State<MyContactsScreen> createState() => _MyContactsScreenState();
}

class _MyContactsScreenState extends State<MyContactsScreen>
    with SingleTickerProviderStateMixin {
  final List<_Contact> _contacts = [];
  String _search = '';
  late final TabController _tabs = TabController(length: 2, vsync: this);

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
        .where((item) => '${item.name} ${item.relationship}'
            .toLowerCase()
            .contains(_search.toLowerCase()))
        .toList();
    final birthdays = _contacts.where((item) => item.birthday != null).toList()
      ..sort(
          (a, b) => _daysUntil(a.birthday!).compareTo(_daysUntil(b.birthday!)));
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(children: [
            Expanded(
                child: Text('My Contacts',
                    style: Theme.of(context).textTheme.headlineMedium)),
            if (_tabs.index == 0)
              FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add contact')),
          ])),
      TabBar(
          controller: _tabs,
          tabs: const [Tab(text: 'Contacts'), Tab(text: 'Birthdays')]),
      Expanded(
          child: TabBarView(controller: _tabs, children: [
        _contactsList(visible),
        _birthdayList(birthdays),
      ])),
    ]);
  }

  Widget _contactsList(List<_Contact> visible) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        TextField(
            decoration: const InputDecoration(
                labelText: 'Search contacts',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder()),
            onChanged: (value) => setState(() => _search = value)),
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
                        Text('People who matter to you',
                            style: TextStyle(
                                fontSize: 21, fontWeight: FontWeight.w700)),
                        SizedBox(height: 8),
                        Text(
                            'Add people you trust. Smriti will only use contact details you choose to provide.')
                      ])))
        else if (visible.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No contacts match that search.'))
        else
          ...visible.map((contact) => Card(
              child: ListTile(
                  leading:
                      const CircleAvatar(child: Icon(Icons.person_outline)),
                  title: Text(contact.name),
                  subtitle: Text(contact.phone.isEmpty
                      ? _subtitle(contact)
                      : '${contact.relationship} · ${contact.phone}'),
                  trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') _edit(contact);
                        if (action == 'delete') _delete(contact);
                      },
                      itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Delete'))
                          ])))),
        const SizedBox(height: 8),
        const Text(
            'Contacts are kept for this session until secure account storage is connected.'),
      ]);

  Widget _birthdayList(List<_Contact> birthdays) => birthdays.isEmpty
      ? const Center(
          child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'No birthdays saved yet. Add a birthday to a contact to see it here.',
                  textAlign: TextAlign.center)))
      : ListView(padding: const EdgeInsets.all(20), children: [
          for (final person in birthdays)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.cake_outlined),
                    title: Text(person.name),
                    subtitle: Text(
                        '${_birthdayLabel(person.birthday!)} · ${person.relationship}'),
                    trailing: Text(_daysUntil(person.birthday!) == 0
                        ? 'Today'
                        : 'In ${_daysUntil(person.birthday!)} days')))
        ]);

  String _subtitle(_Contact contact) => contact.birthday == null
      ? contact.relationship
      : '${contact.relationship} · Birthday ${_birthdayLabel(contact.birthday!)}';

  int _daysUntil(DateTime date) {
    final now = DateTime.now();
    var next = DateTime(now.year, date.month, date.day);
    if (next.isBefore(DateTime(now.year, now.month, now.day))) {
      next = DateTime(now.year + 1, date.month, date.day);
    }
    return next.difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  String _birthdayLabel(DateTime date) => '${date.day}/${date.month}';

  Future<void> _edit([_Contact? existing]) async {
    final result = await showDialog<
            ({String name, String relation, String phone, DateTime? birthday})>(
        context: context,
        builder: (context) => _ContactDialog(contact: existing));
    if (result != null && result.name.trim().isNotEmpty && mounted) {
      setState(() {
        final contact = _Contact(
            name: result.name.trim(),
            relationship: result.relation.trim(),
            phone: result.phone.trim(),
            birthday: result.birthday);
        if (existing == null) {
          _contacts.add(contact);
        } else {
          final index = _contacts.indexOf(existing);
          _contacts[index] = contact;
        }
      });
    }
  }

  Future<void> _delete(_Contact contact) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Delete contact?'),
                content: Text('Remove ${contact.name} from this session?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'))
                ]));
    if (yes == true) setState(() => _contacts.remove(contact));
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({this.contact});
  final _Contact? contact;

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  late final TextEditingController name;
  late final TextEditingController relation;
  late final TextEditingController phone;
  DateTime? birthday;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.contact?.name ?? '');
    relation = TextEditingController(text: widget.contact?.relationship ?? '');
    phone = TextEditingController(text: widget.contact?.phone ?? '');
    birthday = widget.contact?.birthday;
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
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: name,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Name')),
                TextField(
                    controller: relation,
                    decoration: const InputDecoration(
                        labelText: 'Relationship (optional)')),
                TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Phone (optional)')),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cake_outlined),
                  title: Text(birthday == null
                      ? 'Add birthday (optional)'
                      : 'Birthday: ${birthday!.day}/${birthday!.month}'),
                  onTap: () async {
                    final picked = await showDatePicker(
                        context: context,
                        initialDate: birthday ?? DateTime(2000, 1, 1),
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2100),
                        helpText: 'Choose birthday');
                    if (picked != null) setState(() => birthday = picked);
                  },
                )
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(context, (
                      name: name.text,
                      relation: relation.text,
                      phone: phone.text,
                      birthday: birthday
                    )),
                child: const Text('Save'))
          ]);
}
