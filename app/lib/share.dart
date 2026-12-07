import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'main.dart';
import 'videos.dart';

final navKey = GlobalKey<NavigatorState>();
String? _lastHandled;

/// Listens for YouTube links shared into the app (Android share sheet) or opened through the PWA share target.
void initShare() {
  if (kIsWeb) {
    final q = Uri.base.queryParameters;
    final t = [q['url'], q['text'], q['title']].whereType<String>().join(' ');
    if (t.contains('youtu')) Future.delayed(const Duration(seconds: 2), () => handleShared(t));
    return;
  }
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    ReceiveSharingIntent.instance.getInitialMedia().then((l) {
      for (final f in l) { Future.delayed(const Duration(seconds: 2), () => handleShared(f.path)); }
      ReceiveSharingIntent.instance.reset();
    });
    ReceiveSharingIntent.instance.getMediaStream().listen((l) {
      for (final f in l) { handleShared(f.path); }
    });
  } catch (e) {
    debugPrint('share init: $e');
  }
}

Future<void> handleShared(String text) async {
  final ctx = navKey.currentContext;
  if (ctx == null || text == _lastHandled) return;
  final m = RegExp(r'https?://\S+').firstMatch(text);
  final id = ytId(m?.group(0) ?? text);
  if (id == null) return;
  _lastHandled = text;
  try {
    final kids = await sb().from('children').select('id,name,video_minutes');
    if (!ctx.mounted) return;
    if (sb().auth.currentUser == null || (kids as List).isEmpty) { toast(ctx, 'سجّل دخول كولي أمر الأول عشان تضيف الفيديو'); return; }
    final isParent = ((await sb().from('family_members').select('id').limit(1)) as List).isNotEmpty;
    if (!ctx.mounted) return;
    if (!isParent) return;
    final chk = await checkEmbeddable(id);
    if (!ctx.mounted) return;
    if (chk.$1 == false) { toast(ctx, 'الفيديو ده مش متاح أو صاحبه مانع تشغيله جوه التطبيق'); return; }
    final title = TextEditingController(text: chk.$2 ?? 'فيديو');
    String? cid = kids.length == 1 ? kids.first['id'] as String : null;
    int mins = -1;
    final ok = await showDialog<bool>(context: ctx, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: const Text('إضافة فيديو للمعتمدين'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Image.network('https://img.youtube.com/vi/$id/mqdefault.jpg', errorBuilder: (_, __, ___) => const SizedBox()),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم الفيديو')),
        DropdownButton<String>(value: cid, isExpanded: true, hint: const Text('اختار الطفل'), items: [for (final k in kids) DropdownMenuItem(value: k['id'] as String, child: Text(k['name']))], onChanged: (v) => set(() => cid = v)),
        DropdownButton<int>(value: mins, isExpanded: true, items: const [
          DropdownMenuItem(value: -1, child: Text('وقت المشاهدة اليومي: زي ما هو')),
          DropdownMenuItem(value: 15, child: Text('15 دقيقة يومياً')),
          DropdownMenuItem(value: 30, child: Text('30 دقيقة يومياً')),
          DropdownMenuItem(value: 45, child: Text('45 دقيقة يومياً')),
          DropdownMenuItem(value: 60, child: Text('60 دقيقة يومياً')),
        ], onChanged: (v) => set(() => mins = v!)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: cid == null ? null : () => Navigator.pop(c, true), child: const Text('اعتمد'))],
    )));
    if (ok != true || cid == null) return;
    await sb().from('approved_videos').upsert({'child_id': cid, 'yt_id': id, 'title': title.text.trim().isEmpty ? 'فيديو' : title.text.trim()}, onConflict: 'child_id,yt_id');
    if (mins > 0) await sb().from('children').update({'video_minutes': mins}).eq('id', cid!);
    if (ctx.mounted) toast(ctx, 'اتضاف الفيديو للمعتمدين ✅');
  } catch (e) {
    final c2 = navKey.currentContext;
    if (c2 != null && c2.mounted) toast(c2, 'ما اتضافش: $e');
  }
}
