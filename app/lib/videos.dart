import 'dart:async';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'main.dart';

String? ytId(String s) {
  final t = s.trim();
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(t)) return t;
  final u = Uri.tryParse(t);
  if (u == null) return null;
  String? id;
  if (u.host.contains('youtu.be')) id = u.pathSegments.isEmpty ? null : u.pathSegments.first;
  else if (u.host.contains('youtube.com')) id = u.queryParameters['v'] ?? (u.pathSegments.length >= 2 && (u.pathSegments[0] == 'shorts' || u.pathSegments[0] == 'embed') ? u.pathSegments[1] : null);
  return id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
}

String _day() => DateTime.now().toIso8601String().substring(0, 10);

/// Child side: only videos the parent approved, with a daily time allowance. No search, no browsing.
class ChildVideos extends StatefulWidget {
  final Map child;
  const ChildVideos({super.key, required this.child});
  @override
  State<ChildVideos> createState() => _ChildVideosState();
}

class _ChildVideosState extends State<ChildVideos> {
  late Future<List> _f = _load();
  Future<List> _load() async {
    final id = widget.child['id'];
    final c = await sb().from('children').select('video_minutes').eq('id', id).single();
    final v = await sb().from('approved_videos').select().eq('child_id', id).order('created_at');
    final w = await sb().from('watch_log').select('seconds').eq('child_id', id).eq('day', _day());
    return [c['video_minutes'] as int, v, (w as List).isEmpty ? 0 : w.first['seconds'] as int];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('كرتون 📺')),
        body: FutureBuilder<List>(
          future: _f,
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final limit = s.data![0] as int, vids = s.data![1] as List, used = s.data![2] as int;
            final left = limit * 60 - used;
            if (limit == 0) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('المشاهدة مقفولة دلوقتي. اطلب من بابا يفتحها.', style: TextStyle(fontSize: 18), textAlign: TextAlign.center)));
            if (vids.isEmpty) return const Center(child: Text('مفيش فيديوهات اتضافت لسه'));
            return ListView(padding: const EdgeInsets.all(12), children: [
              Card(color: left > 0 ? Colors.green.shade50 : Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(left > 0 ? 'باقي لك النهاردة ${(left / 60).ceil()} دقيقة' : 'خلصت وقت المشاهدة النهاردة. نكمل بكرة 😊', style: const TextStyle(fontSize: 16)))),
              for (final v in vids)
                Card(child: ListTile(
                  leading: Image.network('https://img.youtube.com/vi/${v['yt_id']}/default.jpg', width: 80, errorBuilder: (_, __, ___) => const Icon(Icons.play_circle)),
                  title: Text(v['title']),
                  enabled: left > 0,
                  onTap: left > 0 ? () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => _Player(ytId: v['yt_id'], title: v['title'], limitSeconds: limit * 60, usedStart: used))); setState(() => _f = _load()); } : null,
                )),
            ]);
          },
        ),
      );
}

class _Player extends StatefulWidget {
  final String ytId, title;
  final int limitSeconds, usedStart;
  const _Player({required this.ytId, required this.title, required this.limitSeconds, required this.usedStart});
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  late final YoutubePlayerController ctl = YoutubePlayerController.fromVideoId(
      videoId: widget.ytId, autoPlay: true, params: const YoutubePlayerParams(showControls: true, showFullscreenButton: false, strictRelatedVideos: true, enableKeyboard: false, playsInline: true));
  Timer? _t;
  int used = 0, pending = 0;
  bool over = false;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    used = widget.usedStart;
    _sub = ctl.stream.listen((v) {
      if (v.playerState == PlayerState.ended && mounted) { try { sb().rpc('complete_activity', params: {'a': 'video'}); } catch (_) {} Navigator.pop(context); }
    });
    _t = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (over) return;
      final st = await ctl.playerState;
      if (st != PlayerState.playing) return;
      used++; pending++;
      if (pending >= 15) await _flush();
      if (used >= widget.limitSeconds) {
        over = true;
        await ctl.pauseVideo();
        await _flush();
        if (mounted) setState(() {});
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _flush() async {
    final p = pending; pending = 0;
    if (p == 0) return;
    try { await sb().rpc('add_watch', params: {'d': _day(), 's': p}); } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    _sub?.cancel();
    _flush();
    ctl.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.limitSeconds - used;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        if (over) Container(width: double.infinity, color: Colors.red.shade100, padding: const EdgeInsets.all(16), child: const Text('خلص وقت المشاهدة النهاردة 😊', textAlign: TextAlign.center, style: TextStyle(fontSize: 18))),
        Stack(children: [
          YoutubePlayer(controller: ctl, aspectRatio: 16 / 9),
          if (over) Positioned.fill(child: Container(color: Colors.black87, child: const Center(child: Text('⏰', style: TextStyle(fontSize: 60))))),
        ]),
        Padding(padding: const EdgeInsets.all(12), child: Text('باقي ${(left < 0 ? 0 : left) ~/ 60}:${((left < 0 ? 0 : left) % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 18))),
      ]),
    );
  }
}

/// Parent side: approve videos by link and set the daily limit.
class VideosAdmin extends StatefulWidget {
  final String childId;
  const VideosAdmin({super.key, required this.childId});
  @override
  State<VideosAdmin> createState() => _VideosAdminState();
}

class _VideosAdminState extends State<VideosAdmin> {
  final link = TextEditingController(), title = TextEditingController();
  late Future<List> _f = _load();
  Future<List> _load() async => [
        (await sb().from('children').select('video_minutes').eq('id', widget.childId).single())['video_minutes'],
        await sb().from('approved_videos').select().eq('child_id', widget.childId).order('created_at'),
      ];
  void _re() => setState(() => _f = _load());

  Future<void> _add() async {
    final id = ytId(link.text);
    if (id == null) { toast(context, 'الرابط مش مفهوم. الصق رابط يوتيوب'); return; }
    try {
      await sb().from('approved_videos').insert({'child_id': widget.childId, 'yt_id': id, 'title': title.text.trim().isEmpty ? 'فيديو' : title.text.trim()});
      link.clear(); title.clear();
      _re();
    } catch (e) {
      if (mounted) toast(context, 'ما اتضافش (يمكن مضاف قبل كده)');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('فيديوهات معتمدة')),
        body: FutureBuilder<List>(
          future: _f,
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final lim = s.data![0] as int, vids = s.data![1] as List;
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(children: [
                const Text('وقت المشاهدة اليومي: '),
                DropdownButton<int>(value: [0, 15, 30, 45, 60, 90].contains(lim) ? lim : 0, items: [for (final m in [0, 15, 30, 45, 60, 90]) DropdownMenuItem(value: m, child: Text(m == 0 ? 'مقفول' : '$m دقيقة'))], onChanged: (v) async { await sb().from('children').update({'video_minutes': v}).eq('id', widget.childId); _re(); }),
              ]),
              const Text('الطفل يشوف الفيديوهات اللي هنا بس، بدون بحث ولا تصفح.', style: TextStyle(color: Colors.grey)),
              const Divider(),
              TextField(controller: link, decoration: const InputDecoration(labelText: 'رابط فيديو يوتيوب')),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم الفيديو')),
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('اعتمد الفيديو')),
              const Divider(),
              for (final v in vids)
                ListTile(
                  leading: Image.network('https://img.youtube.com/vi/${v['yt_id']}/default.jpg', width: 80, errorBuilder: (_, __, ___) => const Icon(Icons.play_circle)),
                  title: Text(v['title']),
                  trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () async { await sb().from('approved_videos').delete().eq('id', v['id']); _re(); }),
                ),
            ]);
          },
        ),
      );
}
