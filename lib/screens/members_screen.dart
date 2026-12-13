import 'package:flutter/material.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';
import 'member_detail_screen.dart';
import 'member_groups_screen.dart';

class MembersScreen extends StatefulWidget {
  final int fundId;
  final String currency;
  final VoidCallback onChanged;
  const MembersScreen({super.key, required this.fundId, required this.currency, required this.onChanged});
  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  int revision = 0;
  late Future<List<dynamic>> dataFuture;

  @override
  void initState() {
    super.initState();
    dataFuture = load();
  }
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<List<dynamic>> load() async {
    final groups=await AppDatabase.instance.groups(widget.fundId);
    final members=await AppDatabase.instance.members(widget.fundId,includeInactive:true);
    final db=await AppDatabase.instance.database;
    final current=await db.rawQuery('SELECT member_id,COALESCE(SUM(principal),0) total FROM loans WHERE fund_id=? GROUP BY member_id',[widget.fundId]);
    final legacy=await db.rawQuery('SELECT member_id,COALESCE(SUM(COALESCE(principal,0)),0) total FROM legacy_loan_records WHERE fund_id=? AND member_id IS NOT NULL GROUP BY member_id',[widget.fundId]);
    final totals=<int,int>{};
    for(final row in [...current,...legacy]){
      final id=(row['member_id'] as num).toInt();
      totals[id]=(totals[id]??0)+(row['total'] as num).toInt();
    }
    return [groups,members,totals];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: FloatingActionButton.extended(
      onPressed: add,
      label: const Text('عضو جدید'),
      icon: const Icon(Icons.person_add),
    ),
    body: FutureBuilder<List<dynamic>>(
      future: dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('خطا در دریافت اعضا: ${snapshot.error}'));
        }
        final groups = snapshot.data![0] as List<Map<String, Object?>>;
        final allMembers = snapshot.data![1] as List<Map<String, Object?>>;
        final loanTotals = snapshot.data![2] as Map<int,int>;
        final query = search.text.trim();
        final members = allMembers.where((m) =>
          (m['exit_status'] as num?)?.toInt()!=1 &&
          ((m['name'] as String).contains(query) ||
          (m['phone'] as String).contains(query))
        ).toList();
        final exitedMembers = allMembers.where((m) =>
          (m['exit_status'] as num?)?.toInt()==1 &&
          ((m['name'] as String).contains(query) ||
          (m['phone'] as String).contains(query))
        ).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: TextField(
                controller: search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'جستجوی نام یا تلفن',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() => revision++),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text('اعضا: ${faDigits('${members.length}')} نفر', style: const TextStyle(fontWeight: FontWeight.bold))),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => MemberGroupsScreen(fundId: widget.fundId)));
                      if (mounted) {
                        setState(() { dataFuture = load(); revision++; });
                        widget.onChanged();
                      }
                    },
                    icon: const Icon(Icons.category_outlined, size: 18),
                    label: const Text('مدیریت گروه‌ها'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: members.isEmpty
                ? const Center(child: Text('عضوی با این مشخصات پیدا نشد.'))
                : ListView(
                    key: const PageStorageKey<String>('members-screen-list'),
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 90),
                    children: [
                      ...groups.map((group) {
                        final groupMembers = members.where((m) => m['group_id'] == group['id']).toList();
                        if (query.isNotEmpty && groupMembers.isEmpty) return const SizedBox.shrink();
                        final color = Color((group['color'] as int?) ?? 0xFF147D72);
                        return Card(
                          child: ExpansionTile(
                            key: PageStorageKey<String>('members-group-${group['id']}'),
                            initiallyExpanded: false,
                            leading: CircleAvatar(
                              radius: 13,
                              backgroundColor: color.withOpacity(0.16),
                              child: Icon(Icons.groups_2_outlined, color: color, size: 17),
                            ),
                            title: Text(group['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${faDigits('${groupMembers.length}')} عضو'),
                            children: groupMembers.map((member) => memberTile(member,loanTotals)).toList(),
                          ),
                        );
                      }),
                      Builder(builder: (context) {
                        final ungrouped = members.where((m) => m['group_id'] == null).toList();
                        if (ungrouped.isEmpty) return const SizedBox.shrink();
                        return Card(
                          child: ExpansionTile(
                            key: const PageStorageKey<String>('members-ungrouped'),
                            initiallyExpanded: false,
                            leading: const CircleAvatar(radius: 13, child: Icon(Icons.person_outline, size: 17)),
                            title: const Text('بدون گروه', style: TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${ungrouped.length} عضو'),
                            children: ungrouped.map((member) => memberTile(member,loanTotals)).toList(),
                          ),
                        );
                      }),
                      if(exitedMembers.isNotEmpty) Card(
                        child: ExpansionTile(
                          key: const PageStorageKey<String>('members-exited'),
                          initiallyExpanded: false,
                          leading: const CircleAvatar(radius:13,child:Icon(Icons.person_off_outlined,size:17)),
                          title: const Text('اعضای انصرافی',style:TextStyle(fontWeight:FontWeight.bold)),
                          subtitle: Text('${faDigits(exitedMembers.length.toString())} نفر • سوابق وام و استرداد محفوظ است'),
                          children: exitedMembers.map((member)=>memberTile(member,loanTotals)).toList(),
                        ),
                      ),
                    ],
                  ),
            ),
          ],
        );
      },
    ),
  );

  Widget memberTile(Map<String, Object?> member,Map<int,int> loanTotals) {
    final leader = member['is_group_leader'] == 1;
    final active = member['active'] == 1;
    final color = leader ? Colors.amber.shade800 : active ? Colors.teal : Colors.grey;
    return ListTile(
    dense: true,
    leading: CircleAvatar(radius: 17, backgroundColor: color.withOpacity(0.14), child: Icon(leader ? Icons.workspace_premium : Icons.person, size: 18, color: color)),
    title: Row(children:[Expanded(child:Text(member['name'] as String,style:TextStyle(fontWeight:leader?FontWeight.bold:FontWeight.normal))),if(leader)Container(padding:const EdgeInsets.symmetric(horizontal:7,vertical:3),decoration:BoxDecoration(color:Colors.amber.withOpacity(0.15),borderRadius:BorderRadius.circular(8)),child:const Text('سرگروه',style:TextStyle(fontSize:10,color:Colors.brown,fontWeight:FontWeight.bold)))]),
    subtitle: Text(
      [
        (member['phone'] as String).isEmpty
          ? ((member['exit_status'] as num?)?.toInt()==1 ? 'انصرافی' : active ? 'فعال' : 'غیرفعال')
          : '${member['phone']} • ${(member['exit_status'] as num?)?.toInt()==1 ? 'انصرافی' : active ? 'فعال' : 'غیرفعال'}',
        'مجموع وام‌ها: ${money(loanTotals[(member['id'] as num).toInt()]??0,widget.currency)}',
      ].join('  |  '),
      style:TextStyle(color:active?null:Colors.grey),
    ),
    trailing: Text(member['code'] as String, style: const TextStyle(fontSize: 10, color: Colors.grey)),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MemberDetailScreen(
        fundId: widget.fundId,
        memberId: member['id'] as int,
        currency: widget.currency,
      )),
    ).then((_) {
      if (mounted) setState(() { dataFuture = load(); revision++; });
      widget.onChanged();
    }),
  );
  }

  Future<void> add() async {
    final n = TextEditingController();
    final p = TextEditingController();
    final note = TextEditingController();
    final groups = await AppDatabase.instance.groups(widget.fundId);
    int? selectedGroupId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('افزودن عضو'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: n, decoration: const InputDecoration(labelText: 'نام و نام خانوادگی')),
              TextField(controller: p, decoration: const InputDecoration(labelText: 'شماره تماس اختیاری')),
              TextField(controller: note, decoration: const InputDecoration(labelText: 'توضیحات')),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: -1,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'گروه عضو'),
                items: [
                  const DropdownMenuItem<int>(value: -1, child: Text('بدون گروه')),
                  ...groups.map((group) => DropdownMenuItem<int>(
                    value: (group['id'] as num).toInt(),
                    child: Text(group['name'] as String),
                  )),
                ],
                onChanged: (value) {
                  selectedGroupId = value == null || value == -1 ? null : value;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ثبت')),
        ],
      ),
    );
    if (ok == true && n.text.trim().isNotEmpty) {
      final memberId = await AppDatabase.instance.addMember(widget.fundId, n.text, p.text, note.text);
      if (selectedGroupId != null) {
        await AppDatabase.instance.updateMemberGroup(memberId, selectedGroupId);
      }
      if (mounted) setState(() { dataFuture = load(); revision++; });
      widget.onChanged();
    }
    n.dispose();
    p.dispose();
    note.dispose();
  }
}
