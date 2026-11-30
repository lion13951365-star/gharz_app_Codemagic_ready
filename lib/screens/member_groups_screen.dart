import 'package:flutter/material.dart';
import '../data/app_database.dart';

class MemberGroupsScreen extends StatefulWidget {
  final int fundId;
  const MemberGroupsScreen({super.key, required this.fundId});
  @override State<MemberGroupsScreen> createState() => _MemberGroupsScreenState();
}
class _MemberGroupsScreenState extends State<MemberGroupsScreen> {
  int revision = 0;
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('گروه‌بندی اعضا')),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => editGroup(), icon: const Icon(Icons.add), label: const Text('گروه جدید')),
    body: FutureBuilder<List<dynamic>>(
      key: ValueKey(revision),
      future: load(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final groups = snapshot.data![0] as List<Map<String,Object?>>;
        final members = snapshot.data![1] as List<Map<String,Object?>>;
        return ListView(padding: const EdgeInsets.all(12), children: [
          Card(child: ListTile(leading: const Icon(Icons.person_outline), title: const Text('بدون گروه'), subtitle: Text(members.where((m) => m['group_id'] == null).length.toString() + ' عضو'))),
          ...groups.map((g) {
            final groupMembers = members.where((m) => m['group_id'] == g['id']).toList();
            return Card(child: ExpansionTile(
              leading: CircleAvatar(backgroundColor: Color(g['color'] as int), radius: 12),
              title: Text(g['name'] as String),
              subtitle: Text(groupMembers.length.toString() + ' عضو'),
              trailing: PopupMenuButton<String>(
                onSelected: (v) { if (v == 'rename') editGroup(id: g['id'] as int, name: g['name'] as String); if (v == 'delete') deleteGroup(g['id'] as int); },
                itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('تغییر نام')), PopupMenuItem(value: 'delete', child: Text('حذف گروه'))],
              ),
              children: [
                ...groupMembers.map((m) => ListTile(
                  dense: true,
                  title: Text(m['name'] as String),
                  trailing: IconButton(icon: const Icon(Icons.swap_horiz), tooltip: 'تغییر گروه', onPressed: () => assign(m, groups)),
                )),
                ListTile(leading: const Icon(Icons.person_add_alt_1), title: const Text('افزودن عضو به این گروه'), onTap: () => chooseMember(members, groups, g['id'] as int)),
              ],
            ));
          }),
          const SizedBox(height: 80)
        ]);
      },
    ),
  );

  Future<List<dynamic>> load() async => [await AppDatabase.instance.groups(widget.fundId), await AppDatabase.instance.members(widget.fundId, includeInactive: true)];

  Future<void> editGroup({int? id, String name = ''}) async {
    final c = TextEditingController(text: name);
    final ok = await showDialog<bool>(context: context, builder: (x) => AlertDialog(
      title: Text(id == null ? 'ایجاد گروه' : 'تغییر نام گروه'),
      content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'نام گروه')),
      actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('ذخیره'))],
    ));
    if (ok == true && c.text.trim().isNotEmpty) {
      if (id == null) { await AppDatabase.instance.addGroup(widget.fundId, c.text); }
      else { await AppDatabase.instance.renameGroup(id, c.text); }
      setState(() => revision++);
    }
    c.dispose();
  }

  Future<void> deleteGroup(int id) async {
    final ok = await showDialog<bool>(context: context, builder: (x) => AlertDialog(
      title: const Text('حذف گروه'),
      content: const Text('اعضای گروه حذف نمی‌شوند و به بخش بدون گروه منتقل می‌شوند.'),
      actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('حذف'))],
    ));
    if (ok == true) { await AppDatabase.instance.deleteGroup(id); setState(() => revision++); }
  }

  Future<void> assign(Map<String,Object?> member, List<Map<String,Object?>> groups) async {
    int? chosen = member['group_id'] as int?;
    final ok = await showDialog<bool>(context: context, builder: (x) => StatefulBuilder(builder: (x, ss) => AlertDialog(
      title: Text('گروه عضو: ' + (member['name'] as String)),
      content: DropdownButtonFormField<int?>(
        value: chosen,
        items: [const DropdownMenuItem<int?>(value: null, child: Text('بدون گروه')), ...groups.map((g) => DropdownMenuItem<int?>(value: g['id'] as int, child: Text(g['name'] as String)))],
        onChanged: (v) => ss(() => chosen = v),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('ذخیره'))],
    )));
    if (ok == true) { await AppDatabase.instance.updateMemberGroup(member['id'] as int, chosen); setState(() => revision++); }
  }

  Future<void> chooseMember(List<Map<String,Object?>> members, List<Map<String,Object?>> groups, int groupId) async {
    final available = members.where((m) => m['group_id'] != groupId).toList();
    int? chosen;
    final ok = await showDialog<bool>(context: context, builder: (x) => StatefulBuilder(builder: (x, ss) => AlertDialog(
      title: const Text('انتخاب عضو'),
      content: DropdownButtonFormField<int?>(
        value: chosen,
        isExpanded: true,
        items: available.map((m) => DropdownMenuItem<int?>(value: m['id'] as int, child: Text(m['name'] as String))).toList(),
        onChanged: (v) => ss(() => chosen = v),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('انصراف')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('انتقال'))],
    )));
    if (ok == true && chosen != null) { await AppDatabase.instance.updateMemberGroup(chosen!, groupId); setState(() => revision++); }
  }
}
