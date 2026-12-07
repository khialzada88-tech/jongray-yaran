import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/members_repository.dart';
import 'member_form.dart';
import 'member_profile.dart';

class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});
  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  List<Member> _all = [];
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await MemberRepo.all();
    if (mounted) setState(() => _all = l);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    final q = _q.toLowerCase();
    final list = _all
        .where((m) => m.nameEn.toLowerCase().contains(q) ||
            m.nameUr.contains(_q) || m.phone.contains(_q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(t('members'))),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.gold,
        onPressed: () async {
          final ok = await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => const MemberForm()));
          if (ok == true) _load();
        },
        child: const Icon(Icons.person_add, color: Colors.white),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search), hintText: t('search'),
                border: const OutlineInputBorder()),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(t('no_members')))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final m = list[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                        enabled: m.isActive,
                        leading: CircleAvatar(
                          backgroundColor: m.isActive ? AppColors.darkGreen : Colors.grey,
                          child: Text(m.nameEn[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white)),
                        ),
                        title: Text(m.displayName(lang)),
                        subtitle: Text('${m.phone}  •  Rs. ${m.monthlyAmount}'),
                        trailing: m.isActive ? null : Text(t('inactive')),
                        onTap: () async {
                          final ch = await Navigator.push<bool>(context,
                              MaterialPageRoute(builder: (_) => MemberProfile(member: m)));
                          if (ch == true) _load();
                        },
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
