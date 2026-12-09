import 'package:flutter/material.dart';
import 'main.dart';
import 'growth.dart';

/// Parent: manage the family's rewards and hand them out (deducts points).
class RewardsAdmin extends StatelessWidget {
  const RewardsAdmin({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الجوائز')),
        body: AsyncBox<List>(
            load: () async => [await sb().from('rewards').select().order('cost'), await sb().from('children').select('id,name,fuel').order('name')],
            builder: (c, d, reload) {
              final rewards = d[0] as List, kids = d[1] as List;
              return Scaffold(
                backgroundColor: Colors.transparent,
                floatingActionButton: FloatingActionButton.extended(
                    icon: const Icon(Icons.add),
                    label: const Text('جائزة'),
                    onPressed: () async {
                      final t = TextEditingController(), p = TextEditingController(text: '50');
                      final ok = await showDialog<bool>(context: c, builder: (x) => AlertDialog(title: const Text('جائزة جديدة'), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: t, decoration: const InputDecoration(labelText: 'الجائزة')), TextField(controller: p, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالنقاط'))]), actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('حفظ'))]));
                      if (ok != true || t.text.trim().isEmpty) return;
                      try {
                        final fam = (await sb().from('families').select('id').limit(1)) as List;
                        await sb().from('rewards').insert({'family_id': fam.first['id'], 'title': t.text.trim(), 'cost': int.tryParse(p.text) ?? 50});
                        reload();
                      } catch (e) { if (c.mounted) toast(c, '$e'); }
                    }),
                body: rewards.isEmpty
                    ? const Center(child: Text('أضف أول جائزة، مثلاً «خروجة» أو «لعبة».'))
                    : ListView(children: [
                        for (final r in rewards)
                          ListTile(
                            leading: const Icon(Icons.card_giftcard),
                            title: Text(r['title']),
                            subtitle: Text('${r['cost']} نقطة'),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              PopupMenuButton<String>(tooltip: 'تسليم لطفل', icon: const Icon(Icons.redeem), onSelected: (cid) async { try { await sb().rpc('give_reward', params: {'cid': cid, 'rid': r['id']}); if (c.mounted) toast(c, 'اتسلمت وخصمنا النقاط'); reload(); } catch (e) { if (c.mounted) toast(c, '$e'); } }, itemBuilder: (_) => [for (final k in kids) PopupMenuItem(value: k['id'] as String, child: Text('${k['name']} (${k['fuel']} نقطة)'))]),
                              IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline), onPressed: () async { await sb().from('rewards').delete().eq('id', r['id']); reload(); }),
                            ]),
                          ),
                      ]),
              );
            }),
      );
}
